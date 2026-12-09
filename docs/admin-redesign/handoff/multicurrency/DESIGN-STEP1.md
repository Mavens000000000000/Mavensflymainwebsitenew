# Multi-currency step 1: build design

The rate table with its history; quotations start from it; the procurement desk reads it; an empty
currency cell is no longer read as rupees; the hidden rates go once the owner has typed the first rates.

Builders follow this document. Where it says MUST, there is no choice to make. Where the code differs
from what a line here says, the code wins and the builder stops and reports instead of improvising
(the boards' rule, `boards/DESIGN.md` 7.1).

- Approved scope: `multicurrency/PROPOSAL.md` sections 4, 5.1, 10 (step 1), the step-1 parts of 5.5,
  and decisions 1 to 8, all "as recommended". Decision 13 was not answered: nothing is built for
  foreign-currency bank or cash accounts.
- Code: `/home/user/mf-acct`, commit `2f8aa30c` (live). Every `file:line` below was opened at that
  commit for this design. Short names are listed in 11. The live rules estimate is
  `git -C /home/user/mf-acct show 266e489:firestore.rules`, cited as `266e489:N`.
- Inputs: `mc-build/map-quotation-money.md` (ids Q1-Q43, B1-B12), `mc-build/map-desk-rates.md`,
  `mc-build/map-rules-writes.md` (proof rig `mc-build/rig-poc/`, 66/66 under both rule files),
  `multicurrency/proto/rates.html` with `rates-1440.png` and `rates-390.png`, `boards/DESIGN.md`.
- Never opened: `server/app.js`, `server/index.js`. No address from code is written here; the owner
  list is named only as `kSuperAdminEmails` (`admin_providers.dart`, lines 20-23, never quoted).
- No visible string in this design uses U+2192. Menu paths and before/after values use "›".

Where this design chooses differently from the three maps, it says so and why, at the place it does.

---

## 0. Scope

### 0.1 What step 1 delivers

To the owner:
1. **Settings › Currencies and rates.** One table: for SAR, USD and AED a market rate (costs) and an
   agency ROE (prices), each with since when and who set it, a suggested ROE (market rate + cushion,
   rounded up to the next Rs 0.50, decision 3), and a history line for every save, kept for ever in the
   app. Only the owner logins can save (today's rules, 1.6).
2. **The switch.** The first save must carry all three currencies. From that save on, new quotations
   start at the agency ROE (no 77), the desk and the server read only this table (no 74/278/76, no old
   desk table). Until then the desk and the server work exactly as today and new quotations start at
   77; the quotation changes that need no rate apply from the release (listed in 1.4).
3. **The 7-day amber state and a weekly in-app bell item** while any currency was last reviewed more
   than 7 days ago (decision 2). In-app only, low priority (4.6).
4. The website's card is renamed **Website display rates** and the two screens link to each other.

To sales staff (quotation builder):
5. A new quotation starts at today's agency ROE. Lines can be SAR, USD, AED or PKR; a new transport or
   service line has no currency until one is picked. Each currency used has its own ROE, each starting
   at today's agency ROE (not for a currency an old line was counted in: that one waits for a typed
   rate, 2.4). A price-list row keeps its currency. Duplicate starts at today's ROE.
6. Quoting below the agency ROE needs the owner's OK, given in the console by an owner login (2.6).
7. The PDF prints the rate as it is (76.50, not 77) and, for a quotation with dollar or dirham lines,
   one subtotal per currency, each with its rate (2.8).
8. An old quotation keeps its saved total. A dollar or dirham line that was counted as riyals shows a
   warning when opened and stays counted that way, also when the quotation is saved again, until
   someone types the rate for that currency (2.7).

To the procurement desk:
9. Supplier costs and the bill at the market rate; the customer's price at the agency ROE plus the
   margin (decision 7). The tile shows the arithmetic. A quote the server converted before the first
   rates keeps its cost and its customer price while the supplier's row is unchanged (3.1, 3.4), and
   the quote a request was approved on shows, prints and sends the price it was approved at (3.6).
10. An empty currency cell is never rupees: the supplier's usual currency fills it, or the desk picks
    the currency before the quote can be priced or approved (decision 8). Each supplier record gets a
    "Usual currency".

### 0.2 What waits

| Step | What |
|---|---|
| 2 | Booking lines and invoices carry currency and ROE; quotation to invoice copies the rate as a number (PROPOSAL 10, step 2) |
| 3 | Bills keep foreign amount, rate and rupees (voucher fields); halalas and cents everywhere (`vendor-pull.js:424-429` rounds today, `admin_finance.dart:1841-1844` keeps whole units); payments with the bank's rate; the Exchange gain or loss account; receipts for foreign invoices; supplier statements in riyals |
| 4 | Month-end check, the owner's monthly page, report and register columns |
| Rules step (owner's go-ahead) | Deputy and accounts manager as writers (decision 1), an append-only history rule, a server-side check of decision 5 (10) |
| Not built | Decision 13 (foreign bank or cash accounts); a menu entry with a "New" tag (boards-owned shell files, 5.3) |

### 0.3 Frozen

- Numbering, discount rules (`admin_quotation_models.dart:569-618`), rupee rounding, the
  invoice-equals-quotation rule (`quotation_to_invoice.dart:213-240`), error codes, API actions and
  responses, PDF fonts, colours and layout, the Urdu/English pre-print gate (`print_language.dart:1-15`),
  old records (never rewritten, never re-priced on read).
- The B2B path: `SegmentedOption('B2B — Travel agent')` (`quotation_new_flow.dart:350-351`), the
  builder's B2C/B2B choice and agent fields, `_masterRate` / `_visaMasterRate`
  (`admin_quotation_builder.dart:810-812`, `:824-834`), the readiness check "Agent / Agency + Agent Code
  (B2B)" (`document_wiring.dart:179-187`), the PDF client line (`document_strings.dart:608-610`), the B2B
  invoice prefill (`quotation_to_invoice.dart:251-264`). Pricing has no client-type branch
  (`document_wiring.dart:121-151`), so the approved currency changes apply to B2B and B2C alike and
  every B2B result for riyal and rupee lines is unchanged (2.9).
- Files: `firestore.rules`, `admin_providers.dart` (boards MUST NOT, `boards/DESIGN.md:1944-1949`),
  every file the boards change (5.3), the server's quotation code (`quotation-native.js`,
  `quotation-channel.js`), `app_currency.dart` (website table and its built-ins).
- The analyzer's 39 findings and the density guard's 68 findings stay exactly as they are (6.8). In
  files step 1 edits they sit at: `admin_hotel_desk.dart:2, :21, :5734, :8407, :9278`;
  `admin_quotation_builder.dart:1679, :2170, :4445, :5769, :5816`; `quotation_adapter.dart:1357, :1358,
  :1419` (`boards/baseline/logs/analyze.log`). Builders MUST NOT touch those lines and MUST NOT call
  `_keyedNumField` / `_keyedIntField` (builder `:5769`, `:5816`) or read `_docSettingsLoader` /
  `_pdfRenderer` (adapter `:1357-1358`): using them would remove a finding and change the list.

---

## 1. Data

### 1.1 The two documents

Both live under `settings/`, the only place a staff-readable, owner-writable document can exist under
both rule files (1.6). A history sub-collection is refused even to the owner (proof rig A13, A14) and a
new collection is refused to everyone (A17), so the history is a second `settings` document. Names
follow the proof rig (`rig-poc/fxwrites-poc.mjs:152-153`); the desk map's `fxRateHistory` is not used.

**`settings/fxRates`** (the rates in force; small; streamed by the desk, read once by the builder):

| Key | Type | Meaning |
|---|---|---|
| `schema` | int | `1` |
| `version` | int | `1` after the first save, +1 on every save. The save transaction refuses when it changed since the form opened |
| `firstRatesAt` | string, ISO UTC | Set by the first save, never changed. **The switch** (1.4) |
| `updatedAt` | string, ISO UTC | Last save |
| `updatedBy` | string | The saver's login address (stored, never printed or logged) |
| `updatedByName` | string | `StaffMember.name` of the saver |
| `market` | map code › number | PKR for 1 unit, for costs, as typed (at most 4 decimals). Keys `SAR`, `USD`, `AED` |
| `marketSet` | map code › `{at, by, byName}` | When and by whom each market rate was last changed (not touched by a save that keeps the number) |
| `agency` | map code › number | Agency ROE, PKR for 1 unit, for prices, as typed (at most 4 decimals) |
| `agencySet` | map code › `{at, by, byName}` | As `marketSet`, for the agency ROE |
| `cushion` | map code › number | Rupees added to the market rate for the suggestion. Starts at SAR 1.50, USD 5.50, AED 1.50 (decision 3) |
| `reviewed` | map code › `{at, by, byName}` | Every save that includes the currency, changed or not. Drives the 7-day state (1.3) |

PKR is never stored: it is always 1. Market and agency numbers sit in separate top-level keys with
separate stamps so that the later rules step can let a deputy change `agency`/`agencySet` only and the
accounts manager `market`/`marketSet` only, with `affectedKeys().hasOnly(...)`, without reshaping the
document (the rules map's reason, `map-rules-writes.md` 5).

**`settings/fxRatesLog`** (the history; read by the rates screen only):

```
schema: 1
count: 41                       // entries after the last save
updatedAt: ISO UTC
entries: [                      // oldest first; one entry per save
  { id: "r0042",                // "r" + the table version this save produced, 4+ digits
    version: 42,
    at: ISO UTC, by: <login>, byName: "CEO",
    kind: "first" | "change" | "review",
    reason: "Weekly review",    // required, 1-80 characters
    note: "Bank rate sheet of 7 Dec.",   // optional, 0-200 characters
    changes: [ { code: "SAR",
                 marketFrom: 74.80 | null, marketTo: 74.92,
                 agencyFrom: 76.50 | null, agencyTo: 76.50,
                 cushion: 1.50 } ] }
]
```

- `kind`: `first` for the first save (three changes, `...From` null); `review` when no number changed;
  `change` otherwise. One entry per save (one change per currency in it) so that the later append-only
  rule needs to check exactly one new element (`map-rules-writes.md` 5).
- Size: about 300 bytes an entry. The writer refuses at 2,500 entries (about 750 KB, under the 1 MiB
  document limit) with: "The rate history is full. Ask for it to be moved to a new page before saving."
  At three saves a week that is 16 years.

**Rates as typed.** Every rate is parsed into integer ten-thousandths (`parseRateUnits`, 1.2) and
stored as the double those units give back, so 76.5 typed is stored 76.5 and printed 76.50; 74.9235 is
stored and printed 74.9235. A fifth decimal is refused at the form. All rate comparisons and the
suggestion use the integer units, never doubles.

### 1.2 Pure API (`lib/data/models/rate_table.dart`, new, no Flutter, no Firebase)

```dart
const kRateCurrencies = ['SAR', 'USD', 'AED'];            // decision 6 (PKR is the base)
const kRateReviewDays = 7;                                  // decision 2
const kDefaultCushion = {'SAR': 1.5, 'USD': 5.5, 'AED': 1.5};   // decision 3
const kRateUnit = 10000;                                    // ten-thousandths
const kRoeStepUnits = 5000;                                 // Rs 0.50
const kRateHistoryCap = 2500;
const kRateTablePath = 'settings/fxRates';
const kRateLogPath = 'settings/fxRatesLog';
const kLegacyDeskRatesPath = 'settings/currencyRates';
const kPkOffset = Duration(hours: 5);                       // Pakistan time, no daylight saving

int? parseRateUnits(String raw);      // "76.5" › 765000; "74.9235" › 749235; null for blank,
                                      // text, <= 0, or more than 4 decimals; commas and spaces ignored
int rateToUnits(double rate);         // (rate * 10000).round()
double unitsToRate(int units);
String formatRate(double rate);       // 2 to 4 decimals, no grouping: 76.5 › "76.50",
                                      // 280 › "280.00", 74.9235 › "74.9235", 74.925 › "74.925"
String formatRateShort(double rate);  // the documents' own `_fmt` / `_num` text for a rate with at
                                      // most 2 decimals (`document_wiring.dart:44`,
                                      // `quotation_to_invoice.dart:107-108`), else as typed:
                                      // 77 › "77"; 76.5 › "76.50"; 280 › "280"; 74.9235 › "74.9235"
double suggestedRoe(double market, double cushion);
      // units: ceil((m + c) / 5000) * 5000. 74.92+1.50 › 76.50; 280.95+5.50 › 286.50;
      // 76.50+1.50 › 78.00; 75.00+1.50 › 76.50 (already on the step: unchanged)
bool isRateStale(DateTime? reviewedAt, DateTime now);
      // null › true; now - reviewedAt > 7 x 24 h › true; exactly 7 x 24 h › false
DateTime nextWeeklyReview(DateTime lastReview);
      // the first Monday 00:00 Pakistan time strictly after the Pakistan date of lastReview, as UTC
String pkDay(DateTime utc);           // "Mon 7 Dec"
String pkDayTime(DateTime utc);       // "Mon 7 Dec 2026 · 10:05"
String pkLongDate(DateTime utc);      // "Tuesday, 8 December 2026"
String pkDayMonth(DateTime utc);      // "14 Dec" (review tile, phone chip "Reviewed 7 Dec")
String pkDayTimeShort(DateTime utc);  // "Mon 7 Dec, 10:05" (review tile caption)

class RateStamp { final String at, by, byName; DateTime? get when; }   // at = ISO UTC
class RateRow {
  final String code; final double market, agency, cushion;
  final RateStamp marketSet, agencySet, reviewed;
  int get gapUnits => rateToUnits(agency) - rateToUnits(market);
  double get gap; double get gapPercent;   // 1.58 and 2.1 for SAR 74.92 / 76.50
}
class RateTable {
  const RateTable({...});
  static const empty = RateTable();
  factory RateTable.fromMap(Map<String, dynamic>? m);   // tolerant, never throws; a currency
                                                        // with market or agency <= 0 is absent
  Map<String, dynamic> toMap();                         // exactly the shape of 1.1
  final int version; final String firstRatesAt; final Map<String, RateRow> rows;
  bool get isLive => firstRatesAt.isNotEmpty;
  double? marketFor(String code); double? agencyFor(String code);
  // No FxRates here: FxRates.split is stream D's (fx.dart, 7). D builds the desk's
  // rates from `rows` with FxRates.fromRateTable (3.1) in its own stream (3.2).
}
class RateChange { final String code; final double? marketFrom, agencyFrom;
                   final double marketTo, agencyTo, cushion; }
class RateLogEntry { final String id, at, by, byName, kind, reason, note;
                     final int version; final List<RateChange> changes;
                     factory RateLogEntry.fromMap(Map<String, dynamic> m); Map<String, dynamic> toMap(); }
class RateEditLine { final String code; final String market, agency, cushion; }   // raw text
class RateEdit { final List<RateEditLine> lines; final String reason, note;
                 final int openedVersion; final bool first; }
sealed class RateEditOutcome {}
class RateEditApplied extends RateEditOutcome { final RateTable next; final RateLogEntry entry; }
class RateEditRefused extends RateEditOutcome { final String message; }

RateEditOutcome applyRateEdit(RateTable current, RateEdit edit,
    {required String by, required String byName, required DateTime now});

abstract interface class RateTableSource { Future<RateTable> readRateTable(); }

({String id, Map<String, Object?> data})? rateReminderFor(RateTable table, DateTime now);  // 4.6
```

`applyRateEdit` refusals (each returns `RateEditRefused`, never throws), checked in this order:
1. `edit.openedVersion != current.version` › "Someone saved the rates while you were typing. Nothing was
   saved. Close this and open Change rates again to see the new numbers."
2. `edit.first` and the table is already live, or not `edit.first` and the table is not live › the same
   sentence as 1.
3. A first save without all of SAR, USD and AED › "Type both numbers for SAR, USD and AED. The first
   save sets all three."
4. A market rate that `parseRateUnits` refuses › "Type the SAR market rate as a number above 0, with up
   to 4 decimals, for example 74.92."
5. An agency ROE that `parseRateUnits` refuses › "Type the SAR agency ROE as a number above 0, with up
   to 4 decimals, for example 76.50."
6. A cushion that is not 0 or more with at most 2 decimals › "Type the SAR cushion in rupees, for example
   1.50."
7. Agency ROE below the market rate (units) › "The SAR agency ROE (75.00) cannot be below the market
   rate (76.20)."
8. Empty reason › "Type a reason, for example Weekly review."

`applyRateEdit` builds the next table: `version + 1`; `firstRatesAt = now` on the first save; for each
line, `market`/`agency`/`cushion` set; `marketSet[code]` replaced only if the market units changed,
`agencySet[code]` only if the agency units changed (both on the first save); `reviewed[code] = {now,
by, byName}`; `updatedAt/By/ByName`. The entry is `kind` first/change/review as in 1.1.

### 1.3 The 7-day state (decision 2)

- A currency is **review due** when `isRateStale(reviewed[code].at, now)`. Its amber state shows on the
  rates screen (status chip, band tile), in the quotation builder (the agency line under each ROE
  field) and on the desk (rates line), all from this one function. It never blocks anything.
- "Next weekly review" = `nextWeeklyReview(latest reviewed.at over the three currencies)`.
- The same rule raises the bell item (4.6).

### 1.4 The switch: "once you have typed the first rates"

- Live = `settings/fxRates.firstRatesAt` is a non-empty string. The first save sets it in the same
  transaction as the first history entry and requires all three currencies with both numbers, so no
  currency is ever half-switched.
- Before the switch (from the release until the owner's first save), **the rates behave as today**:
  new quotations start at 77 (`admin_quotation_builder.dart:406`); Duplicate copies the old ROE
  (`admin_quotation_list.dart:440`); the desk converts with `settings/currencyRates`
  (`admin_hotel_desk.dart:136-144`); the server merges that document over `DEFAULT_RATES`
  (`vendor-pull.js:74-85`); one number for cost and price.
  These step-1 changes apply from the release regardless of the switch, because none needs a rate:
  - an empty currency cell is no longer rupees (decision 8, 3.3); the old table's only console writer
    is removed (3.5);
  - quotations: a new transport or service line has no currency until one is picked; on the native
    engine, dollar and dirham lines can be added, each with an ROE that staff type (no agency ROE
    exists yet to start from or to compare with); a price-list row keeps its currency (2.2);
  - the quotation PDF prints the rate as it is ("77.00", "76.50") and, with dollar or dirham lines, one
    line per currency (2.8); an old line counted as riyals shows its warning (2.7);
  - a builder or Duplicate whose read of `settings/fxRates` fails waits for "Try again" (2.4, 2.11),
    because the console cannot tell then whether the first rates exist;
  - the Settings card and the rates screen (4.1-4.3).
  The owner's notes (8.7) say the same.
- After the switch: new quotations and Duplicate start at the agency ROE; a currency without an agency
  ROE starts empty and Save waits for a typed rate; the desk and the server read only `settings/fxRates`;
  `DEFAULT_RATES` and `settings/currencyRates` are never consulted again for a new figure (3.1, 3.4).
- `settings/currencyRates` is left exactly as it is, as history, read only in the console (PROPOSAL
  10.4). A later clean-up commit may delete `DEFAULT_RATES` and the old read path once the live database
  shows `firstRatesAt`; step 1 keeps them.

### 1.5 The supplier's usual currency (decision 8)

- `vendors/{id}.usualCurrency`: `''` (not set), `PKR`, `SAR`, `USD` or `AED`. New field on `Vendor`
  (`vendor.dart:27-60` constructor, `:202-233` `toMap`, `:235-278` `fromMap`; read `''` when absent).
- Written by the vendor dialog (3.6) through `saveDoc('vendors', id, doc)` = `set(merge: true)`
  (`admin_providers.dart:653-660`) and by the desk's "Also make this the supplier's usual currency"
  (3.6) with `update({'usualCurrency': code})` (an `update`, so a supplier that exists only in the old
  `hotelVendors` collection gets no stub `vendors` document; the failure is reported in words).
- The dialog writes the key only when a person changed it, or when the supplier is new, exactly like
  `enabled` (`admin_hotel_desk.dart:7556-7564`), so a stale dialog cannot wipe a value set from the
  desk meanwhile.
- The server's pull already loads every field of every vendor (`vendor-pull.js:739-747`), so it needs
  no extra read.
- Not the services registry's per-service currency: it starts at PKR for every service
  (`service-registry.js:35`) and is rewritten on every registry save
  (`vendor_pipeline_dialogs.dart:396-404`); using it would bring "blank means rupees" back. Unchanged.

### 1.6 Every step-1 write, under both rule files

The rule blocks involved are byte-identical in the two files (`map-rules-writes.md` 0.3; checked again
for this design). Repo file sha256 `71b7a92e…41c8` (1,244 lines); `266e489` sha256 `0660892b…1455`
(1,063 lines).

| # | Write | Who, from where | Rule, repo / 266e489 | Result |
|---|---|---|---|---|
| W1 | `settings/fxRates` (whole document, in a transaction with W2) | owner login, rates screen | `firestore.rules:980-983` / `266e489:814-817`: `allow read: if isPublicSetting(id) \|\| isStaff(); allow write: if isSuperAdmin();` | owner logins only. Refused for a `super`-department staff record, Accounts, Sales, a desk login and a System Admin (rig A3-A7) |
| W2 | `settings/fxRatesLog`: `entries` arrayUnion one entry, `count`, `updatedAt`, merge | same transaction | same | same |
| W3 | `activity/{auto}` through `AdminRepo.logChange` (`admin_providers.dart:522-542`), after W1/W2 commit, best effort | the saver | `firestore.rules:1238-1242` / `266e489:1057-1061`: `allow create: if isStaff();` | allowed |
| W4 | `notifications/fxReview_<Monday>_<codes>` merge-set, fixed content, no `readBy` key (4.6) | any staff session that sees a stale table | `firestore.rules:657, 660-662` / `266e489:572, 575-577`: `allow create: if isStaff(); allow update: if isStaff() && request.resource.data.diff(resource.data).affectedKeys().hasOnly(['readBy']);` | first write creates; an identical repeat changes no key and passes, keeping the owner's read mark; different content under the same id is refused and ignored (rig E1, E6, E7) |
| W5 | `vendors/{id}.usualCurrency` | `procurement.vendors` holders (vendor dialog, desk checkbox) | `firestore.rules:449-452` / `266e489:364-367`: `allow update: if hasPerm('procurement.vendors') \|\| vendorTallyOnly();` | allowed for `procurement.vendors` and the owner; refused for a `procurement.manage`-only login and Sales (rig B1-B7) |
| W6 | `hotelQuotes/{id}`: `currencyPick`, `currencyPickByName`, `currencyPickAt` (3.6) | `procurement.manage` holders, desk tile | `firestore.rules:463-466` / `266e489:378-381`: `allow write: if hasPerm('procurement.manage');` | allowed; view-only and Sales refused (rig C1-C4, there on `currency`; no field checks exist, so the key does not matter) |
| W7 | `hotelQuotes/{id}` from the desk-side legacy sync (existing write, `admin_hotel_desk.dart:487-490`) | `procurement.manage` | same | allowed (content changes only, 3.3) |
| W8 | Approval chain, existing writes with step-1 figures: quotes batch (`admin_hotel_desk.dart:6064-6074`), vendor tally (`:6083-6087`), `hotelRequests/{id}` via `advanceHotelRequest`, private costing with extra keys (`:6126-6136`), `sellingPkr` (`:6137-6142`), the bill via `autoPost` (`:6184-6195`) | desk login | `hotelRequests` update `firestore.rules:370` / `266e489:285`; `private/{docId}` write `firestore.rules:389-392` / `266e489:304-307` (`hasPerm('procurement.manage')`) | allowed as today. The bill is refused for a desk login that is not Accounts under both files, as today (rig D4, pre-existing; `map-rules-writes.md` 8 trap 3) |
| -- | `settings/currencyRates` | nobody in step 1 | -- | the console writer is removed (3.5) |
| -- | `quotations/{n}` | server only (Admin SDK) | clients may never create or update (`firestore.rules:722`); no block at all in `266e489` | not a rules question; step 1 adds no client write and no new client read there |
| -- | `hotelQuotes` stamps, auto-send, private costing from the server | server (Admin SDK) | not evaluated | n/a |

Reads step 1 adds: `settings/fxRates`, `settings/fxRatesLog`, `settings/currencyRates` (already read
today) by every enabled, verified staff login (`firestore.rules:981` / `266e489:815`; not in the public
list `firestore.rules:965-979` / `266e489:799-813`, so the internet and customers are refused, rig A8-A12),
including the builder's second read at Save (2.4); and one `get` of `hotelQuotes/{id}` per answered row
in the desk-side legacy sync (3.3), `hasPerm('procurement.view')` under both files (`firestore.rules:464`
/ `266e489:379`), the rule the desk's quotes stream already needs (`admin_hotel_desk.dart:190-204`).

**Who may change what, under today's rules:**

| Number | PROPOSAL | Step 1 (today's rules) |
|---|---|---|
| Agency ROE | the owner, or one deputy the owner names (decision 1) | owner logins only |
| Market rate | the owner, or the accounts manager (section 4) | owner logins only |
| Cushion | (decision 3) | owner logins only |
| Usual currency of a supplier | (decision 8) | `procurement.vendors` holders |
| Currency of one quote whose cell was empty | (decision 8) | `procurement.manage` holders |
| Below-agency OK on a quotation | the owner (decision 5) | an owner login saving the quotation (2.6) |

"Owner login" is the console's own question `canEnterWorkspace(me, Workspace.ceo)`
(`department_portal.dart:116-122`): department Super Admin AND an address in `kSuperAdminEmails`, the
same addresses the rules' `isSuperAdmin()` lists (`firestore.rules:30-36`). A staff record that merely
says "Super Admin" would see a button the rules refuse (rig A3), so it is never the test.

**When the rules are later published (decision 1).** The owner names a deputy and an accounts
manager; the screen then offers each the one field the rule lets them change. Draft for that later
step only (it must be proved in the emulator and merged onto the LIVE rules, never deployed from the
repo file, `firestore.rules:706-710`):

```
// inside match /settings/{id}: keep read; narrow the owner write; add the two writers
allow write: if isSuperAdmin() && !(id in ['fxRates', 'fxRatesLog']);
allow create, update, delete: if id in ['fxRates', 'fxRatesLog'] && isSuperAdmin();
allow update: if id == 'fxRates' && isStaff() && resource != null && (
     (request.auth.token.email == resource.data.get('deputy', '')
      && request.resource.data.diff(resource.data).affectedKeys().hasOnly(
           ['agency', 'agencySet', 'cushion', 'reviewed', 'version',
            'updatedAt', 'updatedBy', 'updatedByName']))
  || (request.auth.token.email == resource.data.get('marketKeeper', '')
      && request.resource.data.diff(resource.data).affectedKeys().hasOnly(
           ['market', 'marketSet', 'reviewed', 'version',
            'updatedAt', 'updatedBy', 'updatedByName'])));
allow update: if id == 'fxRatesLog' && isStaff() && resource != null
  && request.resource.data.entries.size() == resource.data.entries.size() + 1
  && request.resource.data.entries[0:resource.data.entries.size()] == resource.data.entries
  && request.resource.data.entries[resource.data.entries.size()].by == request.auth.token.email;
```

The `deputy` and `marketKeeper` keys are added to `settings/fxRates` in that step; nothing in step 1's
shapes changes. Promises that need this rule, and step 1's behaviour until then, are in 10.

---

## 2. Quotation money

### 2.1 Where the rates come from

- Seam `RateTableSource` (1.2), implemented by `LiveQuotationAdapter`
  (`quotation_adapter.dart:1313`) with one method that calls `fetchRateTable()` (4.7): a one-time `get`
  of `settings/fxRates`, `RateTable.empty` when `FirebaseBootstrap.initialized` is false. The
  `QuotationAdapter` interface (`quotation_adapter.dart:1068-1145`) is NOT touched: four test fakes
  implement it with no `noSuchMethod` (`phase1_wizard_test.dart:31`, `phase1_goldens_test.dart:35`,
  `quotation_console_phase1_test.dart:107`, `quotation_phase2_test.dart:29`).
- The builder and the list ask `adapter is RateTableSource`. An adapter that is not one (the fakes,
  `UnconnectedQuotationAdapter`, `quotation_adapter.dart:1704`) keeps today's rates exactly: start at
  77, no rate checks, no new readiness rows, a box of SAR and PKR (2.2, 2.5); only the empty currency of
  a new line (2.2) applies to it too. No builder parameter is added (two of the eight call sites are boards files:
  `admin_dashboard.dart:389`, `admin_dashboard_home.dart:1453-1454`).
- The quotation uses the **agency ROE only**, never the market rate (PROPOSAL 4).

### 2.2 Line currencies

- `kQuotationLineCurrencies = ['SAR', 'USD', 'AED', 'PKR']` and `kOwnRoeCurrencies = ['USD', 'AED']`
  (new constants in `admin_quotation_models.dart`). SAR keeps its existing ROE (`pricing.roe`); PKR has
  none.
- Hotel and visa lines stay riyals only (`rateSar`, `admin_quotation_models.dart:303`, `:386`).
- The model defaults stay `'SAR'` (`admin_quotation_models.dart:425`, `:477`): old payloads and tests
  build lines without a currency and rely on it (`quotation_adapter.dart:480-482`, `:501-503`).
- **No default for a new line**: the builder seeds `const TransportLine(qty: 1, currency: '')` and
  `const ServiceLine(qty: 1, currency: '')` instead of `:3395` and `:3631`. The popup's Save stays off
  until a currency is picked (2.10). A line with `currency == ''` can never join the quotation.
- **Which currencies the box offers**: SAR, USD, AED, PKR only when the adapter is a `RateTableSource`
  and the masters have loaded live: `!_mastersLoading && _mastersError == null &&
  !widget.adapter.mastersIsMock` (`admin_quotation_builder.dart:339-340`; native masters answered, the
  one client-side sign that the native engine keeps the client's figures as sent,
  `quotation_adapter.dart:879-925`). `isMock` is a static that starts true and changes only on a live
  answer or the deploy-gated fallback, not on a network failure (`quotation_adapter.dart:905-923`), so
  the loading and failed states are tested first and each has its own helper (2.10). SAR and PKR only
  otherwise. Reason: in the sheet engine the save goes through `toScriptQuotation` with one
  `summary.roe` (`quotation-channel.js:302`) and passes `cur: t.currency` per line (`:264`, `:272`);
  how the workbook prices a `USD` line is not in the repository, so dollar and dirham lines are offered
  only where the client's figures are stored as sent. In the sheet engine (masters loaded and labelled
  sample) the builder also shows no USD or AED ROE field, sends no `currencyRoe` and prices every
  dollar or dirham line as riyals, as today; such a line may stay only as an unchanged old line (2.7).
  Which engine is live is checked read-only at release (8.5).
- **Codes are normalised** (`trim().toUpperCase()`) wherever step 1 reads a line's currency: routing,
  `foreignCurrenciesInUse`, the old-line check and the readiness items (today's picks store
  `m.currency` as given, `admin_quotation_builder.dart:3410`, and `fromJson` keeps its case,
  `quotation_adapter.dart:480-482`, `:501-503`; `_isPkr` already normalises, `document_wiring.dart:91`).
  An old `usd` line is a USD line.
- **Price-list picks** (transport `admin_quotation_builder.dart:3403-3420`, service `:3639-3655`): the
  line takes `m.currency.trim().toUpperCase()`, `''` read as `SAR` (`quotation_adapter.dart:872` already
  reads a missing key as SAR). If the code is offered by the box: rate filled as today (`_masterRate(m)`,
  B2B unchanged); if it is USD or AED and the quotation has no ROE for it yet, that ROE starts at
  today's agency ROE (2.4), unless an old line uses that code (2.7). If the code is not offered: name,
  route and vehicle filled, currency set to `''` and rate to 0 (so an existing SAR line never keeps
  its old rate under the new name), warning (2.10); the popup's Save waits for a pick. Today such a
  pick sets a value the dropdown has no item for (`:3410`, `:3645` with `items: const ['SAR', 'PKR']`
  at `:3557`, `:3811`) and prices it as riyals.
- **Hotel picks** (`:2883-2902`): a guard like the visa one (`:3201-3240`) would make a hotel master
  whose currency is not SAR (or empty) fill name, city, stars and room type but NOT the rate or the
  extra-bed rate, with a warning. It would apply the approved rule "a dollar or dirham price taken from
  a price list keeps its own currency" to the one line kind that cannot hold one, but it reaches past
  the lines the proposal cites and changes a B2B (and B2C) pick result for such a master. It is
  **built only if the lead answers yes before R1** (10, item 9, 7); without that answer hotel picks
  stay exactly as today. Either way nothing changes for a SAR master.

### 2.3 Formulas

Notation: `S` = riyal-side subtotal (hotels + visas + SAR transport/service lines + rupee lines divided
by the riyal ROE, today's grammar, `document_wiring.dart:126-141`), `R` = riyal ROE (`pricing.roe`),
`F_c` = total of the transport/service lines in currency `c` that have an ROE `R_c`, `P_items` =
`pkrItems` (always 0, `document_wiring.dart:352-354` note).

```
line total            = rate x qty, in the line's own currency                 (unchanged, :85-89)
sarInPkr              = S x R                                                    (unchanged, :566)
foreign part c        = F_c x R_c          for c in USD, AED with R_c > 0        (new)
grossTotalPkr         = sarInPkr + P_items + sum over c of F_c x R_c             (new term; 0 when none)
discountPkr           = today's rules on grossTotalPkr: Percentage of it; SAR Amount x R (the riyal ROE);
                        PKR Amount; Round To Total = gross - target; bounded to [0, gross] (:569-618)
netTotalPkr           = grossTotalPkr - discountPkr                              (unchanged, :620)
netTotalSar           = netTotalPkr / R                                          (unchanged meaning, :621)
grossTotalSar         = S                                                        (on-screen row, riyal side)
stored grossTotalSar  = S                       when there is no foreign part (today, bit for bit)
                      = grossTotalPkr / R       when there is one (riyal equivalent of the whole gross,
                                                so stored grossTotalSar x roe == grossTotalPkr holds for
                                                every stored quotation, as it does today)
```

A USD or AED line WITHOUT an ROE is priced exactly as today, as riyals (into `S`). That is the old-line
case of 2.7; for any other line the builder never lets it be saved or printed that way (2.5) and never
shows a total that includes it (the waiting state, 2.10).

**Rounding.** Rupees: whole rupees, only at the end, exactly as today (`rs(p.netTotalPkr.round())`,
builder `:1903`; stored totals `_roundTo(v, 0)`, `quotation_adapter.dart:222-225`, `:338-341`).
Riyals, dollars, dirhams: full precision in the arithmetic, shown with 2 decimals, stored riyal totals
at 2 decimals (`_roundTo(v, 2)`). Rates: as typed, up to 4 decimals (1.2). No intermediate rounding.

**Model change.** In `admin_quotation_models.dart` (pure):

```dart
class CurrencySubtotal {               // one foreign currency on a quotation
  const CurrencySubtotal({required this.code, required this.subtotal, required this.roe});
  final String code; final double subtotal; final double roe;
  double get inPkr => subtotal * roe;
}
class AgencyRoeSnapshot { const AgencyRoeSnapshot({required this.roe, required this.since});
                          final double roe; final String since; }     // since = ISO UTC
class BelowAgencyOk { const BelowAgencyOk({required this.byName, required this.at, required this.roes});
                      final String byName; final String at; final Map<String, double> roes; }
// QuotationPricing gains:   this.otherCurrencies = const <CurrencySubtotal>[]
//   double get grossTotalPkr => sarInPkr + pkrItems + otherCurrencies.fold(0.0, (a, c) => a + c.inPkr);
//   double get grossTotalSarEquivalent =>
//       otherCurrencies.isEmpty ? grossTotalSar : (roe == 0 ? 0 : grossTotalPkr / roe);
```

`DocumentPriceSummary` (`document_models.dart:184-266`) gains the same `otherCurrencies` and the same
`grossTotalPkr`. With an empty list both getters return `sarInPkr + pkrItems + 0.0`, which is
bit-identical to today's value, so every riyal and rupee quotation keeps every figure.

**Wiring.** `liveQuotationPricing`, `buildQuotationPricing` and `buildQuotationSections`
(`document_wiring.dart:121`, `:360`, `:193`) gain `Map<String, double> currencyRoe = const {}`. Per
transport/service line: PKR as today; SAR as today; a code in `kOwnRoeCurrencies` with `currencyRoe[c] >
0` goes to `otherCurrencies` (summed per code, order USD then AED), not to the riyal subtotal; any other
code as today (riyals). `buildVoucherSections` (`:401-435`) keeps its signature and passes nothing, so
vouchers are unchanged (amounts are stripped there, `:425-431`). Every caller passes the rates: builder
`_pricing` (`admin_quotation_builder.dart:838-846`) and renders (`:1358-1374`), list `_onBuilderSaved`
(`admin_quotation_list.dart:293-301`), `QuotationDraft.toJson` (`quotation_adapter.dart:237-245`),
`buildQuotationDocumentFromDraft` (`:1176-1192`), `quotationToInvoicePrefill`
(`quotation_to_invoice.dart:176-184`). New pure helpers in the same file:

```dart
List<String> foreignCurrenciesInUse({required List<TransportLine> transport,
    required List<ServiceLine> services});   // codes not SAR/PKR used by a line with a service name,
                                              // USD, AED, then others A-Z
List<String> currenciesWithoutRoe({required List<TransportLine> transport,
    required List<ServiceLine> services, required Map<String, double> currencyRoe});
double riyalLinesSubtotal({...});            // hotels + visas + SAR lines (+ old foreign lines with no
                                              // ROE), without rupee lines: the "Riyal services" figure
```

**Section tables in the PDF** (L5 option a of the quotation map; no renderer change): a USD or AED line
WITH an ROE gets `rateLabel` `'USD ${_fmt(total)} @ ${formatRateShort(rate)}'` (the grammar of today's
rupee label, `document_wiring.dart:283-284`), `amountSar` = `total x rate / R` (0 when `R == 0`, as the
rupee path guards at `:273-275`), and `amountNote` = the rupee value, `'PKR 140,000'` (grouped, whole
rupees). The rupee label's ROE uses the same `formatRateShort(roe)` in place of `_fmt(roe)` (`:284`,
`:329`), so the rows of one table print rates the same way: 'PKR 150000 @ 77' (as today) beside
'USD 500 @ 280'; a rate with 3 or 4 decimals prints as typed ('@ 74.9235', today '@ 74.92'); every rate
with at most 2 decimals prints exactly as today.
The section subtotal includes that riyal equivalent, as it already includes rupee lines. A line without
an ROE prints exactly as today (`:285`, `:330`). The transport label keeps printing `SAR` for a
non-rupee line without an ROE, as today.

### 2.4 The starting ROE

- **New quotation** (no number, no `initialDraft`; builder `initState`, `:400-443`): if the adapter is a
  `RateTableSource`, the builder reads the table once (`_loadRates`, next to `_loadMasters` at `:425`).
  While it loads: "Rates finished loading" is a missing readiness item (2.5) and the SAR field shows
  "Loading today's rates…".
  - table not live › `_roe` stays 77 (today), helper "No agency ROE yet — new quotations start at 77
    until the owner saves the first rates." (decision L1 of the map: the 77 stays until the first rates).
  - table live › `_roe = agency SAR`, unless the user or a restore already set the ROE
    (`_roeTouched`); the field rebuilds (`ValueKey` with `_roeFieldEpoch`, because
    `initialValue: '$_roe'` at `:4519` is read once). Snapshots: "Snapshots on a quotation with no
    number" below.
  - read failed › "Today's rates could not be loaded: <reason>." with "Try again"; Save and the
    quotation documents wait ("Rates finished loading" stays missing). No hidden rate is used.
- **A currency added to the quotation** (a USD or AED line saved from its popup, or picked from a price
  list, while the quotation has no ROE for it): its ROE starts at today's agency ROE when the table is
  live and has it; otherwise the field is empty and Save waits. Never 77, never a riyal ROE. **Except a
  code an old line uses** (`_oldLineCodes`, 2.7): its ROE is never filled automatically, by a new line,
  a popup save or a pick, because that would re-price the old line at a rate nobody typed (an old USD
  150 counted at R 77 = Rs 11,550 would become 150 x 286.50 = Rs 42,975 the moment a USD 50 transfer is
  added). Only typing the ROE or "Use today's rates" sets it.
- **Snapshots on a quotation with no number** (new, restored or Duplicate): after every successful read
  of a live table, the snapshot of SAR and of every code in use is taken from that table, whatever the
  ROE and `_roeTouched` say, so the below check (2.5) always compares with today's agency ROE (a draft
  autosaved at 76.50 and restored after the agency ROE rose to 78.00 is below it). Save of such a
  quotation reads the table again first (one `get` through the same seam); when its `version` changed,
  the snapshots are re-taken and readiness is checked again before anything is sent, which also covers
  a builder opened before the switch or before a rate change; if that second read fails, the table
  already loaded is used. A numbered (reopened) quotation keeps its saved snapshots.
- **Restore** of an autosaved draft (`:2138-2143`) and **reopen** (`_loadExisting`, `:650-708`,
  `_applyDraft` `:711-768`): the saved ROEs are kept (a restored draft's snapshots follow the previous
  bullet). The table is read for display and checks only; loading it never changes a rate (so
  `_hasUnsavedEdits`, `:228-231`, stays false on a reopened quotation and "Create invoice" is not
  blocked, `:1190-1197`).
- **Duplicate** (`admin_quotation_list.dart:405-470`): see 2.11.
- **"Use today's rates"** (reopened, restored or expired quotation; PROPOSAL 6 "After that, re-pricing
  uses the rate of the day"): shown under the ROE fields when the table is live and at least one
  currency in use has an ROE different from today's agency ROE. Pressing it sets SAR and every currency
  in use to today's agency ROE, takes fresh snapshots, clears the owner's OK and any old-line state
  (2.7). It never runs by itself. Its helper says it re-prices the quotation (2.10).
- **Not RateTableSource** (tests, unconnected): 77 as today, no loading, no checks.

### 2.5 Builder state and the Save gate

New state in `_AdminQuotationBuilderState` (beside `_roe`, `:136`):

```dart
Map<String, double> _currencyRoe = {};              // USD, AED
Map<String, AgencyRoeSnapshot> _agencyRoe = {};     // SAR, USD, AED: agency ROE when each ROE was set
BelowAgencyOk? _belowOk;
RateTable? _rateTable; bool _ratesLoading = false; String? _ratesError;
bool _roeTouched = false;                           // set by _applyDraft and by typing the SAR ROE
bool _roeTypedHere = false;                         // set by typing in any ROE field (item 1 below)
Set<String> _oldLineCodes = {};                     // reopen only: codes priced as riyals when saved (2.7)
Set<String> _oldCodesChanged = {};                  // old-line codes that lost their exemption (2.7)
int _roeFieldEpoch = 0;
```

- `_applyDraft` (`:711`) also sets `_currencyRoe`, `_agencyRoe`, `_belowOk` from the draft (as
  `fromJson` filtered them, 2.12), `_roeTouched = true`, `_roeFieldEpoch++`. `_loadExisting` (`:650`)
  then sets `_oldLineCodes = currenciesWithoutRoe(...)` plus the codes outside SAR, USD, AED, PKR.
- Typing an ROE (SAR at `:4527-4538`, USD and AED in the new fields): a valid value (`> 0`, at most 4
  decimals) is set and its snapshot is re-taken from the loaded table (today's agency ROE for that code);
  a changed value clears `_belowOk`. Invalid text keeps today's `_roeInvalid` behaviour for SAR, with the
  sentence of 2.10 (it now names the 4-decimal limit); for USD and AED a field with invalid or empty text
  counts as "no ROE", and invalid text shows the red ring (`_inputDecoration(error: true)`, as `:4527`)
  and its own sentence (2.10).
- `_draft()` (`:924-942`) passes `currencyRoe` (codes in use only; none in the sheet engine, 2.2),
  `agencyRoe` (SAR + codes in use) and `belowAgencyOk`.
- **Below the agency ROE** (decision 5): `_belowCodes` = codes `c` in SAR + in-use codes whose ROE units
  are below their snapshot's units. A quotation with no number always has today's snapshots (2.4). On a
  numbered quotation, a code with no snapshot (saved before step 1), or a code the table has no agency
  ROE for, is never "below". Quoting above is always allowed.
- **Readiness** (`_readiness`, `:853-890`) gains, after "Valid numbers", four items, **all only when the
  adapter is a `RateTableSource`**, so every fake and the unconnected adapter keep today's eight rows
  (`_readinessCard` counts one row per check, `:6725-6795`):
  1. `Rates finished loading`: `!_ratesLoading && _ratesError == null`. On a numbered (reopened)
     quotation it is required only once `_roeTypedHere` is true: until an ROE is typed there, its prices
     and its below check use only the saved ROEs and snapshots (2.4), so a failed read stops neither
     Save nor the documents (the agency line still shows the read-failed sentence and "Try again").
  2. `An ROE for every currency used`: every USD or AED code in use has `_currencyRoe[c] > 0`, except an
     exempt old-line code (2.7: it may be saved counted as riyals, as when it was saved).
  3. `Every line in a currency this console offers`: no transport or service line (with a service name)
     in a code the box does not offer (2.2), except an exempt old-line code. While the masters load or
     after they fail, the four codes count as offered.
  4. `Owner's OK for an ROE below the agency ROE` (an owner login reads `Your approval for an ROE below
     the agency ROE`): `_belowCodes` is empty, or `_belowOk` is set and its `roes` equal the current ROE
     units of every code in `_belowCodes`.
  `quotationReadinessChecks` (`document_wiring.dart:153-189`) is NOT changed (pinned by
  `phase1_wizard_test.dart:450`, `:472`, `:488`, `:503`; `quotation_phase2_test.dart:324`).
  `_railGuidance` (`:6942-6963`) gains `'rates finished loading missing' => 'Wait for rates'`, `'an roe
  for every currency used missing' => 'Type each ROE'`, `'every line in a currency this console offers
  missing' => 'Change the line currency'`, `"owner's ok for an roe below the agency roe missing" => 'Ask
  the owner'` and `'your approval for an roe below the agency roe missing' => 'Tick the approval'`
  (reasons are lowercased labels, `quotation_step_validity.dart:140-147`).
- **Documents.** The three quotation actions (Export, Preview, Print, `:1492-1522`) render the live
  builder state (`_renderQuotationBytes`, `:1353-1397`), and a reopened quotation prints with its number
  and no SAMPLE band (`document_models.dart:387`). So after `_documentBlocked` (`:1447-1471`, unchanged)
  they call a new `_quotationRatesBlocked`, refused while readiness item 1, 2, 3 or 4 is missing, each
  with its own sentence (2.10). The voucher actions (`:1528-1548`) keep calling `_documentBlocked` only:
  a voucher carries no amounts (`document_wiring.dart:401-435`), so a missing ROE never stops it. An
  exempt old line (2.7) stops nothing, because Save stores the same riyal counting the document prints.
  "Create invoice" works from the saved quotation only (`:1190-1197`).
- `_numericBlocked` (`:175-176`) is NOT widened, so "Create invoice" keeps exactly today's gates
  (`:1183-1197`).

### 2.6 The owner's OK (decision 5), under today's rules

- Quotations are written only by the server with the Admin SDK (`quotation-native.js:298-366`); clients
  may not write them (`firestore.rules:722`). A server refusal would be a new error code (frozen). So
  step 1 enforces decision 5 in the console and records it in the payload.
- A staff login with an ROE below the agency ROE sees under that field, in the warning colour:
  "Below the agency ROE (76.50). Needs the owner's OK." and "Save at the agency ROE, or ask the owner to
  open this quotation and approve it." Save and the quotation documents stay off (readiness item 4,
  2.5).
- An owner login (`canEnterWorkspace(widget.viewer, Workspace.ceo)`, `department_portal.dart:116-122`)
  sees a checkbox "I approve this ROE below the agency ROE." Ticking it sets `_belowOk =
  BelowAgencyOk(byName: viewer.name, at: now ISO, roes: {code: current ROE})`; Save is then on. The
  server's own `updatedBy` (`quotation-native.js:353`) records the saver's login independently of the
  console.
- A reopened quotation whose stored OK still matches its ROEs shows "Approved below the agency ROE by
  CEO on Mon 7 Dec." and staff may save it unchanged (a B2B one after its agency and code are typed
  again, next bullet); changing a below ROE again needs a new OK.
- The flow for a new quotation: staff save it at the agency ROE (it gets its number), the owner reopens
  it, lowers the ROE, ticks the box and saves. Reopen reads `quotations/{n}` exactly as today
  (`quotation_adapter.dart:1043-1054`, `:1390-1391`).
  - **B2B**: the payload has never carried the agent fields (`toJson`, `quotation_adapter.dart:227-362`,
    has no agent key; only the local autosave keeps them, `quotation_draft_store.dart:87-92`), so a
    reopened B2B quotation shows empty "Agent / Agency" and "Agent code" (`_applyDraft`,
    `admin_quotation_builder.dart:737-738`) and its B2B readiness item is missing until both are typed
    again (`document_wiring.dart:179-187`). That is today's behaviour for every B2B reopen and step 1
    keeps it (B2B frozen, 0.3): the staff member gives the agency and code with the request, and the
    owner types them before saving. Carrying them in the payload would change a B2B result, so only on
    the owner's word (10).
  - **Where the live rules refuse the reopen read** (`266e489` has no quotations block, so every client
    read there is refused; the repo file allows it, `firestore.rules:711-724`; proof rig case F4), the
    owner makes the below-agency quotation as a new quotation and ticks the box there; nothing in this
    route reads `quotations/{n}`. 8.5 checks which case holds; 8.7 tells the owner.
- Limit (stated in 10): a call to the API that bypasses the console could still save below the agency
  ROE.

### 2.7 Old quotations

- Stored totals never move: the list shows the server's stored NET (`quotation-native.js:308-310`,
  `:335`); reopening prices exactly as saved because a payload without `pricing.currencyRoe` prices every
  non-rupee transport/service line as riyals, as today (2.3).
- An old line in USD or AED (a price-list pick before step 1, `:3410`, `:3645`) is counted as riyals. On
  reopen its row and the price summary show, in the warning colour: "Counted as riyals when saved. Type
  the USD ROE to re-price it." PROPOSAL 5.1: such a quotation keeps "the total it was saved with" and
  "is re-priced only if someone edits it and types the rate for that currency". So Save is **allowed**
  (the quotation map's L9, "allow"): any edit, a phone number included, saves with the old riyal
  counting and the stored NET of those lines unchanged, and the warning stays.
- **The old-line exemption, exactly.** `_oldLineCodes` (set on reopen of a numbered quotation) lists the
  codes its saved lines priced as riyals: USD or AED with no `currencyRoe` entry, and any code outside
  SAR, USD, AED, PKR. Such a code is **exempt** from readiness items 2 and 3 (2.5) and from the waiting
  state (2.10) until a line in that code is added, or an existing line is changed into it (a popup save
  or a price-list pick); that moves the code to `_oldCodesChanged` and ends the exemption (a new dollar
  line must not be counted at the riyal ROE). Editing an old line that keeps its code keeps the
  exemption. For USD or AED the code's ROE is never filled automatically (2.4); typing it or pressing
  "Use today's rates" re-prices every line of the code, empties both sets for it, and the warning goes.
  An unsupported code (next bullet) has no ROE: its warning goes when its lines are changed. "Create
  invoice" and documents stay available and reproduce what Save stores.
- An old line in a code the box does not offer (for example EUR from a master) is priced as riyals and
  shows "Counted as riyals when saved. EUR is not a quotation currency: change this line to SAR, USD, AED
  or PKR." It is exempt in the same way. In the sheet engine (2.2), where the box offers SAR and PKR
  only, an old USD or AED line is treated the same: no ROE field, exempt while unchanged, and its warning
  reads "Counted as riyals when saved. Dollar and dirham lines are not available in this console yet:
  change this line to SAR or PKR to re-price it."
- A line in an unsupported code that is not an exempt old line (a Duplicate copy or a restored draft
  carrying an EUR line; a new line cannot get one, 2.2) shows "EUR is not a quotation currency: change
  this line to SAR, USD, AED or PKR." and readiness item 3 waits until it is changed.
- Old records have no `pricing.agencyRoe`, so they are never "below the agency ROE" (2.5).
- A payload without `pricing.roe` still reads 77 (`quotation_adapter.dart:517-519`).
- PDFs of old quotations are re-rendered on demand (`quotation_adapter.dart:1266-1300`). The only change
  to a riyal or rupee quotation's PDF is the rate format (2.8): the premium rate line prints "77.00"
  where it printed "77", and 76.5 as "76.50" where it printed "77"; the other places that print the
  rate (2.3, 2.8) keep today's text for every rate with at most 2 decimals.

### 2.8 Document and PDF

Only the lines below change. Fonts, colours and layout do not.

- **Rate format.** New `String pdfRate(double r) => formatRate(r);` in `document_pdf_theme.dart`
  (beside `pdfMoney`/`pdfMoney0`, `:159-170`, which do not change). `roeLine`
  (`document_strings.dart:623-625`) uses it: EN "Exchange rate: 1 riyal = PKR 76.50", UR
  "ایکسچینج ریٹ: 1 ریال = 76.50 روپے" (today `pdfMoney0` prints 77 for 76.5). The two other places that
  print the riyal ROE use `pdfRate` too, so one PDF never shows one rate two ways: the premium card's
  right column "SAR … × ROE" (`quotation_pdf_premium.dart:507-512`, riyal and rupee quotations; replaced
  for dollar or dirham ones below) and the simple theme's rate row (`quotation_pdf_simple.dart:307-308`).
  Both print `pdfMoney(p.roe)` today (`document_pdf_theme.dart:159-167`); `pdfRate` gives the same text
  for every rate below 1,000 with at most 2 decimals (76.5 › "76.50", 77 › "77.00") and the typed digits
  for 3 or 4 (74.9235, where `pdfMoney` printed "74.92").
- **Riyal and rupee quotations** (`otherCurrencies` empty): every line of the premium investment card
  (`quotation_pdf_premium.dart:477-484`, `:503-512`) and of the simple price summary
  (`quotation_pdf_simple.dart:305-313`) is exactly as today, apart from the rate format above.
- **Quotations with dollar or dirham lines**, premium card left column (`:477-479` replaced; `:480-484`
  unchanged): one line per currency with a subtotal above 0, in the order SAR, USD, AED:
  - label `l.currencyLine(code, subtotal, roe)`, value `l.moneyPkr(subtotal x roe)`:
    EN "Riyal services: SAR 3,600.00 × 76.50" | "PKR 275,400";
    "Dollar services: USD 500.00 × 280.00" | "PKR 140,000";
    "Dirham services: AED 300.00 × 78.00" | "PKR 23,400".
    UR labels "ریال والی سروسز", "ڈالر والی سروسز", "درہم والی سروسز", followed by
    "3,600.00 ریال × 76.50", "500.00 ڈالر × 280.00", "300.00 درہم × 78.00", composed with `seq` like
    `discountLine` (`document_strings.dart:633-634`).
  - The riyal subtotal is `riyalLinesSubtotal` (`p.grossTotalSar - pkrPricedSar(doc)`, the same split the
    card already makes at `:428-429`); the rupee line stays "Rupee-priced items" (`:480`).
  - At most three currency lines plus rupee items, gross and discount: six lines, the same count as
    today, so page 3 (one fixed page, `:113-164`, "silently blanks on overflow" `:111-112`) does not grow.
  - Right column: the "SAR … × ROE" line (`:507-512`) becomes, in the same style and place,
    `l.ratesUsedLine(parts)`: EN "Rates used: SAR 76.50 · USD 280.00 · AED 78.00", UR
    "استعمال شدہ ریٹ: ریال 76.50 · ڈالر 280.00 · درہم 78.00" (currencies with a subtotal above 0).
  - The per-traveller lines (`:529-540`) stay; the riyal one is the riyal equivalent, as today.
- **Simple theme, dollar or dirham lines** (`_priceSummary`, `quotation_pdf_simple.dart:274-332`): the
  rows "GROSS TOTAL (SAR)", the rate row and "Riyal-priced services (in rupees)" (`:306-309`) are replaced
  by the same currency lines; "Rupee-priced items" onward is unchanged. English is one fixed page
  (`:84-110`): three rows replaced by at most three, so it does not grow. The net band's "(SAR …
  equivalent)" (`:447`) stays.
- **Rounding of the printed lines.** Each currency line's rupee value is rounded to whole rupees on its
  own for display (`moneyPkr`, `document_strings.dart:894-895`), as today's "Riyal-priced services (in
  rupees)" and "Rupee-priced items" lines already are (`quotation_pdf_premium.dart:479-480`); the gross,
  the discount and the NET are the stored figures. So the printed lines can add up to at most 2 rupees
  more or less than the printed gross (half a rupee per line, at most four lines): USD 1.50 × 281 =
  421.5 prints "PKR 422" and AED 1.50 × 77 = 115.5 prints "PKR 116" under a gross of "PKR 537". An
  invoice made from the quotation puts its own rounding remainder into its largest line
  (`quotation_to_invoice.dart:213-240`), so that line can differ from the quotation's currency line by
  the same amount (USD 421 there). Pinned in 6.3.
- **Section tables**: 2.3, last paragraph.
- New strings live in `document_strings.dart`, each with EN and UR through `pick` (the quotation is
  offered in Urdu through the pre-print gate, so none is English-only). Urdu wording is to be read by an
  Urdu reader before release (8.2).

### 2.9 B2B: what proves it unchanged

The money path never reads the client type (`document_wiring.dart:121-151`, `:360-396`;
`admin_quotation_models.dart:528-622`). Step 1 changes no line listed in 0.3 "the B2B path". Proof
(6.4): the existing B2B pins pass unchanged, and new pins are written first, run green on the unchanged
code, then run green on step 1. The three B2B checks that need step-1 code (dollar picks, dollar
parity, the invoice's rate suffix) are Q's step-1 tests (6.4, last paragraph).

### 2.10 Builder strings (verbatim)

| Where | String |
|---|---|
| ROE field labels | "ROE (1 SAR = PKR)" (existing, `:4509`), "ROE (1 USD = PKR)", "ROE (1 AED = PKR)" |
| under each ROE field (existing helper stays) | "Per quotation — freezes on save." |
| agency line | "Agency ROE 76.50 · since Mon 7 Dec"; when review is due, in the warning colour: "Agency ROE 76.50 · since Mon 30 Nov · review due" |
| table not live (SAR only) | "No agency ROE yet — new quotations start at 77 until the owner saves the first rates." |
| table live, no agency ROE for the code | "No agency ROE for USD — type the rate." |
| loading | "Loading today's rates…" |
| read failed | "Today's rates could not be loaded: <reason>." + button "Try again" (`<reason>` as in 4.2: one of three plain causes, never the error's own text) |
| empty USD / AED field | "Type the USD ROE — dollar lines need their own rate." / "Type the AED ROE — dirham lines need their own rate." |
| invalid USD / AED text (red ring) | "Type the USD ROE as a number above 0, with up to 4 decimals, for example 280.00." / the same with AED and 78.00 |
| invalid SAR text (today's sentence, `:4546-4547`, names the new limit) | "Enter the ROE as a number above 0, with up to 4 decimals — e.g. 74.50. Totals keep the old ROE until this is fixed." |
| waiting state: a currency in use (not an exempt old line) has no ROE, or a line is in a code the box does not offer | every money figure that adds those lines in shows "—": "Subtotal — Transport (SAR)" (`:4491-4495`) when such a line is a transport line and "Subtotal — Other (SAR)" (`:4496`) when it is a service line, "GROSS TOTAL (SAR)", "SAR in PKR", the currency rows, "GROSS TOTAL (PKR)", the discount, the summary card's NET and the NET TOTAL band (`:1899-1907`, `:4680-4690`), the sticky NET (its rupee figure `:7760-7763`; `_NetTotalBar.netTotalPkr`, `:7707`, becomes `int?`, passed null at `:2489-2493` and drawn "—"), "Remaining Balance (PKR)" (`:4881-4886`, `p.netTotalPkr - _received` at `:4817`) and the review card's "NET TOTAL" (`:4968`); the warning "Discount is more than the total…" (`:4644-4648`) is not shown; in place of each "NET (SAR) … · ROE …" echo (`:1910`, `:4693-4694`, `:7750`), and under the ROE fields: "Totals wait for the USD ROE." / "Totals wait until the EUR line is changed to SAR, USD, AED or PKR." |
| below the agency ROE | "Below the agency ROE (76.50). Needs the owner's OK." |
| staff follow-up | "Save at the agency ROE, or ask the owner to open this quotation and approve it." |
| owner checkbox | "I approve this ROE below the agency ROE." |
| stored OK | "Approved below the agency ROE by CEO on Mon 7 Dec." |
| re-price button and helper | "Use today's rates" / "Today's agency ROE: SAR 76.50 · USD 286.50. This re-prices the quotation." |
| old line (row, popup, summary) | "Counted as riyals when saved. Type the USD ROE to re-price it." |
| old line, unsupported code | "Counted as riyals when saved. EUR is not a quotation currency: change this line to SAR, USD, AED or PKR." |
| old USD / AED line, sheet engine (2.7) | "Counted as riyals when saved. Dollar and dirham lines are not available in this console yet: change this line to SAR or PKR to re-price it." |
| unsupported code on a line that is not an exempt old line (2.7) | "EUR is not a quotation currency: change this line to SAR, USD, AED or PKR." |
| price summary note, added only with dollar or dirham lines (today's note `:4472-4475` stays) | "Dollar and dirham lines convert at their own ROE, shown below." |
| price summary rows, after "SAR in PKR" (`:4550`) | label "Dollar lines: USD 500.00 × 280.00", value "PKR 140,000"; "Dirham lines: AED 300.00 × 78.00", "PKR 23,400" (drawn with `_moneyRow`, `:4741-4773`) |
| line row, USD / AED with an ROE (under `:3375`, `:3611`) | "= Rs 140,000 at ROE 280.00" |
| currency box | hint "Pick a currency"; helper while empty "Pick the currency the price is in. A rupee price must be marked PKR." |
| currency box, sheet engine (masters loaded, labelled sample) | helper "Dollar and dirham lines are not available in this console yet." |
| currency box, masters loading | helper "Loading price lists…" |
| currency box, masters failed | helper "Price lists could not load — dollar and dirham lines wait until they do." |
| price-list pick, code not offered | "This price-list row is priced in EUR — quotation lines take SAR, USD, AED or PKR. Pick a currency and type the rate." |
| price-list pick, USD/AED while not offered | "This price-list row is priced in USD — dollar and dirham lines are not available in this console yet. Pick SAR or PKR and type the rate." |
| hotel pick, non-SAR master (only if the lead says yes, 2.2) | "This hotel master is priced in USD — hotel lines are SAR only; add it as a Service line or fix the master." |
| readiness labels | "Rates finished loading", "An ROE for every currency used", "Every line in a currency this console offers", "Owner's OK for an ROE below the agency ROE" (an owner login: "Your approval for an ROE below the agency ROE") |
| rail | "Wait for rates", "Type each ROE", "Change the line currency", "Ask the owner" (an owner login: "Tick the approval") |
| document refused (item 2 or 3 missing) | "Type the ROE for every currency first — the document would count those lines as riyals." |
| document refused (item 1 missing; on a numbered quotation only after an ROE was typed, 2.5) | "Wait for today's rates to load — until then the ROE cannot be set or checked against the agency ROE." |
| document refused (item 4 missing), staff | "This ROE is below the agency ROE and the owner has not approved it — the document would quote it. Use the agency ROE, or ask the owner to approve it." |
| document refused (item 4 missing), owner login | "Tick the approval under the ROE first — the document would quote an ROE below the agency ROE." |

The popup's currency field is `_dropdownField<String?>` (helper `:6046-6077`) with a new optional
`hint`, `value` null when the line's currency is not offered, and a `ValueKey` that includes the
popup's `pickEpoch` so a price-list pick refreshes it (today `initialValue` is read once, `:6063`).
`canSave` (`:3443`) becomes `dlgInvalid.isEmpty && offered.contains(draft.currency)`. The popup total
reads `'${draft.currency} …'` (`:3441`) only when a currency is picked, otherwise the bare number.

The SAR echoes "NET (SAR) … · ROE …" (`:1910`, `:4693-4694`, `:7750`) and "Rates + ROE freeze on save…"
(`:1944-1949`) are not changed, except that the waiting state shows its sentence in place of the echo.

### 2.11 Duplicate

In `_duplicate` (`admin_quotation_list.dart:405-470`), inside today's "Loading copy…" wait
(`_duplicatingNo`, `:409-410`): when `widget.adapter is RateTableSource`, read the table.
- live › the copy gets `roe` = agency SAR, `currencyRoe` = agency ROE for each USD or AED code its lines
  use (codes normalised, 2.2; a code without one is left out: the builder then shows the empty field
  and Save waits), fresh `agencyRoe` snapshots, no `belowAgencyOk`. A line in an unsupported code (EUR)
  is copied as it is and the builder asks for it to be changed (2.7). Lines (with their B2B or B2C
  snapshot rates), discount, client type, theme and language are copied as today (`:428-447`).
- not live › exactly as today (the old ROE is copied, `:440`; `currencyRoe` copied as stored).
- read failed › SnackBar "Could not load today's rates, so the copy was not opened. Try again." and no
  builder is opened.
It is done in the list, not in the builder, because the builder cannot tell a Duplicate from a restore
(both arrive as `initialDraft` with no number, `admin_quotation_builder.dart:427-431`).

### 2.12 Payload, autosave and the list row

`QuotationDraft` (`quotation_adapter.dart:175-212`) gains three optional fields with const defaults
(`currencyRoe = const {}`, `agencyRoe = const {}`, `belowAgencyOk`), so every existing construction
compiles. In `toJson`'s `pricing` (`:325-342`), each key is written **only when not empty**, so every
riyal and rupee draft serialises exactly as today (pinned by `quotation_adapter_test.dart:116`, `:386`):

```
"pricing": { "roe": 76.5, ...today's keys...,
  "grossTotalSar": <grossTotalSarEquivalent, 2 dp>,          // 2.3
  "currencyRoe":   { "USD": 280.0, "AED": 78.0 },             // codes used by lines, with an ROE
  "agencyRoe":     { "SAR": {"roe": 76.5, "since": "2026-12-07T05:05:00.000Z"},
                     "USD": {"roe": 286.5, "since": "..."} },
  "belowAgencyOk": { "byName": "CEO", "at": "2026-12-08T06:12:00.000Z", "roes": {"SAR": 76.0} } }
```

`fromJson` (`:380-538`) reads the three keys when present and tolerates anything else (a non-map reads
empty, a non-number entry is skipped); the `'SAR'` and 77 fallbacks stay. The native server does not
replace the stored payload: it writes it with `ref.set(doc, { merge: true })` (`quotation-native.js:325`,
`:344`, `:364`), and a merge goes into nested maps, so a key the client leaves out of a later save
stays stored (the server writes its own three totals as null on every save for exactly this reason,
`:355-358`; today `toJson` writes every pricing key on every save, `quotation_adapter.dart:325-342`).
A removed USD line would therefore leave `currencyRoe.USD` and `agencyRoe.USD` stored, and a USD line
added later would come back at the old ROE and be judged against the old snapshot. So `fromJson` keeps
`currencyRoe` and `agencyRoe` entries only for codes the draft's lines use (`agencyRoe.SAR` always) and
drops a `belowAgencyOk` whose `roes` differ from the loaded ROEs; a stale entry is never read back by
the builder, the PDF re-render or the invoice prefill. The server checks only `pricing.roe > 0`
(`:251-255`); no action, required field, response or error code changes. The autosave rebuild
(`quotation_draft_store.dart:130-151`) passes the three fields. The optimistic list row
(`admin_quotation_list.dart:293-301`) passes `currencyRoe`.

### 2.13 Quotation to invoice

Step 1 changes only what the approved rupee total requires; the rate as a number on invoice lines is
step 2 (PROPOSAL 10, step 2).
- A transport or service line in USD or AED with an ROE in `draft.currencyRoe` is invoiced at `total x
  that ROE`, rounded (today every non-rupee line is `x` the riyal ROE,
  `quotation_to_invoice.dart:200-211`). PKR lines, SAR lines and old lines without an ROE are as today.
- The drift into the largest line and the discount fallback (`:213-240`) are unchanged, so the invoice
  still equals the quotation NET to the rupee.
- Notes: the sentence "Created from quotation <no> - ROE 1 SAR = PKR <roe>." (`:248-250`) keeps its words;
  its rate and each appended " 1 USD = PKR 280." use `formatRateShort` (1.2), which equals `_num`
  (`:107-108`) for every rate with at most 2 decimals ("80", "76.50": `test/quotation_to_invoice_test.dart:195`
  keeps its result) and prints a 3- or 4-decimal rate as typed instead of rounding it to 2 (the invoice
  PDF prints the notes, `invoice_pdf.dart:192-196`). The B2B text that follows (`:251-257`) and every B2B
  field (`:259-264`) are unchanged.

---

## 3. Procurement desk and server

### 3.1 One conversion, two tables (`lib/data/models/fx.dart`)

- `FxRates` (`fx.dart:58-90`) keeps `const FxRates(map)` meaning one table for both jobs (today; every
  test that builds `FxRates({...})` or `FxRates.empty` keeps its result) and gains
  `const FxRates.split({required market, required roe})`, `bool get isSplit`, and
  `double? roeFor(String code)` (the ROE table when split, else the one table); and
  `factory FxRates.fromRateTable(RateTable t)` = `FxRates.split(market: {code: row.market}, roe:
  {code: row.agency})` over `t.rows` (`fx.dart` imports the pure `rate_table.dart`, 1.2). R's API has no
  `FxRates`: only D may add `FxRates.split` to `fx.dart` (7), and D starts after R1 (10.1).
- `rateFor` (`:83-87`) and `roeFor`: PKR is 1; **a blank code returns null** (decision 8; today blank
  returns 1, `:85`).
- `UnknownCost` (`:107-113`) gains `noCurrency`. The exhaustive `message` (`:161-166`) becomes:
  - `notQuoted`: "No rate given yet" (unchanged)
  - `noFxRate`: "Quoted in EUR and there is no rate for it in Settings › Currencies and rates — ask the
    owner" (today it names "Settings › Margins & currency", a dialog section step 1 removes, 3.5)
  - `noCurrency`: "The supplier left the currency empty. Pick it on the desk before pricing."
- `String quoteCurrency(VendorQuote q)`: the quote's effective currency, in this order: the cell
  (`q.currency`), else the desk's pick (`q.currencyPick`), else the currency the server applied from the
  supplier's usual currency (`q.currencyUsed`), else `''`.
- `costOf` (`:187-213`) uses `quoteCurrency`; a blank effective currency returns
  `CostUnknown(noCurrency)` (replaces `:194-199` for blanks only). The server stamp `ratePkr` wins
  whenever it is above 0 **and was taken in the effective currency** (`q.currencyUsed` empty, as on
  every stamp from before the release, or equal to `quoteCurrency(q)`, codes trimmed and upper-cased),
  exactly as today (`fx.dart:180-186`, `:200-204`), whatever table it was taken under: re-deriving it
  would restate a cost already shown, approved, e-mailed or auto-sent. A stamp taken in another
  currency (the server converted a blank cell with the supplier's usual currency, then the desk pressed
  "Change", 3.6) is ignored and the quote converts live (branches 4-5 below): kept, a PKR 1,500 stamp
  picked as SAR would show cost Rs 1,500 and selling Rs 1,650 and post a Rs 1,500 bill, the bug
  `fx.dart:3-16` describes. A stamped quote's `CostInPkr.rateUsed` is `q.fxMarket` when present (stamps
  taken after the switch only, 3.4). No new figure uses a hidden rate after the
  switch: the server stops converting with 74/278/76 and the old table (3.4), and the desk converts
  unstamped quotes with the new table only.
- New `QuoteCost priceBaseOf(VendorQuote q, FxRates rates)`, the base the margin is added to, in this
  order (the stamp branches never look at the table, so a desk whose rates are still loading,
  `FxRates.empty`, prices a stamped quote exactly as a loaded desk does; they apply only to a stamp
  taken in the effective currency, as in `costOf`, and any other stamp goes to 4-5):
  1. not quoted, blank effective currency, or PKR: as `costOf`;
  2. `q.ratePkr > 0 && q.fxTable == 'fxRates' && q.priceBasePkr > 0 && q.fxMarket > 0 && q.ratePkr ==
     (q.rate * q.fxMarket).round()` (both stamps from one server pass after the switch; the old code's
     re-stamp during an undo, 8.6, leaves an old-table `ratePkr` beside a step-1 `priceBasePkr`, and that
     pair goes to 3): `q.priceBasePkr`;
  3. `q.ratePkr > 0` otherwise (stamped before the switch, or the pair of 2): `q.ratePkr` itself, one
     number for cost and price as when it was priced, so its customer price does not move at the switch
     (PROPOSAL 4 "A new
     rate never re-prices anything already saved"; decision 7 "Prices already approved do not
     change"). Sum: SAR 1,500 stamped at 74 = 111,000 keeps selling 122,100 at 10%; ignoring the stamp
     would have shown, printed and sent 126,225 for a quote approved at 122,100;
  4. no stamp and `rates.isSplit` (after the switch): `native x roeFor(code)`, else unknown (`noFxRate`);
  5. no stamp, one table (before the switch, or nothing loaded): `costOf(q, rates)` (one number, today).
  For a changed row the desk-side legacy sync writes `ratePkr` 0 and leaves an older `priceBasePkr` and
  `fxTable` stored (3.3); because branch 2 needs `ratePkr > 0`, cost and base then both convert live
  from one table, never a new cost beside an old base.

### 3.2 Decision 7: cost at the market rate, price at the agency ROE

- `margin.dart`: `Quotation` (`:91-114`) gains `final int cushionPkr` (default 0); `isAtCost` (`:113`)
  becomes `marginPkr - cushionPkr <= 0`, so "No margin" still means "no margin rule" when the cushion
  alone makes selling exceed cost (`test/margin_test.dart:77-81` keeps its result: cushion 0).
- New `Quotation priceWithCushion({required int costPkr, required int priceBasePkr, required MarginRule
  rule})`: `selling = applyMargin(priceBasePkr, rule).sellingPkr` (`margin.dart:120-146`, unchanged),
  floored at `costPkr`; `marginPkr = selling - costPkr`; `cushionPkr = priceBasePkr - costPkr`. With
  `priceBasePkr == costPkr` it equals `applyMargin(costPkr, rule)` exactly.
- `compareQuotes.priceOf` (`quote_comparison.dart:109-116`): `priceWithCushion(costPkr: cost,
  priceBasePkr: base, rule: policy.resolve(...))` where `cost`/`base` are `costOf`/`priceBaseOf` (0 when
  unknown, as today). Ranking stays on selling (`:176-215`); outlier flags stay on market cost
  (`:183-184`, `:253-256`). The foreign flag (`:240-242`) uses `quoteCurrency` and reads, for a blank
  one, the `noCurrency` message.
- `procurementFxProvider` (`admin_hotel_desk.dart:136-144`) keeps its name and type and its
  `FxRates.empty` when Firebase is off (`:137-139`); otherwise its body returns
  `_deskFxStream(FirebaseFirestore.instance)`, a private function in the same file built like
  `_marginPolicyStream` (`:158-188`): it listens to `kRateTablePath` and `kLegacyDeskRatesPath` (1.2),
  emits once both have answered and again on every change, the value `table.isLive ?
  FxRates.fromRateTable(table) : FxRates.fromSettings(old)` (`RateTable.fromMap`, 1.2), and passes an
  error from either on (`onError: out.addError`, as `:175`, `:180`). It is D's, not R's (4.7), because
  it needs `FxRates.split`. Its six users (`:215`, `:2731`, `:3054`, `:4609`, `:4643`, `:6017`) do not
  change.

Worked numbers (after the switch; SAR 1,500 quote; market 74.92; agency ROE 76.50; rule 10%):
cost 1,500 x 74.92 = 112,380; price base 1,500 x 76.50 = 114,750; cushion 2,370; selling
applyMargin(114,750, 10%) = 126,225; margin shown 13,845 = 11,475 + 2,370. Rule 0%: selling 114,750,
"No margin" flag, auto-send held. Before the switch with the old table SAR 74: cost 111,000, selling
122,100, as `test/fx_quote_cost_test.dart:124-136` pins today; a quote stamped that way keeps cost
111,000 and selling 122,100 after the switch (3.1, branch 3).

### 3.3 Decision 8: an empty currency cell

Effective currency, one rule in Dart (`quoteCurrency`, 3.1) and in JS (`effectiveCurrency`, 3.4), pinned
by one fixture (6.5): the cell, else the desk's pick, else the supplier's usual currency, else unknown.

- **Server pull** (`vendor-pull.js`):
  - `rowToQuote` (`:440-482`): `currency: clip(row.currency).toUpperCase().slice(0, 8)`, `''` when
    blank (today `|| "PKR"`, `:468`). The rig check "lower-case pkr is normalised" stays green
    (`tool/rules/vendorpull.test.mjs:242-243`).
  - The `before` read (`:998-1001`) moves above the conversion (`:954`); still one read per row.
  - Per row: `const { code, source } = effectiveCurrency(quote.currency, (before || {}).currencyPick,
    v.usualCurrency)`; write `currencyUsed: code`, `currencySource: source` (`sheet` | `desk` |
    `supplier` | `''`). Conversion uses `code`.
  - **A quote stored before the release keeps its currency when its cell is blank.** When `before`
    exists, has a non-empty `currency` and no `currencySource` key (no step-1 pull ever wrote it), a
    blank cell is read as `before.currency` (the conversion included) and the write leaves out
    `currency`, `currencyUsed` and `currencySource`, so every later pass does the same. The legacy
    reader re-reads every row at least every 6 hours (`:880-905`, `6 * 3600_000` at `:894`) and writes
    each with a merge (`:1021`); without this rule, day one's usual currencies would re-price old quotes
    (a pre-release PKR 1,500 from a supplier set to SAR becoming SAR 1,500 = Rs 111,000) or make them
    unpriceable ("currency not given").
  - `toPkr` (`:86-87`): a blank code converts to 0 (unknown), never to PKR.
- **Desk-side legacy sync** (`syncVendorSheet`, `admin_hotel_desk.dart:381-520`; "Sync all" runs it for
  every enabled vendor with a sheet id and a legacy webhook, `:687-695`, and it writes a fresh
  `VendorQuote` with a merge, `:471-490`): for every answered row it first reads the stored quote (one
  `get`; `hotelQuotes` read is `hasPerm('procurement.view')`, `firestore.rules:464` / `266e489:379`, the
  rule the desk's own quotes stream already needs, `admin_hotel_desk.dart:190-204`). For a blank cell:
  when that quote exists and has no `currencySource` key, `currency` is left out of the merge
  (`toMap()..remove('currency')`), so a pre-release `'PKR'` stays; otherwise the write carries
  `currency: ''` (today `'PKR'`, `:477-478`). `VendorQuote.toMap` writes the new keys only when set
  (3.6), so this sync cannot wipe a desk pick. **An unchanged row keeps its stamp**, as on the server
  (3.4 item 2): when the stored quote has `ratePkr > 0` and the same `rate` and `currency` as the row
  (after the rule above), `ratePkr` is also left out of the merge (`..remove('ratePkr')`; today `toMap`
  always writes it, `hotel_procurement.dart:457`, so a "Sync all" turns every stamp into a live
  conversion at the rates in force). A changed row is written with `ratePkr` 0, as today, and after step
  1 an older `priceBasePkr` and `fxTable` stay stored beside that 0: `priceBaseOf` ignores them unless
  `ratePkr > 0` (3.1, branch 2), so cost and price base both convert live from one table.
- **Old quotes** already stored with `'PKR'` keep it: the two rules above stop both writers from turning
  a blank cell into `''` on a pre-release quote. `VendorQuote.fromMap` still reads a missing key as
  `'PKR'` (`hotel_procurement.dart:497`): only very old documents lack it, and step 1 always writes the
  key on a new quote.
- **Nothing is priced until the currency is known**: unknown cost › selling 0 › the tile shows "—" and no
  PDF or email button (`admin_hotel_desk.dart:5793-5797`, `:5828`), approval refused (3.6).
- **Staff WhatsApp** (`wa-templates.js:362`): a blank currency prints "Rate: 1500 (currency not given,
  pick it on the desk)" instead of "PKR 1500".
- **Internal costing PDF** (`internal_costing_pdf.dart:147-159`): a blank effective currency is not PKR;
  the cell prints "1,500 (currency not given)" and margin and selling "—". One cell's text; layout,
  fonts and colours unchanged.

### 3.4 Server (`functions/vendor-pull.js`, new `functions/fx-rates.js`)

`functions/fx-rates.js` (new, CommonJS like its neighbours):

```js
const RATE_CURRENCIES = ["SAR", "USD", "AED"];
async function readRateTable(db)        // one get of settings/fxRates, read meter "pull:fx-rates"
  // › { live: firstRatesAt is a non-empty string, market: {PKR: 1, ...}, roe: {PKR: 1, ...},
  //     version }. A failed read throws (as today's currencyRates does). A snapshot without
  //     data or exists (the read-meter rig's fake) reads as not live.
function effectiveCurrency(cell, pick, usual)
  // › { code, source }: cell › "sheet"; pick › "desk"; usual › "supplier"; else { code: "", source: "" }
module.exports = { RATE_CURRENCIES, readRateTable, effectiveCurrency };
```

`vendor-pull.js` changes:
1. `currencyRates(db)` (`:75-85`) returns `{ live, market, roe, table }`: if `readRateTable(db).live`,
   `market`/`roe` from the new table only and `table: "fxRates"`; otherwise today's code unchanged
   (old document over `DEFAULT_RATES`), `roe = market`, `table: "legacy"`. **The exact condition under
   which `DEFAULT_RATES` (`:74`) stops being used: `settings/fxRates.firstRatesAt` is a non-empty
   string.** The call site (`:734`) passes the result on.
2. Per row (`:930-966`): `quote.ratePkr = toPkr(quote.rate, code, rates.market)`, `quote.fxTable =
   rates.table`, `quote.fxAt = now ISO`. When `rates.live`: `quote.fxMarket` = the market rate used
   (when converted), `quote.priceBasePkr = toPkr(quote.rate, code, rates.roe)` and `quote.fxRoe` = that
   rate. Before the switch neither `fxMarket` nor `fxRoe` is written: the old table's number is not a
   market rate, and the desk reads a stamp without `fxMarket` as one taken before the switch (3.6).
   `customerRatePkr = max(applyMargin(priceBasePkr || ratePkr, rule).sellingPkr, ratePkr)`.
   Per-passenger stamps (`:963-966`) stay at the market rate and only when `code` is known.
   **An unchanged row keeps its stamps** (PROPOSAL 4 "A new rate never re-prices anything already
   saved"; decision 7). The legacy reader re-reads every row at least every 6 hours and merges it
   (`:889-905`, `:1021`), and a Gateway row whose `markPulled` stamp failed comes back (`:1005-1011`):
   converting them again would move every pending and approved legacy quote at the switch and at each
   later change, and make a GBP quote converted from the old table unpriceable. So when `before.ratePkr >
   0`, `code` is not empty and equals `(before.currencyUsed || before.currency)` upper-cased, the row's
   `rate`, `adultRate`, `childRate` and `infantRate` equal `before`'s (absent = 0), and `before`'s two
   stamps are from one pass (`before.fxTable !== "fxRates"`, or `before.ratePkr ===
   Math.round(before.rate * before.fxMarket)`, the test of 3.1 branch 2), nothing is converted:
   `ratePkr`, `priceBasePkr`, `fxMarket`, `fxRoe`, `fxTable`, `fxAt` and the per-passenger `*Pkr` keys
   are set in memory from `before`, each only where `before` has it, so the merge (`:1021`) leaves the
   stored ones as they are. `customerRatePkr` is then worked out from them with the rule in force, as
   every re-read does today (`:955-957`), and auto-send (item 3) reads them. A changed row, a stamp
   taken in another currency (a desk pick, or a new usual currency) and a mixed pair are converted
   afresh.
3. Auto-send (`:1338-1378`): `base = Number(quote.priceBasePkr) || cost`. If `cost <= 0` (the currency
   is unknown, or there is no rate for it): this candidate is skipped (`continue`) and nothing is written
   on the request, so a priced quote from a later supplier in the same pass can still be sent.
   `autoQuoteSkipped` is not used for it: that flag is a per-service hold, and the loop skips every later
   candidate of a request that carries it (`:1340-1341`, `:1344-1351`; candidates in vendor order,
   `:1337`, chosen on `available && rate > 0`, `:1080-1087`), so one blank-currency quote would block
   the request for good. Else if `selling <= base`: today's hold and its words, exactly (`:1344-1351`,
   pinned by `vendorpull.test.mjs:506-509`).
   Private costing (`:1361-1367`): `costPkr` stays the first key (`costingprivacy.test.mjs:68-69`), then
   `marginPkr`, `marginSource`, `at`, and new `cushionPkr`, `currency`, `amountFx`, `fxTable` (the
   quote's, left out for a rupee quote), and `fxMarket`, `fxRoe` when the quote carries them (stamps
   taken after the switch, item 2).
   The parent write (`:1368-1373`) is unchanged.
4. Before the switch the output for every row that has a currency is today's, plus the informational
   keys `currencyUsed`, `currencySource`, `fxTable`, `fxAt`; no `fxMarket`, `priceBasePkr` or `fxRoe`.
   An unchanged row keeps its stamp (item 2), which a re-read before the switch would reproduce anyway:
   the old table has no console writer from the release (3.5). The gateway rig's "SAR 5000 converted at
   the stored rate (74) -> PKR 370000" stays green (`tool/rules/gateway.test.mjs:196-197`).

What stays for step 3: whole-unit amounts (`toAmount` rounds, `vendor-pull.js:424-429`;
`VendorQuote.rate` is an int, `hotel_procurement.dart:371`); the bill's currency, rate and foreign amount
(`autoPost` has no such parameters, `admin_providers.dart:1160-1175`, a frozen file).

### 3.5 Margins dialog (`admin_hotel_desk.dart:1869-2465`)

The old table's only console writer is removed (PROPOSAL 10.4 "kept, read only"), from the release:
- Deleted: the currency rows and their snapshot keys (`:1915-1929`, `:1947`, `:1949`), the one-time fill
  with 74/278/76 (`:2066-2104`), the "Currency › PKR" section (`:2269-2339`), the FX validation
  (`:2389-2400`), the second save (`:2428-2439`). Today a save made only to change a margin also writes
  the built-in numbers into `settings/currencyRates` as if typed (`map-desk-rates.md` 1.1).
- In place of the section, a read-only block "Currency rates":
  - after the switch: "Set in Settings › Currencies and rates by the owner accounts. Supplier costs use
    the market rate; customer prices use the agency ROE." and one line per currency "SAR 74.92 cost ·
    76.50 price" (+ " · review due" in the warning colour when stale).
  - before: "The desk still converts with its old table until the owner saves the first rates in
    Settings › Currencies and rates:" and "SAR 74 · USD 278 · AED 76" (a missing value shows the
    built-in number followed by "(built-in)").
- Title "Margins & currency" (`:2131`) › "Margins"; success "Margins and rates saved." (`:2440`) ›
  "Margins saved."; discard text (`:2121-2123`) › "Margins have been changed but not saved. Close without
  saving them?"; the doc comment (`:1865-1868`) follows. The hub tile already says "Margins" only
  (`procurement_settings.dart:240-250`): unchanged.

### 3.6 Desk screens (`admin_hotel_desk.dart`)

- **Quote tile** (`_quoteTile`, `:5520`). The tile recomputes every quote of the request on each build
  (`compareQuotes`, `:4637-4646`, approved ones included, `quote_comparison.dart:121-124`, `:222`) and its
  big price, "Quotation PDF (customer price only)" and "WhatsApp this quote to the customer" all use that
  figure (`:5793-5796`, `:5828-5848`, `:5935-5952`). Nothing here may change an approved quote's price,
  yet the worked-out figure can move after approval: a desk-picked quote from a Gateway supplier is never
  read again, so it has no stamp and converts live (`vendor-pull.js:881-882`); the legacy reader sets
  every row it reads again back to `pending` and stamps a changed one afresh (`vendor-pull.js:479`,
  `:954-957`, `:1021`); "Sync all" does the same with `ratePkr` 0 (`admin_hotel_desk.dart:471-490`;
  `hotel_procurement.dart:334`, `:346`, `:457`, `:469`). 3.1, 3.3 and 3.4 keep the stamps of unchanged
  rows; for the customer's figures:
  - **The request's selected quote** (`q.id == r.selectedQuoteId`, set by approval,
    `admin_hotel_desk.dart:6096-6101`, and by auto-send, `vendor-pull.js:1368-1373`) with a stored
    `r.sellingPkr > 0`: the big price, the `sellingPkr` passed to the quotation PDF
    (`admin_hotel_desk.dart:5844`) and to the WhatsApp text (`:5950-5951`), and the two `> 0` checks
    beside them (`:5794`, `:5828`) use `r.sellingPkr`, the figure the tile's server-composed Email
    (`:5869-5872`) and the automatic email and WhatsApp (`customer-email.js:117-120`, `:325-328`) send.
    New `HotelRequest.sellingPkr` (int, 0 when absent), read in `fromMap` only
    (`hotel_procurement.dart:264-321`; `toMap`, `:237-262`, does not write it); the dialog's `r` is the
    live request (`admin_hotel_desk.dart:4577-4587`). "Set final rate" writes the same key
    (`admin_hotel_desk.dart:347-352`, `:4879-4885`), so after a final rate the tile shows it too, as every
    message already does. The cost line and the arithmetic line under the price stay the desk's working
    at the rates in force (internal); the approved cost and margin are in the private costing.
  - The currency buttons and "Change" below are never shown on the request's selected quote, whatever
    its `status` says (a re-read or "Sync all" sets an approved quote back to `pending`).
  - Under the flags (`:5625-5635`), when `costOf` is `noCurrency` and the quote is pending (`q.status`
    'pending'; `approved` is read from it at `:5522`): "Currency not given by the supplier."
    and four buttons "PKR", "SAR", "USD", "AED"; the supplier's usual currency, when set, is first and
    filled, labelled "SAR (usual)". Pressing one asks "Price this quote in SAR?" / "SAR 1,500 from Makkah
    Rooms. The desk converts it at the rates in force." [Cancel] [Use SAR], then writes W6
    `{currencyPick, currencyPickByName: me.name, currencyPickAt: now ISO}` with `update`, then
    `logChange(action: 'procurement', summary: 'Quote currency picked', requestRef: q.requestNumber,
    field: 'currency', from: '', to: 'SAR')`. Shown only with `canReach(ref, 'procurement.manage')`
    (`:119-120`); a view-only login sees the sentence without buttons.
  - Checkbox "Also make this the supplier's usual currency", shown only with `canReach(ref,
    'procurement.vendors')` (W5, 1.6): when ticked the same press also runs W5. Refused writes read
    "Nothing was saved — your account cannot change this supplier." / "Nothing was saved — your account
    cannot change this quote."
  - Currency line under the supplier's terms when the currency did not come from the cell: "SAR (the
    supplier's usual currency)" or "SAR (picked by Ayesha)", plus a "Change" text button (same flow) on a
    pending quote only. After "Change", a stamp taken in the old currency no longer counts (3.1): cost,
    price base, the arithmetic line and the bill follow the new currency, as the confirm text says.
  - Cost line (`:5799-5805`): "cost Rs 112,380 · margin Rs 13,845 (incl. Rs 2,370 rate cushion)" when the
    cushion is above 0, else today's text. Under it, for a converted quote: "SAR 1,500 × 74.92 = Rs
    112,380 cost · × 76.50 = Rs 114,750 price before margin"; for a stamp taken before the switch (no
    `fxMarket`): "SAR 1,500 = Rs 111,000 cost (converted when the quote arrived)".
- **Comparison dialog** (`:4643` onward): one read-only line at the top "Rates in force (PKR for 1): SAR
  74.92 cost · 76.50 price; USD 280.95 cost · 286.50 price; AED 76.50 cost · 78.00 price." (+ " Review
  due." in the warning colour when stale). Before the switch: "Rates in force (PKR for 1, the desk's old
  table): SAR 74 · USD 278 · AED 76."
- **Approval** (`:6016-6200`): read the one `fx` snapshot (`:6017`). When `procurementFxProvider` has no
  value yet (still loading, or failed with no earlier value: riverpod 3.3.2, `pubspec.lock:358-365`,
  `:728-735`, whose `AsyncValue.value` is then null, package source `lib/src/core/async_value.dart:540-551`),
  refuse with "Cannot approve yet — the rates are still
  loading. Try again." instead of approving against `FxRates.empty`; every display keeps
  `?? FxRates.empty`. Refuse when `costOf` is unknown
  (today, `:6020-6025`) or `priceBaseOf` is unknown ("Cannot approve — there is no agency ROE for USD.
  Ask the owner to set it in Settings › Currencies and rates."); compute `priced =
  priceWithCushion(costPkr:, priceBasePkr:, rule: insight?.quotation.rule ?? const MarginRule())` from
  that same snapshot (today `insight?.quotation` from build time, `:6049-6050`) and pass it to
  `_confirmApproval` (`:5287`), whose lines use it ("Supplier cost Rs 112,380 · your margin Rs 13,845
  (incl. Rs 2,370 rate cushion) (house default)"). The bill amount stays the market cost (`:6187`).
  Costing (`:6126-6136`): `'costPkr'` and `'marginPkr'` stay first (`costingprivacy.test.mjs:53-57`), then
  `marginSource`, `at`, and new `cushionPkr`, `currency`, `amountFx`, `fxTable` (for a foreign quote:
  `'fxRates'` for a figure from the new table, else `'legacy'`; left out for a rupee quote), and
  `fxMarket`, `fxRoe` only for a figure from the new table. "A
  figure from the new table" is a stamp with `fxTable` 'fxRates' (it carries `fxMarket`, 3.4) or a live
  conversion while `rates.isSplit`. The parent update stays `'sellingPkr'` only (`:6137-6142`,
  `costingprivacy.test.mjs:59-64`). Bill description (`:6178-6183`): " — SAR 1,500 × 74.92 market rate"
  for a figure from the new table; " — SAR 1,500 × 74 (old desk table)" for a live conversion with the
  old table before the switch; " — SAR 1,500 (converted when the quote arrived)" for a stamp without
  `fxMarket` (taken before the switch); nothing for a rupee quote. Today a stamped quote's bill names
  no rate (`fx.dart:142-145`, `admin_hotel_desk.dart:6178-6183`), so none of these restates one.
- **Supplier panel** "RECENT QUOTES" (`:7158`): a blank effective currency prints "1,500 (currency not
  given)" instead of "Rs 1,500".
- **Vendor dialog** (`_VendorDialogState`, `:7290`): under Tier (`:8669-8697`), label "Usual currency",
  a `SegmentedFilter` (`console_components.dart`, used as today, no new parameters) with "Not set", "PKR",
  "SAR", "USD", "AED"; help "Used when the supplier leaves the Currency cell empty. Not set: the desk
  asks before pricing." State `_usualCurrency` in `_snapshot` (`:7360-7373`); written only when touched or
  new (1.5), in the save (`:7533-7564`).
- **`VendorQuote`** (`hotel_procurement.dart:326-513`) gains `currencyPick`, `currencyPickByName`,
  `currencyPickAt`, `currencyUsed`, `currencySource`, `priceBasePkr` (int), `fxMarket`, `fxRoe`
  (double?), `fxTable`, `fxAt`; `toMap` (`:449-478`) writes each only when set (like `rateBasis`,
  `:458`); `fromMap` (`:480-512`) reads them. `HotelRequest` gains `sellingPkr` (read only, above).
- **Reminder**: the desk screen calls `remindIfRatesStale` (4.6) when `rateTableProvider` emits a live,
  stale table.

---

## 4. Screens

### 4.1 Where the screen lives

- Settings is opened only by department Super Admin (`_superOnly`, `admin_dashboard.dart:148`; section
  `:315-316`). The menu, the sidebar and the shell are boards files (5.3), so step 1 adds **no menu entry
  and no "New" tag**. The screen is a sub-page of `AdminSettingsSection` (`admin_settings.dart:337-600`):
  a new first card "Currencies and rates" with "Open", which swaps the Settings body for
  `CurrencyRatesScreen` (new file `lib/features/admin/currency_rates_screen.dart`); its back button
  returns to Settings. The shell, the sidebar and the "Settings" highlight stay.
- Everyone else sees rates where they work: the quotation builder (2.10) and the desk (3.5, 3.6).

### 4.2 Settings › Currencies and rates (layout from `proto/rates.html`)

Wide (content width 1060 or more): back row; navy band across; under it two columns, left 2/3 (info,
rates in force, history), right 1/3 (who may change rates, website card). Narrow: one column in the
order band, info, rates in force (cards), history, who may, website (as `rates-390.png`). The picture's
side "Change rates" panel is a dialog opened by the band button (the picture says "Opens when you press
Change rates").

Built only from existing console pieces, used as they are today (no new parameters, so nothing depends
on the boards' additions): `ConsoleHero`, `HeroChip`, `HeroStat`, `HeroButtons`
(`console_hero.dart:22`, `:126`, `:204`, `:243`), `StatusChip` and `SegmentedFilter`
(`console_components.dart:31`), `AdminPanel`, `EmptyState` (`admin_ui.dart:860`, `:782`). Panels use
`EdgeInsets.all(AppSpace.md)`; no `AppSpace.lg` padding and no bare `AppType.h2()` (the density guard,
`tool/build/check_density.mjs`). Rows that end in buttons use `Wrap` (`check_toolbars.mjs`); no `Spacer`
or `Expanded` directly in dialog actions (`check_dialog_actions.mjs`).

Who sees what:
- Owner login (`canEnterWorkspace(me, Workspace.ceo)`): everything, "Change rates", the first-rates form,
  "Export history".
- Department Super Admin without an owner login: everything read only, and a notice under the band "Only
  the owner accounts can change rates until the new database rules are published." No "Change rates",
  no form.

**Every visible string.** The column "Picture" says whether a string is the picture's, verbatim, or
changed for step 1 (and why).

| Part | String | Picture |
|---|---|---|
| back button | "Settings" (with a back icon) | new |
| band chip | "Settings" | verbatim |
| band title | "Currencies and rates" | verbatim |
| band text | "One rate table for the whole system. Every change is kept." | verbatim |
| band date | "Rates in force on Tuesday, 8 December 2026" (today, Pakistan time) | verbatim |
| band buttons | "Change rates" (owner, live table), "Export history" (live table) | verbatim |
| tiles, live | "SAR · agency ROE" / "76.50" / "Market rate 74.92"; same for USD, AED; caption ends " · review due" when stale | verbatim (+ stale suffix) |
| tile, review | "Next weekly review" / "14 Dec" (`pkDayMonth`) / "Monday. Last review Mon 7 Dec, 10:05" (`pkDayTimeShort`, 1.2); overdue: "Due now" / "Last review Mon 30 Nov, 10:05" | verbatim (+ overdue) |
| tiles, not live | "SAR · agency ROE" / "—" / "Not set yet"; "Next weekly review" / "—" / "After the first rates" | new |
| info title | "Two numbers for each currency, each with one job. Customers always pay the PKR total." | verbatim |
| info, market | "Market rate: what one unit costs us" / "From the bank's rate sheet. Used for supplier costs and bills on the procurement desk. Later also for invoices in dirhams or dollars and the month-end check." | changed: step 1 uses it on the desk only |
| info, agency | "Agency ROE: what we charge customers" / "Market rate plus your cushion, rounded up to the next Rs 0.50. Used for prices: new quotations and the desk's customer prices. Later also booking lines and rupee invoices." | changed: booking lines and invoices are step 2 |
| rates title | "Rates in force" / "PKR for one unit. A new rate applies from the minute it is saved." | verbatim |
| columns | "Currency", "Market rate · for costs", "Agency ROE · for prices", "Gap", "Status" | verbatim |
| rows | chip "SAR", "Saudi riyal", "PKR for 1 SAR"; "74.92" "since Mon 7 Dec"; "76.50" "since Mon 30 Nov"; "Rs 1.58" "2.1% cushion"; status "Reviewed Mon 7 Dec" (`StatusChip.confirmed`) or "Review due" (`StatusChip.followUp`, the warning colour). USD "US dollar", AED "UAE dirham" | verbatim (+ review due) |
| PKR row | chip "PKR", "Pakistani rupee", "Books are in rupees", "1", "1", "None", "Base currency" (`StatusChip.draft`) | verbatim |
| phone card | "SAR" "Saudi riyal" chip "Reviewed 7 Dec" (`pkDayMonth`); "Market rate · costs" "74.92"; "Agency ROE · prices" "76.50"; "Gap Rs 1.58 (2.1%). Market rate since Mon 7 Dec, ROE since Mon 30 Nov."; PKR card "Pakistani rupee" "Base currency" "Always 1. The books are kept in rupees." | verbatim |
| rates footer | "A new rate never changes a saved quotation, a confirmed booking, an invoice or a bill." | changed: the picture's second sentence "They keep the rate they were made with." waits for steps 2-3; in step 1 bookings, invoices and bills hold rupees only |
| history title | "Rate history" / "Newest first. A saved rate is never edited: every change is a new line." | verbatim |
| history filter | "SAR", "USD", "AED", "All" (`SegmentedFilter`, starts on SAR) | verbatim |
| history line | "Mon 7 Dec 2026 · 10:05"; "CEO · Weekly review" (by name · reason); "Market rate 74.80 › 74.92 (+0.12)" or "Market rate 74.92, no change"; "Agency ROE 76.00 › 76.50" or "Agency ROE 76.50, no change"; "Gap Rs 1.58"; the note on its own line when there is one. A first entry reads "Market rate 74.92 (first rate)" and "Agency ROE 76.50 (first rate)" | verbatim (+ first-rate wording) |
| history footer | "Showing 10 of 41 entries for the riyal. Kept for ever." (dollar / dirham; "Showing 10 of 41 entries. Kept for ever." for All; one entry: "Showing 1 of 1 entry for the riyal. Kept for ever.") + button "Show 10 more" | changed: "entries", because reviews that changed nothing are counted too (the picture says "changes" and shows 5); the button is new |
| history empty | "No changes yet. The first rates you save start the history." | new |
| history error | "The rate history could not be loaded: <reason>." | new |
| who title | "Who may change rates" | verbatim |
| who lines | "Today: the owner accounts change both numbers." / "Once the new database rules are published: agency ROE, you or one deputy you name; market rate, you or the accounts manager." / "Everyone else: can see the rates, cannot change them." / "Every change is kept with who, when and why." | changed: today's rules (1.6) |
| website card | "Website \"≈\" prices stay separate" / "Visitors can switch the website to see rough prices in other currencies. Those display rates are not money. They keep their own small table, in Settings › Website display rates." + text button "Open Website display rates" | verbatim (+ button) |
| loading | "Loading rates…" | new |
| table error | "The rates could not be loaded: <reason>. Check the connection and open this page again." | new |
| read-only notice | "Only the owner accounts can change rates until the new database rules are published." | new |
| export failed | "The history could not be exported. Try again." | new |

`<reason>` (here and in the builder, 2.10) is one of three plain causes, never the error's own text:
"no connection" (Firestore `unavailable` or `deadline-exceeded`, or a network error), "your account
cannot read them" (`permission-denied`), "an unexpected error" (anything else).

The picture's footer "Design preview with sample data…" and its "Design preview · sample data" pill are
not built.

**Change rates dialog** (owner, live table; `AlertDialog`, ideal width 520):

| Part | String |
|---|---|
| title | "Change rates" |
| currency | label "Currency"; items "SAR · Saudi riyal", "USD · US dollar", "AED · UAE dirham" |
| market | label "Market rate today (PKR for 1 SAR)", prefilled with the rate in force; helper "From the bank's rate sheet." (the picture's "Accounts may also change this number." waits for the rules step) |
| cushion | label "Your cushion (Rs)", prefilled with the stored cushion (new: decision 3 is a number the owner may revise) |
| suggestion | "Suggested agency ROE" / "76.50" / "74.92 + your cushion Rs 1.50 = 76.42, rounded up to the next Rs 0.50." + text button "Use suggested" |
| agency | label "New agency ROE", prefilled with the ROE in force |
| reason | label "Reason", hint "Weekly review" |
| note | label "Note (optional)", hint "Bank rate sheet of 7 Dec." |
| info | "From the minute you save, new quotations and new desk prices use this rate. Nothing already saved changes." (the picture's "new booking lines" is step 2) |
| actions | "Cancel", "Save new rate" |
| check (when a number moves more than 5% from the one in force) | title "Check the new rate"; "The SAR market rate moves by 6.2% (74.92 › 79.55). Is that right?"; actions "Go back", "Yes, save it" |
| refusals | the sentences of 1.2, shown inside the dialog under the fields |
| denied | "Nothing was saved. Only the owner accounts can change rates until the new database rules are published." |
| other failure | "Nothing was saved. Check your connection and try again." |
| success snack | "New SAR rate saved. New quotations and desk prices use it from now." (a save that changed no number, `kind` review: "SAR rates reviewed. Nothing changed.") |

**First rates** (table not live). Owner: a card in place of "Rates in force":

| Part | String |
|---|---|
| title | "Type the first rates" |
| text | "No rates yet. Until you save the first rates, new quotations start at ROE 77 and the procurement desk keeps its old rate table. Type all three currencies; nothing is copied from the old tables." |
| one row each for SAR, USD, AED | "Market rate (PKR for 1 SAR)", "Cushion (Rs)" prefilled 1.50 / 5.50 / 1.50, "Suggested agency ROE 76.50" (live as typed), "Agency ROE" + "Use suggested" |
| reason | label "Reason", hint "First rates" |
| old table | "The desk's old table, for reference only: SAR 74 · USD 278 · AED 76. It is kept as it is, read only." (a missing value: built-in number + "(built-in)") |
| extra codes in the old table | "The old table also has GBP. After you save, a new GBP quote has no rate and cannot be approved." (a GBP quote the server converted before keeps that figure while its row is unchanged, 3.1, 3.4) |
| button | "Save the first rates" |
| check (more than 5% from the old table's value) | "The SAR market rate (79.55) is 7.5% away from the desk's old table (74.00). Is that right?" |
| success snack | "First rates saved. New quotations now start at the agency ROE and the desk uses these rates." |

Non-owner, table not live: "No rates yet. The owner accounts type the first rates here." (no form).

**Export history**: `exportSheet('currency-rate-history', headers, rows)` (`exporter.dart:37`), one row
per currency change, headers "Date (Pakistan time)", "Currency", "Market rate before", "Market rate
after", "Agency ROE before", "Agency ROE after", "Cushion", "By (name)", "Reason", "Note"; the "By (name)"
column holds `byName`, never the login address (1.1). A failed export shows "The history could not be
exported. Try again." (4.2 table).

**History reading**: entries newest first; filter by currency (an entry belongs to every code in its
`changes`); 10 shown, "Show 10 more" adds 10. Rates and gaps are formatted with `formatRate` and the
integer units (1.2): the gap 76.50 − 74.92 is 1.58 and 2.1%; USD 5.55 and 2.0%; AED 1.50 and 2.0%.

### 4.3 Settings section (`admin_settings.dart`)

- New first card (`AdminPanel`, padding `AppSpace.md`): title "Currencies and rates"; text "One rate
  table for the whole system: the market rate and the agency ROE for SAR, USD and AED, with every change
  kept."; status line "Agency ROE in force: SAR 76.50 · USD 286.50 · AED 78.00" (+ " · Review due" in the
  warning colour when stale), or "No rates yet. New quotations start at ROE 77 and the desk uses its old
  table until the first rates are saved."; button "Open".
- Section chips (`:356-363`, keys `:354`) become, in order: "Currencies and rates", "Brand Logo",
  "Payment", "Website rates", "Notifications", "Tracking", "Coming next" (seven keys).
- Toolbar subtitle (`:479-481`): "Currencies and rates, brand logo, payment details, website display
  rates, notifications and tracking. Website settings go live on the site as soon as they are saved."
- Website card (`_CurrencyRatesCard`, `:27-335`): title "Currency Rates" (`:160`) › "Website display
  rates"; text (`:171-173`) › "PKR per 1 unit — used only for the \"≈\" display prices when visitors switch
  currency. Prices remain PKR for booking. Not used for quotations, supplier quotes or the books: those use
  Settings › Currencies and rates. Leave a rate blank to keep the saved rate."; success (`:109`) ›
  "Website display rates saved — live on the site."; denied (`:120-121`) › "Nothing was saved — your
  account does not have permission to change website display rates." Its fields, save path
  (`saveCurrency`, `admin_providers.dart:2109-2110`) and `app_currency.dart` are unchanged.
- "Coming next" text (`:596-597`): "Currency rates and PayFast card payments" › "Website display rates
  and PayFast card payments".
- "Open Website display rates" on the rates screen closes it and scrolls to that card (`_jumpTo`,
  `:395-404`).

### 4.4 Quotation builder

Strings in 2.10. Placement: the agency line, warnings, the owner checkbox and "Use today's rates" sit
under the ROE fields of the price summary (`:4505-4548`); the USD and AED ROE rows follow the SAR row in
the same `Row` shape, shown only while a line uses that currency; the per-currency money rows follow
"SAR in PKR" (`:4550`). The old-line warning also sits under the line's row in the transport and service
steps and inside its popup.

### 4.5 Desk

Strings in 3.5 and 3.6.

### 4.6 The amber state and the in-app reminder (decision 2)

- Amber: the warning colour (`cc.warning`, as `StatusChip.followUp` uses, `console_components.dart:78-79`)
  on the rates screen's status chip, the builder's agency line and the desk's rates line, all from
  `isRateStale` (1.3). Never blocks anything.
- **The bell item is written by the console, not by a server job**, so step 1 changes none of the three
  files it shares with the boards (5.3). This differs from the desk map (a server cron and a new catalogue
  event) and follows the rules map (`map-rules-writes.md` 6).
- `rateReminderFor(table, now)` (pure, 1.2) returns null unless the table is live and at least one
  currency is stale. Otherwise:
  - id `fxReview_<yyyyMMdd of this week's Monday, Pakistan time>_<stale codes joined by "-">`, for example
    `fxReview_20261214_SAR-USD`;
  - data (every value a pure function of the table and the week, so every writer writes the same):
    `title` "Currency rates due for review"; `body` "Last reviewed: SAR Mon 30 Nov, USD Mon 30 Nov. Open
    Settings › Currencies and rates."; `type` "system"; `dept` "super"; `toEmail` ""; `byEmail` "";
    `at` = the later of this week's Monday 00:00 Pakistan time and the moment the most recently reviewed
    stale currency became stale (its `reviewed.at` + 7 days), ISO UTC; `event` "admin.action";
    `priority` "low". No `readBy`, no `refPath`.
- `remindIfRatesStale(table)` (4.7): `set(data, SetOptions(merge: true))` on that id, once per id per
  browser session, errors swallowed (best effort), a no-op when `FirebaseBootstrap.initialized` is false.
  Called by the rates screen, the desk screen and the builder after a successful rate read.
- Who sees it: owner logins, department `super` and the System Admin role (`firestore.rules:649-656`;
  console `notifications.dart:76-81`, admin stream `:133-140`), in the bell's list newest first (`:137`).
  Event `admin.action` exists in both catalogues (`notify_events.dart:225-228`, `notify-events.js:218-220`:
  group System, audience owner, priority low), so the tile has its icon and no "HIGH" pill
  (`admin_dashboard.dart:1013-1035`).
- **In-app only**: no `notificationOutbox` document is written (the console's `pushNotification` writes
  one, `notifications.dart:256-265`, so it is not used), so no WhatsApp, push or e-mail whatever the
  matrix says. One item per week while stale; reading it keeps the read mark (W4).
- Making it louder is the owner's decision and a later change: it then needs a catalogue entry and an
  outbox copy (anchors in 5.3).
- Decision 2's "the same day if the bank's rate moves more than Rs 0.50" is a practice (no bank feed); it
  is in the owner's day-one note (8.7), not in code.

### 4.7 Firebase layer (`lib/data/rate_table_repo.dart`, new)

```dart
final rateTableProvider = StreamProvider<RateTable>(...);        // settings/fxRates; empty when Firebase is off
final rateHistoryProvider = StreamProvider<List<RateLogEntry>>(...);   // settings/fxRatesLog
final legacyDeskRatesProvider = StreamProvider<FxRates>(...);    // settings/currencyRates, read only
Future<RateTable> fetchRateTable();                   // one get; used by LiveQuotationAdapter
Future<RateLogEntry> saveRateEdit(RateEdit edit,
    {required StaffMember me, required AdminRepo audit});
Future<void> remindIfRatesStale(RateTable table, {DateTime? now});
```

The desk's conversion stream (both documents, emitting `FxRates`) is not here: it needs
`FxRates.split`, which only stream D may add to `fx.dart` (7), so it is D's `_deskFxStream` (3.2).

`saveRateEdit`: one `runTransaction` reading both documents; the body calls `applyRateEdit` and never
throws (it returns the outcome; a refusal is raised in plain words after the transaction, the boards'
web rule, `boards/DESIGN.md` 0.1 item 3); writes `settings/fxRates` with `set` (the whole next table)
and `settings/fxRatesLog` with `set(merge: true)` of `{schema, count, updatedAt, entries:
FieldValue.arrayUnion([entry])}`; refuses at `kRateHistoryCap`. After the commit, best effort, one
`audit.logChange` per changed number (`action: 'rates'`, summary "SAR agency ROE 76.00 › 76.50",
`field: 'settings/fxRates.agency.SAR'`, `from`, `to`). `saveSettings` (`admin_providers.dart:2082-2095`)
is not used: it merges without a transaction and logs only "settings/… updated" (`:2094`). A
`permission-denied` becomes the "denied" sentence of 4.2.

---

## 5. Files

### 5.1 New

| Path | Stream | What |
|---|---|---|
| `lib/data/models/rate_table.dart` | R | 1.2 |
| `lib/data/rate_table_repo.dart` | R | 4.7 |
| `lib/features/admin/currency_rates_screen.dart` | R | 4.2 |
| `functions/fx-rates.js` | D | 3.4 |
| `tool/rules/fxrates.fixtures.json` | R | 6.5 |
| `tool/rules/fxrates.test.mjs` | D | 6.5 |
| `tool/rules/fxwrites.test.mjs` | R | 6.6 |
| `test/rate_table_test.dart` | R | 6.1 |
| `test/currency_rates_screen_test.dart` | R | 6.2 |
| `test/quotation_currency_test.dart` | Q | 6.1, 6.3 |
| `test/quotation_rates_builder_test.dart` | Q | 6.2 |
| `test/quotation_b2b_pins_test.dart` | Q (first) | 6.4 |
| `test/quotation_pdf_rates_test.dart` | Q | 6.3 |
| `test/quotation_saved_shapes_test.dart`, `test/fixtures/mc_saved_quotations.json` | Q | 6.3 |
| `test/desk_currency_test.dart` | D | 6.1, 6.2 |

### 5.2 Changed

| Path | Stream | Exactly what changes |
|---|---|---|
| `lib/features/admin/admin_settings.dart` | R | 4.3: new first card and sub-page swap; chips and keys (7); subtitle; website card title, text, two snack texts; "Coming next" text |
| `lib/features/admin/quotation/admin_quotation_models.dart` | Q | constants (2.2); `CurrencySubtotal`, `AgencyRoeSnapshot`, `BelowAgencyOk`; `QuotationPricing.otherCurrencies`, `grossTotalPkr`, `grossTotalSarEquivalent` (2.3). Line defaults and discount untouched |
| `lib/features/admin/quotation/document/document_wiring.dart` | Q | `currencyRoe` on three builders; per-line routing (codes normalised); USD/AED section rows; the rupee row's rate format (`formatRateShort`); three helpers (2.3) |
| `lib/features/admin/quotation/document/document_models.dart` | Q | `DocumentPriceSummary.otherCurrencies`, `grossTotalPkr` (2.3) |
| `lib/features/admin/quotation/document/document_strings.dart` | Q | `roeLine` format; `currencyServices`, `currencyLine`, `ratesUsedLine` EN/UR (2.8) |
| `lib/features/admin/quotation/document/document_pdf_theme.dart` | Q | `pdfRate` (2.8) |
| `lib/features/admin/quotation/document/quotation_pdf_premium.dart` | Q | investment card lines `:477-479` and `:507-512` for multi-currency; the right column's rate format (`pdfRate`) for every quotation (2.8) |
| `lib/features/admin/quotation/document/quotation_pdf_simple.dart` | Q | `_priceSummary` rows `:306-309` for multi-currency; the rate row's format (`pdfRate`, `:307-308`) for every quotation (2.8) |
| `lib/features/admin/quotation/quotation_adapter.dart` | Q | `QuotationDraft` fields, `toJson`/`fromJson` (2.12, `fromJson` keeps only codes in use); `buildQuotationDocumentFromDraft` passes rates; `LiveQuotationAdapter implements RateTableSource` (2.1). Lines `:1357-1358`, `:1419` untouched |
| `lib/features/admin/quotation/quotation_draft_store.dart` | Q | rebuild passes three fields (2.12) |
| `lib/features/admin/quotation/admin_quotation_list.dart` | Q | Duplicate (2.11); optimistic row rates (2.12) |
| `lib/features/admin/quotation/admin_quotation_builder.dart` | Q | 2.4-2.10 (state, loading, picks, popups, ROE fields, summary rows, readiness, rail words, document gate, draft) |
| `lib/features/admin/quotation/quotation_to_invoice.dart` | Q | per-currency line rupees; notes rate format and suffix (2.13) |
| `lib/data/models/fx.dart` | D | 3.1 |
| `lib/data/models/hotel_procurement.dart` | D | `VendorQuote` fields; `HotelRequest.sellingPkr`, read only (3.6) |
| `lib/data/models/vendor.dart` | D | `usualCurrency` (1.5) |
| `lib/data/models/margin.dart` | D | `cushionPkr`, `isAtCost`, `priceWithCushion` (3.2) |
| `lib/features/procurement/quote_comparison.dart` | D | `priceOf`; flag wording (3.2) |
| `lib/features/admin/admin_hotel_desk.dart` | D | 3.2-3.6; reminder call. Lines `:2`, `:21`, `:5734`, `:8407`, `:9278` untouched |
| `lib/core/utils/export/internal_costing_pdf.dart` | D | one cell for a blank currency (3.3) |
| `functions/vendor-pull.js` | D | 3.3, 3.4 |
| `functions/wa-templates.js` | D | line `:362` (3.3) |
| `test/fx_quote_cost_test.dart` | D | three approved assertion changes (6.7) |
| `test/quote_comparison_test.dart` | D | one approved assertion change (6.7) |

Used, never edited: `admin_providers.dart` (`logChange`, `saveDoc`, `adminRepoProvider`,
`staffSelfProvider`), `department_portal.dart` (`canEnterWorkspace`), `console_hero.dart`,
`console_components.dart`, `admin_ui.dart`, `exporter.dart`, `notifications.dart` (`AppNotification`
shape only), `firebase_bootstrap.dart`.

### 5.3 The boards

- The boards change or forbid (`boards/DESIGN.md:1923-1949`): `booking_crm.dart`, `booking_spec.dart`,
  `booking_repo.dart`, `console_hero.dart`, `console_components.dart`, `admin_ui.dart`,
  `booking_costing.dart`, `booking_quick_add.dart`, `notify_events.dart`, `notify-events.js`,
  `server/crons.js`, `admin_dashboard.dart`, `admin_nav_config.dart`, `admin_sidebar.dart`,
  `admin_dashboard_home.dart`, `booking_detail.dart`; MUST NOT: `firestore.rules`,
  `firestore.indexes.json`, `booking-alerts.js`, `booking-voucher.js`, `voucher-model.js`,
  `voucher-pdf.js`, `booking-mirror.js`, `notify-outbox.js`, `server/triggers.js`, `server/app.js`,
  `server/index.js`, every `tool/build/check_*.mjs`, `deploy.yml`, both Dockerfiles,
  `admin_providers.dart`, `booking_providers.dart`, `app_table.dart`. Their new files are under
  `lib/features/admin/ops/`, `functions/ops-time.js`, `functions/board-alerts.js`, `tool/rules/opstime*`,
  `boardalerts*`, `boardwrites*`, `test/support/*`.
- **Step 1 touches none of them, including the three shared files** `lib/data/models/notify_events.dart`,
  `functions/notify-events.js` and `server/crons.js` (the reminder is console-written under the existing
  `admin.action` event, 4.6). It uses `console_hero.dart`, `console_components.dart` and `admin_ui.dart`
  only through widgets and parameters that exist at `2f8aa30c`, which the boards keep "no change at the
  defaults" (`boards/DESIGN.md:1930-1932`); it uses none of the boards' new parameters. No step-1 file
  name collides with a boards file.
- If the owner later wants the reminder louder, the anchors that stay clear of the boards' additions
  (after `booking.voucher` and in the 15-minute job) are: `notify_events.dart` after the `refund.due`
  entry (`:221-224`), before `NotifyEvent('admin.action'` (`:225`); `notify-events.js` after `refund.due`
  (`:212-215`), before the `// ── System` comment; `server/crons.js` as the last element of `jobs`, after
  the quotation-integrity job, with its running flag inside its own `functions/` module
  (`map-rules-writes.md` 6). Not part of step 1.
- The boards' baseline hashes the quotation folder as a frozen set for the boards build
  (`boards/baseline.sh`, step 5). Step 1 lands after the boards and changes that folder by design; the
  boards' check applies to the boards build only.

---

## 6. Tests

All numbers below are test inputs or expected outputs, never real rates.

### 6.1 Unit tests for every formula and rounding case

`test/rate_table_test.dart` (reads `tool/rules/fxrates.fixtures.json` as `test/news_slug_test.dart:22`
reads its fixture):
- `parseRateUnits`: "76.5" › 765000; "76.50" › 765000; "74.9235" › 749235; "1,234.5" › 12345000;
  " 280 " › 2800000; "74.92351" › null; "0" › null; "-1" › null; "" › null; "abc" › null.
- `formatRate`: 76.5 › "76.50"; 280 › "280.00"; 77 › "77.00"; 74.9235 › "74.9235"; 74.925 › "74.925";
  0.5 › "0.50". `formatRateShort`: 77 › "77"; 80 › "80"; 76.5 › "76.50"; 280 › "280"; 74.9235 ›
  "74.9235"; 74.925 › "74.925"; equal to `v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2)` for every
  rate with at most 2 decimals. `pkDayMonth` › "14 Dec"; `pkDayTimeShort` › "Mon 7 Dec, 10:05".
- `suggestedRoe`: (74.92, 1.50) › 76.50; (280.95, 5.50) › 286.50; (76.50, 1.50) › 78.00; (75.00, 1.50) ›
  76.50; (74.9999, 1.50) › 76.50; (75.0001, 1.50) › 77.00; (74.92, 0) › 75.00.
- `isRateStale`: reviewed Mon 30 Nov 2026 05:05Z; now Mon 7 Dec 05:04Z › false; 05:05Z (exactly 7 days)
  › false; 05:06Z › true; null › true.
- `nextWeeklyReview`: Mon 7 Dec 10:05 PKT › Mon 14 Dec 00:00 PKT (2026-12-13T19:00:00Z); Thu 10 Dec ›
  Mon 14 Dec; Mon 14 Dec 00:30 PKT › Mon 21 Dec; Sun 13 Dec 23:59 PKT › Mon 14 Dec.
- `RateTable.fromMap`: the 1.1 shape round-trips through `toMap`; a missing map, numbers as strings, a
  zero or negative rate, an unknown currency key: never throws, the bad currency is absent.
- `applyRateEdit`: every refusal of 1.2 with its exact sentence; a first save sets `firstRatesAt`,
  `version` 1, three stamps of each kind, `kind` first; a change of the SAR market rate only replaces
  `marketSet.SAR`, keeps `agencySet.SAR`, updates `reviewed.SAR`, `kind` change; an unchanged save is
  `kind` review and replaces only `reviewed`; `marketFrom`/`agencyFrom` carry the previous values;
  `version` +1.
- `rateReminderFor`: not live › null; nothing stale › null; Tue 15 Dec 2026 11:00 PKT with SAR and USD
  reviewed Mon 30 Nov 10:05 PKT › id `fxReview_20261214_SAR-USD`, `at` 2026-12-13T19:00:00.000Z, the
  exact title and body of 4.6, `dept` super, `event` admin.action, `priority` low, no `readBy` key; the
  same table one hour later › the identical map.
- Gaps: SAR 74.92/76.50 › "Rs 1.58", "2.1%"; USD 280.95/286.50 › "Rs 5.55", "2.0%"; AED 76.50/78.00 ›
  "Rs 1.50", "2.0%".

`test/quotation_currency_test.dart` (pure, no widgets):
- Riyal and rupee only (regression): hotel SAR 3,600 (1 room × 4 nights × 900) and a rupee line PKR
  150,000 at ROE 76.50 › `sarInPkr` + rupees = gross 425,400; NET 425,400; stored `grossTotalSar` 5560.78,
  `netTotalSar` 5560.78; every figure bit-identical to the same call without `currencyRoe` (compare
  `toJson` maps).
- Multi-currency: the same plus transport USD 500 (rate 500 × qty 1) at 280.00 and a service AED 300 at
  78.00 › `otherCurrencies` [USD 500 × 280 = 140,000; AED 300 × 78 = 23,400]; gross 588,800; riyal-side
  `grossTotalSar` 5560.78; stored `grossTotalSar` 7696.73 (588,800 / 76.5); with 5% discount › discount
  29,440, NET 559,360, `netTotalSar` 7311.90; SAR Amount 100 › discount 7,650 (100 × 76.50, the riyal
  ROE), NET 581,150; Round To Total 580,000 › discount 8,800, NET 580,000; PKR Amount 1,000 › NET
  587,800; a percentage above 100 is bounded as today (NET 0).
- Rounding: USD 120.50 × qty 3 at 280.25 › 361.50 × 280.25 = 101,310.375 › stored and shown PKR 101,310
  (only the final figure rounded); USD 1.50 at 281 › 421.5 › 422 (Dart `round`, half away from zero);
  rate 74.9235 kept and printed "74.9235".
- Routing: a USD line without an ROE counts as riyals (gross as today); the same line with
  `currencyRoe: {USD: 280}` moves to `otherCurrencies`, and so does a line stored as `usd` (codes
  normalised); an EUR line is always riyals; a PKR line never touches `otherCurrencies`;
  `foreignCurrenciesInUse` order USD, AED, then others; a blank-name line is excluded (V-19 D6,
  `document_wiring.dart:85-89`).
- `buildQuotationSections` with USD at 280 and R 76.50: `rateLabel` "USD 500 @ 280", `amountSar`
  1830.065…, `amountNote` "PKR 140,000"; transport subtotal includes it; a rupee line's row unchanged
  ("PKR 150000 @ 76.50"; at R 77 "@ 77"; at R 74.9235 "@ 74.9235").
- `buildQuotationPricing` == `liveQuotationPricing` on every figure for the same inputs (the stored total
  always equals the printed total, `quotation_adapter.dart:227-236` note).
- Invoice prefill: the multi-currency example › lines hotel 275,400; rupee line 150,000; USD 140,000;
  AED 23,400; drift 0; total == NET; notes "Created from quotation MF-QTN-TEST-1 - ROE 1 SAR = PKR 76.50.
  1 USD = PKR 280. 1 AED = PKR 78." An old USD line without an ROE invoices at × 76.50 as today. A riyal
  ROE of 74.9235 prints "PKR 74.9235." in the note; 80 prints "80" as today.
- Payload: `toJson` of a riyal/rupee draft has no `currencyRoe`, `agencyRoe` or `belowAgencyOk` keys;
  with them, the shape of 2.12; `fromJson(toJson(x))` round-trips all three; junk values (a string, a
  list, a negative) read as absent and never throw; the autosave store's `save` then `load` keeps them.
  `fromJson` of a payload whose `currencyRoe` and `agencyRoe` hold USD but whose lines use no USD drops
  the USD entries; a `belowAgencyOk` whose `roes` differ from the loaded ROEs is dropped. With a fake
  store that merges like the server (`quotation-native.js:364`): save a USD 500 line at 280, remove it
  and save, then add a USD line again with the agency ROE at 286.50: it starts at 286.50 with a fresh
  snapshot, not at 280.

`test/desk_currency_test.dart` (pure part):
- Reads `tool/rules/fxrates.fixtures.json` (as `rate_table_test.dart` does) and asserts `quoteCurrency`,
  `costOf` and `priceBaseOf` (code, cost, base, unknown) on every conversion case, the quote and the
  table built as 6.5 says; then, inline:
- `quoteCurrency`: cell "SAR" › SAR; cell "" + pick "AED" › AED; cell "" + used "SAR" › SAR; cell "USD" +
  pick "AED" › USD; all blank › "".
- `costOf` / `priceBaseOf` before the switch (`FxRates({'SAR': 74})`): SAR 1,500 › 111,000 for both.
- After the switch (`FxRates.split(market: {SAR: 74.92, USD: 280.95, AED: 76.5}, roe: {SAR: 76.5, USD:
  286.5, AED: 78})`): SAR 1,500 › cost 112,380, base 114,750; USD 400 › cost 112,380, base 114,600; AED
  1,000 › 76,500 and 78,000; a stamp taken before the switch (`fxTable` "legacy" or absent, `ratePkr`
  111,000) › kept: cost and base 111,000, selling 122,100 at 10%; a stamp with `fxTable` "fxRates",
  `fxMarket` 74.92, `ratePkr` 112,380, `priceBasePkr` 114,750 › stamped both, also with `FxRates.empty`
  (rates still loading); a mixed pair left by an undo (`ratePkr` 111,000 beside `fxTable` "fxRates",
  `fxMarket` 74.92, `priceBasePkr` 114,750) › cost and base 111,000 (branch 3); a stamp taken in
  another currency (cell blank, `currencyUsed` "PKR", `ratePkr` 1,500, `priceBasePkr` 1,500, `fxTable`
  "fxRates", then pick "SAR") › cost 112,380, base 114,750 (live), selling 126,225 at 10%, and with
  `FxRates({'SAR': 74})` 111,000 for both; `currencyUsed` "SAR" stamps 112,380 / 114,750 (`fxMarket`
  74.92), then pick "AED" › 114,750 and 117,000; the legacy-sync reset (rate 1,300, `ratePkr` 0,
  `priceBasePkr` 114,750, `fxTable` "fxRates") › cost 97,396, base 99,450 (both live), selling 109,395 at
  10%; blank › `noCurrency`; EUR › `noFxRate`, message contains "Currencies and rates".
- `priceWithCushion`: (112,380, 114,750, 10%) › selling 126,225, margin 13,845, cushion 2,370,
  `isAtCost` false; (112,380, 114,750, 0%) › selling 114,750, `isAtCost` true; (112,380, 114,750, 10%
  round to 500) › 126,500; (100,000, 100,000, rule) == `applyMargin(100,000, rule)` on every field.
- `compareQuotes`: a cushion-only quote still carries "No margin — this would be sold at the supplier's
  own rate"; ranking by selling, outliers by market cost.

### 6.2 Widget tests

`test/currency_rates_screen_test.dart` (pump `CurrencyRatesScreen` with provider overrides; widths 1440
and 390; light and dark; "nothing cut" with the console's own check, `test/console_dashboards_test.dart:134-135`):
- Owner, live table: band texts and the four tiles; table rows and PKR row; "Reviewed Mon 7 Dec" chips;
  a stale currency shows "Review due" and the tile caption suffix; history newest first, filter SAR/USD/
  AED/All, "Showing 10 of 12 entries for the riyal. Kept for ever.", "Show 10 more"; "Change rates" opens
  the dialog; the suggestion text for 74.92 + 1.50; "Use suggested" fills 76.50; each refusal sentence;
  the 5% check dialog; Save calls the injected saver with the exact `RateEdit`; denied and failure
  sentences; the success snack, and the review snack for a save that changed nothing; the export
  headers (with "By (name)" holding the name) and the export failure sentence; each `<reason>` case of
  4.2 (no raw error text on screen).
- Owner, not live: the first-rates card; cushions prefilled 1.50 / 5.50 / 1.50; a missing currency
  refuses with the first-save sentence; the old-table line and the extra-code line (old table with GBP).
- Super department without an owner login: the read-only notice; no "Change rates"; no form.
- Loading, table error, history error and history empty states.
- Settings: the new first card for live and not-live tables; "Open" swaps to the screen; back returns;
  seven chips; the website card's new title and text; "Open Website display rates" scrolls to it.

`test/quotation_rates_builder_test.dart` (pump the builder with a fake that implements both
`QuotationAdapter` and `RateTableSource`, `mastersIsMock` false unless stated):
- New quotation, live table SAR 76.50: the SAR field shows 76.5 after the read; "Agency ROE 76.50 ·
  since Mon 7 Dec"; Save waits while the read is pending ("Rates finished loading"); a failed read shows
  the sentence and "Try again", and Save waits.
- Not live: 77 and the "No agency ROE yet…" line.
- A restore that lands before the read is not overwritten; its snapshots are today's: a draft at 76.50
  restored after the agency ROE rose to 78.00 is "below" and staff Save is off.
- A builder that read a not-live table: the owner's first save (agency SAR 78.00) lands, Save at 77
  re-reads the table and stops with the below sentence; an unchanged table is read once more and saves.
- Add a transport line: no currency picked, Save in the popup off; pick USD › the USD ROE field appears
  at 286.50; the summary shows "Dollar lines: USD 500.00 × 286.50"; type 280 › the row updates.
- Waiting state: a USD transport line with an empty USD field shows "—" for "Subtotal — Transport
  (SAR)", every total, the discount, the summary card's NET, the NET band, the sticky NET (narrow width),
  "Remaining Balance (PKR)" and the review card's "NET TOTAL", no clamp warning, and "Totals wait for
  the USD ROE."; a USD service line does the same with "Subtotal — Other (SAR)"; invalid USD text
  ("2.80.0") shows the red ring and its
  sentence; a SAR ROE with a fifth decimal shows the SAR sentence naming the 4-decimal limit.
- Below the agency ROE: staff see both sentences and Save is off; an owner viewer sees the checkbox and
  the rail "Tick the approval", ticks it, Save is on and the saved draft carries `belowAgencyOk`;
  changing the ROE again clears it.
- Documents: on a reopened numbered quotation with an ROE typed below the agency ROE, a staff Download,
  Preview and Print are refused with the staff below sentence; an owner login is refused with the owner
  sentence until it ticks the box, then allowed; on a new quotation, and on a reopened one once an ROE
  is typed there, they are refused with the loading sentence while the rates load or after a failed
  read; a reopened quotation with no ROE typed downloads, previews, prints and saves while the read has
  failed; with a new USD line and no USD ROE they are refused, while "Preview voucher" and "Print
  voucher" still work.
- Reopen an old quotation with a USD line and no ROE: totals as saved, the warning on the row and the
  summary; edit the phone number and Save: allowed, and the saved NET equals the stored NET; Download is
  allowed and prints the same figures; "Create invoice" opens with NET == stored NET. Add a USD 50 line:
  the USD field stays empty (not 286.50), the waiting state shows, Save waits; type 280: both USD lines
  re-price; "Use today's rates" re-prices too.
- A stored line `usd` (lower case) reopens as a USD line; a Duplicate or restored draft with an EUR line
  shows its warning, "Every line in a currency this console offers" missing and the rail "Change the
  line currency"; an EUR price-list pick on an existing SAR line leaves currency empty and rate 0.
- The currency box: `mastersIsMock` true (sheet engine) › SAR and PKR only, "Dollar and dirham lines are
  not available in this console yet.", an old USD line has no ROE field, keeps its riyal counting and
  saves; masters loading › "Loading price lists…"; masters failed › "Price lists could not load —
  dollar and dirham lines wait until they do."
- A price-list pick in USD keeps USD; in EUR fills no rate and warns. Only if the lead says yes (2.2):
  a hotel master in USD fills no rate and warns (B2C and B2B alike); otherwise the hotel pick is pinned
  as today.
- Existing builder tests keep their fakes (not `RateTableSource`) and their results: start at 77, no new
  readiness rows (all four are added only for a `RateTableSource`, 2.5) (`phase1_wizard_test.dart:564`, `:589`, `:658`, `:664`, `:699` with its exact counts
  `:743-745`, `:813`; `quotation_console_phase1_test.dart:510`, `:641`, `:672`, `:737`, `:767`;
  `quotation_phase2_test.dart:599`, `:618`, `:651`).

`test/desk_currency_test.dart` (widget part; pump the tile and dialogs with fake providers):
- A blank-currency quote: the sentence, four buttons, "SAR (usual)" first when the supplier has one, the
  confirm dialog, the W6 map written, the remember checkbox only with `procurement.vendors`, the refusal
  sentences; a view-only login sees no buttons; an approved quote, and the request's selected quote
  whatever its status, show no buttons and no "Change".
- The cost line with the cushion and the arithmetic line ("price before margin"); the confirm dialog
  lines; approval refuses an unknown price base with the exact sentence, and refuses with "Cannot
  approve yet — the rates are still loading. Try again." while `procurementFxProvider` has no value.
  The bill description and the costing keys: a stamp taken after the switch › " — SAR 1,500 × 74.92
  market rate", `fxTable` "fxRates", `fxMarket` 74.92, `fxRoe` 76.5; a stamp taken before it › " — SAR
  1,500 (converted when the quote arrived)", `fxTable` "legacy", no `fxMarket` or `fxRoe`; a live
  conversion with the old table › " — SAR 1,500 × 74 (old desk table)".
- "Change" on a stamped quote (blank cell, usual currency PKR, stamp `currencyUsed` "PKR", `ratePkr`
  1,500, `fxTable` "fxRates"; after the switch): after "Change" to SAR the label, the cost line (Rs
  112,380), the arithmetic line and the approval (bill Rs 112,380, " — SAR 1,500 × 74.92 market rate")
  follow SAR.
- Across the switch, rule 10%, each quote the request's selected one with `sellingPkr` 122,100 (SAR
  1,500 at 74): an approved quote and an auto-sent quote stamped before it; a desk-picked quote from a
  Gateway supplier approved before it (blank cell, `currencyPick` SAR, `ratePkr` 0); a legacy row
  stamped again after it (`ratePkr` 112,380, `priceBasePkr` 114,750, `fxTable` "fxRates", `fxMarket`
  74.92, status `pending` again); a "Sync all" row (`ratePkr` 0, status `pending`). Each shows 122,100 as
  the big price and passes 122,100 to the quotation PDF and to the WhatsApp text before the table goes
  live, after it and after a later change to 75.40 / 77.00 (the figures the tile prints,
  `admin_hotel_desk.dart:5793-5796`, `:5844`, `:5950-5951`). After "Set final rate" at 125,000
  (`sellingPkr` 125,000) the tile shows and passes 125,000.
- Margins dialog: title "Margins", no currency rows, the read-only block before and after the switch,
  "Margins saved."
- Vendor dialog: the "Usual currency" control; untouched › the saved map has no `usualCurrency` key on an
  existing supplier; changed › it has the value.

### 6.3 PDF and old-quotation tests

`test/quotation_pdf_rates_test.dart` (copies the drawn-words reader of
`test/urdu_document_order_test.dart:128-180`; fonts as `:704-708` load them):
- `roeLine(76.5)` EN "Exchange rate: 1 riyal = PKR 76.50"; 77 › "PKR 77.00"; 74.9235 › "74.9235"; UR
  through `pick` with the same number; `urduDrawOrder('ایکسچینج ریٹ: 1 ریال = 76.50 روپے')` keeps 76.50
  whole beside its unit (as `:509-510` does for 76).
- Riyal/rupee quotation, premium and simple, English and Urdu: the drawn words equal today's except the
  rate word (render the same draft at `2f8aa30c` once, store the word list as the test's expected value).
- Multi-currency premium (the 6.1 draft: hotels, transport and services, no visa): the investment page,
  found by its content (the page that draws `netInvestment`, "TOTAL YOU PAY" or its Urdu text,
  `document_strings.dart:638-639`), holds "Riyal services:", "SAR 3,600.00 × 76.50", "PKR 275,400",
  "Dollar services:", "USD 500.00 × 280.00", "PKR 140,000", "Dirham services:", "AED 300.00 × 78.00",
  "PKR 23,400", "Rates used: SAR 76.50 · USD 280.00 · AED 78.00", and the NET. Pages, counted from
  `doc.document.pdfPageList.pages` as `test/urdu_document_order_test.dart:149` does
  (`document_theme_test.dart:36` names 4 pages but only checks that both renders are non-empty and
  differ, `:41-49`): English 3 (three sections fit page 1, `quotation_pdf_premium.dart:41`, so there is
  no page 2, `:82-84`; the investment page is page 2; back cover, `:211-216`), Urdu 5 (two sections on
  page 1, one on page 2, the investment page 3, the Urdu-only terms page 4, `:169-171`, back cover).
  With the longest sample terms the investment page still holds "TOTAL YOU PAY" (not blanked). Premium
  English and Urdu with a 7-digit rupee NET and 6-digit riyal amounts: the NET words still on the
  investment page.
- Riyal-only premium and simple at ROE 74.9235: the rate line, the premium right column and the simple
  rate row all print "74.9235" (no "74.92" anywhere); at 76.5 and 77 the right column and the simple
  row print "76.50" and "77.00", as today.
- Multi-currency simple English: 1 page; no "GROSS TOTAL (SAR)" row; the three currency rows; the net
  band. The same with six dollar and dirham lines and the longest sample terms: still 1 page and the
  footer words drawn (each such row has a second amount line, `document_pdf_theme.dart:499-505`, and the
  dense page blanks silently on overflow, `quotation_pdf_simple.dart:26-30`). Urdu: the same page count
  as today's Urdu render of the same draft without dollar lines.
- Printed-line rounding (2.8): USD 1.50 at 281 and AED 1.50 at 77 print "PKR 422", "PKR 116" and gross
  "PKR 537"; for random drafts the printed currency lines never differ from the printed gross by more
  than 2 rupees.
- Section rows: "USD 500 @ 280" and the note "PKR 140,000"; vouchers still carry no amount
  (`document_theme_test.dart:54`, `:82`, `:109`).

`test/quotation_saved_shapes_test.dart` with `test/fixtures/mc_saved_quotations.json` (payloads in the
stored shape the native engine keeps, `quotation-native.js:325`, `:344`):
1. riyal only, ROE 77, 5% discount; 2. riyal + rupee line at 76.5; 3. a USD transport line from a
master, no `currencyRoe` (counted as riyals); 4. B2B (`clientType` B2B; no agent keys, as every stored
payload today, 2.6); 5. no `pricing.roe` (reads 77); 6. a USD ROE and snapshot stored for a USD line that
was later removed (a merge left them, 2.12).
For each: `fromJson` then pricing reproduces the stored `netTotalPkr`, `grossTotalPkr`, `grossTotalSar`,
`netTotalSar` exactly; `toJson` adds no new key; the rebuilt document's figures equal today's. Number 3:
the builder shows the old-line warning, Save is allowed and keeps the stored totals; the invoice prefill
total equals the stored NET. Number 6: `fromJson` drops the USD entries.

### 6.4 B2B regression

Written FIRST, run green on the unchanged code, then on step 1 (`test/quotation_b2b_pins_test.dart`):
- The new-quotation flow: tapping "B2B — Travel agent" returns a header with `clientType` b2b
  (`quotation_new_flow.dart:348-358`; today only the B2C path is pumped, `quotation_phase2_test.dart:371`).
- Builder picks with a fake whose masters have distinct rates (hotel SAR B2C 400 / B2B 380; transport SAR
  1,000 / 900; service SAR 50 / 45; visa child B2B 300): a B2B quotation fills `rateB2BAdult` and the
  B2B child rate, a B2C quotation the B2C ones (`admin_quotation_builder.dart:810-834`).
- The agent fields and the readiness item "Agent / Agency + Agent Code (B2B)"; with them missing, the
  rail reads "Add agent + code" (`_railGuidance`, `admin_quotation_builder.dart:6957`, through the widget).
- Reopening a stored B2B payload (no agent keys, as `toJson` writes it, `quotation_adapter.dart:227-362`)
  gives empty "Agent / Agency" and "Agent code" and the B2B readiness item missing: today's result,
  pinned so step 1 provably keeps it (2.6).
- Duplicate keeps `clientType` b2b and the lines' rates.
- The B2B invoice prefill of a riyal and rupee quotation: `partyType` b2b, name = agency, notes = the ROE
  sentence, then "Traveller: … - Agent code: …." (`quotation_to_invoice.dart:248-264`).
- The PDF client line and the trade tag, exact EN and UR strings (both sit in `document_strings.dart`, a
  file step 1 edits, so the frozen hashes cannot guard them): `clientTypeLine(b2b)` "TRAVEL AGENCY" /
  "ٹریول ایجنسی" (`:608-610`); `b2bTag` "B2B — TRAVEL TRADE" / "بی ٹو بی — ٹریول ٹریڈ" (`:962`).
Existing pins that must pass unchanged: `quotation_to_invoice_test.dart:215`; `quotation_adapter_test.dart:386`,
`:398`, `:484`; `quotation_phase2_test.dart:174`, `:244`; rigs `tool/rules/quotationadapter.test.mjs:271`,
`:288`.

Three B2B checks need step-1 code, so they cannot be written green on the unchanged code and are Q's
step-1 tests instead. Today a USD price-list pick has no debug-mode result to pin: the pick stores
`currency: m.currency` (`admin_quotation_builder.dart:3410`, `:3645`) and the popup then builds
`_dropdownField(value: draft.currency, items: const ['SAR', 'PKR'])` (`:3554-3557`, `:3808-3811`), a
`DropdownButtonFormField(initialValue: …)` (`:6062-6063`) whose constructor asserts that the value is
one of its items (Flutter `material/dropdown.dart:1843-1851`); the field sits outside the "More" block
(`:3488-3531`), so the pick trips the assert under `flutter test`. `liveQuotationPricing` has no
`currencyRoe` today (`document_wiring.dart:121-129`) and the invoice notes have no rate suffix
(`quotation_to_invoice.dart:248-257`).
- In `test/quotation_rates_builder_test.dart`, with its fake (implements `QuotationAdapter` and
  `RateTableSource`, `mastersIsMock` false, masters loaded, with USD transport and service rows whose B2C
  and B2B rates differ): B2B transport and service picks in USD give currency USD and rate =
  `rateB2BAdult`; the same picks on a B2C quotation take `rateB2CAdult`. (The four existing fakes return
  `mastersIsMock` true, `phase1_goldens_test.dart:89`, `phase1_wizard_test.dart:162`,
  `quotation_console_phase1_test.dart:220`, `quotation_phase2_test.dart:112`; with them, or any adapter
  that is not a `RateTableSource`, the same pick gives currency `''` and rate 0, 2.2.)
- In `test/quotation_currency_test.dart`: a B2B quotation with a USD line at 280 prices exactly like the
  same B2C quotation (every figure); the B2B invoice prefill with a USD line: `partyType` b2b, name =
  agency, notes = the ROE sentence, the rate suffix, then "Traveller: … - Agent code: …."

### 6.5 Node rigs (no emulator)

`tool/rules/fxrates.fixtures.json` (owned by stream R, merged in R1 before D starts, 10.1): conversion
cases `{native, cell, pick, usual, market, roe, table, stamps}` › `{code, source, cost, base, unknown}`;
`suggestedRoe` and staleness edges of 6.1; the switch (`firstRatesAt` absent › legacy). A stamped case
is the same row read again after an earlier pull: the desk reads the quote as `rate` = native,
`currency` = cell, `currencyPick` = pick, `currencyUsed` = usual, plus the stamps, with
`FxRates.split(market:, roe:)` when `table` is "fxRates", else `FxRates(market)`; the pull reads the
supplier's usual currency as usual and `before` as the stamps with `rate` = native, `currency` = cell,
`currencyPick` = pick and `currencyUsed` = usual (the cell when usual is empty). Under 3.1 and the keep
rule of 3.4 item 2 both readers then give the case's `cost` and `base`.
No case holds a mixed pair (3.1 branch 2), which the desk and the pull treat differently; each is tested
on its own side (6.1, below). Cases this design adds: a PKR stamp from the usual currency, then picked
SAR (cell blank, usual PKR, pick SAR, stamps `ratePkr` 1,500, `priceBasePkr` 1,500, `fxTable`
"fxRates"; after the switch) › SAR, desk, 112,380, 114,750; a SAR stamp from the usual currency, then
picked AED (usual SAR, pick AED, stamps 112,380 / 114,750, `fxMarket` 74.92, `fxTable` "fxRates") ›
AED, desk, 114,750, 117,000; a GBP quote converted with the old table (cell GBP, stamps `ratePkr`
35,000, `fxTable` "legacy"), after the switch › GBP, sheet, 35,000 for both.

`tool/rules/fxrates.test.mjs` (fake `db` like `tool/rules/vendorpull.test.mjs`):
- Fixture parity: `effectiveCurrency` and the JS conversion, keep rule included, agree with every case
  (read as above).
- Before the switch (no `settings/fxRates`): SAR 5000 › 370,000 at 74; no `fxMarket`, `priceBasePkr` or
  `fxRoe`; `fxTable` "legacy".
- An unchanged row keeps its stamps (a re-pull through the legacy reader, `before` stored): SAR 1,500
  stamped at 74 (`fxTable` "legacy", no `priceBasePkr`) re-pulled unchanged after the first rates keeps
  `ratePkr` 111,000, gets no `priceBasePkr`, `fxMarket` or `fxRoe`, and `customerRatePkr` 122,100 at 10%,
  also after a later change to 75.40 / 77.00; the same row at rate 1,600 is converted afresh (119,872 /
  122,400); a row stamped after the switch (112,380 / 114,750) re-pulled unchanged after that change
  keeps both; a PKR stamp from the usual currency, re-pulled after the desk picked SAR, is converted as
  SAR; a GBP row converted with the old table keeps its figure after the switch; a mixed pair (`ratePkr`
  111,000 beside `fxTable` "fxRates", `fxMarket` 74.92) is converted afresh; a kept row that is an
  auto-send candidate is sent at the kept figures.
- After the switch: SAR 1500 › `ratePkr` 112,380, `priceBasePkr` 114,750, `fxMarket` 74.92, `fxRoe` 76.5,
  `fxTable` "fxRates"; `customerRatePkr` 126,225 at 10%; a GBP row › `ratePkr` 0 even with GBP in the old
  table and `DEFAULT_RATES`.
- Blank cell: no usual currency › `currency` "", `currencyUsed` "", `ratePkr` 0; usual SAR ›
  `currencyUsed` SAR, `currencySource` supplier, stamped; previous `currencyPick` AED › AED, desk; cell
  "sar" › SAR, sheet (the cell wins over the pick). A quote stored before the release as `currency`
  "PKR", rate 1,500, no `currencySource`, re-pulled (legacy reader) with a blank cell and usual currency
  SAR › keeps PKR and `ratePkr` 1,500, and the write carries no `currency`, `currencyUsed` or
  `currencySource` key; the same on a second pass.
- Auto-send: cushion only (0% rule) › held, note contains "no margin"; 10% › sent, costing `costPkr`
  112,380, `marginPkr` 13,845, `cushionPkr` 2,370; unknown cost (supplier A, blank cell, no usual
  currency) › skipped, nothing written on the request, and supplier B's priced quote in the same pass is
  sent.
- `quotationNotifyMessage` with a blank currency › "Rate: 1500 (currency not given, pick it on the
  desk)".
- `readRateTable` with a snapshot that has no `exists` (the read-meter fake, `readmeter.test.mjs:133-136`)
  › not live; with a rejecting `get` › throws.
Existing rigs keep their baseline results (`boards/baseline/rigs.txt`, `rigs-emulator.txt`): every rig
that imports or reads `vendor-pull.js` (13: `costingprivacy`, `driveattach`, `e2e`, `gateway`,
`gatewaycontract`, `journey`, `notifyevents`, `quoterates`, `readmeter`, `rules`, `staffnotify`,
`vendorpull`, `vendortemplate`; `e2e.test.mjs:21` and `journey.test.mjs:40` call `pullQuotes`,
`staffnotify.test.mjs:171`, `:190` and `costingprivacy.test.mjs:33` read its source), and `margin` 17/0,
`watemplates` 40/0. Baseline examples: `vendorpull` 70/0, `gateway` 173/0, `readmeter` 20/0,
`notifyevents` 33/0, `gatewaycontract` 15/1 (pre-existing).

### 6.6 Emulator rig, both rule files

`tool/rules/fxwrites.test.mjs`, started from `rig-poc/fxwrites-poc.mjs` with the changes the rules map
lists (`map-rules-writes.md` 7.3): `projectFor` from `./fresh.mjs`; rules from `RULES_FILE`, default the
repository file; host from `FIRESTORE_EMULATOR_HOST`; the owner address read at run time from
`kSuperAdminEmails`, checked against the rules text's `isSuperAdmin()`, never printed (log lines say
"owner"); `process.exit(1)` on any failure. Cases, each run as the exact step-1 call:
- W1+W2: the owner's first save and a change, as one transaction with the shapes of 1.1 (arrayUnion
  append); refused for a `super`-department record, Accounts, Sales, the Hotels desk, a System Admin.
- Reads of both documents by nine staff kinds; refused for anonymous, a customer, a disabled account, an
  unverified token.
- W4: Sales creates `notifications/fxReview_20261214_SAR-USD` with the 4.6 map; the owner reads it and
  marks it read; a Hotels login merges the identical map (allowed) and `readBy` keeps the owner; a
  different body under the same id is refused; Sales cannot read it.
- W3: `activity` create by staff.
- W5: Hotels (`procurement.vendors`) sets `usualCurrency` (merge and `update`); Transport
  (`procurement.manage` only) refused; Sales refused.
- W6: `currencyPick*` by `procurement.manage`; refused for view-only and Sales.
- W8: private costing with the new keys and `sellingPkr` by the Hotels desk.
- `settings/currencyRates`: staff read; non-owner write refused.
- Quotations: client create and update refused.
- Per-file expectations chosen from the rules text itself (never weakened): an empty-permission-map Hotels
  account setting `usualCurrency` is allowed when the text contains `function deptDefaultPerm(` (repo),
  refused otherwise (`266e489`); reading `quotations/{n}` by `quotations.view` is allowed when it contains
  `match /quotations/{number}`, refused otherwise.
Run twice: `npx firebase-tools@15.38.1 emulators:exec --only firestore --project mavensfly-rules-test
"node tool/rules/fxwrites.test.mjs"`, then the same with `RULES_FILE` = the `266e489` file written to a
scratch path and deleted after the run (it holds the owner addresses). `boards/baseline.sh` belongs to
the boards build and stays untouched (editing it would add an "fxwrites: absent" line to every boards
re-run, `:27`, and it runs each emulator rig once, with the repository file only, `:28`). Stream I
copies it to `mc-build/baseline.sh`, adds `fxwrites` to the copy's `EMU` list (`boards/baseline.sh:17`;
otherwise its plain-Node loop would run the rig without an emulator) and a second emulator pass of
`fxwrites` with `RULES_FILE` set to a scratch copy of the `266e489` file, deleted after the run. CI
runs every `tool/rules/*.test.mjs` under the emulator with the repository file (`deploy.yml:313-321`).

### 6.7 Existing tests whose assertions change (each an approved change)

- `test/fx_quote_cost_test.dart:51-54` "a blank currency is rupees" › blank is `CostUnknown(noCurrency)`
  (decision 8).
- `test/fx_quote_cost_test.dart:114-117` `rateFor('')` is 1 › null; PKR stays 1 (decision 8).
- `test/fx_quote_cost_test.dart:88` message contains "Margins" › contains "Currencies and rates" (3.1).
- `test/quote_comparison_test.dart:397-403` "a blank currency counts as PKR, matching the sheet default" ›
  a blank quote is flagged with the `noCurrency` message and is not cheapest (decision 8). The desk map
  missed this one.
Test names change to state the new rule; the count of tests stays.

### 6.8 Baseline and release checks

Recorded by `boards/baseline.sh` at `2f8aa30c` (`boards/baseline/`), and again at the branch point after
the boards merge, before any step-1 change, with the step-1 copy `mc-build/baseline.sh` (6.6), which
every later step-1 run also uses; `boards/baseline.sh` itself is never edited:

| Check | Expected after step 1 |
|---|---|
| `flutter test --exclude-tags golden`, UTC and `TZ=Asia/Karachi` | baseline 1,714 pass, 0 fail (`release10/RELEASE-10-draft.md:100`; logs `boards/baseline/r10c-*.log`), plus the boards' tests at the branch point, plus every new step-1 test; 0 fail |
| `flutter analyze` | the same 39 issues, line for line in the normalised list (`boards/baseline/analyze.norm`) |
| `check_density` | the same 68 findings (`boards/baseline/density.norm`; 7 in `admin_settings.dart`, 1 in `admin_hotel_desk.dart`, 1 in the builder) |
| every `tool/build/check_*.mjs` | the exit codes of `boards/baseline/guards.sum` (`check_bundle_size` 1 and `check_density` 1 as at baseline, all others 0); `check_glyphs` covers every new string |
| plain-Node rigs | `boards/baseline/rigs.txt` results, plus `fxrates` green |
| emulator rigs | `boards/baseline/rigs-emulator.txt` results (rules 170/2 pre-existing), plus `fxwrites` green under both files (the two passes of `mc-build/baseline.sh`) |
| `flutter build web --release` + bundle check | builds; the rates screen is in the deferred admin library like the rest of `lib/features/admin/` (`boards/DESIGN.md` 4 intro) |
| frozen files | the hashes of `boards/baseline/frozen.sha256` for every file 0.3 freezes |
| glyph check of the doc's strings | no U+2192 in any new string |

---

## 7. Build streams

Built like the boards (`boards/DESIGN.md` 7.1): a fresh clone (never a worktree of `/home/user/mf-acct`),
an integration branch `mc/step1` from GitHub `main` (rebased onto `main` after the boards land), stream
branches from it, `npm ci` in `tool/rules` and `server` of the clone, the baseline of 6.8 recorded first.
Never: edit `/home/user/mf-acct`, push to `main` (only the release, 8), deploy anything, run `firebase
login`, open `server/app.js` or `server/index.js`, print an owner address, fix an existing analyzer
finding.

| Stream | Starts | Owns | Done when |
|---|---|---|---|
| R: rates core and screen | first | `rate_table.dart`, `rate_table_repo.dart` (merged as R1 within the first day, so Q and D build on the real API), then `currency_rates_screen.dart`, `admin_settings.dart`, `fxrates.fixtures.json`, `fxwrites.test.mjs`, `rate_table_test.dart`, `currency_rates_screen_test.dart` | its tests pass; `fxwrites` green under both files; analyzer and density lists equal the baseline; guards as `guards.sum` |
| Q: quotations | after R1 | `quotation_b2b_pins_test.dart` FIRST (green on unchanged code), then every quotation file of 5.2 and the Q tests | its tests pass; every existing quotation test and the B2B pins of 6.4 keep their results; the saved-shape fixture reproduces stored totals |
| D: desk and server | after R1 | `fx.dart`, `hotel_procurement.dart`, `vendor.dart`, `margin.dart`, `quote_comparison.dart`, `admin_hotel_desk.dart`, `internal_costing_pdf.dart`, `vendor-pull.js`, `wa-templates.js`, `fx-rates.js`, `fxrates.test.mjs`, `desk_currency_test.dart`, the four assertion changes of 6.7 | its tests and rigs pass; all 13 rigs that import or read `vendor-pull.js` (6.5) plus `margin` and `watemplates` keep their `boards/baseline/rigs.txt` and `rigs-emulator.txt` results |
| I: integration | after Q and D | merges only | all of 6.8; the run of 8.2 and its pictures |

No two streams edit the same file. Q and D use R's API exactly as 1.2 and 4.7 write it; a missing
function is asked for, not added. Every visible string comes verbatim from this document. Review as the
boards (`boards/DESIGN.md` 7.5): two reviewers per stream (behaviour and strings; defect hunting: a
hidden rate, a write outside 1.6, a B2B result changed, a figure changed on a riyal-only quotation, an
overflowing PDF page, a dark-mode colour, an address in a log), every finding reproduced before repair,
repairs reviewed again, then all of 6.8.

Order: the lead's answer to 10 item 9 (the hotel-master guard) is written into this document › R1 › (R,
Q, D in parallel) › I › review and repair › 8. Without a written yes, stream Q does not build the guard.

---

## 8. Release

### 8.1 Before

- The boards are live. `mc/step1` is rebased onto that `main`; 6.8 passes there.
- Someone with Firebase console access reads the LIVE rules for `settings/{id}`, `vendors`,
  `hotelQuotes`, `hotelRequests` and its `private` documents, `notifications`, `activity` and, for
  Reopen, `quotations` (the repo note says live had a quotations block in November, `firestore.rules:706-710`;
  `266e489` has none). A difference that refuses a step-1 write stops the release (the rig names the write).
  A refused reopen read does not stop it (Reopen is refused today too where that holds); the owner then
  uses the new-quotation route for below-agency quotations (2.6, 8.7), and 8.5 records which case holds.

### 8.2 Test copy and pictures

An emulator-backed build of the candidate (the boards' method, `boards/DESIGN.md` 6.6: `flutter build web
--release --dart-define=FIRESTORE_EMULATOR=… --dart-define=AUTH_EMULATOR=…`, Firestore and Auth
emulators, invented users with verified addresses, seeded old quotations and supplier quotes), never the
live database. Driven in Chromium:
1. Owner: Settings shows the card "No rates yet"; Open; type the first rates; the table and history show
   them; a weekly review; a change with the 5% check.
2. Sales: a new quotation starts at the agency ROE; a USD line; a below-agency ROE blocked (Save and the
   documents); the owner approves it on reopen, rehearsed on a B2B quotation (the agency and code typed
   again, 2.6) and, as the fallback, on a new quotation made by the owner; Duplicate of an old quotation
   starts at today's rates; the old USD-line quotation shows its warning and saves an edit with its
   stored NET; PDFs downloaded (premium and simple, English and Urdu).
3. Desk: a blank-currency quote, picked and remembered; the arithmetic line; approval as an owner login
   (the bill needs Accounts rights, as today); the costing document holds the new keys. A quote approved
   and one auto-sent before the first rates, a desk-picked quote from a Gateway supplier approved before
   them, and two selected quotes seeded as a legacy re-read and "Sync all" leave them (status pending
   again; new stamps, or `ratePkr` 0) show, print (quotation PDF) and pass to WhatsApp the request's
   selling price after them and after a later rate change (a screen and print check: the database diff
   of step 5 cannot see it; no sheet is read on the test copy, so those two states are seeded).
4. A stale table raises one bell item for the owner, in-app only (no outbox document).
5. Every seeded record not touched by a step is unchanged (diff of the emulator before and after).
Pictures for the owner, at 1440 and 390, light and dark: the Settings card, the rates page (no rates,
first rates, live, review due, read-only), the change dialog and its check, the builder's price step
(riyal only, multi-currency, below agency for staff and for the owner, old USD line), the line popup's
currency box, the desk tile (currency not given, usual currency, cushion), the margins dialog, the vendor
dialog, and the PDFs. The Urdu lines are shown to an Urdu reader. Sent to the owner before the push
(PROPOSAL 10.7 "You see each step, in pictures and on the test copy, before anything goes live").

### 8.3 Staging

The exact candidate tree is pushed to the staging branch, as release 10 did
(`release10/RELEASE-10-draft.md:59-62`): the hosting platform builds it with every check and the
container reports healthy. Staging is treated as connected to the live database: it is opened read only
or not at all; nothing is saved there.

### 8.4 Live

- The undo commit is prepared locally before the push (8.6).
- One fast-forward push to `main`; the console and the API rebuild from it. Never a force push. The
  GitHub job keeps stopping at the analyzer, so its hosting and rules steps stay skipped
  (`boards/DESIGN.md` 7.8).
- Staff are told to reload open console tabs. Until a tab is reloaded it runs the old code, which prices
  every dollar and dirham line as riyals: a quotation saved with dollar or dirham lines after the release
  must not be printed, invoiced or re-saved from such a tab (8.6).

### 8.5 Read-only live checks

Both containers on the new image and healthy; `healthz` ok; "Currencies and rates" and "Website display
rates" in the live `main.dart.js`; an owner login opens Settings and sees "No rates yet" (nothing typed by
the release operator); the builder opens a new quotation at 77 with "No agency ROE yet…"; the masters are
not labelled sample (the native engine is live, 2.2); the desk opens and its margins dialog shows the old
table read only; the API log shows the pull running with `pull:fx-rates` reads; an owner login opens one
existing quotation in the builder and closes it without saving (whether the live rules allow the reopen
read decides which route 8.7 item 4 gives the owner). No test save, no test quotation, no test approval.

### 8.6 Undo

`git revert` of the step-1 commits only (the boards stay). After an undo: the documents `settings/fxRates`
and `settings/fxRatesLog`, `usualCurrency`, the quote stamps and the bell items stay and are ignored by
the old code; the server returns to the old table over 74/278/76 and to blank = PKR; the margins dialog's
currency section returns. One risk to state to the owner: the old code prices a quotation saved with
dollar or dirham ROEs as if every dollar and dirham were a riyal. Reopened, printed or invoiced there,
its NET is recomputed that way with no warning (invoice: `quotation_to_invoice.dart:174-185`,
`:200-211`, landing on that recomputed NET, `:213-240`; PDF re-render: `quotation_adapter.dart:1266-1300`):
the 6.1 example stored at 588,800 would print and invoice at (3,600 + 1,960.78 + 500 + 300) × 76.50 =
486,600, 102,200 less. A re-save there would also keep the stored `currencyRoe` (merge, 2.12) beside a
NET counted as riyals. So before any undo the operator lists those quotations read only (Firebase
console: `quotations` whose `quotation.pricing.currencyRoe` is set) and staff do not print, invoice or
re-save them until step 1 is back. The stored totals and the list do not change.

### 8.7 Day one, for the owner

1. Before typing rates: the desk opens each Saudi and UAE supplier and sets "Usual currency" (SAR or AED);
   Pakistani transporters PKR. Until then a quote with an empty currency cell waits for the desk to pick.
2. The owner opens Settings › Currencies and rates and types the first rates: the bank's selling rate for
   SAR, USD and AED, the cushions (1.50 / 5.50 / 1.50 prefilled), the agency ROE (or "Use suggested"), and
   a reason. From that minute: new quotations start at the agency ROE, the desk and the server use these
   rates, and 74/278/76 and the old table are no longer used.
3. Every Monday: open the screen, update the market rate from the bank's sheet, and save each currency
   (with no change if none is needed) so it stays green. The same day if the bank's rate moves more than
   Rs 0.50. A currency not reviewed for 7 days turns amber and the bell reminds you.
4. Quoting below the agency ROE: staff save at the agency ROE and ask; you open the quotation, lower the
   ROE, tick "I approve this ROE below the agency ROE" and save. For an agent (B2B) quotation, type the
   agency and the agent code again first: they are not kept with the saved quotation, as today; staff
   send them with the request. If the quotation will not open for you (8.5), make it yourself as a new
   quotation at the lower ROE and tick the box there.
5. What changes on release day, before you type any rate: quotation lines must have a currency picked;
   dollar and dirham lines can be added with a rate typed by staff; price-list rows keep their currency;
   the PDF shows the rate as it is (77.00); old quotations with a dollar line show a warning; supplier
   quotes with an empty currency cell wait for the desk (1.4). Supplier quotes already converted keep
   their prices after your first rates and after every later change, as long as the supplier does not
   change the quote; a quote you approved always shows, prints and sends the price it was approved at.

---

## 9. Steps 2-4: fields they will add (so step 1's shapes do not change)

Every later record copies a rate VALUE and cites where it came from: `settings/fxRates.version` plus the
number's own stamp (`marketSet[c].at` or `agencySet[c].at`). "The rate in force at time t" is the last
`fxRatesLog` entry with `at <= t` for that code, so month-end and audits never need the table reshaped.

| Record | Step | Fields added later | Taken from |
|---|---|---|---|
| Booking line (`components[i]`, beside `costPkr`/`sellPkr`, `booking_crm.dart:359-365`) | 2 | `money: {currency, sellFx, costFx, bookingRoe, bookingRoeFrom: "quotation"\|"agency", costRate, costRateKind: "estimate"\|"bill", lockedAt}`; rupee fields stay the numbers every report reads | the quotation's `pricing.roe` / `currencyRoe[c]` and `agencyRoe` snapshot; else `agency[c]` + `agencySet[c].at`; costs `market[c]` |
| Invoice line (`InvoiceItem`, `unitPkr`, `cms_models.dart:662-668`) | 2 | `currency`, `amountFx`, `rate`, `rateSource: {quotationNo}` ; invoice `rateNote` | the quotation payload (2.12), as numbers |
| Foreign invoice (decision 11) | 2-3 | `invoiceCurrency`, `bookRate` (market rate of the day), `bookRateAt` | `market[c]`, `marketSet[c].at` |
| Supplier bill (`FinTxn.currency`, `fxRate`, `amountFx`, `finance_models.dart:288-319`) | 3 | `amountFx` becomes decimal; `autoPost` gains currency, rate and foreign amount | the desk's private costing keys written from step 1: `currency`, `amountFx`, `fxTable`, and `fxMarket` where `fxTable` is "fxRates" (a bill converted with the old desk table has no market rate; its rate is its rupees over `amountFx`) (3.6) |
| Supplier quote | 3 | `rateFx` with decimals beside the int `rate` | the sheet cell (today rounded, `vendor-pull.js:424-429`) |
| Receipt / payment | 3 | `amountFx`, `bankRate`, `bookRate`, `exchangeDiffPkr`, `bankChargesPkr` | the invoice's or bill's `bookRate` |
| Exchange gain or loss | 3 | a new chart account | -- |
| Month end | 4 | a revaluation record per open foreign bill/invoice: `{rate, rateAt, version}` | `market[c]` on the last day (from the log) |
| Deputy / accounts manager | rules step | `deputy`, `marketKeeper` on `settings/fxRates` | owner |

Step 1 already writes, for those steps: the per-currency ROE and the agency snapshot on every new
quotation (2.12); the market and agency rates with the cushion on the desk's private costing (3.6); the
rates the server used on every stamped quote (`fxTable`, `fxAt`, and after the switch `fxMarket`,
`fxRoe`, 3.4).

---

## 10. Open questions and promises that need more than today's rules

| # | Item | Needs | Step 1 until then |
|---|---|---|---|
| 1 | Decision 1: a deputy sets the agency ROE; the accounts manager sets the market rate (PROPOSAL 4) | the rule of 1.6, proved in the emulator, merged onto the live rules, published with the owner's go-ahead (the publishing pipeline is blocked today) | owner logins save everything; the screen says so (4.2); the deputy and Accounts see rates read only where they work |
| 2 | "A saved rate is never edited or deleted" (PROPOSAL 4, 6) | the append-only rule of 1.6 on `fxRatesLog` | the app only appends, in a transaction with a version check, and mirrors every changed number to `activity` (whose update and delete are owner-only, `firestore.rules:1241`); an owner could still change the document outside the app; `version` gaps would show it |
| 3 | "Each number shows since when, and who set it", verifiably | a rule that the stamp's `by` equals the writer | stamps are written by the owner's session; only owner logins can write |
| 4 | Decision 5 enforced on the server | a server check (a new refusal is frozen) or a client write path (quotations are server-written) | enforced in the console (2.6) and recorded in the payload; a direct API call could bypass it |
| 5 | The old desk table "kept, read only" | optionally a rule that freezes `settings/currencyRates` | its only console writer is removed (3.5); owners could still write it outside the app |
| 6 | Live rules are an estimate | a read of the live rules (8.1) | `266e489` and the repo file both pass the rig; differences stop the release |
| 7 | Which quotation engine is live | a read-only check at release (8.5) | dollar and dirham lines are offered only when the native masters answer (2.2) |
| 8 | Reopen and Duplicate read `quotations/{n}` from the client; `266e489` has no quotations block (`map-quotation-money.md` fact 3) | nothing new from step 1 | step 1 adds no read there; the owner's approval flow (2.6) and Duplicate work exactly where Reopen and Duplicate work today; where the read is refused, the owner makes the below-agency quotation as a new one and ticks the box there (2.6, 8.7); 8.5 checks which case holds |
| 9 | Hotel-master guard (2.2) reaches past the lines the proposal cites and changes a B2B pick result for a non-SAR hotel master | the lead's yes or no, written here before R1 (7) | not built unless the answer is yes: hotel picks stay exactly as today for B2B and B2C; with a yes it is one block in `applyPick` (`:2883-2902`) |
| 10 | Desk quotes priced before the switch | the lead may prefer re-pricing pending ones at the live ROE until approval | built: a stamp taken before the switch keeps its cost and its customer price (3.1, branches 2-3; `fx.dart:180-182` keeps the cost today), and every writer that reads a row again (the legacy reader, "Sync all") keeps the stamps of an unchanged row (3.3, 3.4), so they move neither at the switch nor at a later change; the request's selected quote shows, prints and sends the request's stored selling price, the figure every message sends (3.6); only quotes converted or stamped after the switch carry the cushion; currency buttons and "Change" act on pending quotes that are not the selected one (3.6). A row the supplier changes is priced afresh at the rates in force |
| 11 | Other currencies in the old desk table (for example GBP) | decision 6 says add one only when needed | after the switch a GBP quote converted afresh is unknown and cannot be approved (one the server converted before keeps its figure while its row is unchanged, 3.1, 3.4); the first-rates card says so (4.2) |
| 12 | A menu entry "Currencies and rates" with a "New" tag (picture) | edits to boards-owned shell files | reached from Settings (4.1) |
| 13 | Decision 13 (riyals or dollars held) | the owner's answer | nothing built |
| 14 | Old quotation with a dollar line and no rate | settled by PROPOSAL 5.1: "It is re-priced only if someone edits it and types the rate for that currency" | built as "allow" (L9): Save keeps the riyal counting and the stored NET, the warning stays; a new line in that currency needs its ROE, which is never filled automatically (2.4, 2.7) |
| 15 | Decision 5 on a B2B quotation: reopen brings back empty agent fields (today's behaviour, quotation map B7) | carrying `agent {name, code}` in the payload changes a B2B result, so only on the owner's word | the agency and code are typed again before the owner's OK (2.6, 8.7) |

Found in passing (not step 1, not changed): Duplicate copies the old quotation's Valid Until with the
header (`admin_quotation_list.dart:428-432`, `QuotationHeader.copyWith` keeps `validUntil`,
`admin_quotation_models.dart:283`), so a copy of an old quotation carries a past date; the existing
auto-send hold note shows an arrow glyph in its text (`vendor-pull.js:1347`, untouched); the desk
bill is refused for desk logins without Accounts rights after the quotes were already approved
(`map-rules-writes.md` 8 trap 3); the legacy reader writes every row it re-reads with `status:
"pending"` (`vendor-pull.js:479`, `:1021`) and "Sync all" does the same (`hotel_procurement.dart:346`,
`:469`), so an approved legacy-mode quote shows as pending again (gateway rows are never re-read,
`:881-882`; `map-desk-rates.md` 8). Step 1 leaves the status as it is; the quote's price is protected by
the keep rule (3.3, 3.4) and the selected-quote rule (3.6).

---

### 10.1 Lead decisions (8 Dec, before R1). These are written answers to the items above.

- Item 9, the hotel-master guard: NO. It would change a B2B pick result, and the owner said "agents (B2B)
  inside quotations keep it". Hotel picks stay exactly as today for B2B and B2C. Stream Q does not build it.
- Item 10, desk quotes priced before the switch: as built in 3.1 and 3.6. A stamp taken before the switch
  keeps its cost and its customer price; only quotes converted or stamped after the switch carry the cushion.
- Item 14, an old quotation with a dollar line and no rate: "allow" (L9), as written in 2.4 and 2.7.
- Item 15, decision 5 on a B2B quotation: the agency and code are typed again before the owner's OK, as
  today. The payload does not carry the agent; no B2B result changes.
- Items 1-8, 11-13: as the table says, under today's rules. Nothing in this step asks for a rule change;
  the drafted rules of 1.6 wait for the owner's go-ahead on publishing (blocked pipeline, task 26).
- Streams are built in worktrees of the build clone /home/user/mf-boards (never of /home/user/mf-acct),
  from the integration branch mc/step1 at 2f8aa30c. R1 = rate_table.dart, rate_table_repo.dart, their
  tests, fxrates.fixtures.json and fxwrites.test.mjs; it merges into mc/step1 before R2 (the screen and
  the Settings section), Q and D start.

### 10.2 Lead decisions after R1 (9 Dec). These override earlier text where they differ.

- R1-AUDIT-2, a save that changes only the cushion: it is a change, not a review. The history entry has
  kind 'change', carries the new cushion and `cushionFrom` (the cushion before), and the save writes one
  activity line, field `settings/fxRates.cushion.<CODE>`, text `<CODE> cushion <old> › <new>` with both
  figures as Rs amounts to 2 decimals (`SAR cushion 1.50 › 2.00`). Stream R2's snack for a save in which only
  cushions changed reads: `<CODE> cushion saved. The suggested agency ROE uses it from now; the agency ROE
  itself has not changed.` (one sentence per currency saved, in the order SAR, USD, AED).
- R1-WORDING-3, the examples in refusals 4-6: each currency uses its own sample figures from 4.2 and 6.1:
  SAR 74.92 / 76.50 / 1.50, USD 280.95 / 286.50 / 5.50, AED 76.50 / 78.00 / 1.50 (market / agency ROE /
  cushion). The sentences are otherwise word for word as 1.2 gives them for SAR.
- R1-READ-5, reading a hand-edited table: R1 adds a `tableRead` section to `fxrates.fixtures.json` now, and
  both readers follow it: a rate stored as text makes that currency absent; a pair with either number at 0
  or below makes that currency absent; a rate with more than 4 decimals is read rounded to 4. Dart
  `RateTable.fromMap` and the server's `readRateTable` (stream D, 3.4) must give the same rows for every
  `tableRead` case; D's rig asserts it. An absent currency behaves exactly as "no rate yet" (no hidden rate).

## 11. Short names

- `admin_quotation_models.dart`, `admin_quotation_builder.dart`, `admin_quotation_list.dart`,
  `quotation_adapter.dart`, `quotation_draft_store.dart`, `quotation_new_flow.dart`,
  `quotation_step_validity.dart`, `quotation_to_invoice.dart` = `lib/features/admin/quotation/<name>`
- `document_wiring.dart`, `document_models.dart`, `document_strings.dart`, `document_pdf_theme.dart`,
  `quotation_pdf_premium.dart`, `quotation_pdf_simple.dart` = `lib/features/admin/quotation/document/<name>`
- `fx.dart`, `hotel_procurement.dart`, `vendor.dart`, `margin.dart`, `notify_events.dart`,
  `finance_models.dart`, `booking_crm.dart`, `cms_models.dart` = `lib/data/models/<name>`
- `notifications.dart` = `lib/data/notifications.dart`; `quote_comparison.dart` =
  `lib/features/procurement/quote_comparison.dart`
- `admin_hotel_desk.dart`, `admin_settings.dart`, `admin_providers.dart`, `admin_dashboard.dart`,
  `admin_finance.dart`, `procurement_settings.dart`, `vendor_pipeline_dialogs.dart` =
  `lib/features/admin/<name>`; `department_portal.dart` = `lib/features/admin/portal/department_portal.dart`
- `console_hero.dart`, `console_components.dart`, `admin_ui.dart` = `lib/features/admin/widgets/<name>`
- `internal_costing_pdf.dart`, `invoice_pdf.dart`, `print_language.dart`, `exporter.dart` =
  `lib/core/utils/export/<name>`; `app_currency.dart` = `lib/core/currency/app_currency.dart`
- `vendor-pull.js`, `wa-templates.js`, `margin.js`, `service-registry.js`, `quotation-native.js`,
  `quotation-channel.js`, `notify-events.js` = `functions/<name>`
- `firestore.rules` = repo file at `2f8aa30c`; `266e489:N` = `git -C /home/user/mf-acct show
  266e489:firestore.rules`
- Tests `test/<name>`; rigs `tool/rules/<name>`
- `boards/…`, `multicurrency/…`, `release10/…`, `mc-build/…` = folders under
  `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/master/`

---

## Review log

Independent skeptics (lenses money, rules, B2B) raised 31 issues. Each was checked against the code at
`2f8aa30c`, the sums were redone and the rules read. **31 fixed, 0 rejected**; where part of a claim or
of a proposed fix was wrong, the entry says so and what was done instead.

| Id | Result | Why (evidence) and what changed |
|---|---|---|
| MO-1 | fixed | Right. The tile prices every quote of the request, approved ones included (`admin_hotel_desk.dart:4637-4646`; `quote_comparison.dart:109-124`, `:222`) and its big price, PDF and WhatsApp use that figure (`:5793-5796`, `:5844`, `:5950-5951`); gateway rows are never re-read (`vendor-pull.js:881-882`, `:1110-1114`). Sum redone: 1,500 x 74 = 111,000, selling 122,100; ignoring the stamp gives applyMargin(114,750) = 126,225, +4,125. 3.1: a stamp above 0 always wins for cost (today's rule, `fx.dart:180-186`, `:200-204`) and a pre-switch stamp is also the price base; 6.1 expectation changed to "kept: 111,000 / 122,100"; 6.2 widget test and 8.2 screen check added; buttons and "Change" on pending quotes only (3.6); 10 item 10 rewritten. Optional hardening (use the request's `sellingPkr`) not taken: `HotelRequest` has no such field (`hotel_procurement.dart:192`, `:255`, `:302` carry `budgetPkr` only) and the stamp rule already keeps every pre-switch price; the legacy reader's re-stamping on any table change is recorded as pre-existing (10, found in passing). |
| MO-2 | fixed | Right: the legacy reader re-reads every row at least every 6 hours (`vendor-pull.js:880-905`, `:894`) and merges each (`:1021`); "Sync all" rewrites every answered row (`admin_hotel_desk.dart:687-695`, `:471-490`; `hotel_procurement.dart:449-478` always writes `currency`). Sum redone: PKR 1,500 (selling 1,650) would become SAR 1,500 x 74 = 111,000 (selling 122,100). 3.3: a pre-release quote (no `currencySource`) keeps its currency on a blank cell in both writers (the desk sync reads the stored quote first, a read both rule files allow, `firestore.rules:464` / `266e489:379`); 1.6 lists the read; 6.5 rig case added. |
| MO-3 | fixed | Right: 2.4 filled the ROE for "a currency added while the quotation has no ROE for it", which re-priced the old line. Sum redone: USD 150 at 77 = 11,550 becomes 42,975 (+31,425), plus the new 14,325 = +45,750. 2.4 and 2.7: a code an old line uses is never filled automatically; only typing or "Use today's rates" sets it; 6.2 case added. |
| MO-4 | fixed | Right: `ref.set(doc, { merge: true })` (`quotation-native.js:364`) merges nested maps, and the server already nulls its own totals for that reason (`:355-358`). Fixed on the read side: `fromJson` keeps `currencyRoe`/`agencyRoe` only for codes the lines use and drops a non-matching `belowAgencyOk` (2.12). Sending `{}`/null was not chosen as the main fix: under a merge, a non-empty map (`{AED: 78}`) would still leave a stale `USD` key, so only read-side filtering covers every case. "Verbatim" corrected in 2.2 and 2.12; 6.1 and 6.3 cases (merging fake, fixture 6). |
| MO-5 | fixed | Right: the old code recomputes the NET with every non-PKR line x the riyal ROE (`quotation_to_invoice.dart:174-185`, `:200-211`, `:213-240`; PDF `quotation_adapter.dart:1266-1300`). Sum redone: 4,400 x 76.50 + 150,000 = 486,600 against 588,800 stored. 8.6 now forbids printing, invoicing and re-saving those quotations under the old code and has the operator list them read only first; 8.4 says the same for tabs not yet reloaded. |
| MO-6 | fixed | Right for the PDF: the premium right column and the simple rate row print `pdfMoney(p.roe)` (`quotation_pdf_premium.dart:507-512`, `quotation_pdf_simple.dart:307-308`, `document_pdf_theme.dart:159-167`); both now use `pdfRate` (identical below 1,000 with at most 2 decimals). Wrong in one detail: the invoice note uses `_num` (`quotation_to_invoice.dart:107-108`), which prints 77 as "77", not "77.00", so `formatRate` there would have changed every note. The note uses the new `formatRateShort`, equal to `_num` for at most 2 decimals (`test/quotation_to_invoice_test.dart:195` keeps its result) and as typed for 3-4 (2.13). |
| MO-7 | fixed | Right, and partly today's behaviour: the two existing lines already round separately (`quotation_pdf_premium.dart:479-480`; `moneyPkr`, `document_strings.dart:894-895`); the invoice puts its remainder in its largest line (`quotation_to_invoice.dart:213-240`). Sum redone: 421.5 › 422, 115.5 › 116, gross 537. The rule and its bound (at most 2 rupees over four lines) are stated in 2.8 and pinned in 6.3. |
| MO-8 | fixed | Right: a restored draft kept its old snapshot and a builder that read a not-live table had none. Sum redone: 3,600 x (78.00 - 76.50) = 5,400. 2.4: on a quotation with no number every snapshot comes from today's table after each read, and Save re-reads the table first; 2.5 "never below" kept for numbered quotations only; 6.2 cases. |
| MO-9 | fixed | Right: PROPOSAL 5.1 (`PROPOSAL.md:160`) keeps the saved total and re-prices only when someone types the rate; "wait" forced re-pricing for any edit. Built as "allow", with an exact exemption rule (2.7: ends when a line is added in, or changed into, that code); 2.5 items 2-3, 6.2, 6.3 (fixture 3) and 10 item 14 changed. |
| MO-10 | fixed | Right: `toMap` always writes `ratePkr` (`hotel_procurement.dart:457`) while the new keys are written only when set. Same fix as RSM-1. |
| MO-11 | fixed | Right: the sheet translation passes `cur` per line and one `summary.roe` (`quotation-channel.js:264`, `:272`, `:302`). 2.2 and 2.7: in the sheet engine there is no USD/AED ROE field and no `currencyRoe` is sent; an old USD/AED line stays counted as riyals while unchanged, with its own warning (2.10). |
| RSM-1 | fixed | Right; sums redone: cost 1,300 x 74.92 = 97,396, stale base 114,750 › selling 126,225 instead of 109,395 (+16,830); at 1,700, cost 127,364 > 126,225 › sold at cost. `priceBaseOf` uses `priceBasePkr` only when `ratePkr > 0 && fxTable == 'fxRates' && priceBasePkr > 0` (3.1 branch 2); the "not made worse" sentence of 3.3 corrected; fixture case in 6.1. |
| RSM-2 | fixed | Facts right: every user falls back to `FxRates.empty` (`admin_hotel_desk.dart:4609`, `:4643`, `:6017-6018`), and riverpod 3.3.2 `AsyncValue.value` is null while loading or after an error with no value (`pubspec.lock:358-365`, `:728-735`; package `async_value.dart:540-551`). After MO-1, trusting a pre-switch stamp is the intended rule, so that half no longer applies; the no-cushion half was real and is closed by making the stamp branches of `priceBaseOf` independent of the table (3.1). The proposed approval refusal while the rates load is also added (3.6, 6.2). |
| RSM-3 | fixed | Same defect as MO-4 (`quotation-native.js:325`, `:344`, `:364`; every pricing key written today, `quotation_adapter.dart:325-342`); same fix. |
| RSM-4 | fixed | Right: a request carrying `autoQuoteSkipped` is skipped for good (`vendor-pull.js:1340-1341`, `:1344-1351`), candidates run in vendor order (`:1337`) and are chosen on `available && rate > 0` (`:1080-1087`). 3.4 item 3: an unknown cost is skipped with nothing written; today's no-margin hold unchanged; 6.5 case changed. |
| RSM-5 | fixed | Right (`boards/baseline.sh:17`, `:27`, `:28`). 6.6 and 6.8: `boards/baseline.sh` stays untouched; stream I copies it to `mc-build/baseline.sh` with `fxwrites` in `EMU` and a second pass under the `266e489` file. |
| RSM-6 | fixed | Right: Reopen reads `quotations/{n}` with no fallback (`quotation_adapter.dart:1043-1054`, `:1390-1391`); the repo file allows it (`firestore.rules:711-724`), `266e489` has no block (proof rig F4: allowed / refused). The new-quotation route added to 2.6 and 8.7, a read-only reopen check to 8.5, and a note to 8.1. |
| RSM-7 | fixed | Right: 13 rigs import or read `vendor-pull.js` (`e2e.test.mjs:21`, `journey.test.mjs:40`, `staffnotify.test.mjs:171`, `:190`, `costingprivacy.test.mjs:33`, and nine more). Stream D's done-when and 6.5 list all 13. |
| M1-document-gate | fixed | (a) and (b) right: documents render live state (`admin_quotation_builder.dart:1353-1397`) and a reopened quotation prints without the SAMPLE band (`document_models.dart:387`); sum redone 3,600 x 74 = 266,400, 9,000 under. The voucher point right (`:1528-1548` share `_documentBlocked`). Quotation documents now need readiness items 1-4 through a separate check; vouchers keep today's gate; three sentences in 2.10; 6.2 cases. (c) is closed by MO-9: an unchanged old line is a legitimate saved state, so its document prints exactly what Save stores (the 38,250 vs 140,000 comparison assumed a typed 280 that PROPOSAL 5.1 does not require). |
| M2-b2b-reopen-approval | fixed | Right and pre-existing: `toJson` has no agent key (`quotation_adapter.dart:227-362`), `_applyDraft` sets the fields from the header (`admin_quotation_builder.dart:737-738`), the B2B item needs both (`document_wiring.dart:179-187`). B2B behaviour kept; 2.6, 8.7 item 4 and 10 item 15 say the agency and code are typed again; 6.4 pin of today's reopen result; 8.2 rehearses the approval on a B2B quotation; fixture 4 described as stored (no agent keys). |
| M3-hidden-rate-on-screen | fixed | Right: the NET bands show `p.netTotalPkr` from `liveQuotationPricing` (`admin_quotation_builder.dart:838-846`, `:1899-1913`, `:4680-4698`, `:7744-7755`). Sum redone: 500 x 77 = 38,500 against 140,000. 2.10 designs the waiting state ("—" and "Totals wait for the USD ROE.") and the invalid USD/AED text state; 2.3 and 6.2 updated. |
| m1-no-snapshot-new-quotation | fixed | Right; same fix as MO-8, including the builder opened on a not-live table (the re-read at Save). |
| m2-before-switch-claim | fixed | Right: the quotation changes of 2.2, 2.4, 2.7 and 2.8 do not wait for the switch. 0.1 item 2, 1.4 and a new 8.7 item 5 list what applies from the release (the old-line save wait is gone with MO-9; the hotel guard is no longer a default, m9). |
| m3-pdf-rate-format | fixed | Right (`document_wiring.dart:44`, `:283-286`, `:328-331`). Same PDF fix as MO-6; the section labels use `formatRateShort` for rupee and USD/AED rows alike ("PKR 150000 @ 77" as today, "USD 500 @ 280"); 6.1 and 6.3 expectations changed from "@ 280.00". |
| m4-strings-not-final | fixed | All eleven right (the SAR error text is at `admin_quotation_builder.dart:4546-4547`). Written out in 2.10, 3.6 and 4.2: the quote refusal, the review snack, `<reason>` mapped to three plain causes, the rates footer without "They keep the rate they were made with.", "not available in this console yet", the owner's rail "Tick the approval", "By (name)", `pkDayMonth` and `pkDayTimeShort` in 1.2, the 4-decimal SAR error, the export failure, "entries". One wording differs from the proposal: "price before margin" instead of "customer price", because Rs 114,750 is not the customer's price (Rs 126,225 is). |
| m5-unsupported-and-unnormalised-codes | fixed | Right: picks store `m.currency` as given (`admin_quotation_builder.dart:3410`) and `fromJson` keeps the case (`quotation_adapter.dart:480-482`, `:501-503`). 2.2 normalises codes; an unsupported code that is not an exempt old line gets its warning and the readiness item "Every line in a currency this console offers"; a pick in a code not offered sets currency `''` and rate 0. |
| m6-readiness-rows-claim | fixed | Right (`_readinessCard` counts one row per check, `admin_quotation_builder.dart:6725-6795`; today eight rows, `:853-890`). 2.5: all four new items are added only for a `RateTableSource`. |
| m7-masters-flag-states | fixed | Right: `_usedMock` starts true and a network failure leaves it (`quotation_adapter.dart:905-923`); `_mastersLoading`/`_mastersError` exist (`admin_quotation_builder.dart:339-340`). 2.2 offers USD/AED only when loaded live; separate helpers for loading, failed and the sheet engine (2.10); the sheet-engine old line per MO-11. |
| m8-stale-pricing-keys | fixed | Same defect as MO-4; same fix. |
| m9-b2b-pins-and-scope | fixed | (a) Right: the guard changes a B2B pick result (`admin_quotation_builder.dart:2883-2902`) beyond the lines the proposal cites, which the task's B2B rule does not allow without approval; it is now built only on the lead's written yes before R1 (2.2, 7, 10 item 9). (b)-(d) pins added to 6.4: B2B USD picks take `rateB2BAdult`; exact EN/UR `clientTypeLine(b2b)` and `b2bTag` (`document_strings.dart:608-610`, `:962`); the rail "Add agent + code" (`:6957`). |
| m10-pdf-test-pins | fixed | Right: `document_theme_test.dart:36-50` names 4 pages but only checks non-empty and different lengths. 6.3 counts pages from `pdfPageList` as `urdu_document_order_test.dart:149` does, and adds the simple dense-page case with six dollar/dirham rows (`quotation_pdf_simple.dart:26-30`, `document_pdf_theme.dart:499-505`) and premium large-amount cases in English and Urdu. |

### Round 2 (9 Dec)

A second check (lenses money and B2B) raised 13 issues, two of them blockers. Each was checked in the
code at `2f8aa30c` and the sums were redone. **13 fixed, 0 rejected**; where part of a claim or of a
proposed fix was wrong, or a fix was done another way, the entry says so. Section 10.1 is unchanged.

- R2-MC-1: fixed. Right: after the switch three doors re-price the quote a request was approved on, on
  the tile only. (a) A desk-picked quote from a Gateway supplier has no stamp and is never read again
  (`vendor-pull.js:881-882`; W6 writes the pick keys only), so it converts live; (b) the legacy reader
  re-reads at least every 6 hours (`:889-905`), stamps afresh (`:954-957`), merges (`:1021`) and sets
  `pending` (`:479`); (c) "Sync all" writes `ratePkr` 0 and `pending` (`admin_hotel_desk.dart:471-490`;
  `hotel_procurement.dart:334`, `:346`, `:457`, `:469`). The big price, PDF and WhatsApp use the
  worked-out figure (`admin_hotel_desk.dart:5793-5796`, `:5844`, `:5950-5951`) while the tile's Email is
  composed by the server from the request (`:5869-5872`; `customer-email.js:117-120`, `:325-328`). Sums
  redone: approved 122,100; 126,225 at 74.92 / 76.50 (+4,125); 127,050 at 75.40 / 77.00 (+4,950). Fixed
  with the proposed smallest fix (3.6): for the request's selected quote with a stored `sellingPkr`, the
  three figures are that stored figure; `HotelRequest.sellingPkr` is read in `fromMap` only
  (`hotel_procurement.dart:264-321`); the currency buttons and "Change" never show on the selected quote,
  because (b) and (c) set it back to `pending`. R2-MC-3 also closes (b) and (c) at the source for
  unchanged rows. Side effect, stated in 3.6: after "Set final rate" (`admin_hotel_desk.dart:4879-4885`,
  which writes `sellingPkr`, `:347-352`) the tile shows the final rate, as every message already does. MO-1's reason
  for not taking this ("the stamp rule already keeps every pre-switch price") was wrong for these three
  doors. Changed: 0.1 item 9, 3.6, 6.2 (three more quotes, a later rate change, a final rate), 8.2 step 3,
  8.7 item 5, 10 item 10.
- R2-MC-2: fixed. Right: `costOf` returns the stamp before it looks at the currency (`fx.dart:200-204`),
  so after "Change" the label moved and the money did not. A PKR 1,500 stamp picked as SAR kept cost Rs
  1,500 and selling Rs 1,650, the bug `fx.dart:3-16` describes, and approval bills `costOf`
  (`admin_hotel_desk.dart:6019-6026`, `:6184-6187`). Sums redone: 112,380 cost, 126,225 selling. 3.1: a
  stamp counts only when taken in the effective currency (`currencyUsed` empty, as on every stamp from
  before the release, or equal to `quoteCurrency`); any other stamp goes to branches 4-5. The
  alternative (W6 also writes `ratePkr` 0) was not taken: the rule also covers a later stamp in a stale
  currency and needs no new write key. Changed: 3.1, 3.6 ("Change"), 6.1, 6.2, 6.5 (fixture cases).
- R2-MC-3: fixed. Right: pending legacy rows are stamped again at the rates in force within 6 hours
  (`vendor-pull.js:889-905`, `:954-957`, `:1021`), a Gateway row whose markPulled failed comes back
  (`:1005-1011`), and a GBP row stamped from the old table drops to 0 at its first read after the switch.
  Fixed as proposed: 3.4 item 2 keeps the stamps of an unchanged row (same rate, same per-passenger
  fares, same effective currency, `before.ratePkr > 0`, both stamps from one pass) and uses them for
  `customerRatePkr` and auto-send; 3.3: "Sync all" reads the stored quote for every answered row and
  leaves `ratePkr` out of an unchanged row (1.6 reads updated). One part not as proposed:
  `customerRatePkr` is worked out again from the kept stamps with the margin rule in force instead of
  being kept, as every re-read does today (`:955-957`), so a margin change reaches pending quotes as it
  does today and as the desk shows it. The five sentences are now true; 4.2's GBP line, 8.7 item 5, 10
  items 10 and 11 and "found in passing" were made exact; 6.5 rig and fixture cases added. Rig
  baselines hold: no rig writes `settings/currencyRates`, and only `gateway.test.mjs:196-208` pins
  `ratePkr`, after a first pull (its second pull, `:213-215`, checks the count only).
- R2-MC-4: fixed. Right: today's writer touches neither `fxTable` nor `priceBasePkr`
  (`vendor-pull.js:954-957`, merge `:1021`), so after an undo and a return branch 2 paired an old-table
  cost with a step-1 base, and with R2-MC-3's keep rule the pair would have stayed. 3.1 branch 2 now
  also requires `q.fxMarket > 0 && q.ratePkr == (q.rate * q.fxMarket).round()`; such a pair goes to
  branch 3 on the desk, and the server's keep rule uses the same test and converts it afresh; 6.1 and
  6.5 cases.
- R2-MC-5: fixed. Right: before the switch 3.4 wrote the old table's 74 as `fxMarket`, so the bill read
  "× 74 market rate" and the costing carried it, while today a stamped quote's bill names no rate
  (`fx.dart:142-145`, `admin_hotel_desk.dart:6178-6183`). It also clashed with 3.6's own tile line,
  which reads "no `fxMarket`" as a stamp taken before the switch. 3.4: `fxMarket` and `fxRoe` only from
  the new table; 3.6: "market rate" only for a figure from the new table, " × 74 (old desk table)" for a
  live conversion with the old table, the old-stamp text otherwise; the costing gets `fxTable`, and
  `fxMarket`, `fxRoe` only from the new table; 3.4 item 3 and 9 follow; 6.2 and 6.5 cases.
- R2-R1-FXRATES-SPLIT-OWNED-BY-D: fixed, not as proposed. Right: `FxRates` has no `split` at
  `2f8aa30c` (`fx.dart:58-90`), `fx.dart` is D's (5.2, 7) and D starts after R1 (10.1), so R1 could not
  build `RateTable.fx` (1.2) or `deskFxStream` (4.7). The proposed fix (R1 edits `fx.dart`) would change
  10.1's R1 list, which this repair may not touch. Instead both leave R's API: 1.2 drops `FxRates get
  fx`, 4.7 drops `deskFxStream`; D adds `FxRates.fromRateTable` (3.1) and builds the stream privately in
  `admin_hotel_desk.dart`, like `_marginPolicyStream` (`:158-188`; 3.2). R1's work in progress (read
  only: untracked `lib/data/models/rate_table.dart:327-372` and `lib/data/rate_table_repo.dart:38-65` in
  `/home/user/mf-mc-r1`) has neither, so nothing built is undone.
- R2-B2B-PINS-NOT-GREEN-ON-UNCHANGED-CODE: fixed. Right: a USD pick stores `m.currency`
  (`admin_quotation_builder.dart:3410`, `:3645`) into a dropdown with items SAR and PKR (`:3554-3557`,
  `:3808-3811`; `DropdownButtonFormField(initialValue:)`, `:6062-6063`) whose constructor asserts
  (Flutter `material/dropdown.dart:1843-1851`), outside the "More" block (`:3488-3531`); the four fakes
  are mock (`phase1_goldens_test.dart:89`, `phase1_wizard_test.dart:162`,
  `quotation_console_phase1_test.dart:220`, `quotation_phase2_test.dart:112`); there is no `currencyRoe`
  (`document_wiring.dart:121-129`) and no rate suffix (`quotation_to_invoice.dart:248-257`). 6.4 split
  as proposed: the other pins and the B2B part of the invoice prefill stay first and green on unchanged
  code; the USD picks (with their fake named) move to `quotation_rates_builder_test.dart`, the parity
  and the suffix to `quotation_currency_test.dart`; 2.9 says so.
- R2-DESK-CHANGE-AFTER-STAMP-IGNORED: fixed; the same defect and fix as R2-MC-2. Sum redone: after
  "Change" to AED, 1,500 converts live at 114,750 cost and 117,000 base; the fixture holds this case.
- R2-PRESWITCH-PRICE-PROMISE-CONTRADICTED: fixed; the same defect as R2-MC-3 (keep rule, server and
  "Sync all") with R2-MC-1 (the selected quote's figures). Wider than proposed: the keep rule covers every
  stamp of an unchanged row, not only one taken before the switch, because PROPOSAL 4 "A new rate never
  re-prices anything already saved" (`PROPOSAL.md:132`) covers later stamps too and Gateway rows already
  keep every stamp; `customerRatePkr` is worked out again, not kept (R2-MC-3). No promise was narrowed,
  so decision 7 (`PROPOSAL.md:338`) holds without the owner's word.
- R2-M3-WAITING-STATE-LIST-INCOMPLETE: fixed. Right: the transport and other subtotals
  (`admin_quotation_builder.dart:4491-4496`), "Remaining Balance (PKR)" (`:4817`, `:4881-4886`), the
  review card's NET TOTAL (`:4968`) and the sticky bar's rupee figure (`:7760-7763`, a non-nullable
  `int`, `:7707`, filled at `:2489-2493`) were missing or mis-cited. Found in the same check: the clamp
  warning (`:4644-4648`) is worked out from the same total. 2.10 lists every one, makes
  `_NetTotalBar.netTotalPkr` an `int?` and hides the warning; 6.2 checks each.
- R2-PDF-TEST-PAGE-NUMBERS: fixed. Right for English (three sections fit page 1,
  `quotation_pdf_premium.dart:41`; no page 2, `:82-84`; back cover, `:211-216`: 3 pages, investment page
  2) and for the Urdu count (the Urdu-only page 4, `:169-171`: 5 pages). One detail was wrong: in Urdu
  the investment page is page 3, as 6.3 said. 6.3 now finds that page by its content (`netInvestment`,
  `document_strings.dart:638-639`) and states 3 and 5 pages. The width measurement was not redone; the
  fix does not depend on it.
- R2-DOC-GATE-REOPEN-RATE-READ: fixed. Right: readiness item 1 applied to every `RateTableSource`
  builder, while a reopened quotation prices from its saved ROEs only (2.4) and today prints past
  `_documentBlocked` (`admin_quotation_builder.dart:1447-1471`). 2.5 item 1: on a numbered quotation it
  counts only once an ROE is typed there (new `_roeTypedHere`), for Save and documents alike (Save had
  the same needless stop); 2.10: the item-1 sentence is true in both cases, and an owner login gets its
  own item-4 sentence; 6.2 updated.
- R2-FIXTURE-PARITY-GAPS: fixed. Right: no Dart test ran D's functions against the fixture (6.1 listed
  D's cases inline), and 10.1 merges the fixture in R1 before D starts. 6.1: `desk_currency_test.dart`
  reads the fixture and asserts `quoteCurrency`, `costOf` and `priceBaseOf` on every conversion case;
  6.5: the copy sentence is gone, and how each side reads a stamped case is defined (with R2-MC-3 the
  pull keeps an unchanged row's stamps, so both sides expect the same figures); 7: the I row no longer
  compares copies.

### Needs the lead

Nothing in round 2 needs the lead's answer. One action: R1 is being built now, and its brief changed in
1.2 (no `RateTable.fx`), 4.7 (no `deskFxStream`) and 6.5 (a stamped fixture case is read by the pull as
a re-pull, the desk reads `usual` as `currencyUsed`, and three cases are added). R1 should hear this
before it merges.
