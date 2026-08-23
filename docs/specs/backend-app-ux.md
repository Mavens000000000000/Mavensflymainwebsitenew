# The console stops being a website

The brief: the backend looks and behaves like a website with an admin
panel, and it needs to behave like a business application — CRM, ERP,
travel operations, accounting. Fewer clicks, less typing, more visible
at once, and nothing broken on the way.

This is the design spine. Audit first, then the decisions, then what
each wave shipped.

---

## What an application does that a website does not

Six patterns separate an operations application from an admin page, and
every one of them is a click count or a lost context:

1. **The workspace never goes away.** A website navigates; an
   application opens a panel over what you were doing and closes it
   again. You come back to the same list, the same filter, the same
   scroll position, the same selected row.
2. **Entry is a station, not a trip.** In a data-entry application you
   sit at a form and records come off it. Save and the form is ready for
   the next one; the last thing you saved is on screen so you can see
   the run of work behind you.
3. **Repetition is the enemy.** The second hotel booking of the morning
   differs from the first by a name and two dates. An application knows
   that and offers to copy it; a website asks you to type it again.
4. **The list is a tool, not a report.** Search, sort, filter, choose
   columns, select many, act on many, export — in the list, without
   opening anything.
5. **Density is respect.** An operator who can see twenty rows makes
   decisions an operator who can see six cannot. Not cramped: dense
   where data lives, generous where decisions are made.
6. **Feedback is immediate and specific.** "✓ Saved 12:42" beside the
   thing you saved beats a toast that has already gone by the time you
   look up.

## The rules this redesign holds itself to

- **Nothing changes what the code DOES.** Every panel is redrawn around
  the mechanism underneath it, never in place of it. Leads, Procurement,
  Accounts, Sheets, WhatsApp, permissions, the ledger — untouched
  behaviour, new surface.
- **No screen is left half-migrated.** A wave finishes a pattern
  everywhere it applies, or it is not in the wave.
- **Keyboard is an accelerator, never a requirement.** Every shortcut
  has a visible control that does the same thing.
- **Density has a floor.** Contrast and hit targets stay accessible;
  `check_contrast.mjs` still has to pass.

## Where the clicks actually go

Measured, not guessed. (Filled in per wave as each workflow is reworked
— the count before, the count after, and what was removed.)

| Workflow | Before | After |
|---|---|---|
| Record one booking | 1 open + 1 save + **close, find it, open it, add service, fill, save** | 1 open + 1 save |
| Record ten similar bookings | 10 × the above | 1 open, then **Save & Duplicate ×10** — a name and two dates each |
| Check the last four landed | close form → find list → search → open each | they are listed beside the form |

---

## Waves

Each wave is a commit that leaves the console working.

- **1 · The kit.** The application-grade table and the entry-panel
  scaffold, built once so every screen inherits them rather than
  reinventing a list.
- **2 · Fast entry.** Save / Save & New / Save & Duplicate, the saved
  indicator, and the live "just added" list beside the form.
- **3 · The shell.** Density, breadcrumbs, back inside the console,
  preserved list state.
- **4 · Screen by screen.** Leads, Booking CRM, Procurement, Accounts —
  each onto the kit, each with its click count recorded above.
- **5 · Regression.** Every workflow exercised; nothing broken.

---

## Wave 1 — the kit

Two things every section was missing because there was nowhere to put
them.

### What the audit measured

| | Count |
|---|---|
| Console source | 41,097 lines across `lib/features/admin/` |
| `ListTile` surfaces | 70 |
| `Card` surfaces | 67 |
| Real tables (`DataTable`) | **2** |
| `EdgeInsets.all(AppSpace.lg)` | 64 |
| `AppType.bodyDense` uses | **1** |
| `AppType.labelSmall` uses | **1** |

The shape of it: every list in the application is hand-rolled out of
cards and tiles, so not one of them can sort, choose its columns, select
many rows or export what is on screen. Those were not features somebody
forgot — they were impossible to have, because there was nothing to have
them in. And the dense type steps the scale already carries were used
once each, which is the density problem stated as a number.

### `AppTable<T>` — `lib/features/admin/widgets/app_table.dart`

One table. Search, sort, column visibility, bulk select, pagination,
quick view and export, written once. A section adopts it and gets all of
them.

Three claims it makes about itself, each pinned by a test:

1. **Export is what you are looking at** — the filtered rows, the
   visible columns. An export that quietly dumps the whole collection is
   how a supplier receives a spreadsheet of every customer the company
   has.
2. **Select-all takes the FILTERED set**, never the whole dataset.
3. **A selection the filter has hidden is still a selection, and it says
   so** — "4 selected (2 not shown by this filter)". Acting on rows you
   cannot see is legitimate; being silent about it is not.

`appTableFilter`, `appTableSort` and `appTableCsvRows` are pure and
top-level, so "what is on screen" has exactly one definition that the
row count, select-all and export all read. Three call sites, one
function, nothing to drift.

State is remembered per `stateKey` — search, sort, hidden columns, page
and selection survive leaving a section and coming back. In memory only,
per session: a filter somebody set three weeks ago silently hiding rows
today is a support call, not a convenience.

### Two defects found while building it

Both were caught by tests that BUILD the widget, which is the lesson the
grey box taught on 23 August.

**A row click that waited 300ms.** Rows had `onDoubleTap` for "open"
alongside `onTap` for the quick view. Flutter's recognizer must hold the
first tap to see whether a second follows, so *every single click* in
the highest-traffic surface of the application paid the double-tap
timeout — and in the widget test the peek never opened at all. On a
brief whose thesis is fewer clicks and immediate feedback, buying a
desktop shortcut nobody asked for with a lag on the most common
interaction is a bad trade. `onDoubleTap` is gone: one click peeks, the
Open control is the explicit way through, and that is the accessible
path too.

**A remembered column choice that un-remembered itself.** The
first-sight test for `hiddenByDefault` stored a bare column id and
looked up `"$stateKey/$id"`, so every visit was a first sight and a
column the operator had deliberately unhidden was re-hidden on their
next visit. The keys now match.

---

## Wave 4a — Booking CRM onto the kit

The reference migration. What the screen gained, and what it had to be
careful not to lose.

### Gained

Sort on any column, choose columns, select many rows, page, export, and
a quick view that answers "should I open this?" without navigating.
None of these were written for Booking CRM — it adopted the table and
they arrived.

Two columns exist because a list should answer without being opened:
**Needs doing** spells out the overdue task, the supplier who has not
confirmed, the confirmation with no reference, the refund still owed;
and **In** counts the days to travel, coloured by tier.

### The risk, and what was done about it

The old list had its own `_matches`, walking every component for a PNR,
a hotel confirmation number, a visa number, a supplier name — whatever
the customer reads down the phone. The shared table searches column
text, so a naive swap would have dropped all of it silently, and nobody
would have found out until a desk could not look up a booking by its PNR
with the customer on the line.

The haystack is now a hidden, searchable column (`_deep`). It is never
rendered and, because export takes only the VISIBLE columns, never
exported — a cell holding every reference concatenated is not something
to hand somebody in a spreadsheet. `test/booking_crm_table_test.dart`
asserts the PNR, the supplier name and a service field value all still
find their booking, and that `_deep` stays out of the CSV.

Sorting carried the same class of risk. "Days to travel" rendered as
`9`, `45`, `gone`, `—` sorts as text into nonsense, and a booking with
no travel date is not imminent — it sorts last, not first. Every numeric
column declares a `sortKey`, and a test asserts that generically rather
than one column at a time.

### Click counts

| Workflow | Before | After |
|---|---|---|
| Read a booking's state | open the record (1 click + a screen change) → read → back | **1 click**, quick view beside the list, list keeps its place |
| Find a booking by PNR | type in the list's own search box | same 1 action — deliberately unchanged, and tested |
| Sort by what sold most | not possible | **1 click** on the column header |
| Get this view into Excel | not possible | **1 click**, and it exports what is filtered, not everything |
| See outstanding money per row | open each record | **1 click** to unhide the column, then it stays |
| Come back to a filtered list | re-apply the filter every time | **0** — search, sort, columns and page are remembered |

### Removed

`_BookingRow`, `_matches` and the screen's own `_search` field. The
analyzer flagged all three as unreferenced the moment the table went in,
which is the migration being complete rather than additive — a screen
half on the kit and half off it is the drift this whole exercise is
trying to end.

---

## Wave 4b — Leads onto the kit

The screen with the most to lose, so the migration was mostly about not
losing it.

### What had to survive, and did

**The four bulk actions.** Assign department, assign staff, set status,
delete — each keeps `runGuarded` (a rules refusal says so instead of
closing the bar and changing nothing), each stays ONE batched write with
one summary ping rather than a per-lead loop, and the delete still names
the signed-in account when the rules refuse it, because "log in as the
Super Admin" is the fix worth stating. They moved onto the shared bar
unchanged: `AppBulkAction.onRun` is async, so an action can open its own
department or staff picker exactly as it did.

**Bulk stays an overseer capability.** A non-overseer is passed an empty
action list, and the table then renders no checkbox column at all —
the same permission, expressed as the absence of a control rather than a
disabled one.

**The nineteen-column export.** The toolbar's Excel and PDF buttons are
untouched and the table's own export is deliberately switched OFF.
Those buttons are gated on `crm.export`, they already export the
filtered list, and they carry Reference and Value — both added because
their absence made the export useless. Two export buttons producing
different files is worse than one.

### The defect this nearly reintroduced

The Leads search was debounced at 250ms, with a comment recording why:
un-debounced, every keystroke re-filtered the whole list and rebuilt
every row, so "typing a phone number was ten full-screen rebuilds in a
second". The shared table debounced nothing.

Moving Leads onto it as-was would have undone that fix *and* spread the
defect to every other screen that adopts the table. **The debounce now
lives in the kit**, at the same 250ms — the text lands in the field
immediately, the filter runs after the pause, and clearing is instant
because a click is not typing. Two tests pin it: the list is still
unfiltered 50ms after typing, and filtered after 300.

Four existing table tests failed the moment the debounce went in, which
is the correct behaviour — they assumed instant filtering. They now wait
past it, as a person does without thinking about it.

### Click counts

| Workflow | Before | After |
|---|---|---|
| Sort the pipeline by deal value | not possible | **1 click** |
| See a lead's city / email / campaign | open the lead | **1 click** to unhide, then it stays |
| Read a lead without losing your place | open, read, close | **1 click** quick view |
| Return to a filtered pipeline | re-apply every time | **0** — remembered |
| Bulk-assign twenty leads | same | same, deliberately |

### Removed

`_LeadTile`, `_BulkBar`, `_selectAllRow`, the `_selected` set, `_key`'s
selection role and the screen's own debounced search field — all
unreferenced once the table landed. `_pickDept` and `_pickStaff` were
lifted to top level so they survive `_BulkBar`'s deletion.

---

## Wave 4c — the procurement board onto the kit

The board's whole job is to tell a desk which requests are in trouble.
It was doing that in the `trailing` edge of a `ListTile`.

### What was there

Every state rendered as a pill competing for whatever width was left
after the customer's name: NO VENDOR MATCHED, HELD, PIPELINE OFF,
DELIVERY FAILED, EMAILED, EMAIL FAILED, WHATSAPP OK, WHATSAPP FAILED —
plus a quotes chip and four icon buttons.

Two problems, and only one of them is layout. The layout one: below a
wide desktop the row runs out of room and the state, the entire point of
the board, is the first thing to go. The real one: **a state you cannot
sort by is a state you have to hunt for.** "Show me everything that
failed to reach a supplier" was a scroll-and-squint across four hundred
rows.

### What it is now

`lib/features/admin/request_state.dart` derives two states — did it
reach a *supplier*, did it reach the *customer* — as pure functions
returning a label, a tone, a sort rank and the explanation. They are
columns. One click on `To suppliers` groups every broken request at the
top.

**Sorted by rank, not alphabetically.** `DELIVERED 3` sorts above `HELD`
as text, which buries the request that needs a human under the ones that
are finished. Rank puts broken first, then waiting, then done — a test
asserts exactly that, and asserts the alphabetical order would be wrong.

**The branch order is the old `if` chain's order, and that is tested.**
A request that is both held and delivery-failed reads HELD, because it
never ran; no-vendor beats everything. This was a move, not a redesign,
and the tests are what make that claim checkable.

**`failed: true` with `delivered > 0` is not a failure.** Some sheets
took the row. Reporting DELIVERY FAILED there sends a desk chasing a
non-problem — pinned by its own test.

The tooltips are no longer the only place the explanation lives: the
quick view spells out *why* a request is in the state it is, which a
tooltip only tells somebody already hovering the right pill.

### Kept

All four row actions — send/re-send, internal costing PDF,
communications log, delete — plus the conditional send-to-vendors,
repair-row and retry-customer buttons, each still conditional on exactly
the same state, now read from the shared derivation instead of re-tested
inline. The board's Excel and PDF exports are untouched and the table's
own export stays off: `_requestHeaders`/`_requestRow` already exist so
the two cannot drift.

### Click counts

| Workflow | Before | After |
|---|---|---|
| Find every request that reached no supplier | scroll 400 rows, read pills | **1 click** on the column header |
| Find every quotation that failed to reach the customer | not possible | **1 click** |
| See why a request is held | hover the exact pill | **1 click** — quick view says it in words |
| Sort by quote count | not possible | **1 click** |
| See check-in dates on the board | open each request | **1 click** to unhide |

---

## Wave 4d — Accounts onto the kit

The money surface, so the column rules are stricter. Every figure is
numeric — right-aligned, tabular figures, so a column of money lines up
on the decimal — and every one declares a `sortKey`, because a total
sorted as text puts 9,000 above 480,000. A test asserts that
generically, so the next money column added cannot quietly sort as text.

`Outstanding` reads the model's own `balancePkr` rather than subtracting
again here: two places computing what a customer owes is how a statement
and an invoice come to disagree. An overpayment shows as a negative
rather than clamping to zero, because clamping hides a real bookkeeping
problem — both pinned.

A receipt is labelled a receipt and does not report an invoice status.
A `paid` receipt showing UNPAID because the status field was rendered
blindly is the kind of thing nobody notices until a customer asks.

---

## Wave 5 — the full regression, and what it caught

`flutter analyze` clean · **934 Dart tests** · **174 node suites**
against the Firestore emulator · **14 build guards**.

### It caught two real regressions of my own

`tool/rules/b2cspeed.test.mjs` went from 90/90 on `main` to 85/90 on
this branch. Both failures were behaviour I had deleted along with a row
widget, and both were the kind that costs a customer something:

**The invoice delete.** `_InvoiceTile` carried the delete button *and*
its confirmation — the one that says the document AND its auto-posted
ledger entries go together, because a document deleted alone leaves its
sale voucher inflating receivables forever, and that a PAID invoice's
receipt is a separate document that stays. Deleting the tile deleted all
of it. Restored whole, as a row action.

**The leads bulk delete.** Its confirmation counted the inquiries and
the bookings separately and warned that bookings carry
customer-uploaded passport and CNIC scans which are deleted with them.
I had replaced it with the table's generic "Delete 4 rows?" — accurate
and useless. Restored, and `AppBulkAction.confirms: false` now lets an
action suppress the generic dialog when it has a better one of its own,
because two dialogs in a row is worse than either.

Two source-grep assertions were updated rather than satisfied: they
matched `_confirmDelete(context)` and `_confirmDelete(context, ref)`,
and those signatures legitimately changed when the dialogs moved off row
widgets onto their screens. Every *behavioural* assertion around them —
counts each kind, names the passport documents, explains the ledger
consequence, names the Super Admin requirement — passes unchanged, which
is the part that actually protects somebody.

### The lesson worth keeping

A migration that deletes a widget deletes everything that lived inside
it, including the parts nobody remembered were there. The analyzer says
"unreferenced" and it is telling the truth — the reference is gone
because the caller is gone, not because the behaviour was unwanted.
**Read what a widget does before deleting it, not just whether anything
still points at it.**
