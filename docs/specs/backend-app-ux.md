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
