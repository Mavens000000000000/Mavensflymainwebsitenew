# Transport dispatch and Hotel check-ins: technical design

Architect's design for the two approved boards of the Sales & Operations console.
Builders follow this document. Where it says MUST, there is no choice to make.
Revised after two independent reviews (48 points); section 9 records each point and what was done.

- Code base: `/home/user/mf-portal`, read at `57749449` (release 8, the live code). While this
  document was written, `main` moved to `d0ad7486` (release 9's list changes: `app_table.dart`,
  `admin_leads.dart` and two tests). Of the files cited here only `app_table.dart` changed, and its
  change is additive (an optional `phoneToolbarGrid`, a public `appTableOnPhone`, new behaviour in a
  bounded slot); section 5.3.2 uses only parameters that exist in both versions. The code base is read
  only. Build in a separate clone of current `main` on a new branch (section 7.1) and re-check the
  cited lines there. Never edit `/home/user/mf-portal`.
- Inputs read: `PROPOSAL.md` (17 approved answers), the five maps in `boards/map/`
  (`data.md`, `shell.md`, `docs.md`, `backend.md`, `proto.md`), the four approved pictures, and the
  code at the lines cited. Citations are `file:line` relative to the repository root. A citation
  of the form "(data.md §8)" points at a map section.
- The two owner addresses are never written in this document, in code, in tests or in logs.
  Code refers to them only through `kSuperAdminEmails` (`lib/features/admin/admin_providers.dart`,
  defined at lines 20-23, which nobody prints).

---

## 0. Read me first

### 0.1 The shape of the solution in ten lines

1. Board state lives in a new top-level map `ops.<componentId>` on the booking document. `toMap()`
   never writes it, so no console save (this build, an older cached build or a stale editor) can
   erase or revert it. Same pattern as `vouchers` (`booking_crm.dart:830-839`).
2. Steps that are really line data (driver, Cancelled) change the line itself, inside a transaction
   that reads the fresh booking and replaces only that one line (L2).
3. Every press is one Firestore transaction: read fresh, check the card's state is still true, write,
   and append one `timeline` entry naming the line. All decisions are made by one pure function,
   `planOps()`, so they are unit-tested without Firestore. The transaction body never throws: on the
   web a Dart error thrown there reaches the caller as an anonymous JavaScript error. It returns an
   outcome, and a refusal is raised in plain words after the transaction (section 3.9.2).
4. The service editor's save becomes a transactional three-way merge per line (L3), so an open editor
   can no longer silently undo a board press, a cost typed by Accounts or a cancellation. The other
   writers that save a booking captured before a dialog (cancel, task waiver, stage, refund paid,
   costs) apply their own change to the fresh booking the same way (C12).
5. Trip day and pick-up moment are computed the way the voucher prints them, read in the pick-up
   place's time zone. The same logic exists in Dart and in JS and both read one fixture. The transport
   board shows each trip on the Saudi date of its pick-up moment (C10). A driver phone already on a
   line counts as a driver (C9).
6. The boards read the existing 300-booking window plus one extra realtime range query on
   `travelEndAt` (single field, no composite index), merged and department-scoped like the CRM, except
   that each desk sees its own board in full (C11, lead decision).
7. Saved drivers are one document, `settings/transportDrivers`. Every staff member reads it; only the
   owner logins write it. No rule change.
8. Two new in-app-only bell events are raised by the API server: a 15-minute "trip starts soon with no
   driver" check and an hourly 09:23-13:23 PKT "stay not marked yesterday" check.
9. The UI is built from the console's own pieces. Statuses use `StatusChip`; time labels and flags use
   one small sentence-case label widget built from `cc` tokens.
10. Six build streams; stream A (data and logic) lands first.

### 0.2 Corrections to the lead decisions

The lead decisions L1-L14 are followed. Fourteen points are corrected or made precise. C1, C2, C9,
C10 and C11 change behaviour and are proved wrong (or, for C11, contradictory) as written. C3-C8 and
C12-C14 make a decision precise or extend it without changing its intent. C11 and C12 need the lead's
confirmation (section 9.3).

**C1. L9's server query cannot see most arrival transfers. Widen its upper bound.**
- L9 asks for `travelEndAt` between now − 1 day and now + 1 day.
- `travelEndAt` is the latest end over all live travel lines of the booking (`booking_crm.dart:1048-1062`).
  A 14-night Umrah booking whose airport pick-up is today has `travelEndAt` 14 days from now.
  It is outside the window, so its first and its mid-trip transfers are never checked.
  Only bookings ending within a day are seen.
- The existing 120-booking sweep cannot cover it either: L9 also says its behaviour stays unchanged,
  so the new rule must not run inside `bookingDueAlerts` (`booking-alerts.js:195-287`).
- Fix: keep the same query shape (one field, both bounds, ordered by that field, no composite index),
  with bounds now − 1 day and now + 60 days, read in pages of 400 (C13). Every booking whose travel
  overlaps the next two hours ends within that range unless the trip is longer than 60 days.
- Proof the lower bound is safe: a transport line is travel-defining (`booking_spec.dart:136`),
  so `travelEndAt ≥ startAt` of that line. The stored `startAt` differs from the real pick-up by at
  most the device's offset from the place (≤ 5 h, data.md §2). A pick-up in the next 2 hours therefore
  has `travelEndAt ≥ now − 5 h > now − 1 day`.
- Cost: about one read per booking ending in the next 60 days, every 15 minutes
  (100 bookings → 9,600 reads a day). The project is on the Blaze plan (`functions/read-meter.js:15-18`),
  so this is a small cost, not an outage risk. It is metered with `count()` so the owner can see it.
  If the meter shows it is too much, section 8 R13 describes a cheaper variant.

**C2. L6's rule "lines without text use startAt" makes the countdown 2 hours early for most
upcoming trips. Use the voucher's clock instead.**
- Approved Decision 2: the pick-up time is "the local time of the pick-up place, the same time that
  prints on the voucher".
- For a line without clock text, the voucher prints the Pakistan clock of `startAt`
  (`booking-voucher.js:138-159`, data.md §2).
- A Jeddah 14:30 pick-up typed in Lahore before 8 Dec is stored as 09:30Z. The voucher prints 14:30.
  The real moment is 14:30 Saudi time = 11:30Z. Counting down to `startAt` (09:30Z) is 2 hours early.
- Every booking created before release 6 (8 Dec 2026) has no clock text, which is nearly every trip in
  the coming weeks.
- Fix: for every line, take the voucher's date and the voucher's clock (text when present, otherwise
  the Pakistan date and clock of `startAt`), and read that clock in the pick-up place's zone.
  For a Pakistan pick-up this is exactly `startAt`, as L6 intended.
- What it costs: a line saved before 8 Dec from a device set to Saudi time already prints a wrong time
  on its voucher (data.md §2); the board will show and count down to that same wrong time. The trip
  dialog says so for such lines (section 5.4.1). Staff fix it by re-saving the date in the editor.

**C3. L7's merge rule "newest updatedAt wins" needs a tie-break.** Ops-only presses do not bump
`updatedAt` (L1), so two copies of one booking can have the same `updatedAt` and different `ops`.
Freshness is the latest of `updatedAt` and every `ops` timestamp (section 3.10).

**C4. L7's query key is quantised, and one listener serves both boards.** The lower bound is
`min(chosen day, today in Pakistan − 1 day) − 15 days`, not `chosen day − 15 days`. The Saudi today is
never earlier than the Pakistan today minus one day, so today, tomorrow and every future day of EITHER
board share one listener; the result is a superset, filtered in Dart. Only a past day opens a second
listener. When the key changes (at Pakistan midnight, or on picking a past day) the board keeps the
previous result on screen until the new one arrives, so it never blanks (section 3.10).

**C5. L9's code lives in two new server modules.** `functions/booking-alerts.js` stays byte-identical.
The new rules go into `functions/board-alerts.js` and the zone logic into `functions/ops-time.js`, so
the existing sweep and listener provably keep their behaviour.

**C6. L2 writes also stamp `ops` in the same write.** An L2 write is one `set(merge: true)` whose map is
`toMap()` plus a nested `{'ops': {cid: {...}}}`. Set-merge merges nested maps leaf by leaf, so only
the named `ops` leaves change and other lines' `ops` are untouched.

**C7. "Owner login" means the address list, not the department.** `Manage drivers` is shown when
`me.department == Department.superAdmin && kSuperAdminEmails.contains(me.email)`, the same test as the
CEO door (`department_portal.dart:116-122`). The rules' `isSuperAdmin()` knows owners by address
(backend.md §3); a staff record that only says "Super Admin" would see a button the server refuses.

**C8. Hotel presses accept Reserved and Confirmed as one starting state.** The conflict check for
"Mark checked in", "No-show" and "Cancel stay" refuses only when the stay was already marked or closed.
A Reserved stay that became Confirmed while the screen was open is not a reason to refuse a check-in.

**C9. L4's "driver" includes a driver phone already on the line.** Today `driverContact` exists on
transport lines and prints on the voucher as "Driver mobile" (`booking_spec.dart:441-442`,
`voucher-model.js:390`), while `driverName` exists on no line. Deriving Requested from the name alone
would show every trip whose driver is already known by phone as "No driver assigned" on go-live day,
raise a high-priority bell alert for each one within 2 hours of its pick-up, hide the stored phone, and
let "Assign driver" overwrite it. Fix: a line whose `driverContact` holds at least 7 digits counts as
Driver assigned, shown with its phone and an amber `Add the driver's name`; it is never alerted as having
no driver (Dart and JS, one fixture; sections 2.1, 3.11). Every driver the board can choose carries a
phone, so the board removes a stored phone only through Remove driver.

**C10. L6's trip day decides the clock; the transport board column follows the Saudi date of the
pick-up.** L6 puts a trip on its voucher day (the pick-up place's calendar) while the board's Today and
Tomorrow are Saudi dates. A Pakistan pick-up between 00:00 and 02:00 PKT (UAE 00:00-01:00) happens
during the PREVIOUS Saudi day: under L6 it stays under Tomorrow until Saudi midnight, after its pick-up,
so an unassigned 00:30 PKT trip is never on Today while it is upcoming and the approved "first card on
the board" rule fails for exactly the night departures from LHE, ISB and KHI. Fix: the transport board
shows a trip on the Saudi date of its pick-up moment (`boardDay`); a trip with no time stays on its
voucher day. The card and the dialog keep the local clock and add the local date when it differs from
the board day (sections 3.1.7, 3.3.2). Everything else that names a trip's day (stamps, alerts,
`ops.<cid>.day`) keeps the voucher day of L6.

**C11. L9's desk copies contradict L12's scoping. Proposed: each desk sees its own board in full (lead
decision).** L12 scopes the boards like the CRM (`b.dept == mine || b.assignedTo == me`,
`booking_providers.dart:172-186`), and bookings carry the SELLING department, so the Transport and Hotels
desks would see almost none of the trips and stays L9 alerts them about. Both cannot hold. Built by
default: a Transport-department login sees every booking's trips on the Transport board, and a
Hotels-department login sees every booking's stays on the Hotel board (a read the rules already allow to
any `bookings.view` holder, `firestore.rules:1065`); everyone else is scoped exactly as L12 says; the
desk copies of L9 stay. If the lead keeps L12 strictly, two lines change: `opsVisibleBookings` returns
`visibleBookings` for everyone and `pushForDesks` sends no desk copy (sections 3.10, 3.11). Either way the
Transport department's defaults lack `bookings.update`, so its staff stay view only until an admin
grants it (R7).

**C12. L3's protection extends to the other writers that save a booking captured before a dialog.**
`repo.cancel` (reason dialog), `setTask` (waiver reason dialog), `setStage` (status menu),
`markRefundPaid` (confirm dialog) and the costing panel's add and remove (cost dialog, confirm dialog)
write the whole booking as it was when the dialog opened (`booking_detail.dart:214, 303, 489, 672`;
`booking_costing.dart:205-238`). A driver assigned, a trip cancelled or an undo made while such a dialog
is open is reverted, which also re-arms the no-driver alert. Fix: these methods keep their signatures
and call sites (the costing panel calls two new methods) and apply their own change to the fresh booking
in a transaction, with plain-word refusals (section 3.9.5). The lead may narrow this back to L3's
editor only; R4 then states the real window ("as long as the dialog is open").

**C13. L9's server sweeps page through their range, the morning job repeats, and trips with no time
are alerted.** (a) The range query is read in pages of 400 (`startAfter` the last document, at most 10
pages), so a cap never silently drops the latest-ending bookings, which are the long packages travelling
now; a run that stops at the page cap logs an error. (b) The stay job runs at 04:23, 05:23, 06:23, 07:23
and 08:23 UTC (09:23-13:23 PKT), so a restart or deploy at 04:23 does not lose the day; keys make the
repeats harmless. (c) A trip with no driver and no pick-up time is alerted from 06:00 at the pick-up
place on its day (section 3.11).

**C14. L1's `ops.<cid>` gains `day`.** Every state-changing press stamps the line's day (a trip's
voucher day, a stay's check-in day). A stored step whose `day` is not the line's current day is ignored,
because the trip or stay was moved on the booking after it was marked (Dart and JS). The history keeps
it, and the stamp reads `Rescheduled since marked <step> on <d MMM>` (sections 1.2, 2.1, 2.3).

### 0.3 Words used in this document

| Word | Meaning |
|---|---|
| Line | One element of `components[]` on `confirmedBookings/{number}` (`booking_crm.dart:789`). |
| `cid` | The line's `id` (`c1`, `c2`…). Stable for the life of the booking (data.md §1). |
| Trip | A line whose `kind == 'transport'`. |
| Stay | A line whose `kind == 'hotel'`. |
| Step | The board's status: `TripStep` (9 values) or `StayStep` (8 values). Never stored in the line. |
| Supplier status | `ComponentStatus` of the line (`booking_crm.dart:125-156`): draft, requested, confirmed, declined, waitlisted, cancelled. |
| Stage | `BookingStage` of the booking (`booking_crm.dart:62-122`). |
| Board day | The day chosen on the band. Transport: a Saudi calendar date; a trip appears on the board day that holds its pick-up moment in Saudi time, or on its voucher day when it has no time (C10). Hotel: a Pakistan calendar date. |
| Voucher day | A trip's own date, as its voucher prints it: `fields.serviceDate`, else the Pakistan date of `startAt` (3.1.3, L6). Stamped into `ops.<cid>.day`. |
| Civil date | A date with no time zone, `YYYY-MM-DD`. Type `OpsDay` in Dart, a string in JS. |
| W | The content width inside the page padding. Every layout threshold is a value of W (5.1). |
| Outcome | What a transaction body returns instead of throwing: written, refused (plain words) or failed (the original error), raised by the caller after the transaction (3.9.2). |
| Desk | The Transport department for the Transport board, the Hotels department for the Hotel board (C11). |
| Zone | One of PK (UTC+5), AE (UTC+4), SA (UTC+3). Fixed offsets; none of the three uses daylight saving. |
| Voucher clock | The pick-up date and hour exactly as the transport voucher prints them (section 3.1). |
| Ops-only press | A press that writes only `ops.<cid>.*` and the timeline. It does not change `updatedAt`. |
| Line press (L2) | A press that changes the line (driver, Cancelled). It writes the whole booking with merge, like `save()`, and bumps `updatedAt`. |

### 0.4 The constraints, and the mechanism that keeps each one

| Constraint | Mechanism |
|---|---|
| No change to `firestore.rules` | Every write is already allowed: `confirmedBookings` update and `timeline` create under `bookings.update` (`firestore.rules:1064-1093`, identical at `266e489`); `settings/{id}` read by staff, write by owners (`firestore.rules:980-983`). Proved in the emulator against both rule files (section 6.6). |
| Analyzer keeps its 39 issues, adds none | No touched file has an existing issue (release 7 analyzer output: the 39 sit in other files). Builders compare the sorted `flutter analyze` issue list before and after; it must be identical. Nobody fixes an existing issue. |
| No new database, backend or collection | Board state is a map on the booking; drivers are one document in `settings`; alerts use `notifications`/`notificationOutbox` through `queueStaffNotification`. Section 6.6 lists the emulator's collections after the run. |
| Register mirror, vouchers, numbering, pricing, accounting | `ops` is invisible to the mirror (reads named keys, `booking-mirror.js:290-418`) and to the voucher. The only new `fields` keys are the five approved items; only `driverName` prints (`voucher-model.js:389`). No board code writes `sellPkr`, `costPkr`, `otherCosts`, `cancellation`, `vouchers`, `invoiceNumber` or mints a number. Source guards in section 6.4. |
| Never a new word in `components[i].status` | Board steps live in `ops`. The board writes `status` only as `cancelled` or, on undo, a value read from its own history and checked against the six known values. Source guard and plan tests. |
| Plain-word refusals on the web | No transaction body throws; refusals are returned and raised after the transaction (3.9.2). Source guard 6.4 item 13; E2E step 5 checks the words in a real browser. |
| Bell in-app only, no existing event touched | Two new events with `channels: ['inApp']` in both catalogues, same position. Nothing writes `settings/notifications`. |
| No dead buttons; List and Calendar work | Every button is shown only when its action can succeed for this login and this day; List is an `AppTable`, Calendar is the large day timeline. Widget tests press every button. |
| Guards | Section 6.7 lists each guard and how the design satisfies it. `check_density` stays at 68. |
| Owner addresses never printed | Code uses `kSuperAdminEmails`; tests and the E2E read the address at run time and mask it in every log line. |

---

## 1. Data

### 1.1 What is stored and what is derived

| Value | Stored where | Written by | Derived from |
|---|---|---|---|
| Trip step Requested | not stored | — | no `fields.driverName`, no driver phone (`fields.driverContact` with at least 7 digits), no valid `ops.<cid>.status`, line not closed |
| Trip step Driver assigned | not stored | — | `fields.driverName` or a driver phone present, no valid `ops.<cid>.status` (C9) |
| Trip steps On the way, Picked up, Dropped, Completed, No-show | `ops.<cid>.status` | ops-only press | — |
| Trip step Cancelled | `components[i].status = 'cancelled'`, or booking `stage = 'cancelled'` | line press (Cancel trip), the booking form, `repo.cancel` | — |
| Trip step Declined | `components[i].status = 'declined'` | booking form only | — |
| Stay steps Reserved, Confirmed | `components[i].status` (draft/requested/waitlisted → Reserved; confirmed → Confirmed) | booking form | — |
| Stay steps Checked in, Checked out, No-show, Left early | `ops.<cid>.status` | ops-only press | — |
| Stay step Cancelled / Declined | as for trips | | |
| Who and when of the last change | `ops.<cid>.statusAt`, `statusBy`, `statusByName` | every state-changing press | — |
| The line's day when it was last marked | `ops.<cid>.day` | every state-changing press (C14) | — |
| Every change ever made from a board | `ops.<cid>.history[]` and one `timeline` document each | every press | — |
| Reason of the current closed state | `ops.<cid>.reason` | Cancel, No-show, Left early | — |
| Staff notes | `ops.<cid>.notes[]` | Add a note | — |
| Real check-in / check-out moment | `ops.<cid>.checkedInAt`, `checkedOutAt` | Mark checked in / out | — |
| Real leaving date | `ops.<cid>.leftOn` | Mark left early | — |
| Driver name and phone | `fields.driverName`, `fields.driverContact` | Assign / Change / Remove driver (line press), booking form | — |
| Airport, terminal, flight number, flight time | `fields.airport`, `terminal`, `flightNo`, `flightTime` | booking form only | — |
| Trip day, pick-up clock, pick-up moment, drop-off | not stored | — | voucher clock + zone (section 3.1) |
| Zone of a trip | not stored | — | airport and place text (section 3.1) |
| Stay check-in day, check-out day, nights | not stored | — | Pakistan dates of `startAt` / `endAt` |
| "Not marked" flags | not stored | — | step + days + today (section 3.6) |
| Urgent (amber outline) | not stored | — | step + pick-up moment + now |
| Saved drivers | `settings/transportDrivers` | Manage drivers (owners) | — |
| Recent drivers | not stored | — | driver names on loaded transport lines |
| Bell alerts | `notifications/{key}` + `notificationOutbox/{key}` | API server crons | — |

### 1.2 `ops.<cid>` on a transport line

Type: `Map<String, dynamic>` at `confirmedBookings/{number}.ops[cid]`. Every key is optional.

| Key | Type | Values | Meaning |
|---|---|---|---|
| `status` | string | `onTheWay`, `pickedUp`, `dropped`, `completed`, `noShow` | The stored step. Absent = derived step (Requested or Driver assigned). Any other value is ignored when read (treated as absent). Also ignored when `day` is present and is not the line's current voucher day (C14). |
| `day` | civil date `YYYY-MM-DD` | the line's voucher day at the press | Written by every state-changing press (not by a note). A trip moved to another day on the booking after it was marked therefore starts again from its derived step. Absent (no press yet) = no check. |
| `statusAt` | string, ISO-8601 UTC with milliseconds (`2026-12-08T11:15:02.120Z`) | | Moment of the last state-changing press. Never a Firestore Timestamp (data.md §8 point 7). |
| `statusBy` | string | staff email | Who made it. |
| `statusByName` | string | `StaffMember.name` at the time (`CEO` / `Super Admin` for owners, `admin_providers.dart:57-63`) | Display name, kept so a later rename does not rewrite history. |
| `reason` | string, 1-140 chars | | Reason of the CURRENT closed state: Cancelled (board cancel) or No-show. Deleted by every other state change. |
| `history` | array of maps | section 1.4 | Append-only (`arrayUnion`). |
| `notes` | array of maps | section 1.4 | Append-only. |

Example (the urgent and the on-the-way cards of the approved picture, invented data):

```json
"ops": {
  "c2": {
    "status": "onTheWay",
    "day": "2026-12-08",
    "statusAt": "2026-12-08T11:15:02.120Z",
    "statusBy": "sana.khalid@example.test",
    "statusByName": "Sana Khalid",
    "history": [
      {
        "action": "assignDriver", "from": "requested", "to": "driverAssigned",
        "at": "2026-12-07T15:15:40.010Z", "by": "sana.khalid@example.test", "byName": "Sana Khalid",
        "driverName": "Asif Javed", "driverContact": "+92 321 0000000", "driverVehicle": "Toyota HiAce",
        "prevDriverName": "", "prevDriverContact": ""
      },
      {
        "action": "advance", "from": "driverAssigned", "to": "onTheWay",
        "at": "2026-12-08T11:15:02.120Z", "by": "sana.khalid@example.test", "byName": "Sana Khalid"
      }
    ],
    "notes": [
      {
        "at": "2026-12-08T10:50:11.000Z", "by": "sana.khalid@example.test", "byName": "Sana Khalid",
        "headline": "Flight delayed",
        "text": "Now arrives 15:35, was 14:05. Pick-up moved from 14:35 to 16:05."
      }
    ]
  }
}
```

### 1.3 `ops.<cid>` on a hotel line

Same keys as 1.2, plus:

| Key | Type | Meaning |
|---|---|---|
| `status` | `checkedIn`, `checkedOut`, `noShow`, `leftEarly` | Stored step. Absent = Reserved or Confirmed (from the supplier status). Ignored when `day` is present and is not the stay's current check-in day (C14). |
| `day` | civil date | The stay's check-in day (Pakistan calendar) at the press. A changed check-out date (an extension) keeps the step; a changed check-in date drops it. |
| `checkedInAt` | ISO string | Moment "Mark checked in" was pressed. Deleted by "Undo check-in". |
| `checkedOutAt` | ISO string | Moment "Mark checked out" was pressed. Deleted by "Undo check-out". |
| `leftOn` | civil date `YYYY-MM-DD` (Pakistan calendar) | Real leaving date of a Left early stay. Deleted by "Undo left early". |
| `reason` | string | Reason of the current No-show, Left early or board Cancelled. |

```json
"ops": {
  "c4": {
    "status": "checkedIn",
    "day": "2026-12-08",
    "checkedInAt": "2026-12-08T09:10:44.300Z",
    "statusAt": "2026-12-08T09:10:44.300Z",
    "statusBy": "sana.khalid@example.test",
    "statusByName": "Sana Khalid",
    "history": [
      { "action": "checkIn", "from": "confirmed", "to": "checkedIn",
        "at": "2026-12-08T09:10:44.300Z", "by": "sana.khalid@example.test", "byName": "Sana Khalid" }
    ]
  }
}
```

### 1.4 History and note entries

History entry (`ops.<cid>.history[]`). Keys `action`, `from`, `to`, `at`, `by`, `byName` are always
written. The others are written only by the actions named, and only when not empty, except
`prevDriverName` and `prevDriverContact`, which driver actions always write (even empty) so a removal
can be read back exactly.

| Key | Type | Written by |
|---|---|---|
| `action` | string | always: `advance`, `back`, `noShow`, `undo`, `assignDriver`, `changeDriver`, `unassignDriver`, `cancel`, `undoCancel`, `checkIn`, `checkOut`, `leftEarly` |
| `from`, `to` | step id (`TripStep.id` / `StayStep.id`) | always |
| `at` | ISO string | always (equals `statusAt` of the same press) |
| `by`, `byName` | string | always |
| `reason` | string ≤ 140 | back, noShow, undo, unassignDriver, cancel, undoCancel, leftEarly |
| `driverName`, `driverContact`, `driverVehicle` | string | assignDriver, changeDriver (vehicle only when the choice has one) |
| `prevDriverName`, `prevDriverContact` | string | assignDriver, changeDriver, unassignDriver |
| `prevLineStatus` | `ComponentStatus.id` | cancel (the supplier status before the cancel) |
| `restoredLineStatus` | `ComponentStatus.id` | undoCancel |
| `leftOn` | civil date | leftEarly |

Note entry (`ops.<cid>.notes[]`): `{at, by, byName, headline (1-80 chars), text (0-300 chars, omitted when empty)}`.
Notes are never edited or deleted from the board. A note changes no step and no `statusAt`.

Size: a busy line collects 10-20 history entries of about 250 bytes. A booking stays far below
Firestore's 1 MiB document limit.

### 1.5 Timeline entries

Every press appends exactly one document to `confirmedBookings/{number}/timeline/{autoId}` in the same
transaction. Shape: the existing `{what, detail, by, at}` (`booking_repo.dart:43-48`) plus
`componentId`. `at` MUST be an ISO string: the booking page casts it with `as String?`
(`booking_detail.dart:902-940`). The booking page shows these entries in its HISTORY as
`when · what · detail — by` with no code change.

`what` names the line: `Trip <cid> › <words>` for transport, `Stay <cid> › <words>` for hotels.
`detail` is built from the parts below joined with ` · `, empty parts left out:

| Press | `what` | `detail` parts |
|---|---|---|
| Assign driver | `Trip c2 › Driver assigned` | driver name; driver phone; `<from> › <to>`; `<d MMM> <clock>` |
| Change driver | `Trip c2 › Driver changed` | `<new name> (was <old name>)`; new phone; route; day and clock |
| Remove driver | `Trip c2 › Back to Requested` | `Driver <old name> removed`; `Reason: <reason>` |
| Forward step | `Trip c2 › On the way` (`Picked up`, `Dropped`, `Completed`) | route; day and clock |
| Back one step | `Trip c2 › Back to <step label>` | `Reason: <reason>` |
| No-show | `Trip c2 › No-show` | `Reason: <reason>` |
| Undo no-show | `Trip c2 › No-show undone` | `Back to <step label>`; `Reason: <reason>` |
| Cancel | `Trip c2 › Cancelled` / `Stay c4 › Cancelled` | `Reason: <reason>`; `Was <supplier status label> with the supplier` |
| Undo cancel | `Trip c2 › Cancel undone` / `Stay c4 › Cancel undone` | `Back to <supplier status label>`; `Reason: <reason>` |
| Check in / out | `Stay c4 › Checked in` / `Stay c4 › Checked out` | `<hotel>, <city>`; guest name |
| Stay no-show | `Stay c4 › No-show` | `Reason: <reason>` |
| Left early | `Stay c4 › Left early` | `Left on <d MMM>`; `Reason: <reason>` |
| Undo (stay) | `Stay c4 › Check-in undone` (`Check-out undone`, `No-show undone`, `Left early undone`) | `Reason: <reason>` |
| Note | `Trip c2 › Note` / `Stay c4 › Note` | `<headline> — <text>` |

Example:

```json
{ "what": "Trip c2 › On the way",
  "detail": "Makkah · Rawdat Al Khair › Jeddah Airport · 8 Dec 14:50",
  "by": "sana.khalid@example.test", "at": "2026-12-08T11:15:02.120Z", "componentId": "c2" }
```

### 1.6 `settings/transportDrivers`

```json
{
  "drivers": [
    { "id": "d_m3x8k2", "name": "Naveed Akhtar", "phone": "+92 312 0000000",
      "vehicle": "Toyota HiAce", "active": true },
    { "id": "d_m3x8q9", "name": "Imran Yousaf", "phone": "+92 301 0000000",
      "vehicle": "Hyundai Staria", "active": false }
  ],
  "updatedAt": "2026-12-08T08:02:10.000Z",
  "updatedBy": "<an owner login, never printed>"
}
```

| Key | Type | Rule |
|---|---|---|
| `id` | string | `d_` + base-36 of the creation microseconds; unique in the list; never reused. |
| `name` | string 2-60, trimmed | required |
| `phone` | string, trimmed, at least 7 digits | required |
| `vehicle` | string ≤ 60 | optional, "usual vehicle" |
| `active` | bool | inactive drivers are not offered in Assign driver |

- Read: every enabled staff member (`isStaff()`, `firestore.rules:981`; the id is not in the public
  list at `firestore.rules:965-978`, so the internet cannot read it).
- Write: owner logins only (`isSuperAdmin()`, `firestore.rules:982`). The console offers the
  Manage drivers dialog only to them (C7).
- A missing document reads as an empty list. It is created by the first save.
- The document is written whole, inside a transaction that reads it first (section 3.9.4).

### 1.7 The five new transport fields

Appended to `kTransportSpec.fields` (`booking_spec.dart:435-443`) AFTER the six existing fields, in this
order, so every existing column of the Transport report keeps its position (`booking_reports.dart:456,482`):

```dart
    BookingField('driverName', 'Driver name',
        hint: 'Prints on the transport voucher.'),
    BookingField('airport', 'Airport',
        hint: 'Name or code, for example JED or Jeddah. The board uses it '
            'to know which clock the pick-up time is in.'),
    BookingField('terminal', 'Terminal', hint: 'For example 1, or North.'),
    BookingField('flightNo', 'Flight number', hint: 'For example SV 9739.'),
    BookingField('flightTime', 'Flight time',
        hint: 'HH:MM, local time at the airport, when the flight lands or '
            'leaves.'),
```

- All five are `BookingFieldKind.text`, `required: false`, `summary: false` (docs.md §1.3).
  Never `choice` (the editor would stamp the first option on old lines, `booking_detail.dart:1038-1039`).
- Keys are exact. `driverName` prints on the existing Driver row (`voucher-model.js:389`); `flightNo`
  matches the flight spec key (`booking_spec.dart:198`); none of the five is in the forbidden list
  of docs.md §2.3, and none has a voucher row, so none other than `driverName` prints.
- Both forms render them with no other change (`booking_service_form.dart:96-145`,
  `booking_detail.dart:1170`).
- Example of a stored transport line after the change:

```json
{
  "id": "c1", "kind": "transport", "status": "confirmed",
  "supplierName": "Al Rayyan Transport", "supplierRef": "ART-5521",
  "startAt": "2026-12-08T11:00:00.000Z", "endAt": "2026-12-08T12:30:00.000Z",
  "tzLabel": "PKT", "pax": 0, "costPkr": 0, "sellPkr": 0, "deadlines": [],
  "fields": {
    "vehicle": "GMC Yukon XL", "route": "JED Airport - Makkah", "pax": "6",
    "pickupPoint": "Jeddah Airport", "dropPoint": "Makkah · Al Safa Heights",
    "driverContact": "+92 312 0000000", "driverName": "Naveed Akhtar",
    "airport": "JED", "terminal": "1", "flightNo": "SV 9739", "flightTime": "15:30",
    "serviceDate": "2026-12-08", "pickupTime": "16:00", "dropoffTime": "17:30"
  }
}
```

Visible side effects, all intended and told to the owner: the register's "Details" cell gains these
keys when the line is next saved (content only, `booking-mirror.js:361-371`); the Transport report
gains five columns at its end; the CRM's hidden search column finds a flight number or a driver
(`admin_booking_crm.dart:855-867`).

Copying a booking in "Add booking" (the row's `Duplicate`, and `Save & Duplicate`) MUST NOT carry the
driver to the next customer (S8). A copied driver would show the new trip as Driver assigned, keep it
out of the no-driver alert and print another trip's driver on its voucher. So `_duplicateFrom` loads
`{...c.fields}..remove('driverName')..remove('driverContact')` instead of `c.fields`, and the
`Save & Duplicate` branch (`after == _After.keep`) reloads `_inputs.values()` without the same two keys
after the save (`BookingFieldInputs._load` sets every spec field from the map, so a missing key clears
its box, `booking_service_form.dart:39-60`). Airport, terminal, flight number and flight time ARE kept:
the next booking of a group usually shares the flight, none of them prints, and the board shows them so
a wrong one is visible. This changes one existing behaviour (today a copy also keeps the driver phone)
and is told to the owner (R21). The pinned lines of `test/booking_days_local_test.dart:281-295` and
`test/booking_transfer_clock_test.dart:420-423` stay as they are.

### 1.8 Model change: `ConfirmedBooking.ops`

In `lib/data/models/booking_crm.dart`, exactly as `vouchers` is handled:

```dart
  /// Board state for each line, keyed by component id: what the
  /// Transport dispatch and Hotel check-ins boards record
  /// (`ops.<componentId>`).
  ///
  /// Written ONLY by the boards, with field-path updates inside a
  /// transaction (features/admin/ops/ops_writer.dart). It is read by
  /// [fromMap] and carried by [copyWith], and it is NEVER written by
  /// [toMap]: `save()` merges, so a key the client does not write cannot
  /// be erased or reverted by any console save — this build's, an older
  /// build's, or a service editor opened an hour ago.
  final Map<String, dynamic> ops;
```

- Constructor: `this.ops = const {},` (after `this.vouchers = const {},`).
- `fromMap`: `ops: m['ops'] is Map ? Map<String, dynamic>.from(m['ops'] as Map) : const {},`
  The cast form `m['ops'] as Map?` MUST NOT be used: `ops` is client-writable and unvalidated, and one
  document holding a non-map `ops` would throw inside the shared 300-booking stream and take down the
  CRM, the dashboard and the sidebar for every user (data C3). A test feeds `ops: 'x'`, `ops: 3` and
  `ops: [1]` and expects an empty map.
- `copyWith`: carried, never a parameter: `ops: ops,` next to `vouchers: vouchers,` (`booking_crm.dart:1139-1141`).
- `toMap`: unchanged. A source guard fails the build if `'ops'` ever appears in either `toMap()` body.
- `BookingComponent` is not changed.
- `check_deadfields` is not affected: it only checks fields serialised as `'name': value`
  (`check_deadfields.mjs:100-104`), and `ops` is not.

### 1.9 How every value is shown

Transport (the card is section 5.3.1; the table section 5.3.2; the dialog section 5.4.1):

| Value | Shown as | Source and rule |
|---|---|---|
| Pick-up time | `16:00` in `AppType.price()`; amber `Time not set` when none | voucher clock (3.1). |
| Its clock | label above the time: `Pick-up` (Saudi zone), `Pick-up · Pakistan time`, `Pick-up · UAE time`; when the voucher day is not the board day, the local date is added: `Pick-up · Pakistan time · Wed 9 Dec` (only Pakistan and UAE pick-ups just after their midnight can differ) | zone (3.1), `boardDay` (3.1.7). |
| Route | two lines `<pickupPoint> ›` / `<dropPoint>`; one line `<route>` when both places are empty | `fields`. A missing side shows `—`. |
| Flight | `SV 9739 · arrives 15:30 · Terminal 1` | `flightNo`; `arrives`/`departs` from where the airport is (3.1.6); `flightTime` as typed when it is not `H:MM`/`HH:MM`; terminal `1` → `Terminal 1`, other text as typed. Missing parts are left out with their `·`. |
| No flight | muted `Hotel to hotel · no flight` when no airport and no place mentions an airport; amber `Flight number not entered yet` when an airport is set or mentioned but `flightNo` is empty | |
| Lead passenger | `Tariq Mahmood · 6 passengers` (`1 passenger`; count left out when unknown) | `customerName`; count = `int.tryParse(fields.pax)` else `component.pax` when > 0 (data.md R10). |
| Vehicle | `GMC Yukon XL` | `fields.vehicle` as typed. |
| Driver | bold name, phone on a second muted line, copy button | `fields.driverName`, `fields.driverContact`. |
| Driver phone only (C9) | the phone in bold with its copy button, then amber `Add the driver's name`; when the trip's history named a driver whose name is no longer on the line, amber `Driver name removed by a booking edit` instead (S10) | `driverContact` with at least 7 digits and no `driverName`. |
| No driver | amber block `No driver assigned` (Requested); when the history named a driver that a booking edit removed, a second line `<name> was removed by a booking edit`; muted `No driver was assigned` (closed without driver) | |
| Supplier status | grey pill `COMPANY: ON REQUEST`, `COMPANY: DRAFT`, `COMPANY: WAITLISTED` beside the step chip (the trip dialog's own words, `Transport company` and `Status with the company`, as the approved proposal names it; never a bare `ON REQUEST` next to the step `REQUESTED`, S22); nothing when confirmed | `component.status`. |
| Booking stage | grey pill `BOOKING ON HOLD`, `BOOKING COMPLETED`, `BOOKING CANCELLED` | `stage` when onHold/completed/cancelled. |
| Note | amber block: headline, text, `Note by Sana K. · 13:50` | latest of `ops.notes`. |
| Reason | red block `Cancelled` / `No-show` / `Booking cancelled` + reason | `ops.reason`, or `cancellation.reason` for a cancelled booking. |
| Stamp | `Marked on the way by Sana K. · 14:15` | section 3.3.4. |
| Reference | `MF-BKG-261208-123456` | booking number. |

Hotel (table section 5.6.1, card 5.6.2, dialog 5.7.1):

| Value | Shown as | Source and rule |
|---|---|---|
| Guest | `Imtiaz Rana` | `customerName` (`—` when empty). |
| Guests | `3 guests` / `1 guest` / `Guests not recorded` | `adults + children` parsed from strings or ints; else `component.pax` when > 0. |
| Hotel, city | `Dar Al Noor` / `Makkah` | `fields.hotelName`, else `supplierName` (as the voucher, `booking-voucher.js:398-400`); `fields.city`. |
| Room and meals | `Triple × 1` / `Breakfast` | `roomType` × `rooms`; `Room × 2` when no type; `Triple` when no count; meal plan as stored (it may be an editor default, data.md P3). |
| Stay | `Mon 7 Dec to Sat 12 Dec` (`7 Dec to 12 Dec` when W ≤ 1124, 5.1) / `5 nights` | Pakistan dates of `startAt`/`endAt`; nights = days between; `—` when no check-out. |
| Confirmation no. | `DAN-000002`; amber chip `None yet` (table); muted `None yet` + amber `No confirmation number` chip at the top (card) | `supplierRef.trim()`. |
| Step | chip, with `by Sana K. · 14:10` under it | section 2.3. |
| Supplier status | grey pill `SUPPLIER: DRAFT` or `SUPPLIER: WAITLISTED` only; never `ON REQUEST`, which Reserved already says (S22) | `component.status`. |
| Late check-in date | the check-in date in amber, weight 600 | Not marked (3.6.3). |
| Actual moments | dialog only: `Checked in Tue 8 Dec, 14:10 by Sana K.` | `checkedInAt`, `checkedOutAt`, Pakistan clock. |

Time of stamps: transport stamps in Saudi time (the board's clock, as the picture: stamps before the
14:20 Saudi "now"); hotel stamps in Pakistan time (the board's calendar). Format: `HH:mm` when on the
board's today, else `d MMM, HH:mm`. Every stamp has a tooltip with the full form:
`Tue 8 Dec 2026, 14:15 Saudi time (16:15 Lahore)`.

### 1.10 Value hygiene

- Every date written by the boards is an ISO-8601 UTC string from `DateTime.now().toUtc().toIso8601String()`.
  Never `FieldValue.serverTimestamp()` (data.md §8 point 7).
- Every text typed by staff is trimmed. Reasons: 3-140 characters. Note headline: 1-80. Note text: ≤ 300.
  Driver name: 2-60. Phone: at least 7 digits among `0-9`, allowed characters `+ - ( ) space`.
- Nothing the boards write goes into `fields` except `driverName` and `driverContact`.
  Never `fields.notes` (prints on the voucher, `voucher-model.js:474`).
- `ops` keys are addressed with `FieldPath(['ops', cid, leaf])`, never with a dotted string, so an odd
  component id cannot be misread as a path (data.md §8 point 6).

---

## 2. State machines

Who: every press below needs `staffCan(me, 'bookings.update')` (L12; `permissions.dart:467-487`).
Without it the board is view only: no press buttons anywhere, and the line
`View only — changes need "bookings.update".` (the CRM's wording, `admin_booking_crm.dart:382`).
Manage drivers additionally needs an owner login (C7). The rules enforce `bookings.update` again on
the server (`firestore.rules:1078-1093`).

### 2.1 Transport steps and how a step is derived

| Step | id | Tier | Chip (`StatusChip`) | Stored as |
|---|---|---|---|---|
| Requested | `requested` | Open | `followUp` (amber) | derived |
| Driver assigned | `driverAssigned` | Open | `draft` (grey) | derived |
| On the way | `onTheWay` | Open | `sent` (blue) | `ops.status` |
| Picked up | `pickedUp` | Open | `sent` (blue) | `ops.status` |
| Dropped | `dropped` | Finished or closed | `confirmed` (green) | `ops.status` |
| Completed | `completed` | Finished or closed | `confirmed` (green) | `ops.status` |
| Cancelled | `cancelled` | Finished or closed | `cancelled` (red) | line `status` / booking `stage` |
| No-show | `noShow` | Finished or closed | `cancelled` (red) | `ops.status` |
| Declined | `declined` | Finished or closed, shown in the Cancelled column | `cancelled` (red), text `Declined` | line `status` |

`deriveTripStep(booking, line, ops)`, first match wins:

1. `booking.stage == cancelled` → `cancelled` (reason block `Booking cancelled` + `cancellation.reason`).
2. `line.status == cancelled` → `cancelled`.
3. `line.status == declined` → `declined`.
4. `ops.status ∈ {onTheWay, pickedUp, dropped, completed, noShow}` and (`ops.day` absent or equal to
   the line's voucher day) → that step. A stored step whose `ops.day` differs is ignored (the trip was
   moved on the booking after it was marked, C14); the view records it as
   `rescheduledFrom = (step, ops.day)` for the stamp (3.3.4).
5. `fields.driverName.trim()` not empty → `driverAssigned`.
6. `hasDriverPhone(fields.driverContact)` (at least 7 digits among `0-9`) → `driverAssigned`, with
   `driverPhoneOnly = true` (C9).
7. otherwise → `requested`.

Supplier status `draft`, `requested`, `waitlisted` do not change the step; they add the grey pill
`COMPANY: DRAFT` / `COMPANY: ON REQUEST` / `COMPANY: WAITLISTED` (L4, S22).

`hasDriverPhone(s) = count of characters of s in '0'..'9' >= 7`. The same function exists in JS
(`ops-time.js`); the fixture's `needsDriver` cases pin both. A contact such as `N/A` or `-` is no
driver.

### 2.2 Transport transitions

Buttons: "card" = the one button on the card (and the List row); "dialog" = inside the trip dialog.
Every press is refused with plain words when the precondition fails (section 2.6).
Ops-only presses do not bump `updatedAt`; line presses do, and write it as the press moment itself
(the same instant as the history entry's `at`, 3.9.2). Every state-changing press (all rows except T16)
also writes `ops.<cid>.day` = the line's voucher day (C14).

| # | From | To | Button text (where) | Reason | Writes | Timeline `what` |
|---|---|---|---|---|---|---|
| T1 | Requested (no name, no driver phone) | Driver assigned | `Assign driver` (card, dark; dialog primary) → Assign dialog → `Assign driver` | no | Line press: `fields.driverName` and `fields.driverContact` from the choice; every choice carries a phone (S9), so a stored contact is replaced only by a real one. `ops`: `day`, `statusAt/By/ByName`, delete `reason`, history `assignDriver` with `prevDriverName ''`, `prevDriverContact` = old contact (a junk value such as `N/A` is kept there). | `Trip c2 › Driver assigned` |
| T2 | Driver assigned (with a name, or phone only) or On the way | same step | `Change driver` (dialog) → Assign dialog titled `Change the driver` → `Change driver`; on a phone-only trip the button is `Add the driver's name` → the same dialog titled `Add the driver's name`, the stored phone pre-filled and a saved or recent driver with the same phone digits pre-selected → `Save driver` | no | Line press: new name and phone. `ops`: `day`, stamp, history `changeDriver` with previous name and phone. Refused if the driver on the fresh line (name and phone digits) is not the one the dialog showed. | `Trip c2 › Driver changed` |
| T3 | Driver assigned | Requested | `Remove driver` (dialog) | yes | Line press: remove `driverName` and `driverContact` from `fields`. `ops`: stamp, history `unassignDriver` with the removed name and phone. | `Trip c2 › Back to Requested` |
| T4 | Driver assigned | On the way | `Mark on the way` (card, white; dialog primary) | no | Ops-only: `status = onTheWay`, stamp, delete `reason`, history `advance`. | `Trip c2 › On the way` |
| T5 | On the way | Picked up | `Mark picked up` (card; dialog) | no | Ops-only: `status = pickedUp` … | `Trip c2 › Picked up` |
| T6 | Picked up | Dropped | `Mark dropped` (card; dialog) | no | Ops-only: `status = dropped` … | `Trip c2 › Dropped` |
| T7 | Dropped | Completed | `Mark completed` (card; dialog) | no | Ops-only: `status = completed` … | `Trip c2 › Completed` |
| T8 | On the way | Driver assigned | `Back to Driver assigned` (dialog) | yes | Ops-only: delete `status`, stamp, delete `reason`, history `back`. | `Trip c2 › Back to Driver assigned` |
| T9 | Picked up | On the way | `Back to On the way` (dialog) | yes | Ops-only: `status = onTheWay` … history `back`. | `Trip c2 › Back to On the way` |
| T10 | Dropped | Picked up | `Back to Picked up` (dialog) | yes | as T9 with `pickedUp` | `Trip c2 › Back to Picked up` |
| T11 | Completed | Dropped | `Back to Dropped` (dialog) | yes | as T9 with `dropped` | `Trip c2 › Back to Dropped` |
| T12 | Driver assigned or On the way | No-show | `Mark no-show` (dialog, red text) | yes | Ops-only: `status = noShow`, `reason`, stamp, history `noShow`. | `Trip c2 › No-show` |
| T13 | No-show | the step before it | `Undo no-show` (dialog) | yes | Ops-only: the `from` of the latest history entry whose `to == noShow`: `onTheWay` → `status = onTheWay`; `driverAssigned` → delete `status`. Delete `reason`. History `undo`. If no such entry: delete `status` (the step falls back to Driver assigned or Requested). | `Trip c2 › No-show undone` |
| T14 | Requested, Driver assigned or On the way | Cancelled | `Cancel trip` (dialog, red text) | yes | Line press: `components[i].status = cancelled`; roll-ups recomputed. `ops`: `reason`, stamp, history `cancel` with `prevLineStatus` = the supplier status before. `ops.status` is left as it was. | `Trip c2 › Cancelled` |
| T15 | Cancelled (by the board), and nothing saved the booking since | the step it had | `Undo cancel` (dialog) | yes | Line press: `components[i].status = prevLineStatus` of the latest `cancel` entry, only if it is one of `draft`, `requested`, `confirmed`, `waitlisted`, and only while the booking's `updatedAt` is still the `at` of that entry (the cancel wrote both, 3.9.2). A later save of the booking, for example a form un-cancel and re-cancel, makes the old entry stale (data C2). `ops`: delete `reason`, stamp, history `undoCancel` with `restoredLineStatus`. The step then falls back to whatever `ops.status`/driver say. | `Trip c2 › Cancel undone` |
| T16 | any step, open or closed | same | `Add a note` (dialog) | headline required | Ops-only: `notes` arrayUnion. No stamp change. | `Trip c2 › Note` |

Not offered, on purpose:
- No forward step from Completed; no Change driver from Picked up or later; no Cancel from Picked up or later
  (the trip happened); no No-show from Requested (nobody went).
- A line cancelled on the booking form (no `cancel` entry in `ops.history`) or a Declined line: no
  Undo; the dialog says `Cancelled on the booking. Change it there.` / `The supplier declined this
  service. Change it on the booking.` and offers `Open booking`. A board cancel followed by any save of
  the booking (T15's condition fails): no Undo; the dialog says `The booking was changed after this
  cancel, so the board cannot undo it safely. Change it on the booking.` and offers `Open booking`.
- A booking whose stage is Cancelled: every line is Cancelled with the reason `Booking cancelled`;
  only `Add a note` and `Open booking` are offered. Un-cancelling a booking stays where it is
  (it needs `bookings.cancel`, `booking_detail.dart:143-153`).

### 2.3 Hotel steps and how a step is derived

| Step | id | Chip | Stored as |
|---|---|---|---|
| Reserved | `reserved` | `draft` (grey) | line `status` draft / requested / waitlisted |
| Confirmed | `confirmed` | `sent` (blue) | line `status` confirmed |
| Checked in | `checkedIn` | `confirmed` (green) | `ops.status` |
| Checked out | `checkedOut` | `draft` (grey) | `ops.status` |
| No-show | `noShow` | `cancelled` (red) | `ops.status` |
| Left early | `leftEarly` | `followUp` (amber) | `ops.status` |
| Cancelled | `cancelled` | `cancelled` (red) | line `status` / booking `stage` |
| Declined | `declined` | `cancelled` (red), text `Declined` | line `status` |

`deriveStayStep(booking, line, ops)`, first match wins:

1. `booking.stage == cancelled` → `cancelled`.
2. `line.status == cancelled` → `cancelled`.
3. `line.status == declined` → `declined`.
4. `ops.status ∈ {checkedIn, checkedOut, noShow, leftEarly}` and (`ops.day` absent or equal to the
   stay's check-in day) → that step. Otherwise the stored step is ignored and recorded as
   `rescheduledFrom` (C14).
5. `line.status == confirmed` → `confirmed`.
6. otherwise (draft, requested, waitlisted) → `reserved`; the pill shows `SUPPLIER: DRAFT` or
   `SUPPLIER: WAITLISTED`, and nothing for `requested`, because Reserved already says "on request" (S22).

"Not marked" (Reserved or Confirmed) is the family `{reserved, confirmed}` (C8).

### 2.4 Hotel transitions

`todayPk` is today's Pakistan date; `in`/`out` are the stay's Pakistan check-in and check-out days.
Every state-changing press (all rows except H11) also writes `ops.<cid>.day = in` (C14).

| # | From | To | Button text (where) | Allowed when | Reason | Writes | Timeline `what` |
|---|---|---|---|---|---|---|---|
| H1 | Reserved or Confirmed | Checked in | `Mark checked in` (row/card: dark if overdue, else white; dialog primary) | `in ≤ todayPk` | no | Ops-only: `status = checkedIn`, `checkedInAt = now`, stamp; delete `reason`, `checkedOutAt`, `leftOn`; history `checkIn`. Allowed with no confirmation number (Decision 3; the amber stays). | `Stay c4 › Checked in` |
| H2 | Checked in | Checked out | `Mark checked out` (row/card; dialog primary) | always | no | Ops-only: `status = checkedOut`, `checkedOutAt = now`, stamp, history `checkOut`. When `todayPk < out` a confirm dialog asks first (5.7.4). | `Stay c4 › Checked out` |
| H3 | Reserved or Confirmed | No-show | `Mark no-show` (dialog, red text) | `in ≤ todayPk` | yes | Ops-only: `status = noShow`, `reason`, stamp, history `noShow`. | `Stay c4 › No-show` |
| H4 | Reserved or Confirmed | Cancelled | `Cancel stay` (dialog, red text) | always | yes | Line press: `components[i].status = cancelled`; `ops`: `reason`, stamp, history `cancel` with `prevLineStatus`. | `Stay c4 › Cancelled` |
| H5 | Checked in | Left early | `Mark left early` (dialog) | always | yes, plus the leaving date | Ops-only: `status = leftEarly`, `leftOn`, `reason`, stamp, history `leftEarly`. `leftOn` must satisfy `in ≤ leftOn ≤ min(todayPk, out − 1 day)` (when there is no `out`: `≤ todayPk`). | `Stay c4 › Left early` |
| H6 | Checked in | Reserved or Confirmed | `Undo check-in` (dialog) | always | yes | Ops-only: delete `status`, `checkedInAt`; stamp; history `undo`. | `Stay c4 › Check-in undone` |
| H7 | Checked out | Checked in | `Undo check-out` (dialog) | always | yes | Ops-only: `status = checkedIn`; delete `checkedOutAt`; stamp; history `undo`. | `Stay c4 › Check-out undone` |
| H8 | No-show | Reserved or Confirmed | `Undo no-show` (dialog) | always | yes | Ops-only: delete `status`, `reason`; stamp; history `undo`. | `Stay c4 › No-show undone` |
| H9 | Left early | Checked in | `Undo left early` (dialog) | always | yes | Ops-only: `status = checkedIn`; delete `leftOn`, `reason`; stamp; history `undo`. | `Stay c4 › Left early undone` |
| H10 | Cancelled (by the board), and nothing saved the booking since | Reserved or Confirmed | `Undo cancel` (dialog) | always | yes | Line press: restore `prevLineStatus` as T15, under T15's condition (data C2). | `Stay c4 › Cancel undone` |
| H11 | any | same | `Add a note` (dialog) | always | headline | Ops-only: `notes` arrayUnion. | `Stay c4 › Note` |

Nothing changes when a date passes (Decision "Nothing changes by itself"). An unmarked stay keeps
its step and gets a flag (3.6.3) until someone marks it Checked in, No-show or Cancelled.

### 2.5 Booking stages and supplier statuses

| Case | Transport board | Hotel board |
|---|---|---|
| Stage `cancelled` | Every line shows Cancelled, pill `BOOKING CANCELLED`, reason block `Booking cancelled` + `cancellation.reason`. Counted as cancelled. Only Add a note and Open booking. | Same: Cancelled, closed group, no buttons. |
| Stage `onHold` | Shown normally with pill `BOOKING ON HOLD`; all presses allowed. The server's no-driver alert stays silent for it (dormant stages, `booking-alerts.js:35-36`). | Shown normally with the pill; presses allowed; no morning alert. |
| Stage `completed` | Shown normally with pill `BOOKING COMPLETED`; presses allowed (records can be closed). No alert. | Same. |
| Other stages | Normal. | Normal. |
| Line `draft` / `requested` / `waitlisted` | Step by 2.1; grey pill `COMPANY: …`. | Step Reserved; grey pill `SUPPLIER: …` only for `draft` and `waitlisted`. |
| Line `confirmed` | No pill. | Step Confirmed. |
| Line `declined` | Step Declined in the Cancelled column, red chip `Declined`, no presses except a note. | Step Declined, closed group, no presses except a note. |
| Line `cancelled` | Step Cancelled. Undo only if cancelled by the board. | Same. |

### 2.6 Preconditions and the conflict wording

Every press carries the state the screen showed. Inside the transaction `planOps()` re-derives the step
from the fresh document and returns `Refused(message)` (it never throws; the writer raises
`OpsConflict(message)` only after the transaction has returned, 3.9.2), when:

| Check | Message (verbatim; `{…}` filled) |
|---|---|
| Booking document missing | `Booking {number} no longer exists. Nothing was saved.` |
| Line missing | `This service is no longer on booking {number}. Nothing was saved.` |
| Booking stage is cancelled (any press except a note) | `This booking was cancelled. Nothing was saved.` |
| Trip step differs from the one shown | `This trip changed while you were looking. It is now {Step}{ — Sana K. · 14:12}. Nothing was saved.` |
| Stay left the "not marked" family, or its step differs | `This stay changed while you were looking. It is now {Step}{ — Sana K. · 14:12}. Nothing was saved.` |
| Driver differs from the one shown (Change / Remove driver; name and phone digits compared) | `The driver on this trip changed while you were looking. It is now {name, or the phone, or "no driver"}. Nothing was saved.` |
| Undo cancel after a later save of the booking (data C2) | `The booking was changed after this cancel, so the board cannot undo it safely. Change it on the booking.` |
| A driver choice without a phone (the dialogs prevent it) | `Write a phone number with at least 7 digits.` |
| Check-in or no-show before the check-in day | `Check-in can be marked from {Mon 7 Dec}. Nothing was saved.` |
| Left early date out of range | `Choose a leaving date from {Mon 7 Dec} to {Thu 10 Dec}. Nothing was saved.` |
| Undo cancel without a board cancel entry, or the stored status is not one of the four allowed | `This {trip|stay} was cancelled on the booking itself, so the board cannot tell what it was before. Change it on the booking.` |
| Same driver chosen again | `That driver is already on this trip.` |
| Missing reason (the dialogs prevent it) | `Write a short reason first.` |

The ` — Sana K. · 14:12` part appears when `ops.statusAt` is newer than the screen's copy; times use the
board's zone (1.9). `runBoardPress` shows these messages in a plain (not red) snackbar; a
`permission-denied` failure shows `Your account cannot change bookings ("bookings.update"). Ask an
admin to grant it under User Management.`, except on a saved-drivers write, where it shows
`Only the owner can change the saved drivers.` (S21); any other failure shows `runGuarded`'s own red
`Failed: <error>` (`admin_ui.dart:943-970`), with the original error, never a wrapped JavaScript one,
so the console keeps one failure grammar.

### 2.7 Which presses a day allows

- Transport: `Assign driver`, `Change driver`, `Add the driver's name`, `Remove driver`, `Cancel trip`,
  `Add a note`, back steps and undos are allowed on any day. The movement steps (T4-T6) and
  `Mark no-show` are shown only when the trip's board day (3.1.7) is on or before today in Saudi Arabia,
  or the pick-up moment is less than 6 hours away (a 00:30 pick-up tomorrow can be "on the way" at
  23:50 today). `Mark completed` is always allowed. On a future day the card shows no button instead of
  a movement button.
- Hotel: H1 and H3 only from the check-in day (Pakistan calendar). Everything else any day.
- Past days keep every allowed button, so records can be closed late.

---

## 3. Algorithms

All functions in this section are pure (no Flutter, no Firestore) unless they say otherwise.
Dart names are given; the JS twins (section 4.5) use the same names in camelCase JS.

### 3.1 Days, zones, the voucher clock and the pick-up moment

#### 3.1.1 Civil dates and today

```
offset(PK) = 5 h; offset(AE) = 4 h; offset(SA) = 3 h          // fixed, no daylight saving
civilDateOf(instantUtc, offsetH) = Y-M-D of (instantUtc + offsetH hours), read as UTC fields
clockOf(instantUtc, offsetH)     = HH:MM of (instantUtc + offsetH hours), two digits each
saudiToday(nowUtc)    = civilDateOf(nowUtc, 3)       // transport board "Today"
pakistanToday(nowUtc) = civilDateOf(nowUtc, 5)       // hotel board "Today", server stay check
day.startUtc(offsetH) = DateTime.utc(y, m, d) - offsetH hours
```
`OpsDay.tryParse` accepts only `^\d{4}-\d{2}-\d{2}$` and a real calendar date (round trip through
`DateTime.utc` must give the same Y-M-D). `now` always comes from `opsClockProvider` so tests can pin it.

#### 3.1.2 The zone of a trip

```
TEXTS = [ (airport, 'airport'), (pickupPoint, 'pickupPoint'), (route, 'route'), (dropPoint, 'dropPoint') ]

zoneOf(fields):
  for (key, source) in TEXTS:                      // the Airport field first: it is the one place
    t = collapseWhitespace(trim(String(fields[key] ?? '')))   // the form promises decides the clock (S6)
    if t is empty: continue
    hit = bestPlace(t, codesInAnyCase: source == 'airport')
    if hit != null: return (zone: hit.zone, source: source)
  return (zone: SA, source: 'default')

bestPlace(t, codesInAnyCase):
  hits = []                                        // every (index, zone) found in t
  for zone in [PK, AE, SA]:
    for w in WORDS[zone]:                          // lower case, may hold one space
      i = boundedIndexOf(lowercase(t), w)
      if i >= 0: hits.add((i, zone))
    for c in CODES[zone]:                          // three capitals
      hay = codesInAnyCase ? uppercase(t) : t
      i = boundedIndexOf(hay, c)
      if i >= 0: hits.add((i, zone))
  if hits is empty: return null
  away = hits where zone in {PK, AE}               // a Pakistan or UAE place beats a Saudi word in the
  pool = away is empty ? hits : away               // same text: "Madina Town, Faisalabad",
  return the hit of pool with the smallest i,      // "Hotel Madina, Lahore" (S6); Saudi is the default
         ties broken in the order PK, AE, SA       // anyway

boundedIndexOf(hay, needle) = first i where hay[i ..] starts with needle,
    and (i == 0 or hay[i-1] is not an ASCII letter),
    and (i + len(needle) == len(hay) or hay[i + len(needle)] is not an ASCII letter); else -1
```

The tables (identical in Dart and JS; the shared fixture lists them and both suites compare their own
table with it, section 6.2):

| Zone | Words (lower case) | Codes |
|---|---|---|
| PK, UTC+5 | `lahore`, `karachi`, `islamabad`, `rawalpindi`, `peshawar`, `multan`, `sialkot`, `faisalabad`, `quetta`, `gwadar`, `sukkur`, `gujranwala`, `bahawalpur`, `abbottabad`, `murree`, `gilgit`, `skardu`, `sahiwal`, `sargodha`, `mardan`, `jhelum`, `gujrat`, `okara`, `kasur`, `sheikhupura`, `rahim yar khan`, `dera ghazi khan`, `dera ismail khan`, `hyderabad`, `larkana`, `nawabshah`, `mirpur`, `muzaffarabad`, `chiniot`, `jhang`, `khanewal`, `vehari`, `attock`, `chakwal`, `mianwali`, `kohat`, `bannu`, `swat`, `mingora`, `nowshera`, `mandi bahauddin`, `hafizabad`, `wazirabad`, `kharian`, `pakpattan`, `taxila`, `allama iqbal`, `jinnah international`, `dha`, `gulberg`, `johar town`, `bahria town`, `model town`, `clifton`, `cantt` | `LHE`, `KHI`, `ISB`, `PEW`, `MUX`, `SKT`, `LYP`, `UET`, `GWD`, `SKZ`, `RYK`, `BHV`, `DEA`, `GIL`, `KDU`, `TUK`, `WNS`, `DSK`, `CJL`, `PJG`, `MJD` |
| AE, UTC+4 | `dubai`, `abu dhabi`, `sharjah`, `ajman`, `ras al khaimah`, `fujairah`, `al ain`, `deira`, `bur dubai`, `jumeirah` | `DXB`, `DWC`, `AUH`, `SHJ`, `RKT`, `FJR`, `AAN` |
| SA, UTC+3 | `jeddah`, `jedda`, `makkah`, `mecca`, `makka`, `madinah`, `medina`, `madina`, `taif`, `riyadh`, `dammam`, `khobar`, `abha`, `yanbu`, `tabuk`, `alula`, `al ula`, `aziziyah`, `aziziya`, `ajyad`, `misfalah`, `al haram`, `nabawi`, `quba` | `JED`, `MED`, `TIF`, `RUH`, `DMM`, `AHB`, `YNB`, `TUU`, `ULH`, `ELQ` |

Rules behind the tables: country names are left out on purpose ("Pakistan House", "Saudi German
Hospital" and "UAE Exchange" are names, not places); codes count only in capitals outside the
Airport field, so "med center" is not Madinah; inside the Airport field codes count in any case
("isb"). Words that also name places elsewhere are left out ("Defence Road" is in Abu Dhabi, "Al Nahda"
in Riyadh and Dubai). Inside one text a Pakistan or UAE place beats a Saudi word, because Pakistani
addresses often carry a holy-city name ("Madina Town, Faisalabad", "Makkah Colony", "Hotel Madina,
Lahore") while Saudi pick-up texts rarely carry a Pakistani city; between Pakistan and UAE the earliest
wins. The Saudi words still matter: they turn a `default` zone into a named one, so the dialog and the
alert do not call a known Saudi place a guess (S11). Nothing recognised means Saudi (L6), and the trip
dialog and the bell alert then say the zone was guessed (5.4.1, 3.11). A new word goes into both tables
and the fixture together.

#### 3.1.3 The voucher clock (pick-up)

This is exactly what the transport voucher prints (`booking-voucher.js:110, 138-171, 336-365`), with
text that does not parse ignored (C2):

```
voucherPickup(line):
  f = line.fields
  sd = trim(String(f.serviceDate ?? ''))
  if OpsDay.tryParse(sd) != null:                          // text mode (saved since 8 Dec 2026)
    pt = trim(String(f.pickupTime ?? ''))
    clock = pt matches ^([01]\d|2[0-3]):[0-5]\d$ ? pt : null
    return (day: sd, clock: clock, fromText: true)
  if line.startAt != null:                                 // instant mode (older lines)
    day = civilDateOf(startAt, 5)
    hhmm = clockOf(startAt, 5)
    return (day: day, clock: hhmm == '00:00' ? null : hhmm, fromText: false)
  return (day: null, clock: null, fromText: false)
```
- The trip's voucher day is `day` (L6). A line with no day is on no board day (section 5.8 counts
  them). The board day is 3.1.7.
- `clock == null` means "Time not set": no countdown, no urgent outline, sorted first in its column.

#### 3.1.4 The pick-up moment

```
instantAt(day, clock, zone) = DateTime.utc(y, m, d, hh, mm) - offset(zone)
pickupAt(line) = clock == null ? null : instantAt(day, clock, zoneOf(line.fields).zone)
```
Examples (all in the shared fixture): text `2026-12-08` `16:00` at Jeddah Airport → 13:00Z;
an older line with `startAt` 09:30Z (Lahore desk, 14:30 PKT) at a Makkah hotel → 14:30 Saudi = 11:30Z;
an older line at DXB with `startAt` 05:00Z → 10:00 UAE = 06:00Z.

#### 3.1.5 The drop-off

```
voucherDropoff(line, pick):
  f = line.fields
  if pick.fromText:
    dt = trim(String(f.dropoffTime ?? ''))
    if dt matches ^HH:MM$                → (day: pick.day, clock: dt, text: dt)
    if dt matches ^(YYYY-MM-DD) (HH:MM)$ → (day: g1, clock: g2, text: '<d MMM of g1>, <g2>')   // '9 Dec, 02:15'
    else                                 → none
  else if line.endAt != null:
    d = civilDateOf(endAt, 5); hh = clockOf(endAt, 5)
    if hh == '00:00' → none
    text = (d == pick.day) ? hh : '<d MMM of d>, <hh>'
    → (day: d, clock: hh, text: text)
  else → none
dropoffAt(line) = none ? null : instantAt(day, clock, zoneOf(line.fields).zone)   // the pick-up's zone
```

#### 3.1.6 Flight row words

```
mentionsAirport(text): text contains, word-bounded and ignoring case, 'airport', 'arrivals' or 'terminal';
                       or the Airport field's own text (when not empty); or any code of 3.1.2 in capitals
direction: mentionsAirport(pickupPoint) and not mentionsAirport(dropPoint) → 'arrives'
           mentionsAirport(dropPoint) and not mentionsAirport(pickupPoint) → 'departs'
           otherwise → no word
flightTime shown: H:MM or HH:MM is shown as HH:MM; anything else as typed
terminal shown:  ^\d+[A-Za-z]?$ → 'Terminal <t>'; anything else as typed
flight row = join(' · ', [flightNo, (direction == null ? flightTime : '<direction> <flightTime>'), terminal])
```

#### 3.1.7 The board day of a trip (C10)

```
boardDay(t) = t.pickupAt != null ? civilDateOf(t.pickupAt, 3)   // the Saudi date of the pick-up moment
                                 : t.day                         // no time set: the voucher day
```
- Only Pakistan pick-ups between 00:00 and 01:59 PKT and UAE pick-ups between 00:00 and 00:59 UAE time
  have a board day one day before their voucher day; for every other trip the two are equal.
- The card's clock label then adds the local date (`Pick-up · Pakistan time · Wed 9 Dec`, 1.9); the
  dialog's Pick-up row always shows the local date.
- `tripsOn(bookings, D)` keeps the trips whose `boardDay == D`. The figures, the columns, the List view
  and the timeline lanes all read that set, so every trip with a time lies inside its board's Saudi
  axis (3.5).
- The voucher day stays the trip's day for everything that is not placement: stamps, `ops.<cid>.day`,
  the alert key and the no-time rule.

### 3.2 "Starts in" labels and the 2-hour amber rule

```
minutesUntil(at, now) = floor((at - truncateToMinute(now)) / 1 minute)     // may be negative

durationWords(m):  m == 0 → 'less than 1 min'
                   m < 60 → '<m> min'
                   else   → '<m ~/ 60> h <(m % 60) two digits> min'         // '1 h 05 min', '6 h 05 min'
durationSpoken(m): 'less than a minute' | '<m> minutes' | '<h> hour(s) <mm> minutes'   // screen readers

tripChip(t, now):
  P = t.pickupAt; E = t.dropoffAt
  switch t.step:
    requested, driverAssigned:
      if P == null: return none                 // the big time reads 'Time not set' in amber instead
      m = minutesUntil(P, now)
      if m < 0       → amber 'Pick-up was <durationWords(-m)> ago'
      if m <= 120    → amber 'Starts in <durationWords(m)>'
      if m < 24 * 60 → grey  'Starts in <durationWords(m)>'
      else           → none
    onTheWay:
      if P == null → none
      m = minutesUntil(P, now)
      m >= 0 → blue 'Pick-up in <durationWords(m)>' ; else amber 'Pick-up was <durationWords(-m)> ago'
    pickedUp:
      if E == null → none
      now <= E → blue 'Drop-off about <dropoffText>' ; else amber 'Drop-off was due <dropoffText>'
    otherwise → none

tripIsUrgent(t, now) = t.step == requested and t.pickupAt != null and minutesUntil(t.pickupAt, now) <= 120
```
- The 120-minute boundary is inclusive. A Requested trip whose pick-up has passed stays urgent.
- The chip icon is `Icons.schedule` (12 px). Tones map to `cc.warning`, `cc.textTertiary`, `cc.info`.
- The labels refresh every 30 seconds from the board's timer (section 5.1); minutes are truncated so
  they agree with the clock pill.

### 3.3 Ordering and the first-card rule

#### 3.3.1 Inside a board column

```
columnRank(t) = tripIsUrgent(t, now) ? 0
              : (t.step is open and t.pickupAt == null) ? 1
              : 2
compareForColumn(a, b) = columnRank asc,
                         then pickupAt asc (null last),
                         then booking number asc,
                         then cid by its numeric suffix asc ('c2' < 'c10'), then cid as text
```
Open steps: requested, driverAssigned, onTheWay, pickedUp. Moments are real instants, so a Lahore trip
and a Saudi trip sort by when they really happen; the card's label says which clock its time is in.

#### 3.3.2 The board

- Open tier columns, left to right: Requested, Driver assigned, On the way, Picked up.
- Finished or closed tier: Dropped, Completed, Cancelled (Cancelled and Declined), No-show.
- First-card rule (PROPOSAL "It is the first card on the board"): urgent trips are only ever Requested,
  the Requested column is first, and urgent trips sort first inside it. So whenever an urgent trip
  exists, the first card in reading order (left-to-right, top-to-bottom on wide panes; top-to-bottom
  on a phone, where the columns stack in the same order) is the earliest urgent trip. Because a trip is
  on the board day of its pick-up moment in Saudi time (3.1.7), an unassigned Lahore pick-up at 01:30
  PKT is on Today (23:30 Saudi) while it is upcoming.
- Across Saudi midnight the next day's trips belong to Tomorrow. So that an urgent trip just after
  midnight is not missed from Today, the Today board shows a notice row under the controls when at
  least one trip of tomorrow is urgent: `1 trip after midnight starts within 2 hours and has no
  driver.` (`<n> trips …`) with `TextButton('Show tomorrow')`, which selects Tomorrow. The bell alert
  covers it as well (3.11).
- Test: for 200 generated days and for `now` values spread over the whole day, including the two
  hours before Saudi midnight and the hours around Pakistan midnight: if any trip on the shown day is
  urgent, the first rendered card is urgent; and when the shown day is today and a trip of tomorrow is
  urgent, the notice shows and its button selects Tomorrow.

#### 3.3.3 List view order

```
listRank(t) = urgent ? 0 : (open and pickupAt == null) ? 1 : open ? 2 : (step == dropped) ? 3 : 4
compareForList = listRank asc, pickupAt asc (null last), number asc, cid asc
```
`AppTable` keeps this as its initial order (no `initialSortId`); staff may sort by any column.

#### 3.3.4 The stamp under the reference

```
tripStamp(t, now, namesByEmail):
  if t.rescheduledFrom != null:                                   // C14
    return 'Rescheduled since marked <step label, lower case> on <d MMM of rescheduledFrom.day>'
  last = the history entry with the greatest parseable `at`
  if last != null and last.to == t.step.id:                       // data C1: the board made the current state
    if last.action in {assignDriver, changeDriver} and norm(last.driverName) != norm(t.driverName):
      return 'Driver changed on the booking'
    return '<VERB(last)> by <shortName(last.byName, last.by)> · <stampWhen(last.at, now, SA)>'
  switch t.step:                                                  // the booking made it (or no history)
    requested      → t.driverNameRemoved ? 'Driver removed by a booking edit'
                   : createdAt == null ? '' :
                     'Booking made by <shortName(namesByEmail[createdBy] ?? '', createdBy)> · <stampWhen(createdAt)>'
    driverAssigned → t.driverNameRemoved ? 'Driver name removed by a booking edit'
                   : 'Driver set on the booking'
    cancelled      → booking cancelled ? 'Booking cancelled by <shortName(cancellation.by)> · <stampWhen(cancellation.at)>'
                                       : 'Cancelled on the booking'
    declined       → 'Declined by the supplier'
    otherwise      → 'Changed on the booking'                     // e.g. a form un-cancel back to On the way

driverNameRemoved(t) = fields.driverName is empty and the latest history entry whose action is in
    {assignDriver, changeDriver, unassignDriver} is an assignDriver or changeDriver that named a driver
    (S10: a booking edit, typically from a console tab still running the old build, dropped the name)
VERB: assignDriver 'Assigned' · changeDriver 'Driver changed' · unassignDriver 'Driver removed' ·
      advance→onTheWay 'Marked on the way' · advance→pickedUp 'Marked picked up' ·
      advance→dropped 'Marked dropped' · advance→completed 'Completed' · back 'Moved back' ·
      noShow 'Marked no-show' · undo 'No-show undone' · cancel 'Cancelled' · undoCancel 'Cancel undone'

shortName(name, email): 2+ words → '<first> <initial of last>.' ('Sana K.'); one word → that word
                        ('CEO'); empty → the part of email before '@'; both empty → 'someone'
stampWhen(at, now, zone): civilDateOf(at) == civilDateOf(now) in that zone ? 'HH:mm' : 'd MMM, HH:mm'
norm(name) = lower case, trimmed, inner whitespace collapsed
```
The prototype's "Requested by Omar F." becomes "Booking made by Omar F.": a line has no creation stamp of
its own (data.md §6), and only the booking's `createdBy`/`createdAt` exist. The wording does not claim
more than the data holds.

### 3.4 The four transport counts

For the chosen day D (`trips` = every trip whose board day is D, after scoping, 3.1.7):

| Figure | Value | Caption |
|---|---|---|
| `Trips <day>` (`Trips today`, `Trips tomorrow`, `Trips yesterday`, `Trips on 10 Dec`) | `trips.length` | parts `<c> cancelled`, `<d> declined`, `<n> no-show` (zero parts left out); all zero → `none cancelled` |
| `Not assigned` (amber dot only when the value is above 0 and loaded, S21) | step == requested | D == today (Saudi), the most urgent part first: `<p> past pick-up time`, `<u> within 2 hours` (0 ≤ m ≤ 120), joined by `, `; none of both → `none within 2 hours`. D ≠ today: `first pick-up at <HH:MM>` (earliest voucher clock among them), or `no pick-up times set`. Count 0 → `every trip has a driver`. |
| `On the road` | step ∈ {onTheWay, pickedUp} | `<a> on the way, <b> picked up` (zero parts left out); both zero → `nobody on the road` |
| `Completed` | step == completed | `<d> dropped, still to close` (d = step dropped); d == 0 → `none waiting to close` |

Before the data has loaded every value is `—` and every caption `Loading…` (never 0; shell.md §3.2).
Captions may take two lines and never more (5.1.1). Measured with the bundled Inter at 12 px, the longest
transport caption at two-digit counts, `12 past pick-up time, 14 within 2 hours`, is about 218 px: two
lines in the narrowest band tile (about 209 px a line, W just above 984), one line from W 1070.

### 3.5 Day timeline lanes and bars

```
axisStart = D.startUtc(3); axisEnd = axisStart + 24 h          // 00:00-24:00 Saudi time of D
barOf(t):
  if t.pickupAt == null → strip 'No time set'
  s = t.pickupAt                                  // inside [axisStart, axisEnd): the board day IS its Saudi date (3.1.7)
  e = t.dropoffAt ?? s + 60 min;  if e <= s: e = s + 30 min
  → bar(left = s, right = min(e, axisEnd), kind = KIND[t.step])   // a drop-off after midnight is cut at 24:00
KIND: requested → noDriver (amber tint, dashed amber edge) · driverAssigned → navy fill ·
      onTheWay, pickedUp → blue fill · dropped, completed → green tint, green edge ·
      cancelled, declined, noShow → white, dashed lineStrong edge, struck-through text

lanes(trips, saved):
  noDriver = trips with no driverName and no driver phone (any step)
  byDriver = trips with a driverName, grouped by norm(driverName);
             trips with a driver phone only (C9), grouped by the phone's digits
  lane order: 'No driver' first (when it has trips), then drivers by earliest pickupAt (null last), then name
  lane name: the saved driver's name when norm names match, else the most frequent spelling;
             a phone-only lane: the saved driver whose phone digits match (when exactly one), else the
             phone as typed, with the caption part 'name not entered'
  caption (not layout.phone, W ≥ 608): 'No driver' → '<r> trip(s) to assign' (r = requested; r == 0 → '<n> without a driver')
                         driver    → '<vehicle> · <k> trip(s)' ; vehicle = saved driver's vehicle, else the
                                     newest history driverVehicle among its trips, else the most common
                                     fields.vehicle, else left out
  caption (layout.phone, W < 608):  'No driver' → '<r> to assign · <clocks joined ", ">' ; driver → '<k> trip(s) · <first clock>'
  sub-rows: bars sorted by left; each goes to the first sub-row whose last bar ends at or before its left,
            else a new sub-row; lane height = 10 + 34 × sub-rows (wide), 40 per sub-row (stacked)
  the lane's trip count includes its cancelled, declined and no-show trips (as drawn)
now line: only when D == saudiToday(now); x = (now - axisStart) / 24 h of the track width
bar label: Saudi clock of the bar's start (clockOf(s, 3)); for a non-Saudi trip the tooltip adds the local clock.
  W > 1064 and bar ≥ 170 px and a short route exists → '<clock> <shortRoute>'
  bar ≥ 46 px → '<clock>' (centred when W ≤ 1064)
  else → '<clock>' 6 px right of the bar, muted
  stacked layout (W ≤ 924) → no text in bars; the lane caption carries the times, and the whole lane
  (name, caption and track, at least 44 px high) is one tap target that opens the lane's trip sheet;
  single bars are not separate targets below that width (S21)
shortRoute = '<shortPlace(pickupPoint)> › <shortPlace(dropPoint)>'; shortPlace = the first recognised city word
  of 3.1.2 in Title Case, else the text before the first '·', ',' or ' - ', clipped to 14 characters
hour labels: every 2 hours 00:00-24:00 (phone: 00, 06, 12, 18, 24); a label within 22 px of the now line is hidden
```
The one strip above the axis, `No time set`, lists its trips as chips (`No time <lead passenger>`);
each chip opens the trip dialog. There is no "outside this day" strip: every trip with a time is inside
its board day's axis (3.1.7). The Board view shows the compact timeline under the board; the Calendar
view is the large version (bars 36 px, a light grid line every hour).

### 3.6 Hotel: days, lists, groups, order, flags and buttons

#### 3.6.1 Stay days

```
stayDays(line): in  = line.startAt == null ? null : civilDateOf(startAt, 5)
                out = line.endAt   == null ? null : civilDateOf(endAt, 5)
                if in != null and out != null and out < in: out = null      // the editor refuses this anyway
nights = (in and out) ? days(out - in) : null
```
Only hotel lines with a check-in day become `StayView`s. Pakistan dates agree with the voucher and the
register (`booking-voucher.js:138-149`, `booking-mirror.js:140-151`) and are right for dates picked on
any device between UTC+0 and UTC+5 (shell.md §5.4).

#### 3.6.2 Definitions used below

```
closedSteps = {cancelled, declined, noShow}
notMarkedFamily = {reserved, confirmed}
isToday = (D == todayPk)
touches(s, D) = s.in <= D and (s.out == null ? s.in == D : D <= s.out)
```

#### 3.6.3 The "not marked" rule and the other flags

```
alarmDay = pakistanToday(now − 3 h)                                   // rolls over at 03:00 PKT (data C9)
notMarkedArrival(s)   = s.step in notMarkedFamily and s.in < todayPk
notMarkedDeparture(s) = s.step == checkedIn and s.out != null and s.out < todayPk
noConfirmation(s)     = trim(s.line.supplierRef) == '' and s.step not in {cancelled, declined}
overdue(s)  = (notMarkedArrival(s) and s.in < alarmDay)
           or (notMarkedDeparture(s) and s.out < alarmDay)            → dark button, amber flag
flagged(s)  = overdue(s) or noConfirmation(s)                         → amber left edge (table) / outline (card)
arrival flag text:   s.in == todayPk - 1 ? 'Not marked: was due yesterday' : 'Not marked: was due on <EEE d MMM>'
departure flag text: s.out == todayPk - 1 ? 'Not marked: was due to leave yesterday'
                                          : 'Not marked: was due to leave on <EEE d MMM>'
before 03:00 PKT (not marked, not yet overdue): the same text in the GREY tone, no amber edge, a white
button: 00:00 PKT is still 22:00 in Makkah, and a late guest may not have arrived yet
```
The flags are relative to today, whatever day is chosen. The step itself never changes by itself.
List membership (3.6.4) uses `notMarkedArrival` / `notMarkedDeparture`, so a stay never leaves the
Arrivals list between 00:00 and 03:00 PKT; only its tone and its button change at 03:00.
Stays whose dates are more than 15 days before the chosen day may be outside the loaded data (section
3.10) and then drop off silently; that limit is accepted (L7).

#### 3.6.4 List membership and groups (each tab is a list of groups; empty groups are not shown)

| Tab | Groups, in order | Members |
|---|---|---|
| Arrivals | `Not marked from an earlier day` (only when D is today) | `notMarkedArrival(s)` |
| | `Arriving today` / `Arriving tomorrow` / `Arriving on 10 Dec` | `s.in == D` and step not closed |
| | `No-show or cancelled` | `s.in == D` and step closed |
| In house, D is today | `Not marked: should have left` | step checkedIn and `s.out < D` |
| | `Leaving today` | step checkedIn and `s.out == D` |
| | `Staying on` | step checkedIn, the rest (including no check-out date) |
| In house, D not today | `Leaving <day words>` | `s.in < D`, `s.out == D`, step not closed, not (leftEarly and leftOn < D) |
| | `Staying on` | `s.in < D < s.out`, same conditions |
| Departures | `Not marked from an earlier day` (only when D is today) | `notMarkedDeparture(s)` |
| | `Leaving today` / `Leaving <day words>` | `s.out == D` and step in {reserved, confirmed, checkedIn} |
| | `Checked out` | `s.out == D` and step in {checkedOut, leftEarly} |
| All | first match wins, each stay once: `Not marked from an earlier day` (today only: either not-marked flag) · `Arriving` (`s.in == D`, not closed) · `In house` (`s.in < D`, `s.out == null or D < s.out`, step not closed, not checkedOut, not leftEarly) · `Leaving` (`s.out == D`, step not in {cancelled, declined, noShow}) · `Closed` (everything else that touches D) | candidates: `touches(s, D)`, plus the not-marked stays when D is today |

Order inside groups:
- Not-marked groups: by the late day ascending (`in` or `out`), then city, hotel, guest.
- `Arriving …`: rank 0 = no confirmation number and still to arrive; rank 1 = still to arrive
  (Reserved, Confirmed); rank 2 = arrived (Checked in, Checked out, Left early). Ranks 0 and 1 by city,
  hotel, guest (one phone call to a hotel covers its guests); rank 2 by `statusAt` ascending.
- `Leaving …` (Departures): never checked in first, then Checked in; then city, hotel, guest.
- Every other group: city, hotel, guest. Comparisons ignore case.

Tab counts (shown in the segmented control) = the number of stays in that tab, all groups included.

#### 3.6.5 The button on each stay

```
stayButton(s, tab, canEdit, todayPk):
  if not canEdit → none
  if s.step in notMarkedFamily:
     if tab in {inHouse, departures} or s.in > todayPk → none
     → 'Mark checked in' (dark when overdue(s), white otherwise)
  if s.step == checkedIn:
     if tab == arrivals → none                    // already arrived; the stamp shows under the chip
     → 'Mark checked out' (dark when overdue(s))
  → none
```
A stay with no confirmation number is white unless it is also overdue (picture: Hira Baig).
The approved text says the Departures list's button is "Mark checked out" (PROPOSAL.md:153). A stay on
Departures that nobody marked as checked in therefore shows no button; it carries its not-marked flag
(`Not marked: was due on <EEE d MMM>`, 3.6.3) and opens the stay dialog, whose primary action is
`Mark checked in` and, after it, `Mark checked out` (S13).

### 3.7 The four hotel counts

| Figure | Value | Caption |
|---|---|---|
| `Arriving <day>` (`Arriving today`, `Arriving tomorrow`, `Arriving on 10 Dec`) | stays with `in == D`, step not in {cancelled, declined} | the part still to do first: `<b> still to arrive, <a> checked in` (b = Reserved or Confirmed; a = Checked in, Checked out or Left early), plus `, <n> no-show` when n > 0; zero parts left out; count 0 → `none` |
| `In house` | the In house tab's count | `<n> of them leave <day words>` (n = `out == D`); n == 0 → `none leave <day words>` |
| `Leaving <day>` | stays with `out == D`, step not in {cancelled, declined, noShow} | `<y> still to leave, <x> checked out` (x = Checked out or Left early) |
| `No confirmation number` (amber dot only when the value is above 0 and loaded) | stays of the All tab with `noConfirmation(s)` | where they are: `<a> arriving`, `<b> in house`, `<c> leaving` (each stay once, first that applies); count 0 → `all stays have one` |

Measured at 12 px, the longest hotel caption at two-digit counts, `16 still to arrive, 12 checked in,
3 no-show`, is about 237 px: two lines in every band tile, one line from W 1144 (5.1.1).

### 3.8 The three-way merge of a service line (L3)

```dart
/// booking_line_merge.dart
LineMerge mergeLine({
  required Map<String, dynamic> base,    // BookingComponent.toMap() of the line as the editor opened it
  required Map<String, dynamic> mine,    // BookingComponent.toMap() of the editor's result
  required Map<String, dynamic> theirs,  // BookingComponent.toMap() of the line in the fresh document
});
class LineMerge {
  final Map<String, dynamic> merged;
  final List<String> conflicts;
  final String? refusal;          // non-null: write nothing, show this (data C8)
}
```

```
DATE_GROUP(kind) = top-level {startAt, endAt} plus the kind's clock-text keys in fields
                   (transport: serviceDate, pickupTime, dropoffTime; groupTicket: departDate,
                   departTime, returnDepartDate, returnDepartTime; any other kind: none) —
                   the same keys as `_clockKeys` (`booking_service_form.dart:186-201`)

mergeLine(base, mine, theirs):
  out = {}; conflicts = []
  G = DATE_GROUP(mine.kind)
  // 1. The date group is ONE unit (S2). The editor stores instants and clock text together
  //    (`serviceDatesToStore`, booking_service_form.dart:320-351); merging them key by key could
  //    keep A's startAt with B's serviceDate, and the voucher, the board and the roll-ups would read
  //    different days with nothing flagging it.
  mineChangedDates = not deepEquals(project(mine, G), project(base, G))
  dateSide = mineChangedDates ? mine : theirs
  if mineChangedDates and not deepEquals(project(theirs, G), project(base, G))
                      and not deepEquals(project(theirs, G), project(mine, G)):
     conflicts.add('dates')
  // 2. Every other key, one by one.
  for k in keys(base) ∪ keys(mine) ∪ keys(theirs), k not a top-level key of G:
    if k == 'id': out['id'] = mine['id']; continue
    if k == 'fields' and every present value of k is a Map:
       sub = mergeKeys(base.fields ?? {}, mine.fields ?? {}, theirs.fields ?? {}, skip: G's field keys)
       out['fields'] = sub.merged; conflicts += ['fields.' + c for c in sub.conflicts]; continue
    pick(k)
  // 3. The date group from the one side chosen in step 1, absences included.
  copy project(dateSide, G) into out (top-level keys and fields keys alike)
  // 4. Never un-cancel by accident (data C8).
  if theirs.status == 'cancelled' and base.status != 'cancelled'
     and mine.status != base.status and mine.status != 'cancelled':
     refusal = 'This service was cancelled while you were editing{ — <ops statusByName> · <time>}. ' +
               'Nothing was saved. Close the editor and open the service again to see it.'
  return (out, conflicts, refusal)

pick(k):
  if deepEquals(mine[k], base[k]):          // absent == absent; the editor did not change k
     if k in theirs: out[k] = theirs[k]      // keep what the database holds now
  else:                                      // the editor changed k: the editor's intent wins
     if k in mine: out[k] = mine[k]          // absent in mine = the editor removed it
     if not deepEquals(theirs[k], base[k]) and not deepEquals(theirs[k], mine[k]):
        conflicts.add(k)                     // both changed it differently; recorded, mine kept

mergeKeys = the key loop of step 2 applied to one map, with `pick`
project(side, G) = the map of G's keys present on that side (a missing key stays missing)
deepEquals: maps by key set and values, lists by order and values, numbers by value (3 == 3.0),
            everything else by ==; a missing key equals only a missing key
```
- If the editor left the status alone, a cancel made meanwhile (by the board or the form) survives
  through `pick`; if the editor changed it, step 4 refuses rather than silently un-cancel a line whose
  `ops.reason` and Cancel stamp would stay behind. A change TO `cancelled` by the editor is never
  refused.
- All three sides come from `toMap()` of parsed components, so dates are compared in one format.
- Effects: a cost typed by Accounts while a desk edits the room type survives (the editor carries the
  old cost unchanged, `booking_detail.dart:973-977`); a board Cancel survives (mine.status == base.status);
  a driver assigned by the board survives (base and mine have no `fields.driverName`); dates and clock
  text survive as one consistent group unless the editor changed any of them, in which case the
  editor's whole group is written (the editor keeps text letter for letter when dates are untouched,
  `booking_service_form.dart:302-351`).
- Artefacts of today's editor stay as they are: it drops `supplierId`, resets `tzLabel` and pre-fills
  the first choice of an empty choice field (data.md P3, P4). Those are "changes by the editor" and are
  written, exactly as today.
- Conflicts are not shown to the operator (mine wins, as a save does today); they are appended to the
  timeline detail of the save as ` · kept your change to: <keys>` so the history tells the truth. A
  refusal is shown in the editor as `Not saved — nothing was written. <refusal>` and keeps the dialog
  open (`booking_detail.dart:1472-1479`).

```
nextComponentId(lines) = 'c' + (max(maxN, lines.length) + 1)
    where maxN = the largest n among ids matching ^c(\d+)$, 0 when none
```

### 3.9 Transactional writes

#### 3.9.1 The press command and its plan

```dart
enum OpsAction { tripAdvance, tripBack, tripNoShow, assignDriver, changeDriver,
                 cancelLine, undoCancel, stayCheckIn, stayCheckOut, stayNoShow,
                 stayLeftEarly, stayUndo, addNote }

class OpsCommand {
  final String number;          // booking number = document id
  final String cid;             // line id
  final OpsAction action;
  final String expected;        // TripStep.id or StayStep.id the screen showed
  final String expectedDriver;  // driverKey the screen showed: '<normName(name)>|<phone digits>' ('|' when none)
  final String reason;          // required where section 2 says so
  final OpsDay? leftOn;         // stayLeftEarly only
  final DriverChoice? driver;   // assignDriver / changeDriver only
  final String noteHeadline, noteText;   // addNote only
}

class OpsPlan {
  final String number, cid;
  final ConfirmedBooking? nextBooking;     // non-null = line press (L2)
  final Map<String, Object> opsSet;        // ops.<cid>.<leaf> = value (strings only)
  final Set<String> opsDelete;             // ops.<cid>.<leaf> removed
  final Map<String, Object>? historyEntry; // appended to ops.<cid>.history
  final Map<String, Object>? noteEntry;    // appended to ops.<cid>.notes
  final Map<String, Object> timeline;      // {what, detail, by, at, componentId}
  final String atIso;                      // now.iso: statusAt, history at, and (line presses) updatedAt
  final String successText;                // snackbar
}

sealed class PlanResult {}
final class Planned extends PlanResult { Planned(this.plan); final OpsPlan plan; }
final class Refused extends PlanResult { Refused(this.message); final String message; }

PlanResult planOps(ConfirmedBooking fresh, OpsCommand cmd,
    {required OpsActor actor, required DateTime now});   // pure; never throws
```

`planOps` (pure; the transition tables of section 2 are its specification). It never throws, because it
runs inside the transaction body (3.9.2); every precondition of 2.6 that fails returns `Refused`:

```
planOps(fresh, cmd, actor, now):
  line = fresh.components where id == cmd.cid, else return Refused(line missing)
  if cmd.action != addNote and fresh.stage == cancelled: return Refused(booking cancelled)
  require line.kind == 'transport' for trip actions, 'hotel' for stay actions, either for cancel/undo/note
  ops = LineOps.of(fresh, cmd.cid)
  stamp = { statusAt: now.iso, statusBy: actor.email, statusByName: actor.name,
            day: trip ? voucherPickup(line).day.iso : stayDays(line).checkIn.iso }   // C14; not for addNote
  undoCancel: Refused(2.6 'changed after this cancel') unless fresh.updatedAt is the same instant as
              the latest cancel entry's `at` (data C2)
  driver presses: the choice must carry a phone (hasDriverPhone); the fresh driverKey must equal
              cmd.expectedDriver (T2, T3)
  hist(action, from, to, extra) = { action, from, to, at: now.iso, by: actor.email, byName: actor.name, ...extra non-empty }
  line press: next = rederiveBooking(fresh.copyWith(components: [replace line by newLine]), now: now)
  dispatch on cmd.action using the rows of sections 2.2 and 2.4:
    check the precondition (2.6) against the fresh step / fresh driver / days; on failure return Refused
    fill opsSet, opsDelete, historyEntry or noteEntry, nextBooking (line presses only), timeline (1.5)
  a line press never sets ops.status; ops-only presses never return nextBooking
  the only ComponentStatus values a plan may write: cancelled (cancelLine), and on undoCancel the
  history's prevLineStatus when it is one of draft, requested, confirmed, waitlisted
  return Planned(plan)
```
`rederiveBooking(b, now)` is today's `save()` derivation, made public in `booking_repo.dart`:
`b.copyWith(tasks: recomputeDueDates(b.tasks, b.components, createdAt: b.createdAt ?? now)).rollUp(now: now)`
(`booking_repo.dart:126-131`). `save()` calls it too, so both paths stay identical.

#### 3.9.2 The Firestore calls for a press

**The transaction body never throws (M1).** On Flutter web, the console's only platform, the body's
future is handed to the JS SDK through `handleFutureWithMapper`
(`cloud_firestore_web-5.7.1/lib/src/interop/firestore.dart:139-157`). A Dart error thrown there
rejects with a new JS `Error('Dart exception thrown from converted Future…')` that holds the Dart error
only in its `error` property (`firebase_core_web-3.9.1/lib/src/interop/utils/utils.dart:19-42`); the
SDK does not retry it and rejects the transaction with it; `guardWebExceptions` maps only errors whose
text mentions Firebase and rethrows this one as it is
(`_flutterfire_internals-1.3.75/lib/_flutterfire_internals.dart:91-160`). An `on OpsConflict catch`
would never match, and staff would read `Failed: Error: Dart exception thrown from converted Future…`.
`cloud_firestore` does return the body's VALUE through its own closure on every platform
(`cloud_firestore-6.7.1/lib/src/firestore.dart:254-269`: `output = await transactionHandler(...)`).
So every transaction body in `ops_writer.dart` and `booking_repo.dart` follows one pattern: catch
everything, return a `TxOutcome`, write nothing on a refusal, and raise after `runTransaction` returns.

```dart
// booking_line_merge.dart (shared by ops_writer.dart and booking_repo.dart)
sealed class TxOutcome { const TxOutcome(); }
final class TxWritten extends TxOutcome { const TxWritten(); }
final class TxRefused extends TxOutcome { const TxRefused(this.message); final String message; }
final class TxFailed extends TxOutcome {               // any error inside the body, kept intact
  const TxFailed(this.error, this.stack); final Object error; final StackTrace stack;
}

Future<void> run(OpsCommand cmd) async {
  final ref = _db.collection('confirmedBookings').doc(cmd.number);
  final outcome = await _db.runTransaction<TxOutcome>((tx) async {
    try {
      final snap = await tx.get(ref);
      if (!snap.exists) {
        return TxRefused('Booking ${cmd.number} no longer exists. Nothing was saved.');
      }
      final fresh = ConfirmedBooking.fromMap(snap.id, snap.data()!);
      final OpsPlan plan;
      switch (planOps(fresh, cmd, actor: _actor, now: DateTime.now().toUtc())) {
        case Refused(:final message):
          return TxRefused(message);
        case Planned(plan: final p):
          plan = p;
      }
      if (plan.nextBooking == null) {
        // Ops-only: field paths, so nothing else on the document is touched
        // and updatedAt does not move (L1).
        tx.update(ref, <Object, Object?>{
          for (final e in plan.opsSet.entries)
            FieldPath(['ops', plan.cid, e.key]): e.value,
          for (final k in plan.opsDelete)
            FieldPath(['ops', plan.cid, k]): FieldValue.delete(),
          if (plan.historyEntry != null)
            FieldPath(['ops', plan.cid, 'history']):
                FieldValue.arrayUnion([plan.historyEntry]),
          if (plan.noteEntry != null)
            FieldPath(['ops', plan.cid, 'notes']):
                FieldValue.arrayUnion([plan.noteEntry]),
        });
      } else {
        // Line press (L2): today's save() write, from the FRESH booking, plus
        // the ops leaves merged in the same write (C6). updatedAt is the press
        // moment itself, so a later Undo cancel can tell whether anything
        // saved the booking since (data C2).
        tx.set(ref, <String, Object?>{
          ...plan.nextBooking!.toMap(),
          'updatedAt': plan.atIso,
          'ops': {
            plan.cid: <String, Object?>{
              ...plan.opsSet,
              for (final k in plan.opsDelete) k: FieldValue.delete(),
              if (plan.historyEntry != null)
                'history': FieldValue.arrayUnion([plan.historyEntry]),
            },
          },
        }, SetOptions(merge: true));
      }
      tx.set(ref.collection('timeline').doc(), plan.timeline);
      return const TxWritten();
    } catch (e, st) {
      return TxFailed(e, st);           // never thrown across the JS boundary
    }
  });
  switch (outcome) {
    case TxWritten():
      return;
    case TxRefused(:final message):
      throw OpsConflict(message);       // plain words, caught by runBoardPress
    case TxFailed(:final error, :final stack):
      Error.throwWithStackTrace(error, stack);   // e.g. a FirebaseException from the read
  }
}
```
- `Transaction.update` takes `Map<Object, Object?>` with `FieldPath` keys (cloud_firestore 6.7.1,
  `lib/src/transaction.dart:64-80`).
- Set with merge merges nested maps leaf by leaf, so `ops.<other cid>` and `ops.<cid>.notes` are untouched;
  `FieldValue.delete()` is allowed inside a merge set.
- The closure is re-run by Firestore on contention (up to 5 attempts) and recomputes everything from the
  fresh read, so it is safe to retry; `cloud_firestore` returns the outcome of the attempt that
  committed. A commit refused by the rules rejects outside the body as a real `FirebaseError`, which
  `guardWebExceptions` maps to `FirebaseException`, so `runGuarded`'s permission wording still works.
- An error inside the body (a read refused, a bug) ends the transaction with no write and is raised
  after it with its own type and stack, so `runGuarded` shows the real message.
- Source guard 6.4 item 13 fails the build if a `throw` or `rethrow` appears inside a `runTransaction`
  body in `ops_writer.dart` or `booking_repo.dart`; E2E step 5 checks the plain words in a real browser.
- Rules: update needs `bookings.update`; the stage is never moved into or out of cancelled by a board, so
  `bookings.cancel` is never needed (`firestore.rules:1078-1083`); the timeline create needs `bookings.update`.
- Transactions need a connection. Offline, the press fails with `runGuarded`'s `Failed: <error>` (2.6)
  and nothing is queued.
- The same `TxOutcome` pattern is used by `updateComponent`, `addComponent` and `saveFresh` (3.9.3,
  3.9.5) and by `editDrivers` (3.9.4). Their refusals are raised as `BookingSaveRefused(message)`
  (`booking_repo.dart`, `toString()` returns the message, so the editor reads `Not saved — nothing was
  written. <message>` and not `Bad state: …`) or, for drivers, `OpsConflict(message)`.

#### 3.9.3 The service editor's save (L3)

`BookingRepo.updateComponent(b, c)` and `addComponent(b, c)` keep their signatures and their callers
(`booking_detail.dart:548-550`); only their bodies change.

```dart
/// A save refused in plain words; nothing was written. toString() is the message.
class BookingSaveRefused implements Exception {
  const BookingSaveRefused(this.message);
  final String message;
  @override String toString() => message;
}

Future<ConfirmedBooking> updateComponent(ConfirmedBooking b, BookingComponent c) async {
  final base = b.components.where((x) => x.id == c.id).firstOrNull;   // the line as the editor opened it
  final ref = _col.doc(b.number);
  ConfirmedBooking? result;
  final outcome = await _db.runTransaction<TxOutcome>((tx) async {
    try {
      final snap = await tx.get(ref);
      if (!snap.exists) {
        return TxRefused('Booking ${b.number} no longer exists. Nothing was saved.');
      }
      final fresh = ConfirmedBooking.fromMap(snap.id, snap.data()!);
      final theirs = fresh.components.where((x) => x.id == c.id).firstOrNull;
      final merge = (base == null || theirs == null)
          ? null
          : mergeLine(base: base.toMap(), mine: c.toMap(), theirs: theirs.toMap());
      if (merge?.refusal case final String why) return TxRefused(why);   // data C8
      final line = merge == null ? c : BookingComponent.fromMap(merge.merged);
      final next = rederiveBooking(fresh.copyWith(components: [
        for (final x in fresh.components) if (x.id == line.id) line else x,
        if (theirs == null) line,
      ]));
      tx.set(ref, next.toMap(), SetOptions(merge: true));
      tx.set(ref.collection('timeline').doc(), bookingTimelineEvent(
          'Updated ${bookingSpecFor(c.kind).label}', _me,
          detail: [c.supplierRef,
                   if (merge != null && merge.conflicts.isNotEmpty)
                     'kept your change to: ${merge.conflicts.join(', ')}']
              .where((s) => s.isNotEmpty).join(' · ')));
      result = next;
      return const TxWritten();
    } catch (e, st) {
      return TxFailed(e, st);
    }
  });
  return _settle(outcome, () => result!);
}

Future<ConfirmedBooking> addComponent(ConfirmedBooking b, BookingComponent c) async {
  final ref = _col.doc(b.number);
  ConfirmedBooking? result;
  final outcome = await _db.runTransaction<TxOutcome>((tx) async {
    try {
      final snap = await tx.get(ref);
      if (!snap.exists) {
        return TxRefused('Booking ${b.number} no longer exists. Nothing was saved.');
      }
      final fresh = ConfirmedBooking.fromMap(snap.id, snap.data()!);
      final now = DateTime.now().toUtc();
      final id = nextComponentId(fresh.components);
      final line = c.id == id ? c : BookingComponent.fromMap({...c.toMap(), 'id': id});
      final next = rederiveBooking(fresh.copyWith(
        components: [...fresh.components, line],
        tasks: [...fresh.tasks, ...tasksForComponent(line, createdAt: now, owner: fresh.assignedTo)],
      ));
      tx.set(ref, next.toMap(), SetOptions(merge: true));
      tx.set(ref.collection('timeline').doc(), bookingTimelineEvent(
          'Added ${bookingSpecFor(line.kind).label}', _me, detail: line.supplierName));
      result = next;
      return const TxWritten();
    } catch (e, st) {
      return TxFailed(e, st);
    }
  });
  return _settle(outcome, () => result!);
}

/// After the transaction: the value, a plain-word refusal, or the original error.
T _settle<T>(TxOutcome o, T Function() value) => switch (o) {
      TxWritten() => value(),
      TxRefused(:final message) => throw BookingSaveRefused(message),
      TxFailed(:final error, :final stack) => Error.throwWithStackTrace(error, stack),
    };
```
- `TxOutcome` lives in `booking_line_merge.dart` (stream A), which both `booking_repo.dart` and
  `ops_writer.dart` import, so the two files share one definition.
- `result` is assigned on every attempt; `cloud_firestore` returns after the attempt that committed, so
  `_settle` reads the committed value.
- `bookingTimelineEvent` is today's private `_event` (`booking_repo.dart:43-48`) made public; `_event`
  stays as a one-line alias so nothing else changes.
- `save()` and `create` keep their batch writes. `save(b)` writes the booking it is given, which is its
  contract; after this release no console screen calls it with a booking captured before a dialog
  (3.9.5).
- The editor's error path already shows `Not saved — nothing was written. <error>` and keeps the dialog
  open (`booking_detail.dart:1472-1479`); with `BookingSaveRefused` the error is the plain sentence.

#### 3.9.4 Saved drivers

```dart
Future<void> editDrivers(DriversEdit edit) async {
  final ref = _db.collection('settings').doc('transportDrivers');
  final outcome = await _db.runTransaction<TxOutcome>((tx) async {
    try {
      final snap = await tx.get(ref);
      final list = SavedDriver.listFrom(snap.data());
      switch (applyDriversEdit(list, edit)) {             // pure; never throws
        case DriversRefused(:final message):
          return TxRefused(message);
        case DriversNext(:final drivers):
          tx.set(ref, {
            'drivers': [for (final d in drivers) d.toMap()],
            'updatedAt': DateTime.now().toUtc().toIso8601String(),
            'updatedBy': _actor.email,
          });
          return const TxWritten();
      }
    } catch (e, st) {
      return TxFailed(e, st);
    }
  });
  switch (outcome) {
    case TxWritten(): return;
    case TxRefused(:final message): throw OpsConflict(message);
    case TxFailed(:final error, :final stack): Error.throwWithStackTrace(error, stack);
  }
}
sealed class DriversEdit {}
class AddDriver extends DriversEdit { final SavedDriver driver; }      // id assigned by applyDriversEdit
class UpdateDriver extends DriversEdit { final SavedDriver driver; }   // matched by id
class SetDriverActive extends DriversEdit { final String id; final bool active; }
class DeleteDriver extends DriversEdit { final String id; }
```
`applyDriversEdit` returns `DriversNext(list)` or `DriversRefused(message)`: a second driver with the same
`norm(name)` and the same phone digits is refused with `A driver with this name and phone is already
saved.`; an id that is no longer in the list with `This driver was changed by someone else. Close the
list and open it again.`; a driver without a name or with fewer than 7 phone digits with the form's own
texts (5.4.2).

#### 3.9.5 The other writers that save a booking captured before a dialog (C12)

Today `repo.cancel(b, …)`, `repo.setTask(b, …)` (the waiver asks for a reason in a dialog first),
`repo.setStage(b, …)` (chosen from a menu), `repo.markRefundPaid(b)` (after a confirm dialog) and the
costing panel's `_addCost` / `_removeCost` (after the cost dialog or a confirm dialog) write the whole
booking `b` as it was when the dialog opened (`booking_detail.dart:214, 303, 489, 672`;
`booking_costing.dart:205-238`). A driver assigned, a trip cancelled or an undo made while such a dialog
is open would be reverted. They now apply their own change to the FRESH booking:

```dart
/// booking_repo.dart: read fresh, apply [change], write as save() does, in one transaction.
Future<ConfirmedBooking> saveFresh(String number,
    FreshChange Function(ConfirmedBooking fresh) change,
    {required String what, String detail = ''});

sealed class FreshChange {}
final class FreshNext extends FreshChange { FreshNext(this.next); final ConfirmedBooking next; }
final class FreshRefused extends FreshChange { FreshRefused(this.message); final String message; }
```
`saveFresh` follows the `TxOutcome` pattern of 3.9.2: it reads the fresh booking, calls `change`
(pure, never throws), writes `rederiveBooking(next).toMap()` with merge plus the timeline entry
`{what, detail}`, and raises a `FreshRefused` as `BookingSaveRefused` after the transaction. Each
change is a public pure function in `booking_repo.dart` (`withCancellation`, `withTaskState`,
`withStage`, `withRefundPaid`, `withCostAdded`, `withCostRemoved`) so it is unit-tested without
Firestore. The existing methods keep their signatures and their call sites; only their bodies change:

| Method | Change applied to the fresh booking | Refused when the fresh booking … |
|---|---|---|
| `cancel(b, reason, penalty, refund)` | stage cancelled + the same `BookingCancellation` | is already cancelled: `This booking was already cancelled by <who> on <d MMM>. Nothing was saved.` (today a second cancel overwrites the first one's reason, penalty and refund) |
| `setTask(b, code, state, waivedReason)` | the task with that `code`, as today | has no task with that code: `This task is no longer on the booking. Nothing was saved.` |
| `setStage(b, stage)` | `stage` | was cancelled meanwhile: `This booking was cancelled meanwhile. Nothing was saved.` (a stale menu would otherwise un-cancel it, which the rules allow to any `bookings.cancel` holder) |
| `markRefundPaid(b)` | `cancellation.refundPaidAt = now` | has no outstanding refund: `The refund is already marked paid. Nothing was saved.` |
| `addCost(b, line)` (new; the costing panel's `_addCost` calls it instead of `save(b.copyWith(otherCosts: …))`) | append `line` to the fresh `otherCosts` | — |
| `removeCost(b, line)` (new; `_removeCost` calls it) | remove the first fresh cost equal to `line` (description, vendor and amount) | holds no such cost: `This cost was already removed. Nothing was saved.` |

- The `what` and `detail` written are exactly today's (`booking_repo.dart:142-220`; the costing panel's
  `save` wrote `Booking updated` with no detail).
- These writes now need a connection, like the editor's (R2).
- No ledger call is added (`test/booking_crm_test.dart:462-480` keeps passing); no figure is computed
  differently; only the copy of the booking the change is applied to changes.
- If the lead narrows C12 back to L3, these rows are dropped and R4 states the window as "as long as
  the dialog is open".

### 3.10 The merged data source and its limits (L7, C3, C4)

```
rangeKey(chosen, todayPk) = (min(chosen, todayPk - 1 day) - 15 days).iso     // C4: both boards, one key
lowerBoundIso(key)        = key.startUtc(5).toIso8601String()       // 00:00 Pakistan time of that day

opsRangeBookingsProvider(key):      // StreamProvider.autoDispose.family; kept alive 10 min after the last listener
  if !FirebaseBootstrap.initialized → Stream.value(OpsRangeResult([], full: false))
  FirebaseFirestore.instance
      .collection('confirmedBookings')
      .where('travelEndAt', isGreaterThanOrEqualTo: lowerBoundIso(key))
      .orderBy('travelEndAt')
      .limit(600)
      .snapshots()
      .map((s) => OpsRangeResult([for (d in s.docs) ConfirmedBooking.fromMap(d.id, d.data())],
                                 full: s.docs.length >= 600,
                                 lastEnd: the travelEndAt of the last document, parsed))

mergeBookingSources(window, range):
  byNumber = {}
  for b in window ++ range:                       // range second: it wins ties
    old = byNumber[b.number]
    if old == null or freshness(b) >= freshness(old): byNumber[b.number] = b
  return byNumber.values sorted by number

freshness(b) = max of: b.updatedAt, and for every cid in b.ops: statusAt, every history[].at, every notes[].at
                (unparseable values ignored; null when none)

opsBookingsProvider((key, desk)):   // Provider.autoDispose.family<AsyncValue<OpsBookings>, (String, Department)>
  window = watch(confirmedBookingsProvider); range = watch(opsRangeBookingsProvider(key))
  last = watch(lastOpsRangeProvider)          // Notifier: the last range result that arrived, any key;
                                              // opsRangeBookingsProvider records each result it emits
                                              // there (in its stream's map, never during a build)
  me = watch(staffSelfProvider).value
  rangeNow = range.value ?? (range.isLoading ? last : null)   // C4: never blank while a new key loads
  window has an error and no value → AsyncError (the board shows AsyncSection's error)
  window loading, or range loading with no remembered result → AsyncLoading
  merged = mergeBookingSources(window.value, rangeNow?.bookings ?? [])
  → AsyncData(OpsBookings(
        bookings: opsVisibleBookings(merged, me, desk: desk),   // C11
        all: merged,                       // unscoped; ONLY for the busy hint of 4.3.3 (times, no names)
        rangeError: range.error,
        rangeFull: rangeNow?.full ?? false, rangeLastEnd: rangeNow?.lastEnd,
        scoped: !seesAllBookings(me) && me?.department != desk))

opsVisibleBookings(all, me, desk) =
    me?.department == desk ? all              // the desk sees its own board in full (C11, lead decision)
                           : visibleBookings(all, me)   // everyone else exactly as the CRM (L12)
```
The remembered result belongs to an earlier key; its superset still holds every booking the new key
needs except, for a past day, the bookings that ended between the two lower bounds, which arrive with
the new result a moment later. A past day's board shows `Loading…` figures only when nothing was ever
loaded.
- The query is one chain starting at `.collection('confirmedBookings')`, so `check_indexes` sees it
  (backend.md §4). One inequality plus an order on the same field needs no composite index.
- `travelEndAt` is an ISO string written by `rollUp()`; ISO UTC strings sort in time order.
- Department scoping is the CRM's own `visibleBookings` (`booking_providers.dart:172-186`), composed in
  `ops_sources.dart` (that file stays frozen). `seesAllBookings(me)` = owner, System Admin or Accounts
  (the same three branches). The desk rule of C11 is the only difference, and only on the desk's own
  board: a Transport login on the Hotel board, or a Hotels login on the Transport board, is scoped.
- Limits, stated on screen where it matters (section 5.8):
  - A booking with no dated travel line has no `travelEndAt` and comes only from the 300-booking window;
    such a booking cannot have a trip or stay with a day anyway.
  - A stay or trip whose booking's travel ended more than 15 days before the earliest day shown is not
    loaded. Unmarked stays older than that drop off the Arrivals list silently (accepted, L7).
  - The range is capped at 600 documents in ascending `travelEndAt` (L7), so when it is full the cut
    falls on the bookings that end LATEST. Those can include multi-week packages travelling on the
    chosen day, whose end is weeks away; "only far-future endings are cut" would be wrong. When the cap
    is reached the board says so and names the date from which bookings may be missing (5.8). A
    realtime listener is not paged (pages of a live query shift as documents change); the server
    sweeps are (3.11). If the notice is ever seen on live, raising the cap is the lead's call (R5).
  - A line cancelled on a booking whose other dates ended long ago may be missing (cancelled lines are
    not in the roll-up, `booking_crm.dart:1048-1052`); its reason is still in the booking.
- Cost: the first open reads up to 600 documents (realistically the bookings ending in the last 15 days
  and the future), then only changes. Today, tomorrow and future days of both boards share one listener
  (C4); the listener stays alive 10 minutes after the board is left, so going back and forth is free.

### 3.11 Server alerts (L9 with C1, C5, C9, C13 and C14)

Both rules use the JS twin of 3.1 (`functions/ops-time.js`).

```js
// functions/board-alerts.js
const TRIP_OPS = new Set(["onTheWay", "pickedUp", "dropped", "completed", "noShow"]);
const STAY_OPS = new Set(["checkedIn", "checkedOut", "noShow", "leftEarly"]);
const DORMANT = new Set(["cancelled", "completed", "onHold"]);   // same set as booking-alerts.js:35

// A stored step counts only when it was marked on the line's current day (C14).
function liveOpsStatus(ops, day) {
  const st = String((ops || {}).status || "");
  const at = String((ops || {}).day || "");
  return at && at !== String(day || "") ? "" : st;
}

function tripNeedsDriver(b, c) {
  if (DORMANT.has(String(b.stage || "confirmed"))) return false;
  if (c.kind !== "transport") return false;
  const st = String(c.status || "draft");
  if (st === "cancelled" || st === "declined") return false;
  const f = c.fields || {};
  if (String(f.driverName || "").trim()) return false;
  if (hasDriverPhone(f.driverContact)) return false;          // C9: a driver phone is a driver
  const ops = ((b.ops || {})[c.id] || {});
  return !TRIP_OPS.has(liveOpsStatus(ops, voucherPickup(c).day));   // unknown words ignored, as in Dart
}

function transferNoDriverAlerts(b, nowMs) {                 // pure
  const out = [];
  for (const c of (b.components || [])) {
    if (!tripNeedsDriver(b, c)) continue;
    const pick = voucherPickup(c);                          // ops-time.js
    if (!pick.day) continue;
    const z = zoneOf(c.fields || {});
    let when;
    if (pick.clock) {                                       // within 2 hours of a known time
      const left = instantAt(pick.day, pick.clock, z.zone) - nowMs;
      if (left < 0 || left > 2 * HOUR) continue;
      when = `${pick.clock} pick-up (${ZONE_WORD[z.zone]} time${z.source === "default" ? ", guessed" : ""})`;
    } else {                                                // C13(c): no time set, from 06:00 on its day
      if (nowMs < instantAt(pick.day, "06:00", z.zone) ||
          nowMs >= instantAt(addDays(pick.day, 1), "00:00", z.zone)) continue;
      when = "Pick-up time not set";
    }
    const base = {
      event: "transfer.noDriver",
      key: `trfnodriver_${b.number}_${c.id}_${pick.day}`,
      title: pick.clock ? `Trip starts soon with no driver — ${b.number}`
                        : `Trip today with no driver and no time — ${b.number}`,
      body: [driverRemovedNote(b, c), when, routeOf(c.fields), clip(b.customerName, 60)]
              .filter(Boolean).join(" · "),
      toEmail: "",
    };
    pushForDesks(out, base, clip(b.dept, 40), "transport");
  }
  return out;
}

// S10: when the board's history named a driver and a booking edit removed it, say so.
function driverRemovedNote(b, c) {
  const h = (((b.ops || {})[c.id] || {}).history || []).filter((e) =>
    e && ["assignDriver", "changeDriver", "unassignDriver"].includes(e.action));
  const last = h.sort((x, y) => Date.parse(x.at) - Date.parse(y.at)).pop();
  return last && last.action !== "unassignDriver" && String(last.driverName || "").trim()
    ? "Driver removed by a booking edit" : "";
}

function staysUnmarkedAlerts(b, nowMs) {                    // pure
  const yesterday = addDays(civilDateOf(nowMs, 5), -1);
  for each c with c.kind === "hotel":
    skip when DORMANT stage, status cancelled or declined,
         or STAY_OPS has liveOpsStatus(ops, stayDays(c).checkIn)          // C14
    if (stayDays(c).checkIn !== yesterday) continue;
    base = { event: "stay.unmarked",
             key: `stayunmarked_${b.number}_${c.id}_${yesterday}`,
             title: `Stay not marked yesterday — ${b.number}`,
             body: [clip(b.customerName, 60), `${hotelOf(c)}, ${cityOf(c)}`, `was due ${shortDate(yesterday)}`]
                     .filter(Boolean).join(" · "),
             toEmail: "" };
    pushForDesks(out, base, clip(b.dept, 40), "hotels");
}

// One document for the booking's department; one more for the desk when different.
// An empty booking department sends only the desk copy (never dept '' = everyone).
function pushForDesks(out, base, dept, desk) {
  if (dept) out.push({ ...base, dept });
  if (dept !== desk) out.push({ ...base, dept: desk, key: `${base.key}_${desk}` });
}

// C13(a): one query shape, read in pages until it is exhausted, with a hard page count.
async function pagedRange(db, meterName, lo, hi, { pageSize = 400, maxPages = 10 } = {}) {
  const docs = [];
  let last = null;
  for (let page = 0; page < maxPages; page++) {
    let q = db.collection("confirmedBookings")
      .where("travelEndAt", ">=", lo).where("travelEndAt", "<=", hi)
      .orderBy("travelEndAt");
    if (last) q = q.startAfter(last);
    const snap = count(meterName, await q.limit(pageSize).get());
    docs.push(...snap.docs);
    if (snap.size < pageSize) return { docs, full: false };
    last = snap.docs[snap.docs.length - 1];
  }
  return { docs, full: true };          // stopped at the page cap: logged as an error by the caller
}

async function runTransferNoDriverSweep(db, { queue, nowMs = Date.now(), log = null } = {}) {
  const lo = new Date(nowMs - DAY).toISOString();
  const hi = new Date(nowMs + 60 * DAY).toISOString();
  let got;
  try { got = await pagedRange(db, "cron:transfer-no-driver", lo, hi); }
  catch (e) { return { error: String(e).slice(0, 300) }; }
  // for each doc: for each alert → queue(db, {...a, refPath: `confirmedBookings/${number}`, byEmail: "operations boards"})
  // count raised and dropped exactly as runBookingAlertSweep does (booking-alerts.js:345-374)
  // return { scanned, raised, dropped, full: got.full }
}

async function runStayUnmarkedSweep(db, { queue, nowMs = Date.now(), log = null } = {}) {
  const yesterday = addDays(civilDateOf(nowMs, 5), -1);
  const lo = new Date(startUtcOf(yesterday, 5) - DAY).toISOString();
  const hi = new Date(nowMs + 60 * DAY).toISOString();
  // pagedRange(db, "cron:stay-unmarked", lo, hi) and the same counting as above
}
```
- Paging (C13a): `startAfter` the last document of the previous page, 400 per page, at most 10 pages
  (4,000 bookings). The query is the same single-field, two-bound chain on every page, so it needs no
  composite index. Reads cost the same per document whether paged or capped; the page cap only bounds a
  runaway. A run that stops at the cap returns `full: true`, which the cron logs at ERROR level and the
  read meter counts, so a lost alert is never silent.
- Timing: the sweep runs at minutes 7, 22, 37 and 52 (`server/crons.js:223`), so a trip is first alerted
  between 2 h 00 and 1 h 45 before its pick-up; repeats update the same documents (key per line and day).
  The alert stops once the pick-up passes or a driver (a name or a phone) is set.
- A trip with no time set and no driver is alerted from 06:00 at its pick-up place on its day until the
  day ends there (C13c); older lines picked with a date only are of this kind. Same key, so it is one
  bell item a day, refreshed by each sweep.
- The body says when the clock's zone was guessed (`16:00 pick-up (Saudi time, guessed)`, S11) and
  starts with `Driver removed by a booking edit` when that is what happened (S10).
- `queueStaffNotification` writes the bell and the outbox (`notify-outbox.js:462-543`); with
  `channels: ['inApp']` the outbox resolves to in-app only, so nothing is sent outside the console.
  A repeat of a delivered key only refreshes the bell's words and does not mark it unread
  (`notify-outbox.js:504-529`).
- Owners and System Admins see both copies of an alert whose booking is not in the desk's department
  (they read every notification, `notifications.dart:124-156`). Accepted cost of L9's audience.
- Desk copies follow C11: the desk can see the trip or stay on its own board, and the Hotels desk can
  press there; the Transport desk can press once an admin grants it `bookings.update` (R7). If the lead
  keeps L12 strictly, `pushForDesks` sends only the booking department's copy.
- The stay rule runs at minute 23 of the hours 04-08 UTC (09:23-13:23 PKT, C13b). The first run of
  the morning raises; the later runs find the same keys and only refresh the words, so a restart or a
  deploy at 04:23 costs nothing but a later first alert.
- Nothing reads or writes `settings/notifications`; no existing event, mute or matrix entry changes.

---

## 4. Code layout

All new console code sits under `lib/features/admin/`, inside the deferred admin library
(`app_router.dart:10-13`), so the main bundle budget is untouched (shell.md §3.8) and the density and
toolbar guards cover it. The stream letter in brackets is the owner of the file (section 7).

### 4.1 New files

| Path | Stream | What it holds |
|---|---|---|
| `lib/features/admin/booking_line_merge.dart` | A | `mergeLine`, `LineMerge`, `nextComponentId` (3.8); `TxOutcome` and its three cases (3.9.2), shared by `booking_repo.dart` and `ops_writer.dart` |
| `lib/features/admin/ops/ops_time.dart` | A | zones, `OpsDay`, voucher clock, instants, stay days, word helpers (3.1, 3.2, 3.3.4) |
| `lib/features/admin/ops/ops_model.dart` | A | `TripStep`, `StayStep`, `LineOps`, `OpsHistoryEntry`, `OpsNote`, `OpsActor`, `OpsConflict`, `SavedDriver`, `DriverChoice` |
| `lib/features/admin/ops/trip_logic.dart` | A | `TripView` and every transport rule of 3.2-3.5, actions, stamps, driver options |
| `lib/features/admin/ops/stay_logic.dart` | A | `StayView` and every hotel rule of 3.6-3.7, actions |
| `lib/features/admin/ops/ops_plan.dart` | A | `OpsAction`, `OpsCommand`, `OpsPlan`, `planOps` (3.9.1) and the command builders |
| `lib/features/admin/ops/ops_writer.dart` | A | `OpsWriter`, `FirestoreOpsWriter`, `OfflineOpsWriter`, `DriversEdit`, `applyDriversEdit`, `opsWriterProvider` |
| `lib/features/admin/ops/ops_press.dart` | A | `runBoardPress` |
| `lib/features/admin/ops/ops_sources.dart` | A | providers, `mergeBookingSources`, `opsFreshness`, `rangeKey`, `opsVisibleBookings` (C11), selections, `isOwnerLogin`, `seesAllBookings` (3.10) |
| `lib/features/admin/ops/transport_dispatch.dart` | A creates a stub; B owns the body | `TransportDispatchSection` (public, const constructor) |
| `lib/features/admin/ops/hotel_checkins.dart` | A creates a stub; D owns the body | `HotelCheckinsSection` (public, const constructor) |
| `lib/features/admin/ops/ops_ui.dart` | S | the shared board widgets (4.3.8) |
| `lib/features/admin/ops/transport_board.dart` | B | tiers, columns, column headers |
| `lib/features/admin/ops/transport_card.dart` | B | `TripCard` |
| `lib/features/admin/ops/transport_list.dart` | B | the List view (`AppTable`) |
| `lib/features/admin/ops/transport_timeline.dart` | B | `DayTimeline` (compact, large, phone sheet) |
| `lib/features/admin/ops/transport_dialogs.dart` | B | trip dialog, assign / change driver dialog |
| `lib/features/admin/ops/drivers_dialog.dart` | B | Manage drivers dialog and the driver form |
| `lib/features/admin/ops/hotel_stays_table.dart` | D | `StaysTable` and the pure `stayColumnWidths` (5.6.1) |
| `lib/features/admin/ops/hotel_stay_card.dart` | D | `StayCard` |
| `lib/features/admin/ops/hotel_dialogs.dart` | D | stay dialog, left-early dialog, early check-out question |
| `functions/ops-time.js` | C | JS twin of `ops_time.dart` (the parts the server needs) |
| `functions/board-alerts.js` | C | the two alert rules and their sweeps (3.11) |
| `tool/rules/opstime.fixtures.json` | A | the shared fixture (6.2) |
| `tool/rules/opstime.test.mjs` | C | JS side of the fixture |
| `tool/rules/boardalerts.test.mjs` | C | both alerts, keys, audience, wiring |
| `tool/rules/boardwrites.test.mjs` | C | emulator rig: the board's writes against the rules file named by `RULES_FILE` |
| `test/support/fake_ops_writer.dart` | A | `FakeOpsWriter` (4.4) |
| `test/support/ops_sample_days.dart` | A | the sample transport and hotel days, sample staff (6.3) |
| Dart tests listed in 6.1 | per row | |

### 4.2 Changed files

| Path | Stream | Change, and nothing else |
|---|---|---|
| `lib/data/models/booking_crm.dart` | A | `ops` field: doc comment, constructor parameter, `fromMap`, carried in `copyWith` (1.8). |
| `lib/data/models/booking_spec.dart` | A | Five `BookingField`s appended to `kTransportSpec.fields` (1.7). |
| `lib/features/admin/booking_repo.dart` | A | Public `rederiveBooking(b, {now})` used by `save()`; public `bookingTimelineEvent(what, by, {detail})` with `_event` delegating to it; `BookingSaveRefused`; transactional `updateComponent` / `addComponent` (3.9.3); `saveFresh`, the six pure `with…` changes, new `addCost` / `removeCost`, and the bodies of `cancel`, `setTask`, `setStage`, `markRefundPaid` moved onto `saveFresh` with unchanged signatures (3.9.5, C12); import of `booking_line_merge.dart`. `save()` and `create()` unchanged. |
| `lib/features/admin/widgets/console_hero.dart` | S | `HeroStat` gains `final bool warn` (default false): an 8 px dot in `ConsoleDark.warning` before the label, wrapped in `ExcludeSemantics`. `ConsoleDark.warning` (`tokens.dart:370`) is used because the band is navy in both brightnesses; it measures 5.24:1 on the band's lightest blue (shell.md §3.1). And `final int captionLines` (default 1): when 2, the caption wraps to at most two lines in a box of fixed two-line height, so tiles in a row stay level (S06). No change at the defaults. |
| `lib/features/admin/widgets/console_components.dart` | S | `SegmentedOption` gains `final IconData? icon` (default null): a 16 px icon 6 px before the label, coloured like the label. `SegmentedFilter` gains `final bool compact` (default false): horizontal padding 8 instead of 16, the segments fill the track in proportion to their label length (label plus count, in characters), each label in a `FittedBox(fit: BoxFit.scaleDown)` so it never wraps or cuts (UX S10). No change at the defaults (135 call sites). |
| `lib/features/admin/widgets/admin_ui.dart` | S | `StatCard` gains `final bool warn` (default false: an 8 px `cc.warning` dot before the label, `ExcludeSemantics`) and `final int textLines` (default 1: the label and the caption may wrap to that many lines, in boxes of fixed height so tiles in a row stay level) (S06, S07). Nothing else in the file changes; `runGuarded`, `DetailRow` and the rest stay byte for byte. |
| `lib/features/admin/booking_costing.dart` | E | `_addCost` calls `repo.addCost(b, line)` and `_removeCost` calls `repo.removeCost(b, line)` instead of `_write(…, [...b.otherCosts …])`; `_write` is deleted (C12). Nothing else changes. |
| `lib/features/admin/booking_quick_add.dart` | E | A copy no longer carries the driver: `_duplicateFrom` and the `Save & Duplicate` branch drop `driverName` and `driverContact` (1.7, S8). The pinned lines stay. |
| `lib/data/models/notify_events.dart` | C | Two `NotifyEvent`s after `booking.voucher` (4.5.3). |
| `functions/notify-events.js` | C | Two `ev(...)` after `booking.voucher`, same order (4.5.3). |
| `server/crons.js` | C | The 15-minute booking job runs `runTransferNoDriverSweep` after `runBookingAlertSweep`; a new job `"23 4-8 * * *"` runs `runStayUnmarkedSweep` (4.5.4, C13). |
| `lib/features/admin/admin_dashboard.dart` | E | Two imports; two `_Section`s directly after Booking CRM (after line 191); `tag: navTagFor(s.label, DateTime.now().toUtc())` in the `AdminNavItem` mapping (`admin_dashboard.dart:753-776`). |
| `lib/features/admin/widgets/admin_nav_config.dart` | E | `AdminNavItem.tag` (`String?`, default null); `navTagFor` and `kOpsNewTagUntil`; the two entries mirrored into `kAdminNavItems` after Booking CRM; the header count 38 → 40. |
| `lib/features/admin/widgets/admin_sidebar.dart` | E | `_NavRow` draws the tag pill after the label and before the badge, expanded rail only (`admin_sidebar.dart:600-623`). |
| `lib/features/admin/admin_dashboard_home.dart` | E | `_OperationsToday`: a `Wrap` of up to two `TextButton.icon`s under the tiles (5.11.3). The header and "Open Booking CRM" stay exactly as they are (pinned by `test/operations_today_test.dart:154-166`). |
| `lib/features/admin/booking_detail.dart` | E | "Copy flight number" in the service editor (5.11.4): a public pure helper `flightNumberChoices`, one new optional parameter on `_ComponentEditor`, and a button under the Flight number field. The source-pinned lines of `test/booking_transfer_clock_test.dart:403-424` are not touched. The calls to `repo.cancel`, `repo.setTask`, `repo.setStage` and `repo.markRefundPaid` stay as they are; their new refusals reach `runGuarded` as `BookingSaveRefused` and read as plain words. |

Files that MUST NOT change: `firestore.rules`, `firestore.indexes.json`, `functions/booking-alerts.js`,
`functions/booking-voucher.js`, `functions/voucher-model.js`, `functions/voucher-pdf.js`,
`functions/booking-mirror.js`, `functions/notify-outbox.js`, `server/triggers.js`, `server/app.js`,
`server/index.js` (never opened), every `tool/build/check_*.mjs`, `.github/workflows/deploy.yml`,
`Dockerfile`, `server/Dockerfile`, `lib/features/admin/admin_providers.dart`,
`lib/features/admin/booking_providers.dart`, `lib/features/admin/widgets/app_table.dart`.

### 4.3 Dart public API

#### 4.3.1 `ops_time.dart`

```dart
enum OpsZone {
  pk(5, 'Pakistan'), ae(4, 'UAE'), sa(3, 'Saudi');
  const OpsZone(this.offsetHours, this.word);
  final int offsetHours;
  final String word;
}

@immutable
class OpsDay implements Comparable<OpsDay> {
  const OpsDay(this.year, this.month, this.day);
  final int year, month, day;
  static OpsDay? tryParse(String? iso);                 // 'YYYY-MM-DD' and a real date only
  factory OpsDay.ofInstant(DateTime utc, int offsetHours);
  String get iso;                                       // 'YYYY-MM-DD'
  OpsDay addDays(int days);
  int daysUntil(OpsDay other);                          // other - this, in days
  DateTime startUtc(int offsetHours);                   // 00:00 local, as a UTC instant
  DateTime get asUtcDate;                               // DateTime.utc(y, m, d), for DateFormat
  // ==, hashCode, compareTo, toString => iso
}

OpsDay saudiToday(DateTime nowUtc);
OpsDay pakistanToday(DateTime nowUtc);

const Map<OpsZone, List<String>> kOpsZoneWords;         // 3.1.2, lower case
const Map<OpsZone, List<String>> kOpsZoneCodes;         // 3.1.2, capitals

({OpsZone zone, String source}) zoneOf(Map<String, dynamic> fields);
({OpsDay? day, String? clock, bool fromText}) voucherPickup(BookingComponent line);
DateTime instantAt(OpsDay day, String clock, OpsZone zone);
({OpsDay day, String clock, String text})? voucherDropoff(
    BookingComponent line, ({OpsDay? day, String? clock, bool fromText}) pick);
({OpsDay? checkIn, OpsDay? checkOut}) stayDays(BookingComponent line);

String clockOf(DateTime utc, int offsetHours);          // 'HH:MM'
int minutesUntil(DateTime at, DateTime nowUtc);         // 3.2
String durationWords(int minutes);                      // '1 h 40 min'
String durationSpoken(int minutes);                     // '1 hour 40 minutes'
String dayWords(OpsDay day, OpsDay today);              // 'today' | 'tomorrow' | 'yesterday' | 'on 10 Dec'
String longDate(OpsDay day);                            // 'Tuesday, 8 December 2026'
String shortDate(OpsDay day, {bool weekday = true});    // 'Mon 7 Dec' | '7 Dec'
String stampWhen(DateTime at, DateTime nowUtc, OpsZone zone);   // '14:10' | '7 Dec, 18:15'
String fullStamp(DateTime at, OpsZone zone);            // 'Tue 8 Dec 2026, 14:15 Saudi time (16:15 Lahore)'
String shortName(String name, String email);            // 'Sana K.'
String normName(String name);
String phoneDigits(Object? phone);                      // the characters '0'..'9' only
bool hasDriverPhone(Object? phone);                     // phoneDigits(phone).length >= 7 (C9)
String driverKey(String name, Object? phone);           // '<normName(name)>|<phoneDigits(phone)>'
```

#### 4.3.2 `ops_model.dart`

```dart
enum TripStep {
  requested('requested', 'Requested'), driverAssigned('driverAssigned', 'Driver assigned'),
  onTheWay('onTheWay', 'On the way'), pickedUp('pickedUp', 'Picked up'),
  dropped('dropped', 'Dropped'), completed('completed', 'Completed'),
  cancelled('cancelled', 'Cancelled'), noShow('noShow', 'No-show'), declined('declined', 'Declined');
  const TripStep(this.id, this.label);
  final String id, label;
  bool get isOpen;                                  // requested, driverAssigned, onTheWay, pickedUp
  static TripStep? byId(String? id);
}

enum StayStep {
  reserved('reserved', 'Reserved'), confirmed('confirmed', 'Confirmed'),
  checkedIn('checkedIn', 'Checked in'), checkedOut('checkedOut', 'Checked out'),
  noShow('noShow', 'No-show'), leftEarly('leftEarly', 'Left early'),
  cancelled('cancelled', 'Cancelled'), declined('declined', 'Declined');
  const StayStep(this.id, this.label);
  final String id, label;
  bool get notMarked;                               // reserved, confirmed
  bool get isClosed;                                // cancelled, declined, noShow
  static StayStep? byId(String? id);
}

const Set<String> kTripOpsStatuses = {'onTheWay', 'pickedUp', 'dropped', 'completed', 'noShow'};
const Set<String> kStayOpsStatuses = {'checkedIn', 'checkedOut', 'noShow', 'leftEarly'};

@immutable
class OpsHistoryEntry {
  final String action, from, to, by, byName, reason;
  final DateTime? at;
  final String driverName, driverContact, driverVehicle, prevDriverName, prevDriverContact;
  final String prevLineStatus, restoredLineStatus, leftOn;
  factory OpsHistoryEntry.fromMap(Map<dynamic, dynamic> m);   // tolerant: missing/odd values read as ''
}

@immutable
class OpsNote {
  final DateTime? at;
  final String by, byName, headline, text;
  factory OpsNote.fromMap(Map<dynamic, dynamic> m);
}

@immutable
class LineOps {
  final String status;                    // '' when absent or not a known word for its kind
  final OpsDay? day;                      // the line's day at the last state-changing press (C14)
  final DateTime? statusAt, checkedInAt, checkedOutAt;
  final String statusBy, statusByName, reason;
  final OpsDay? leftOn;
  final List<OpsHistoryEntry> history;    // stored order
  final List<OpsNote> notes;              // stored order
  static const LineOps none;
  factory LineOps.fromMap(Object? raw);   // never throws; non-maps read as none
  static LineOps of(ConfirmedBooking b, String cid);
  OpsHistoryEntry? get lastChange;        // greatest `at`
  OpsNote? get latestNote;                // greatest `at`
  DateTime? get freshness;                // latest of statusAt, history[].at, notes[].at
}

@immutable
class OpsActor { const OpsActor(this.email, this.name); final String email, name; }

class OpsConflict implements Exception {
  const OpsConflict(this.message);
  final String message;
  @override String toString() => message;
}

@immutable
class SavedDriver {
  final String id, name, phone, vehicle;
  final bool active;
  factory SavedDriver.fromMap(Map<dynamic, dynamic> m);
  Map<String, Object> toMap();
  static List<SavedDriver> listFrom(Map<String, dynamic>? doc);  // missing doc → []
}

enum DriverSource { saved, recent, typed }

@immutable
class DriverChoice {
  final String name, phone, vehicle;      // name 2-60 chars; phone with at least 7 digits, ALWAYS (S9)
  final DriverSource source;
  final String savedId;                   // '' unless saved
}
```

#### 4.3.3 `trip_logic.dart`

```dart
enum FlightGap { none, noFlight, numberMissing }

@immutable
class TripView {
  final ConfirmedBooking booking;
  final BookingComponent line;
  final LineOps ops;
  final TripStep step;
  final OpsDay? day;                // voucher day (L6)
  final OpsDay? boardDay;           // the Saudi date of pickupAt, else day (3.1.7, C10)
  final bool driverPhoneOnly;       // a driver phone and no name (C9)
  final bool driverNameRemoved;     // the history named a driver a booking edit removed (S10)
  final ({TripStep step, OpsDay day})? rescheduledFrom;   // a stored step ignored by C14
  final String driverKey;           // driverKey(driverName, driverContact), for OpsCommand
  final String? clock;              // voucher clock; null = Time not set
  final bool clockFromText;         // false = saved before 8 Dec, voucher reads startAt
  final OpsZone zone;
  final String zoneSource;          // 'pickupPoint' | 'airport' | 'route' | 'dropPoint' | 'default'
  final DateTime? pickupAt, dropoffAt;
  final String? dropoffText;
  final String driverName, driverPhone, from, to, route, vehicle, leadPassenger;
  final int? passengers;
  final String flightRow;           // '' when none
  final FlightGap flightGap;
  final String supplierPill, bookingPill, reasonTitle, reasonText;
  String get key;                   // '<number>#<cid>', as the register's Row Key
}

TripStep deriveTripStep(ConfirmedBooking b, BookingComponent line, LineOps ops);
TripView tripViewOf(ConfirmedBooking b, BookingComponent line);
List<TripView> tripsOn(Iterable<ConfirmedBooking> bookings, OpsDay day);   // boardDay == day
List<TripView> crossMidnightUrgent(Iterable<ConfirmedBooking> bookings,
    {required DateTime now, required OpsDay todaySa});   // tomorrow's urgent trips, for the notice (3.3.2)
int undatedTripCount(Iterable<ConfirmedBooking> bookings);   // live bookings, transport lines with no day

enum ChipTone { amber, grey, blue }
@immutable class TripChip { final String text, spoken; final ChipTone tone; }
TripChip? tripChip(TripView t, DateTime now);
bool tripIsUrgent(TripView t, DateTime now);
int compareForColumn(TripView a, TripView b, DateTime now);
int compareForList(TripView a, TripView b, DateTime now);
Map<TripStep, List<TripView>> tripColumns(List<TripView> trips, DateTime now);  // keys: the 8 columns; declined inside cancelled

@immutable class OpsFigure { final String label, value, caption; final bool warn; }
List<OpsFigure> tripFigures(List<TripView> trips,
    {required DateTime now, required OpsDay day, required OpsDay todaySa});

enum BarKind { noDriver, assigned, onRoad, done, closed }
@immutable class TimelineBar { final TripView trip; final DateTime start, end; final BarKind kind; final int subRow; }
@immutable class TimelineLane {
  final String title;               // 'No driver' or the driver's name
  final bool isNoDriver;
  final String caption, phoneCaption;
  final int tripCount, subRows;
  final List<TimelineBar> bars;
}
@immutable class TimelineDay {
  final List<TimelineLane> lanes;
  final List<TripView> noTime;      // strip 'No time set'
  final DateTime axisStart;         // no "outside" strip: every timed trip is inside its board day (3.1.7)
}
TimelineDay timelineDay(List<TripView> trips, List<SavedDriver> saved, OpsDay day);
String shortRoute(TripView t);

enum TripAction {
  assignDriver, changeDriver, removeDriver, markOnTheWay, markPickedUp, markDropped,
  markCompleted, backToDriverAssigned, backToOnTheWay, backToPickedUp, backToDropped,
  noShow, undoNoShow, cancel, undoCancel, addNote,
}
Set<TripAction> tripActions(TripView t,
    {required bool canEdit, required DateTime now, required OpsDay todaySa});   // 2.2 + 2.7
TripAction? cardAction(TripView t,
    {required bool canEdit, required DateTime now, required OpsDay todaySa});   // the card's one button
String tripStamp(TripView t, {required DateTime now, required Map<String, String> namesByEmail});

@immutable class DriverOption {
  final DriverChoice choice;
  final List<TripView> tripsThatDay;  // other trips of this driver on the day
  final String? busyAt;               // 'HH:MM' of a trip within 90 min of this one, else null
}
List<DriverOption> driverOptions({
  required List<SavedDriver> saved, required Iterable<ConfirmedBooking> bookings,
  required List<TripView> dayTrips, required TripView forTrip, String query = '',
});  // saved active drivers first, then up to 8 recent drivers not already saved (by normName or phone
     // digits), taken ONLY from lines that hold both a name and a driver phone (S9), so every option
     // carries a phone. `bookings` and `dayTrips` here are UNSCOPED (OpsBookings.all, S23): a shared
     // driver busy on another department's trip shows `Busy at 16:05`; the hint shows times and
     // counts only, never a customer, a route or a booking number.

bool tripNeedsDriverAlert(ConfirmedBooking b, BookingComponent line);   // parity with JS tripNeedsDriver
```

#### 4.3.4 `stay_logic.dart`

```dart
@immutable
class StayView {
  final ConfirmedBooking booking;
  final BookingComponent line;
  final LineOps ops;
  final StayStep step;
  final OpsDay checkIn;
  final OpsDay? checkOut;
  final int? nights, guests;
  final String guest, hotel, city, room, mealPlan, confirmation, supplier;
  final String supplierPill, bookingPill, reasonTitle, reasonText;   // supplierPill only Draft / Waitlisted
  final ({StayStep step, OpsDay day})? rescheduledFrom;              // a stored step ignored by C14
  String get key;
}

StayStep deriveStayStep(ConfirmedBooking b, BookingComponent line, LineOps ops);
List<StayView> allStays(Iterable<ConfirmedBooking> bookings);  // every hotel line with a check-in day
int undatedStayCount(Iterable<ConfirmedBooking> bookings);

@immutable class StayFlags {
  final bool notMarkedArrival, notMarkedDeparture, noConfirmation;
  final bool overdue;              // not marked AND past 03:00 PKT of the next day (data C9)
  final String? flagText;          // the not-marked text of 3.6.3, null when none
  bool get flagged;                // overdue or noConfirmation
  bool get flagIsAmber;            // overdue; a not-marked stay before 03:00 PKT has a grey flag
}
StayFlags stayFlags(StayView s, {required OpsDay todayPk, required OpsDay alarmDay});

enum StayTab { arrivals, inHouse, departures, all }
@immutable class StayGroup { final String title; final List<StayView> stays; }
List<StayGroup> stayGroups(List<StayView> stays, StayTab tab,
    {required OpsDay day, required OpsDay todayPk});        // 3.6.4, empty groups dropped
Map<StayTab, int> stayTabCounts(List<StayView> stays,
    {required OpsDay day, required OpsDay todayPk});
List<OpsFigure> stayFigures(List<StayView> stays,
    {required OpsDay day, required OpsDay todayPk});        // 3.7

@immutable class StayButton { final String text; final bool dark; final StayAction action; }
enum StayAction {
  checkIn, checkOut, noShow, cancel, leftEarly, undoCheckIn, undoCheckOut,
  undoNoShow, undoLeftEarly, undoCancel, addNote,
}
StayButton? stayButton(StayView s, StayTab tab, {required bool canEdit, required OpsDay todayPk});
Set<StayAction> stayActions(StayView s, {required bool canEdit, required OpsDay todayPk});
String stayStamp(StayView s, {required DateTime now});
    // 'Rescheduled since marked <step> on <d MMM>' when rescheduledFrom != null (C14); else
    // 'by Sana K. · 14:10' when the latest history entry's `to` is the current step (as tripStamp, data C1);
    // else 'Changed on the booking' when history exists; else ''

bool stayUnmarkedYesterday(ConfirmedBooking b, BookingComponent line, DateTime nowUtc);  // parity with JS
```

#### 4.3.5 `ops_plan.dart`

```dart
enum OpsAction { tripAdvance, tripBack, tripNoShow, assignDriver, changeDriver,
                 cancelLine, undoCancel, stayCheckIn, stayCheckOut, stayNoShow,
                 stayLeftEarly, stayUndo, addNote }
class OpsCommand { /* fields of 3.9.1; const constructor */ }
class OpsPlan { /* fields of 3.9.1 */ }
sealed class PlanResult {}   // Planned(OpsPlan) | Refused(String message), 3.9.1
PlanResult planOps(ConfirmedBooking fresh, OpsCommand cmd,
    {required OpsActor actor, required DateTime now});   // never throws

/// The only way the UI builds commands, so a card and its dialog cannot disagree.
OpsCommand tripCommand(TripView t, TripAction a,
    {String reason = '', DriverChoice? driver, String headline = '', String text = ''});
OpsCommand stayCommand(StayView s, StayAction a,
    {String reason = '', OpsDay? leftOn, String headline = '', String text = ''});
```

#### 4.3.6 `ops_writer.dart` and `ops_press.dart`

```dart
abstract interface class OpsWriter {
  Future<void> run(OpsCommand cmd);          // throws, AFTER the transaction: OpsConflict, or the body's own error
  Future<void> editDrivers(DriversEdit edit);   // the same
}
class FirestoreOpsWriter implements OpsWriter {
  FirestoreOpsWriter(FirebaseFirestore db, OpsActor actor);   // 3.9.2, 3.9.4
}
class OfflineOpsWriter implements OpsWriter {                  // no Firebase app (tests, misconfiguration)
  const OfflineOpsWriter();                                    // throws StateError('The console is not connected.')
}
sealed class DriversEdit {}
final class AddDriver extends DriversEdit { AddDriver(this.driver); final SavedDriver driver; }
final class UpdateDriver extends DriversEdit { UpdateDriver(this.driver); final SavedDriver driver; }
final class SetDriverActive extends DriversEdit { SetDriverActive(this.id, this.active); final String id; final bool active; }
final class DeleteDriver extends DriversEdit { DeleteDriver(this.id); final String id; }
sealed class DriversResult {}   // DriversNext(List<SavedDriver> drivers) | DriversRefused(String message)
DriversResult applyDriversEdit(List<SavedDriver> list, DriversEdit edit,
    {String Function()? newId});   // pure; never throws (3.9.4)

final opsWriterProvider = Provider<OpsWriter>((ref) {
  final me = ref.watch(staffSelfProvider).value;
  if (!FirebaseBootstrap.initialized || me == null) return const OfflineOpsWriter();
  return FirestoreOpsWriter(FirebaseFirestore.instance, OpsActor(me.email, me.name));
});

/// ops_press.dart — runGuarded, plus the conflict as a plain message.
Future<bool> runBoardPress(BuildContext context, Future<void> Function() op,
    {required String success, String? denied});   // denied: the drivers text of 2.6 for editDrivers
```
`runBoardPress` calls `runGuarded(context, () async { try { await op(); } on OpsConflict catch (e) { conflict = e; } }, denied: denied ?? '<2.6 bookings.update text>')`, then shows the conflict message or `success` in a `SnackBar`. It returns true only when the write landed. The `on OpsConflict` clause works on the web because the writer raises `OpsConflict` only after `runTransaction` has returned (3.9.2).

#### 4.3.7 `ops_sources.dart`

```dart
const kOpsRangeLimit = 600;
const kOpsRangeLookbackDays = 15;

final opsClockProvider = Provider<DateTime Function()>((ref) => () => DateTime.now().toUtc());

String rangeKey(OpsDay chosen, OpsDay todayPk);         // 3.10
String rangeLowerBoundIso(String key);

@immutable class OpsRangeResult {
  final List<ConfirmedBooking> bookings; final bool full;
  final DateTime? lastEnd;                 // travelEndAt of the last document (the notice's date, 5.8)
}
final opsRangeBookingsProvider =
    StreamProvider.autoDispose.family<OpsRangeResult, String>((ref, key) { /* 3.10, keepAlive 10 min */ });
final lastOpsRangeProvider =
    NotifierProvider<LastOpsRangeNotifier, OpsRangeResult?>(LastOpsRangeNotifier.new);   // C4

List<ConfirmedBooking> mergeBookingSources(
    List<ConfirmedBooking> window, List<ConfirmedBooking> range);
DateTime? opsFreshness(ConfirmedBooking b);

List<ConfirmedBooking> opsVisibleBookings(List<ConfirmedBooking> all, StaffMember? me,
    {required Department desk});           // C11; Department.transport or Department.hotels

@immutable class OpsBookings {
  final List<ConfirmedBooking> bookings;   // merged and scoped (opsVisibleBookings)
  final List<ConfirmedBooking> all;        // merged, unscoped: ONLY for the driver busy hint (S23)
  final Object? rangeError;
  final bool rangeFull, scoped;
  final DateTime? rangeLastEnd;
}
final opsBookingsProvider = Provider.autoDispose
    .family<AsyncValue<OpsBookings>, (String, Department)>((ref, arg) { /* 3.10 */ });

final transportDriversProvider = StreamProvider<List<SavedDriver>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance.collection('settings').doc('transportDrivers')
      .snapshots().map((d) => SavedDriver.listFrom(d.data()));
});

enum OpsDayKind { today, tomorrow, picked }
@immutable class OpsDayPick {
  const OpsDayPick.today(); const OpsDayPick.tomorrow(); const OpsDayPick.picked(OpsDay day);
  final OpsDayKind kind; final OpsDay? day;
  OpsDay resolve(OpsDay today);
}
class OpsDayPickNotifier extends Notifier<OpsDayPick> {
  @override OpsDayPick build() => const OpsDayPick.today();
  void showToday(); void showTomorrow();
  void pick(OpsDay day, OpsDay today);     // today or tomorrow → those kinds, so their button lights
}
final transportDayProvider = NotifierProvider<OpsDayPickNotifier, OpsDayPick>(OpsDayPickNotifier.new);
final hotelDayProvider = NotifierProvider<OpsDayPickNotifier, OpsDayPick>(OpsDayPickNotifier.new);

enum TransportView { board, list, calendar }
final transportViewProvider = NotifierProvider<TransportViewNotifier, TransportView>(TransportViewNotifier.new);
final hotelTabProvider = NotifierProvider<StayTabNotifier, StayTab>(StayTabNotifier.new);

bool isOwnerLogin(StaffMember? me);      // superAdmin department AND kSuperAdminEmails.contains(email) (C7)
bool seesAllBookings(StaffMember? me);   // the three branches of visibleBookings
```
Every provider returns empty or loading when `FirebaseBootstrap.initialized` is false, as
`confirmedBookingsProvider` does (`booking_providers.dart:46`), so the existing dashboard tests that pump
the whole console keep working. Selections are kept for the console session (not auto-disposed), so
leaving a board and coming back keeps its day, view and tab (shell.md §1.6).

#### 4.3.8 `ops_ui.dart` (stream S)

Presentation only: no providers, no ops logic imports, only `cc`, `AppColors`, `AppType`, `AppSpace`,
`AppRadius` and the console widgets.

```dart
enum OpsTone { amber, grey, blue, green, red }
Color opsToneColor(OpsTone t);   // warning, textTertiary, info, success, error (all cc)

/// Every layout decision of both boards, computed ONCE from W (5.1) and passed down.
@immutable class OpsLayout {
  factory OpsLayout.of(double w);                // pure; unit-tested at every threshold ±1
  final double w;
  final bool phone;          // W < 608 (pane < 640)
  final bool bandPhone;      // W < 560
  final bool bandWide;       // W > 984
  final bool timelineFull;   // W > 924
  final bool fourColumns;    // W > 1064
  final bool fullDetail;     // W > 1124 (weekday in the stays table, card padding 14 instead of 12)
  final bool staysTable;     // W >= 1060
  final bool listTable;      // W >= 1060
}

class OpsBand extends StatelessWidget {          // one navy band; layout decided by the caller (S05)
  const OpsBand({super.key, required this.layout, required this.title, required this.subtitle,
      required this.dateLabel, required this.figures, required this.selected,
      required this.onToday, required this.onTomorrow, required this.onPickDate});
  final OpsLayout layout;                        // bandWide / bandPhone come from here, never measured inside
  final String title, subtitle, dateLabel;
  final List<({String label, String value, String caption, bool warn})> figures;  // exactly 4
  final OpsDayButton selected;                   // enum OpsDayButton { today, tomorrow, pick }
  final VoidCallback onToday, onTomorrow, onPickDate;
}
class OpsFocusRing extends StatefulWidget {      // the console's _FocusRing pattern (admin_ui.dart:1141-1172),
  const OpsFocusRing({super.key, required this.builder});   // public here: a Focus whose onFocusChange
  final Widget Function(bool focused) builder;   // calls setState; the builder draws a 2 px cc.ink500 edge
}
class OpsDetailRow extends StatelessWidget {     // DetailRow's look with a styled value (S20)
  const OpsDetailRow(this.label, this.value, {super.key, this.valueStyle});
  final String label, value; final TextStyle? valueStyle;
}
class OpsStatusBox extends StatelessWidget {     // sentence + steps; showSteps false when layout.phone
  const OpsStatusBox({super.key, required this.sentence, required this.steps,
      required this.whenNeeded, this.showSteps = true});
  final String sentence;
  final List<Widget> steps, whenNeeded;          // StatusChip widgets, joined by '›' here
}
class OpsLegendCard extends StatelessWidget { /* 'Status steps' card for phones */ }
class OpsFlag extends StatelessWidget {          // sentence-case label chip: 24 px high, 12/600, 9% tint
  const OpsFlag(this.text, {super.key, required this.tone, this.icon, this.semanticsLabel});
}
class OpsCountPill extends StatelessWidget { const OpsCountPill(this.count, {super.key}); }
class OpsClockPill extends StatelessWidget {     // 'Saudi time now 14:20 · Lahore 16:20'
  const OpsClockPill({super.key, required this.saudi, required this.lahore, this.plain = false});
}
class OpsNoticeRow extends StatelessWidget {     // amber icon, 13 px text, optional TextButton (5.8)
  const OpsNoticeRow(this.text, {super.key, this.actionLabel, this.onAction});
}
class OpsTierHeader extends StatelessWidget { /* title 15/600, count pill, hint right or below */ }
class OpsColumnHeader extends StatelessWidget { /* 22 px tone circle with step number or icon, title, count */ }
class OpsEmptyColumn extends StatelessWidget { /* 56 px quiet box 'No trips' */ }
class OpsGroupRow extends StatelessWidget { /* paper ground, 12/600 title, white count pill */ }
class OpsNoteBlock extends StatelessWidget {     // amber block: headline, text, 'Note by …'
  const OpsNoteBlock({super.key, required this.headline, required this.text, required this.stamp});
}
class OpsReasonBlock extends StatelessWidget {   // red block: title, reason
  const OpsReasonBlock({super.key, required this.title, required this.text});
}
class DashedRRectPainter extends CustomPainter {
  DashedRRectPainter({required this.color, this.radius = 8, this.dash = 4, this.gap = 3, this.strokeWidth = 1.2});
}
Color onFill();                                  // cc.dark ? cc.paper : Colors.white (admin_ui.dart:1054-1060)

Future<String?> showOpsReasonDialog(BuildContext context, {required String title,
    required String message, required String actionLabel, bool destructive = false});
Future<({String headline, String text})?> showOpsNoteDialog(BuildContext context);
```

### 4.4 The test seam and the fake writer

- Widget tests override `opsWriterProvider` with `FakeOpsWriter`, and the data providers with
  `Stream.value(...)`: `staffSelfProvider`, `staffListProvider`, `confirmedBookingsProvider`,
  `opsRangeBookingsProvider` (family: `overrideWith((ref, key) => Stream.value(...))`),
  `transportDriversProvider`, and `opsClockProvider` (a fixed instant).
- `test/support/fake_ops_writer.dart`:

```dart
class FakeOpsWriter implements OpsWriter {
  FakeOpsWriter(List<ConfirmedBooking> bookings,
      {this.actor = const OpsActor('tester@example.test', 'Test User'), DateTime Function()? clock});
  final OpsActor actor;
  final List<OpsCommand> commands = [];
  final List<DriversEdit> driverEdits = [];
  List<SavedDriver> drivers = [];
  Object? failNext;                         // thrown once by the next call (OpsConflict, or an error whose text holds 'permission-denied')
  Stream<List<ConfirmedBooking>> get bookings;   // feed confirmedBookingsProvider with it
  Stream<List<SavedDriver>> get savedDrivers;
  Map<String, dynamic> rawDoc(String number);    // what Firestore would hold, for assertions
  @override Future<void> run(OpsCommand cmd);    // records, then planOps() on its raw copy and applies the plan
  @override Future<void> editDrivers(DriversEdit edit);
}
```
The fake applies a plan the way Firestore does: ops-only plans set and delete leaves and append to
`history`/`notes`; line plans merge `nextBooking.toMap()` with `updatedAt = plan.atIso` (arrays
replaced, maps merged) and then the nested `ops` leaves; every plan appends its timeline map to
`timeline(number)`. On `Refused` it throws `OpsConflict`, exactly as the real writer does after its
transaction. Because it runs the real `planOps`, widget tests exercise the real rules, and `rawDoc` lets
them assert that `updatedAt` did not move on an ops-only press. The fake cannot show the web's error
boxing (M1); that is covered by the source guard of 6.4 item 13 and by E2E step 5 in a real browser.

### 4.5 Server and JS API

#### 4.5.1 `functions/ops-time.js`

```js
"use strict";
const ZONE_OFFSET = { PK: 5, AE: 4, SA: 3 };
const ZONE_WORD = { PK: "Pakistan", AE: "UAE", SA: "Saudi" };
const ZONE_WORDS = { PK: [...], AE: [...], SA: [...] };   // 3.1.2, lower case
const ZONE_CODES = { PK: [...], AE: [...], SA: [...] };   // 3.1.2, capitals

function zoneOf(fields) {}              // -> { zone: "PK" | "AE" | "SA", source }; Airport field first,
                                        //    PK/AE beat SA inside one text (3.1.2)
function phoneDigits(s) {}              // -> the characters 0-9 of s
function hasDriverPhone(s) {}           // -> phoneDigits(s).length >= 7 (C9)
function parseDay(s) {}                 // "YYYY-MM-DD" -> { y, m, d } | null (real dates only)
function civilDateOf(ms, offsetH) {}    // -> "YYYY-MM-DD"
function clockOf(ms, offsetH) {}        // -> "HH:MM"
function addDays(day, n) {}             // -> "YYYY-MM-DD"
function startUtcOf(day, offsetH) {}    // -> ms of 00:00 local
function voucherPickup(line) {}         // -> { day, clock, fromText }
function instantAt(day, clock, zone) {} // -> ms
function voucherDropoff(line, pick) {}  // -> { day, clock, text } | null
function stayDays(line) {}              // -> { checkIn, checkOut }
function shortDate(day) {}              // -> "Mon 7 Dec" (Intl en-GB, timeZone UTC)

module.exports = { ZONE_OFFSET, ZONE_WORD, ZONE_WORDS, ZONE_CODES, zoneOf, phoneDigits,
  hasDriverPhone, parseDay, civilDateOf, clockOf, addDays, startUtcOf, voucherPickup, instantAt,
  voucherDropoff, stayDays, shortDate };
```
Pure; no `require` of anything but Node built-ins; never reads the fixture at run time (the server
image copies only `functions/*.js`, `server/Dockerfile`).

#### 4.5.2 `functions/board-alerts.js`

```js
"use strict";
const { count } = require("./read-meter");
const t = require("./ops-time");
module.exports = {
  TRIP_OPS, STAY_OPS,
  liveOpsStatus,             // (ops, day) -> the stored step, or "" when marked on another day (C14)
  tripNeedsDriver,           // (booking, line) -> bool
  stayUnmarkedYesterday,     // (booking, line, nowMs) -> bool
  transferNoDriverAlerts,    // (booking, nowMs) -> alert[]
  staysUnmarkedAlerts,       // (booking, nowMs) -> alert[]
  pagedRange,                // (db, meterName, lo, hi, { pageSize = 400, maxPages = 10 }) -> { docs, full }
  runTransferNoDriverSweep,  // (db, { queue, nowMs?, log? }) -> { scanned, raised, dropped, full } | { error }
  runStayUnmarkedSweep,      // (db, { queue, nowMs?, log? }) -> same shape
};
```
An alert is `{ event, key, title, body, dept, toEmail: "" }`; the sweeps add
`refPath: "confirmedBookings/<number>"` and `byEmail: "operations boards"` before calling
`queue(db, alert)` (the injected `queueStaffNotification`). Never throws (a failed queue write is counted
and logged as `runBookingAlertSweep` does, `booking-alerts.js:305-335`).

#### 4.5.3 Both catalogues

`functions/notify-events.js`, directly after the `booking.voucher` entry:

```js
  ev("transfer.noDriver", "Trip starting soon with no driver", {
    group: "Bookings", audience: AUDIENCE.DEPARTMENT, priority: "high",
    channels: ["inApp"],
    about: "Raised by the server when a pick-up is two hours away or less " +
      "and the trip still has no driver. In-app only.",
  }),
  ev("stay.unmarked", "Stay not marked on its day", {
    group: "Bookings", audience: AUDIENCE.DEPARTMENT, priority: "normal",
    channels: ["inApp"],
    about: "Raised each morning for a hotel stay whose check-in day was " +
      "yesterday and that nobody marked. In-app only.",
  }),
```

`lib/data/models/notify_events.dart`, directly after `NotifyEvent('booking.voucher', …)`:

```dart
  NotifyEvent('transfer.noDriver', 'Trip starting soon with no driver',
      group: 'Bookings', priority: 'high',
      channels: ['inApp'],
      audience: 'department',
      about: 'Raised by the server when a pick-up is two hours away or less and the trip still has no driver. In-app only.'),
  NotifyEvent('stay.unmarked', 'Stay not marked on its day',
      group: 'Bookings', priority: 'normal',
      channels: ['inApp'],
      audience: 'department',
      about: 'Raised each morning for a hotel stay whose check-in day was yesterday and that nobody marked. In-app only.'),
```
The parity test compares ids in order, priority, audience and channels
(`tool/rules/notifyevents.test.mjs:495-518`). High priority gives the bell's HIGH pill
(`admin_dashboard.dart:1014-1018`); not urgent, so quiet hours would apply if a channel were ever added.

#### 4.5.4 `server/crons.js`

In the existing 15-minute job (`server/crons.js:223-245`), after `await runBookingAlertSweep(...)` and
inside the same `bookingAlertsRunning` guard, a separate try block so the existing sweep's result and
logging are untouched:

```js
        try {
          // eslint-disable-next-line global-require
          const { runTransferNoDriverSweep } =
            require("../functions/board-alerts.js");
          const tr = await runTransferNoDriverSweep(db,
            { queue: queueStaffNotification, log });
          if (tr && tr.error) {
            if (isQuotaExhausted(tr.error)) quotaHold("transfer alerts", tr.error);
            else log.error("transfer alerts failed", { error: tr.error });
          } else if (tr && tr.full) {
            // Stopped at the page cap: some bookings were not checked (C13a).
            log.error("transfer alerts stopped at the page cap", tr);
          } else if (tr && (tr.raised || tr.dropped)) {
            log.info("transfer alerts", tr);
          }
        } catch (e) {
          log.error("transfer alerts failed", { error: String(e).slice(0, 300) });
        }
```

A new job in the `jobs` list, with its own in-flight flag `stayAlertsRunning`:

```js
    // Stays nobody marked on their check-in day: at 04:23, 05:23, 06:23, 07:23
    // and 08:23 UTC (09:23-13:23 PKT), so a restart or a deploy at 04:23 does
    // not lose the morning; the keys make the later runs harmless. Minute 23
    // is off every other tick (17 4 is the template check; 7/22/37/52 the
    // booking sweep; 11/26/41/56 the follow-ups; 3, */3 and 2-59/5 the others).
    cron.schedule("23 4-8 * * *", async () => {
      if (Date.now() < quotaHoldUntil) return;
      if (stayAlertsRunning) return;
      stayAlertsRunning = true;
      try {
        // eslint-disable-next-line global-require
        const { runStayUnmarkedSweep } = require("../functions/board-alerts.js");
        // eslint-disable-next-line global-require
        const { queueStaffNotification } = require("../functions/notify-outbox.js");
        const r = await runStayUnmarkedSweep(db, { queue: queueStaffNotification, log });
        if (r && r.error) {
          if (isQuotaExhausted(r.error)) quotaHold("stay alerts", r.error);
          else log.error("stay alerts failed", { error: r.error });
        } else if (r && r.full) {
          log.error("stay alerts stopped at the page cap", r);
        } else if (r && (r.raised || r.dropped)) {
          log.info("stay alerts", r);
        }
      } catch (e) {
        if (isQuotaExhausted(e)) { quotaHold("stay alerts", e); }
        else log.error("stay alerts failed", { error: String(e).slice(0, 300) });
      } finally {
        stayAlertsRunning = false;
      }
    }),
```
The container runs on UTC, as the existing `17 4` job's comment states (`server/crons.js:390-395`).
`module.exports` of `crons.js` is unchanged. A morning is lost only if the server is down for all five
runs (04:23 to 08:23 UTC); the board still shows the amber flag (section 8).

---

## 5. UI

Pictures: `proto/transport-dispatch-1440.png`, `-390.png`, `proto/hotel-checkin-1440.png`, `-390.png`.
Measurements and the token map are in proto.md §1.2-1.5; this section decides every point that the
pictures and proto.md leave open. The deliberate differences from the pictures (L10), all shown to the
owner with the screenshots (7.6): below W 560 the four figures leave the band and follow it as
`StatCard`s; there is no "Design preview · sample data" pill and no preview foot note; statuses use the
console's chips (`StatusChip`, capitals with a dot); the supplier pill reads `COMPANY: ON REQUEST` on
trips and appears on stays only for Draft and Waitlisted (S22); between W 1060 and the phone width the stays are cards, two across, and the List view shows the
board's cards in list order, because real booking numbers and names do not fit the drawn table there
(S02, S03); a never-checked-in stay on the Departures list has no button and is marked from its dialog
(S13); captions may take two lines.

### 5.1 Rules shared by both boards

- ONE unit (S04, S05). The section's root `LayoutBuilder` gives the pane (`admin_responsive.dart:27-41`);
  the page padding is 24 when the pane is at least 640, else 16; **W = pane − 2 × padding**, the width
  inside the padding. Every threshold below is a value of W, as proto.md §1.5 measures them
  (`Pane width = window − 248 − 48`). `OpsLayout.of(W)` (4.3.8, pure and unit-tested) computes them
  once at the root and passes them down; no child measures itself to choose a layout.
- Window → W, with the shell's 248 px rail from a 1100 px window: 1920 → 1624; 1440 → 1144;
  1366 → 1070; 1280 → 984; 1100 → 804; 1099 (drawer) → 1051; 1024 → 976; 820 → 772; 640 → 592;
  639 → 607; 390 → 358; 360 → 328.
- Thresholds: full detail W > 1124; board four columns W > 1064 (else two); stays table and List table
  W ≥ 1060 (else cards; the measured minimums of 5.3.2 and 5.6.1); band side by side W > 984 (else
  stacked); timeline full W > 924 (else stacked); phone arrangement W < 608 (that is, pane < 640,
  `AdminBreakpoints.narrow`); band phone rule W < 560 (the dashboards measure theirs the same way,
  inside the padding, `admin_dashboard_home.dart:828`).
- Page padding: pane ≥ 640: `EdgeInsets.all(AppSpace.lg), // density: generous` (the comment on the
  same line, or `check_density` adds a 69th finding); pane < 640: `EdgeInsets.all(AppSpace.md)`.
  Never copy the CRM's padding line (`admin_booking_crm.dart:347`). Never a bare `AppType.h2()`.
- Nothing that names a booking, a time or a flag is ever cut. Booking numbers (real format
  `MF-BKG-YYMMDD-NNNNNd`, about 155 px at 13 px), chips, figures and flags get widths measured with
  the bundled Inter (`assets/google_fonts/`); only names of people, hotels and rooms may end in `…`,
  and then a `Tooltip` holds the full text. Tests assert it (6.1).
- Vertical rhythm: 20 between blocks, 28 between the two board tiers, 12 between cards.
- The board body is one `SingleChildScrollView`; the section gets a bounded height
  (`admin_dashboard.dart:873`). The List view's `AppTable` uses `stickyHeader: false` because it is
  part of a scrolling page (`app_table.dart` doc on `stickyHeader`).
- One navy band per board (`ConsoleHero`), nothing else navy (tokens.dart:162-170).
- A `Timer.periodic(const Duration(seconds: 30))` in each board's `State` calls `setState`, so the
  clock pill, the chips and the urgent outline stay current; it is cancelled in `dispose`. No looping
  animation anywhere (`check_motion`).
- Widgets that paint `cc` are not `const` (shell.md §3.10). Colours come only from `cc`,
  `AppColors` (band) and `ConsoleDark.warning` (band dot). No hex in screen code (`tokens.dart:7-8`).
- Glyphs: only `›`, `·`, `×`, `—`, `…` outside ASCII. Never `→`, `✓`, `⚠` (`check_glyphs`).
  Icons do the work of symbols (proto.md §1.6).
- Toolbars: a `Row` with a `Spacer` and two or more buttons must also contain an `Expanded`,
  `Flexible` or `Wrap` (`check_toolbars`); no `Spacer` or `Expanded` directly inside any `actions: [`
  list (`check_dialog_actions`). The designs below use `Wrap` for every row of buttons.

#### 5.1.1 The band (`OpsBand`, stream S)

```
layout.bandWide (W > 984):
             ConsoleHero(                               // default padding 24, density comment already there
               Row(crossAxisAlignment: center, children: [
                 Expanded(flex: 5, Column[ heading, SizedBox(24), dayButtons ]),
                 SizedBox(32),
                 Expanded(flex: 6, figures 2×2) ]))
560 ≤ W ≤ 984: ConsoleHero(Column[ heading, SizedBox(24), figures 2×2, SizedBox(24), dayButtons ])
layout.bandPhone (W < 560):
             Column[ ConsoleHero(padding: EdgeInsets.all(AppSpace.md + 4), Column[ heading, SizedBox(16), dayButtons(phone) ]),
                     SizedBox(12),
                     LayoutBuilder › Wrap(spacing 12, runSpacing 12) of 4
                        StatCard(width: (constraints.maxWidth − 12) / 2, label, value, caption,
                                 warn: warn, textLines: 2) ]   // tile width from the band's own box, as the dashboard
```
- The figures are ALWAYS 2 × 2, as every picture draws them (S06). The dashboards' 4-across rule is not
  used: four across at W 772 left 138 px for a caption. Each `HeroStat` has `captionLines: 2` and the
  phone `StatCard`s `textLines: 2`, so `NO CONFIRMATION NUMBER` takes two lines on a phone instead of
  `NO CONFIRMATION N…`. Measured (12 px captions): the narrowest band tile leaves about 209 px a line
  (W just above 984), and the longest caption (about 237 px, 3.7) fits in two.
- The warn dot shows only when the figure's value is above 0 and loaded (S21), on `HeroStat` and on the
  phone `StatCard` alike (S07: `StatCard`'s `color` paints only an icon, so it cannot carry the dot).
- heading: `HeroChip(label: 'Operations', icon: Icons.event_available_outlined)` · 16 ·
  title `AppType.h1(color: AppColors.textOnDark).copyWith(fontSize: 28, letterSpacing: -0.6)` · 8 ·
  subtitle `AppType.bodySmall(color: AppColors.textOnDarkMuted)` · 8 · date row: `Icons.calendar_today_outlined`
  13 px in `AppColors.heroAccent`, 6, the chosen day as `longDate()` in
  `AppType.bodySmall(color: AppColors.textOnDarkFaint).copyWith(fontSize: 12.5, fontWeight: FontWeight.w500)`
  (copied from `admin_dashboard_home.dart:906-959`).
- day buttons: `Wrap(spacing: 10, runSpacing: 10)` of `Today`, `Tomorrow`, and
  `Pick a date` (with `Icons.calendar_today_outlined` 16). All three are `OutlinedButton`s; only the
  STYLE changes with the selection: `HeroButtons.primary()` for the selected one,
  `HeroButtons.secondary()` for the others (`console_hero.dart:243-274`). One widget type keeps the
  button's focus when it is pressed; swapping `FilledButton` for `OutlinedButton` replaced the element
  and dropped keyboard focus (S21). A picked day equal to today or tomorrow lights that button instead.
  Phone (W < 560, S09): a `Row` of three `Expanded` buttons with flex 7, 9 and 10 (about their measured
  widths: 67, 94 and 98 px at 14/600 with 12 px side padding), gap 8, padding set with
  `style.copyWith(padding: …symmetric(horizontal: 12))`, no calendar icon, each label in
  `FittedBox(fit: BoxFit.scaleDown)` with `maxLines: 1`: at W 358 every label fits whole, at W 328
  `Tomorrow` shrinks to about 99 %, and no label ever wraps. Each button is wrapped in
  `Semantics(selected: <is selected>)`.
- `Pick a date` opens `showDatePicker(initialDate: chosen, currentDate: <the board's today>,
  firstDate: today − 60 days, lastDate: today + 365 days)`, read as a civil date (year, month, day of the
  picked `DateTime`). `currentDate` is the Saudi today on the transport board and the Pakistan today on
  the hotel board, so the picker rings the board's today, not the device's (S22).
- Transport date line: `longDate(day)` + ` · Saudi date` (`Tuesday, 8 December 2026 · Saudi date`), so the
  2 hours each night when the board's Today differs from the top bar's date explain themselves (S22).
- figures: `HeroStat(label, value, caption, warn: warn && loaded && value > 0, captionLines: 2)`;
  before data `value: '—'`, `caption: 'Loading…'`.

#### 5.1.2 Status line, legend and clock

- `OpsStatusBox`: `cc.ink50` ground (the picture's `#F1F5FA` sits between the page and this token;
  `cc.paper` IS the page ground, `app_theme.dart:181`, so the box would show only as a border, S20),
  `cc.line` border, radius `AppRadius.md`, padding 18 × 14.
  A 28 px `cc.surface` circle with a `cc.line` edge holding `Icons.info_outline` 16 in `cc.ink500`, 12,
  then the sentence (`AppType.bodySmall(color: cc.textPrimary)`, 14, w500) and, 10 below and only when
  not `layout.phone`, a `Wrap(spacing 6, runSpacing 6)`: `Status steps` (12, w600, `cc.textTertiary`),
  the step chips joined by `›` (15, `cc.textTertiary`), 10 px, `When needed`, the exception chips.
- On phones the steps move to `OpsLegendCard` at the foot of the page: an `AdminPanel` (padding 16)
  titled `Status steps` (`AppType.h3()`, 15) holding the same chips, then `When needed` and its chips.
- Chips in the legend are `StatusChip` with the tones of 2.1/2.3. Transport labels carry their step
  number: `1 Requested`, `2 Driver assigned`, `3 On the way`, `4 Picked up`, `5 Dropped`, `6 Completed`;
  then `Cancelled`, `No-show`. Hotel: `Reserved`, `Confirmed`, `Checked in`, `Checked out`; then
  `No-show`, `Cancelled`, `Left early`.
- `OpsClockPill` (transport only): 40 high, padding 14, radius 12, `cc.surface`, `cc.line` edge;
  `Icons.schedule` 16 `cc.textTertiary`, 8, `Saudi time now ` + **`14:20`** + ` · Lahore ` + **`16:20`**
  (13 px `cc.textTertiary`; the times w600 `cc.textPrimary`, tabular figures). Times are `clockOf(now, 3)`
  and `clockOf(now, 5)`. `semanticsLabel: 'Saudi time 14:20, Lahore time 16:20'`. On phones the same
  text without the box, on the page ground.

#### 5.1.3 Shared small pieces

- `OpsFlag` (time labels, flags, "None yet"): 24 high, horizontal padding 9, pill radius, ground the
  tone at 9 % alpha (the console's tint, `admin_ui.dart:252`), text 12/600 in the tone, optional 12 px icon
  6 before the text, sentence case. Never `StatusPill` (it upper-cases).
- Note block (`OpsNoteBlock`): padding 9/11/10, radius 10, `cc.warning` at 9 %; headline w600 `cc.warning`
  with `Icons.warning_amber_outlined` 14; body `cc.textSecondary` 12.5; stamp 11.5 `cc.textTertiary`
  `Note by Sana K. · 13:50`.
- Reason block (`OpsReasonBlock`): the same shape in `cc.error`, no icon.
- Count pill: minimum 24 × 22, `cc.mist`, `cc.textTertiary` 12/600, tabular figures.
- Group row (`OpsGroupRow`, hotel table): `cc.paper` ground, padding 7 × 20, 12/600 `cc.textTertiary`,
  count pill white with a `cc.line` edge.
- Buttons on cards and rows use the console theme: the dark one is a plain `FilledButton` (navy by day,
  accent with `onAccent` at night, `app_theme.dart:178-234`, `console_palette.dart:272-310`), the white
  one a plain `OutlinedButton`. Height 40 (44 on phones), full width on cards. In tables a button is
  sized by its content (13/600 label, side padding 14: `Mark checked out` measures 141 px, `Mark on the
  way` 132 px) and right-aligned in a fixed action column, never stretched to the column (S02).
  While a press runs the button shows `Saving…` and is disabled; it re-enables when the write returns.
- Every pressable card or row paints its own ground on a `Material` and draws its keyboard focus with
  `OpsFocusRing` (S12): `Material(color: cc.surface, shape: RoundedRectangleBorder(radius, side: edge))`
  › `InkWell(customBorder: …)` › content, with no opaque `Container` above the `InkWell` (that hid the
  ink: hover, press and focus never showed). The focused card gets a 2 px `cc.ink500` edge, as the
  console's select cards do (`admin_ui.dart:1067-1073, 1141-1172`).
- Semantics on a card or row: the information part is one `Semantics(button: true, label: <spoken
  summary>, excludeSemantics: true)`; the card's own press button stays OUTSIDE it, as a separate node
  with its own label, so a screen reader reads the summary once and still finds the button.

### 5.2 Transport dispatch, page by width

#### 5.2.1 Window 1440 (W 1144)

```
TransportDispatchSection                                  // ConsumerStatefulWidget; Timer 30 s
└ LayoutBuilder
  └ SingleChildScrollView(padding: EdgeInsets.all(AppSpace.lg), // density: generous)
    └ Column(crossAxisAlignment: stretch)
      ├ OpsBand(title 'Transport dispatch', subtitle, date, 4 figures, day buttons)     // side by side
      ├ 20
      ├ OpsStatusBox(sentence + steps)
      ├ 20
      ├ Wrap(alignment: spaceBetween, crossAxisAlignment: center, runSpacing: 8)
      │   ├ SegmentedFilter([Board (Icons.view_kanban_outlined), List (Icons.view_list_outlined),
      │   │                  Calendar (Icons.calendar_today_outlined)])
      │   └ Wrap(spacing 8)[ OpsClockPill, (owner only) OutlinedButton.icon(Icons.badge_outlined, 'Manage drivers') ]
      ├ (view only)   8 · Text('View only — changes need "bookings.update".', bodySmall(cc.textSecondary))
      ├ (scoped)      8 · Text(<scoped sentence of 5.8>, bodySmall(cc.textSecondary))   // S15
      ├ (today, a trip after midnight is urgent) 8 · OpsNoticeRow(<3.3.2 text>, 'Show tomorrow')   // C10
      ├ (range error) 8 · OpsNoticeRow(…, 'Try again')                                  // 5.8
      ├ (range full)  8 · OpsNoticeRow(…)                                                // 5.8
      ├ 20
      ├ Board view:
      │   ├ OpsTierHeader('Open trips', count, 'Earliest pick-up first. Press a trip to open it.')
      │   ├ 8 · Row(crossAxisAlignment: start) of 4 Expanded columns, gaps 16:
      │   │     Requested | Driver assigned | On the way | Picked up
      │   ├ 28 · OpsTierHeader('Finished or closed', count, 'A dropped trip waits here until someone marks it completed.')
      │   ├ 8 · Row of 4 Expanded columns: Dropped | Completed | Cancelled | No-show
      │   └ 20 · DayTimelineCard(compact)            // hidden when the day has no trips
      ├ List view:  layout.listTable ? AppTable<TripView> (5.3.2; its own card, no AdminPanel around it, S20)
      │                              : the trip cards in list order (5.3.2)
      ├ Calendar view: DayTimelineCard(large) with its strip                             // 5.3.3
      └ (undated note) 12 · Text(5.8)
```
Each column: `OpsColumnHeader` (36 high: a 22 px circle in the step tone at 12 % holding the step
number 11.5/700, or `Icons.close` for Cancelled and `Icons.person_off_outlined` for No-show, 12 px; the
title 14/600 in an `Expanded`; the count pill), 4, then the cards 12 apart, or `OpsEmptyColumn`
(`No trips`, 56 high, 12 px `cc.textTertiary`, `cc.line` edge). Card padding 14 when `fullDetail`.

#### 5.2.2 Window 1366 (W 1070) and window 1024 (W 976)

- 1366, the common laptop: as 1440 except card padding 12 and detail rows 12 px (W ≤ 1124; four columns
  of 255 px, card content 231 px) and the stays table without weekdays. The timeline follows 3.5 as at
  1440 (W > 1064). The List view is still the table (W ≥ 1060).
- 1024 (drawer): the board tiers are two rows of two columns each (Requested + Driver assigned, then
  On the way + Picked up; Dropped + Completed, then Cancelled + No-show), 16 apart; card padding 14; the
  timeline keeps its full layout (W > 924) with time-only labels, centred; the band is stacked
  (W ≤ 984): heading, the figures 2 × 2, the buttons; the List view shows the cards (W < 1060).

#### 5.2.3 Window 820 (W 772)

As 1024 except: the timeline is stacked (W ≤ 924): each lane is its name and caption on one wrapping
line, then a 40 px track with 26 px bars of radius 6 and no text, the whole lane one tap target of at
least 44 px (S21); the first and last hour labels sit inside the track.

#### 5.2.4 Window 390 (W 358)

```
SingleChildScrollView(padding: EdgeInsets.all(AppSpace.md))
└ Column(stretch)
  ├ OpsBand → phone: band (chip, title, subtitle, date, Row of 3 stretched buttons) + 4 StatCards 2×2
  ├ 16 · OpsStatusBox(sentence only)
  ├ 16 · SegmentedFilter (full width; it scrolls inside its track if needed)
  ├ 8 · clock as plain text with its icon
  ├ (owner only) 8 · OutlinedButton.icon('Manage drivers') full width
  ├ (view only / notices)
  ├ 16 · Board: 'Open trips' + count, the hint on its own line;
  │         the columns stacked in order, each a header then its cards; empty columns left out
  │      'Finished or closed' + count + hint; its non-empty columns
  │      timeline, phone layout (hour labels at 00, 06, 12, 18, 24; phone captions; a lane is one tap target)
  │   List: the trip cards in list order, one across, under the group rows 'Open trips' / 'Finished or closed'
  │   Calendar: the phone timeline; tapping a lane opens a bottom sheet '<Driver> · <n> trips'
  │             (or 'No driver · <n> trips') listing compact trip cards that open the trip dialog
  └ 16 · OpsLegendCard('Status steps')
```
Card padding 16, detail text 13, buttons 44 high.

### 5.3 Transport pieces

#### 5.3.1 Trip card (`TripCard`)

```
DecoratedBox(shadow: AppShadows.e1 (+ urgent: BoxShadow(color: cc.warning.withValues(alpha: .12), spreadRadius: 3))) ›
OpsFocusRing › Material(                                  // the card's ground is the Material (S12)
  color cc.surface,
  shape: RoundedRectangleBorder(radius AppRadius.md,
    side: focused ? BorderSide(cc.ink500, 2)
        : urgent ? BorderSide(cc.warning.withValues(alpha: .6), 1.5) : BorderSide(cc.line))) ›
InkWell(customBorder: the same shape, onTap: open trip dialog) ›
Padding(fullDetail ? 14 : (phone ? 16 : (fourColumns ? 12 : 14)))
└ Column(start)
  ├ Semantics(button, label: <spoken summary>, excludeSemantics: true) › Column(start)[   // the info part
  ├ Wrap(alignment: spaceBetween, crossAxisAlignment: start, spacing 8, runSpacing 6)[       // S08
  │     Column[ label 12 cc.textTertiary,                // 'Pick-up' | 'Pick-up · Pakistan time' | '… · Wed 9 Dec' (1.9)
  │             time AppType.price(color: cc.textPrimary)  // '16:00'; Cancelled: cc.textTertiary + lineThrough (2 px)
  │             or 'Time not set' 15/600 cc.warning ],
  │     OpsFlag(chip) when tripChip() != null ]          // beside the time when it fits, else on the next line, never cut
  ├ (pills) 6 · Wrap(spacing 6)[ StatusPill.tone(supplierPill, StatusTone.idle), StatusPill.tone(bookingPill, StatusTone.idle) ]
  ├ 10 · route: '<from> ›' (the › 500 cc.textTertiary) / '<to>', 14/600 cc.textPrimary, 2 lines max each
  ├ 10 · detail rows, 6 apart, each Row[ Icon 15 cc.textTertiary, 8, Expanded(Text.rich 12.5) ]:
  │      Icons.flight: '<b>SV 9739</b> · arrives 15:30 · Terminal 1'
  │        or Icons.bed_outlined muted 'Hotel to hotel · no flight'
  │        or OpsFlag(amber, Icons.warning_amber_outlined, 'Flight number not entered yet')
  │      Icons.people_alt_outlined: '<b>Tariq Mahmood</b> · 6 passengers'
  │      Icons.directions_car_outlined: 'GMC Yukon XL'
  │      Icons.person_outline: '<b>Naveed Akhtar</b>' / phone on a second line (muted)
  │        + IconButton(Icons.copy, 16, tooltip 'Copy driver phone') → Clipboard + SnackBar('Phone number copied.')
  │        or (phone only, C9) '<b><phone></b>' + copy button, then OpsFlag(amber, "Add the driver's name")
  │           or OpsFlag(amber, 'Driver name removed by a booking edit') (S10)
  │        or amber block (radius 10, padding 10/9, Icons.warning_amber_outlined 16) 'No driver assigned' (Requested),
  │           with a second line '<name> was removed by a booking edit' when that is what happened (S10)
  │        or Icons.person_outline muted 'No driver was assigned' (closed with no driver)
  ├ (note) 10 · OpsNoteBlock(latest note)
  ├ (closed with a reason) 10 · OpsReasonBlock('Cancelled' | 'No-show' | 'Booking cancelled' | 'Declined', text)
  ├ 12 · top rule cc.line · 10 · Text(number, 12/600 cc.textSecondary, never cut: 147 px in at least 230)
  │      · Text(stamp, 12 cc.textTertiary) (Tooltip(fullStamp) on the stamp)
  ]                                                      // end of the info part
  └ (canEdit and cardAction != null) 12 · SizedBox(width: infinity) › FilledButton('Assign driver')
                                         or OutlinedButton('Mark on the way' | 'Mark picked up' | 'Mark dropped' | 'Mark completed')
```
- Cards are focusable and open on Enter or Space; the information part is one
  `Semantics(button: true, label: <spoken summary>, excludeSemantics: true)` and the press button is a
  separate node after it (5.1.3). The summary is, for example, `16:00 pick-up, Jeddah Airport to Makkah,
  Al Safa Heights. Requested, no driver assigned. Starts in 1 hour 40 minutes. Tariq Mahmood, 6
  passengers. Booking MF-BKG-261208-123456. Press to open.` (`›` and `·` are never read out; durations
  use `durationSpoken`).
- The top row is a `Wrap` (S08): the chip stays beside the time when both fit and moves under it when
  they do not. Measured at the narrowest four-column card (W 1065, card content 230 px): `16:00` is
  69 px and `Pick-up was 1 h 05 min ago` 194 px, so that chip moves under the time; `Starts in 1 h
  40 min` (146 px) stays beside it.
- The button has its own semantics label: `Assign driver for the 16:00 trip of Tariq Mahmood`.
- Pressing a card button: `Assign driver` opens the Assign dialog (5.4.2); the others call
  `runBoardPress(context, () => writer.run(tripCommand(t, action)), success: …)` directly, no confirmation
  (Decision: every change is a press; back steps exist for mistakes).
- Success texts: `Marked on the way · 14:15`, `Marked picked up · 14:15`, `Marked dropped · 14:15`,
  `Marked completed · 14:15` (Saudi clock of the press).

#### 5.3.2 List view (`AppTable<TripView>`, L10)

When `layout.listTable` (W ≥ 1060):

```dart
AppTable<TripView>(                                    // directly on the page: it draws its own card (S20)
  rows: trips sorted by compareForList,
  rowId: (t) => t.key,
  stateKey: 'ops-transport-list',
  onOpen: (t) => showTripDialog(context, t),          // no quickView: a row press opens the trip
  rowActions: canEdit ? (ctx, t) => [card button of t, sized by its content, or nothing] : null,
  actionsWidth: 188,                                   // the widest button (Mark on the way, 132 px at 13/600)
                                                       // + 8 + the 32 px Open icon AppTable adds (app_table.dart:1258-1278)
  searchHint: 'Search trips',
  exportName: day == today ? 'transport-trips' : 'transport-trips-for-<day iso>',   // AppTable appends the export date once (S20)
  emptyTitle: 'No transfers on this day',
  emptyHint: 'Transfers appear here when a transport line with that pick-up date is added to a booking.',
  dense: false,
  stickyHeader: false,
  columns: [
    AppColumn(id: 'pickup', label: 'Pick-up', width: 236,
        text: (t) => t.clock == null ? 'Time not set'
                   : t.zone == OpsZone.sa ? t.clock : '${t.clock} ${t.zone.word} time',   // S14
        sortKey: (t) => t.pickupAt?.millisecondsSinceEpoch ?? 1 << 52,
        cell: time 13/600 tabular + (non-Saudi) ' Pakistan time' / ' UAE time' 12 muted,
              Tooltip('16:00 Pakistan time · 14:00 Saudi time'); then the chip of 3.2 or nothing
              (the longest chip, 213 px, fits the 220 px inside the cell; cells pad 8 a side)),
    AppColumn(id: 'route', label: 'Route', flex: 2, minWidth: 150,
        text: (t) => '<from> › <to>' (or route), cell: two lines as on the card, ellipsis + Tooltip),
    AppColumn(id: 'pax', label: 'Passengers and booking', flex: 2, minWidth: 168,
        text: (t) => '<lead> · <n> passengers · <number>',
        cell: '<b><lead></b> · <n>' (ellipsis + Tooltip), then the booking number 12/400 muted (143 px; never cut)),
    AppColumn(id: 'driver', label: 'Vehicle and driver', flex: 2, minWidth: 150,
        text: (t) => '<vehicle> · <driver> · <phone>' or '<vehicle> · No driver assigned',
        cell: vehicle, then driver line or OpsFlag amber 'No driver assigned'),
    AppColumn(id: 'status', label: 'Status', minWidth: 150,
        text: (t) => t.step.label,
        cell: StatusChip (DRIVER ASSIGNED is 128 px), then one line: the note headline (amber), or the
              reason (red), or the stamp (muted); ellipsis + Tooltip),
    AppColumn(id: 'flight', label: 'Flight', flex: 2, minWidth: 170, hiddenByDefault: true,
        text: (t) => flight row, or 'Hotel to hotel · no flight', or 'Flight number not entered yet'),
  ],
)
```
- Width (S03): `AppTable` lays out at the sum of every visible column's `width ?? minWidth` plus
  `actionsWidth` and scrolls sideways below it (`app_table.dart:400-410, 569-605`). Here that sum is
  236 + 150 + 168 + 150 + 150 + 188 = 1042 px, inside the 1366 laptop's W 1070 with room for the
  card's edge, so the row button is always on screen. Flight is off by default (the column chooser
  shows it; a hidden column is still searched, `app_table.dart:148-153`); shown, it adds 170 px and the
  table scrolls sideways below about W 1210, as any console table does.
- A view-only login has no action slot, so the same table is 188 px narrower; both layouts are tested.

When not `layout.listTable` (W < 1060, the 1024 window and every phone): the List view is the board's
trip cards in list order (`compareForList`) under two group rows, `Open trips <n>` and `Finished or
closed <n>` (`OpsGroupRow`), two across when not `layout.phone`, one across on a phone (proto.md §2.12).

There is no timeline under the List view. The table's search, sort, column chooser and CSV export are
the console's own (they work; nothing to build).

#### 5.3.3 Day timeline (`DayTimeline`, compact and large)

```
AdminPanel(padding: EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: 20))
└ Column(stretch)
  ├ Wrap(spaceBetween)[ Column[ 'Day timeline' (h3 15), 'One row per driver, 00:00 to 24:00, Saudi time.' (13 muted)
  │                             + (large) ' Press a bar to open the trip.' ],
  │                     legend Wrap: swatches 16 × 10 radius 3: 'Driver assigned', 'On the road', 'Dropped or completed',
  │                                  'No driver yet' (dashed amber), 'Cancelled or no-show' (dashed lineStrong) ]
  ├ strip (when not empty): OpsFlag-style chips under 'No time set: <n> trip(s)'
  ├ axis row: hour labels (11.5 muted, centred on grid lines, every 2 h; phone 00/06/12/18/24),
  │           now pill 'Now 14:20' (20 high, 11.5/600 in onFill() on cc.info) above the axis — today only
  │           (onFill() is white by day and cc.paper at night: white on the night cc.info #93CBF8 is 1.73:1, UX S11)
  └ lanes: name column 176 px (name 13/600; 'No driver' in cc.warning with Icons.warning_amber_outlined;
           caption 12 muted) + track (48 px per lane in compact, 58 in large; grid lines every 2 h in cc.line,
           every hour in large); bars 28 high (36 large), radius 8, 10 from the top of each sub-row;
           a 2 px cc.info now line through every track (today only)
```
- Bars are `Semantics(button: true, label: '<Saudi clock>, <driver or no driver>, <from> to <to>, <step>')`
  with a `Tooltip`: `<local clock> <zone word> time · <from> › <to> · <lead passenger> · <driver or 'No driver'>`.
  Pressing a bar opens the trip dialog. Dashed edges use `DashedRRectPainter`.
- Fill colours: navy `cc.ink800`, blue `cc.info`, both with text `onFill()`; green `cc.success` at 12 %
  with a `cc.success` edge at 45 % and green text; amber `cc.warning` at 9 % with a dashed `cc.warning`
  edge; closed `cc.surface` with a dashed `cc.lineStrong` edge and struck-through `cc.textTertiary` text.
- The horizontal position is computed from the track's width, so bars never overflow; a label that does
  not fit goes outside the bar (3.5). No label may be cut (proto.md, `_qa/widths-run.txt`).

### 5.4 Transport dialogs

All dialogs: `showDialog(barrierDismissible: false)`, width `dialogWidth(context, <ideal>)`
(`admin_ui.dart:700-703`), actions as `[TextButton…, FilledButton]` with no `Spacer`/`Expanded`.

#### 5.4.1 Trip dialog (`showTripDialog`, ideal width 640)

A `ConsumerWidget` that finds its trip by `key` in `opsBookingsProvider((rangeKey, Department.transport))`
on every build, so it shows a press's result live. If the trip is no longer there: title `Trip`, text
`This trip is no longer on the board.`, action `Close`.

```
AlertDialog
├ title: Column(start)[
│   Wrap(spacing 6, runSpacing 6)[ StatusChip(step), supplier pill, booking pill, OpsFlag(chip) ],
│   8 · Text('<clock or Time not set> · <from> › <to>', AppType.h3()),
│   4 · Text('<lead> · <n> passengers · <number>', bodySmall(cc.textTertiary)) ]
├ content: SizedBox(width) › SingleChildScrollView › Column(start)[
│   DetailRow('Pick-up', '<Wed 9 Dec>, <00:30>, <Pakistan> time' + (zone not Saudi) ' (<Tue 8 Dec>, <22:30> Saudi time)'
│                        | '<Tue 8 Dec>, time not set'),                    // always the local date (3.1.7)
│   DetailRow('Drop-off', 'about <dropoffText>' | 'Not set'),
│   DetailRow('From', from | '—'), DetailRow('To', to | '—'), DetailRow('Route', fields.route | '—'),
│   DetailRow('Flight', flight row | 'None'),
│   DetailRow('Airport and terminal', '<airport> · Terminal <t>' | '—'),
│   DetailRow('Vehicle', vehicle | '—'),
│   DetailRow('Passengers', '<lead> · <n>'),
│   driver row, one of:                                                    // C9, S10
│     DetailRow('Driver', '<name> · <phone>') | DetailRow('Driver', '<name> · phone not entered'),
│     OpsDetailRow('Driver', '<phone> · name not entered', valueStyle: 600 cc.warning)        (phone only),
│     OpsDetailRow('Driver', 'None yet', valueStyle: 600 cc.warning)                           (Requested),
│     then, when a booking edit removed a name the history gave, 4 · Text('<name> was removed by a booking edit on <d MMM, HH:mm>.', 12 cc.warning),
│   DetailRow('Transport company', supplierName | '—'),
│   DetailRow('Company reference', supplierRef | 'None yet'),
│   DetailRow('Status with the company', ComponentStatus.label),
│   DetailRow('Booking', '<number> · <stage label>'),
│   (older line) 8 · Text('Time as printed on the voucher. This trip was saved before 8 Dec 2026, so the board reads that time as <Saudi> time.', 12 muted),
│   (zoneSource == 'default') 8 · Text('Saudi time is a guess: no airport and no known place was found on this trip. Fill in the Airport field on the booking so the board and the alert use the right clock.', 12 muted),   // S11
│   (rescheduled, C14) 8 · Text('Marked <step> on <d MMM> before the trip was moved to <d MMM> on the booking. The board starts it again from <current step>.', 12 muted),
│   (note) 12 · OpsNoteBlock(latest) and, when there are more, 'Earlier notes' with each as a small line,
│   (reason) 12 · OpsReasonBlock,
│   (canEdit and secondary actions) 16 · eyebrow 'OTHER ACTIONS' · 8 · Wrap(spacing 8, runSpacing 8)[ buttons ],
│   16 · eyebrow 'HISTORY' · 8 · newest first, each '<stampWhen> · <phrase> · <short name>' (+ reason on its own muted line);
│        none → 'No changes from the board yet.' ]
└ actions: [ TextButton('Open booking') → showBookingDetail(context, number),
             TextButton('Close'),
             (canEdit and a primary) FilledButton('<primary text>') ]
```
No cost or selling price appears anywhere on either board (proto.md §2.11; `booking_crm.dart:359-365`).

Secondary action buttons (only those `tripActions` returns):

| Action | Button | Then |
|---|---|---|
| changeDriver | `OutlinedButton.icon(Icons.person_outline, 'Change driver')`; on a phone-only trip (C9) `OutlinedButton.icon(Icons.person_outline, "Add the driver's name")` | Assign dialog in change mode, or in name mode (5.4.2) |
| removeDriver | `TextButton('Remove driver')` | reason dialog |
| backToDriverAssigned / OnTheWay / PickedUp / Dropped | `TextButton('Back to Driver assigned')` (… `On the way`, `Picked up`, `Dropped`) | reason dialog |
| noShow | `TextButton('Mark no-show')`, text `cc.error` | reason dialog |
| undoNoShow | `TextButton('Undo no-show')` | reason dialog |
| cancel | `TextButton('Cancel trip')`, text `cc.error` | reason dialog |
| undoCancel | `TextButton('Undo cancel')` | reason dialog |
| addNote | `OutlinedButton.icon(Icons.edit_note_outlined, 'Add a note')` | note dialog |

History phrases: `Assigned <driver>`, `Changed driver to <new> (was <old>)`, `Added the driver's name
<new>` (a `changeDriver` entry whose previous name is empty and whose phone digits did not change),
`Removed driver <old, or the old phone>`, `Marked on the way`, `Marked picked up`, `Marked dropped`,
`Marked completed`, `Moved back to <step>`, `Marked no-show`, `No-show undone`, `Cancelled`,
`Cancel undone`.

Reason dialogs (`showOpsReasonDialog`; field label `Reason (one short line)`, `maxLength: 140`, autofocus;
an empty or shorter-than-3 reason shows `Write a short reason first.` under the field and keeps the
dialog open; actions `[TextButton('Go back'), FilledButton(<action>)]`, red when destructive):

| Action | Title | Message | Button | Red |
|---|---|---|---|---|
| removeDriver | `Remove the driver?` | `The trip goes back to Requested, and the driver's name and phone are taken off the booking.` | `Remove driver` | yes |
| back… | `Move back to <step>?` | `Use this to correct a wrong press. The reason is kept in the trip's history.` | `Move back` | no |
| noShow | `Mark this trip as no-show?` | `Use this when the driver went and the passengers did not come.` | `Mark no-show` | yes |
| undoNoShow | `Undo the no-show?` | `The trip goes back to <step>.` | `Undo no-show` | no |
| cancel | `Cancel this trip?` | `The transport line on booking <number> is marked Cancelled, and no voucher can be issued for it.` | `Cancel trip` | yes |
| undoCancel | `Undo the cancel?` | `The line goes back to <On request / Confirmed / …> with the transport company.` | `Undo cancel` | no |

Success texts: `Driver removed`, `Moved back to <step>`, `Marked no-show`, `No-show undone`,
`Trip cancelled`, `Cancel undone`, `Note added`.

#### 5.4.2 Assign a driver (`showAssignDriverDialog`, ideal width 560)

Three modes: assign (Requested), change (a named driver), name (a phone-only trip, C9).

```
AlertDialog
├ title: Column[ Text('Assign a driver' | 'Change the driver' | "Add the driver's name"),
│                4 · Text('<clock> · <from> › <to> · <day words>', bodySmall(cc.textTertiary)),
│                (name mode) 4 · Text('The phone <phone> is on this trip. Choose the driver it belongs to, or write the name.', bodySmall(cc.textSecondary)) ]
├ content: SingleChildScrollView › Column(start)[
│   (more than 8 options) TextField(decoration: InputDecoration(labelText: 'Search drivers', prefixIcon: Icon(Icons.search))),
│   eyebrow 'SAVED DRIVERS',
│     each option: ListTile(selected, leading Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked),
│       title '<name>' (w600), subtitle '<phone> · <vehicle>' and, when it has trips that day,
│       '<k> trip(s) that day · 06:30, 10:30' + OpsFlag(amber, 'Busy at 16:05') when busyAt != null)
│     none → Text('No saved drivers yet. The owner keeps this list.') + (owner) TextButton('Manage drivers')
│   (any) eyebrow 'RECENT DRIVERS', the same rows (from transport lines that hold both a name and a phone, S9),
│   eyebrow 'NEW DRIVER',
│     TextField('Driver name *'), TextField('Phone *', keyboardType: phone), TextField('Vehicle (optional)'),
│     (owner) CheckboxListTile('Also add to saved drivers', default on),
│   (error) Text(<message>, bodySmall(cc.error)) ]
└ actions: [ TextButton('Go back'), FilledButton('Assign driver' | 'Change driver' | 'Save driver') ]
```
- Every option and every typed driver carries a phone (S9): saved drivers always have one (1.6), recent
  drivers come only from lines with a name and a phone (`driverOptions`, 4.3.3), and the typed driver's
  `Phone *` is required. A stored phone is therefore never replaced by nothing.
- Name mode opens with the stored phone already in `Phone *`. When a saved or recent driver has the same
  phone digits, that option is selected instead (and the typed fields are empty), so one press saves the
  name.
- The `<k> trip(s) that day` and `Busy at` hints count the trips of EVERY department (`OpsBookings.all`,
  S23) and show only times; a scoped login never sees another department's customer, route or number.
- Typing in the New driver fields clears the list selection, and choosing from the list clears them.
- Errors: nothing chosen and nothing typed `Choose a driver, or write a new one.`; name
  `Write the driver's name.`; phone `Write a phone number with at least 7 digits.`
- Press: `runBoardPress(context, () => writer.run(tripCommand(t, assign ? TripAction.assignDriver :
  TripAction.changeDriver, driver: choice)), success: …)`.
- On success the dialog closes; snackbar `Driver assigned · <name>` / `Driver changed · <name>` /
  `Driver name saved · <name>`. For an owner with the box ticked and a typed driver,
  `editDrivers(AddDriver(...))` runs next (`denied:` the drivers text of 2.6), with snackbar
  `Saved to the drivers list`; a failure there leaves the trip assigned and says `Failed: …`
  (`runGuarded`).

#### 5.4.3 Manage drivers (owner only; `showManageDriversDialog`, ideal width 560)

```
AlertDialog
├ title: Text('Saved drivers')
├ content: Column(start)[
│   Text('Staff pick from this list when they assign a trip. Only the owner can change it.', bodySmall),
│   12 · rows: Row[ Expanded(Column[ '<name>' (w600) + (inactive) ' · inactive' muted, '<phone> · <vehicle>' ]),
│                   Switch(value: active) in Semantics(label: 'Active, <name>'),
│                   IconButton(Icons.edit_outlined, tooltip: 'Edit <name>'),
│                   IconButton(Icons.delete_outline, tooltip: 'Delete <name>') ]
│      none → Text('No saved drivers yet.')
│   12 · OutlinedButton.icon(Icons.add, 'Add a driver') ]
└ actions: [ TextButton('Close') ]
```
- Driver form (add or edit): title `Add a driver` / `Edit <name>`; fields `Name *`, `Phone *`,
  `Usual vehicle`; errors as 5.4.2 plus `A driver with this name and phone is already saved.`;
  actions `[TextButton('Go back'), FilledButton('Save driver')]`.
- Delete: `confirmDialog(title: 'Delete <name>?', message: 'Trips already assigned keep the name and phone they were given.', confirmLabel: 'Delete')`.
- Every change: `runBoardPress(context, () => writer.editDrivers(edit), success: 'Driver list saved',
  denied: 'Only the owner can change the saved drivers.')` (S21: the `bookings.update` sentence would
  name the wrong permission here). A refusal from `applyDriversEdit` (3.9.4) shows as a plain snackbar.

#### 5.4.4 Add a note (`showOpsNoteDialog`, stream S; both boards)

Title `Add a note`; fields `Headline *` (hint `For example: Flight delayed`, `maxLength: 80`) and
`Details (optional)` (3 lines, `maxLength: 300`); empty headline → `Write a headline first.`;
actions `[TextButton('Go back'), FilledButton('Add note')]`.

### 5.5 Hotel check-ins, page by width

The thresholds are the ones of 5.1, in W, from the same `OpsLayout`.

#### 5.5.1 Window 1440 (W 1144)

```
HotelCheckinsSection                                      // ConsumerStatefulWidget; Timer 30 s
└ LayoutBuilder › SingleChildScrollView(padding: EdgeInsets.all(AppSpace.lg), // density: generous)
  └ Column(stretch)
    ├ OpsBand(layout, title 'Hotel check-ins', subtitle, date, 4 figures, day buttons)   // side by side (W > 984)
    ├ 20 · OpsStatusBox(sentence + steps)
    ├ 20 · Wrap(alignment: spaceBetween, crossAxisAlignment: center, runSpacing: 8)
    │       [ SegmentedFilter([Arrivals n, In house n, Departures n, All n]),
    │         Text('Stays that need attention come first.', 13 cc.textTertiary) ]
    ├ (view only)   8 · the view-only line, as transport
    ├ (scoped)      8 · the scoped sentence of 5.8 (S15)
    ├ (range error / range full) 8 · OpsNoticeRow (5.8)
    ├ 20 · layout.staysTable ? StaysTable(tab, groups) (5.6.1, with weekdays: W > 1124)
    │                        : group headers and StayCards (5.5.2)
    └ (undated note)
```

#### 5.5.2 Window 1366 (W 1070), 1280 (W 984) and 1024 (W 976)

- 1366: as 1440, except the table's Stay column drops the weekday (`7 Dec to 12 Dec`, W ≤ 1124).
- 1280 and 1024 (W < 1060): the stays are `StayCard`s, two across (gap 12), under group headers
  (`<title>` 14/600 + count pill), then the foot hint `Press a stay to open it. No-show, Cancelled and
  Left early are chosen there.` (12.5 muted). The band is stacked (W ≤ 984): heading, figures 2 × 2,
  buttons.

#### 5.5.3 Window 820 (W 772)

As 1024: cards two across, band stacked, figures 2 × 2.

#### 5.5.4 Window 390 (W 358)

```
SingleChildScrollView(padding: EdgeInsets.all(AppSpace.md)) › Column(stretch)[
  OpsBand → phone band + 4 StatCards 2 × 2,
  16 · OpsStatusBox(sentence only),
  16 · SegmentedFilter(compact: true, …),    // UX S10: all four tabs visible, nothing scrolls
  8 · the hint, left-aligned,
  (view only / scoped / notices),
  16 · groups of StayCards, one across,
  the foot hint,
  16 · OpsLegendCard('Status steps') ]
```
- The tabs use `SegmentedFilter`'s new `compact` mode (4.2): 8 px side padding, segments in proportion
  to their labels, each label scaled down rather than wrapped. Measured at 13 px (the selected one 700,
  the others 600) with two-digit counts (`Arrivals  12`, `In house  14`, `Departures  12`, `All  38`), the
  four need about 346 px with the track: they fit whole at W 358, and at W 328 they scale to about 95 %.
  Today's mode (16 px padding) needs about 410 px and scrolled `All` out of view. Segments keep the
  filter's own 44 px minimum height.

### 5.6 Hotel pieces

#### 5.6.1 Stays table (`StaysTable`, `layout.staysTable`: W ≥ 1060)

```
Container(cc.surface, radius 16, cc.line edge 1 px, AppShadows.e1, clipBehavior: antiAlias)
├ head: Padding(fromLTRB 20, 16, 20, 14) › Wrap(crossAxisAlignment: end, spacing 12)[
│        Text(<tab title>, h3 15), Text(<tab subtitle>, 13 cc.textTertiary) ]
├ header row: Container(cc.paper, top rule) › Padding(horizontal 12) › Row of cells 11.5/600 cc.textTertiary,
│        each cell padded 8 × 10, so every column's text starts 20 px in, like the head:
│        Guest · Hotel · Room and meals · Stay · Confirmation no. · Booking ref · Status · Action (right-aligned)
├ per group: OpsGroupRow(<group title>, count), then rows:
│   OpsFocusRing › Material(color cc.surface) › InkWell(onTap: open stay dialog) ›       // S12
│   Container(decoration: border left 3 px cc.warning when flags.flagged (overdue or no confirmation number);
│                         top 1 px cc.line,
│             foregroundDecoration: focused ? 2 px cc.ink500 frame : null) ›        // borders only: the ink shows
│   Padding(horizontal 12) › Column[
│     Row(crossAxisAlignment: start) of cells padded 8 × 10:
│       Guest: name 13.5/600 cc.textPrimary (1 line, ellipsis + Tooltip) · '<n> guests' 12 muted (up to 2 lines)
│       Hotel: hotel 13 (1 line, ellipsis + Tooltip) · city 12 muted
│       Room and meals: '<room>' 13 (ellipsis + Tooltip) · meal plan 12 muted
│       Stay: '<Mon 7 Dec>' (amber 600 when not marked on arrival) + ' to ' (muted) + '<Sat 12 Dec>' · '<n> nights' 12 muted
│             (no weekday when not layout.fullDetail: '7 Dec to 12 Dec')
│       Confirmation no.: the number 13 (up to 2 lines, then ellipsis + Tooltip),
│             or OpsFlag(amber, Icons.warning_amber_outlined, 'None yet')
│       Booking ref: number 13, never cut
│       Status: StatusChip(step) · 4 · stamp 'by Sana K. · 14:10' 11.5/18 muted, up to 2 lines (Tooltip fullStamp)
│       Action: the stayButton sized by its content (13/600, side padding 14), 40 high, right-aligned; empty otherwise,
│     (any flag or pill) the flag line: Padding(left: the Stay column's left edge + 8, bottom 10) ›
│       Wrap(spacing 6, runSpacing 6)[ OpsFlag(<amber or grey>, Icons.flag_outlined, <not-marked text>),
│                                      supplier pill, booking pill ]          // S02: never inside a cell
│   ]
└ foot: top rule, Padding(fromLTRB 20, 11, 20, 13) › Text('Press a stay to open it. No-show, Cancelled and Left early are chosen there.', 12.5 muted)
```

Column widths (S02). Fixed: Stay 124 (184 with weekdays, `layout.fullDetail`), Booking ref 176, Status 132,
Action 164 (only when the login can edit). Flexible, each with a minimum: Guest flex 14 min 120, Hotel
flex 14 min 104, Room and meals flex 12 min 104, Confirmation no. flex 10 min 108. Every flexible column
starts at its minimum and the width left over is shared in proportion to `flex` (a pure
`stayColumnWidths(double inner, {required bool weekday, required bool action})`, unit-tested), so no
column is ever below its minimum. Inner width = W − 2 (edges) − 24 (row padding).

Measured with the bundled Inter (content = column − 16):

| Column | Longest content that must fit whole | Width | Content room |
|---|---|---|---|
| Stay, no weekday | `28 Nov to 12 Dec` 105 px | 124 | 108 |
| Stay, weekday | `Wed 30 Dec to Tue 12 Jan` 162 px | 184 | 168 |
| Booking ref | `MF-BKG-261208-123450` at 13/400, 155 px | 176 | 160 |
| Status | chip `CHECKED OUT` 108 px; the stamp `by Sana K. · 7 Dec, 18:15` (132 px) takes two lines | 132 | 116 |
| Action | `Mark checked out` 141 px | 164 | 148 |
| Confirmation no. | flag `None yet` 88 px; `DAN-000002` 83 px | ≥ 108 | ≥ 92 |
| Guest | `Tariq Mahmood` 103 px (longer names end in `…` with a tooltip) | ≥ 120 | ≥ 104 |
| Hotel, Room | names, `…` allowed; `Quadruple × 2` 88 px | ≥ 104 | ≥ 88 |

Sum at the minimums: 124 + 176 + 132 + 164 + 120 + 104 + 104 + 108 = 1032, + 24 + 2 = 1058 ≤ W 1060.
With weekdays (W ≥ 1125): 1092 + 26 = 1118 ≤ 1125. The flag line holds the longest flag,
`Not marked: was due to leave on Wed 30 Dec` (300 px), beside a supplier pill (145 px) in the
540 px from the Stay column to the end of the Status column; a booking pill wraps under them.
The table never scrolls sideways; below W 1060 the cards take over. Row semantics:
`Imtiaz Rana, 3 guests, Dar Al Noor, Makkah, check-in Monday 7 December, not marked, was due
yesterday, Confirmed. Press to open.` (the information cells inside one `Semantics(button: true,
label: …, excludeSemantics: true)`; the row's button is a separate node, 5.1.3).

Tab titles and subtitles:

| Tab | Title | Subtitle, chosen day is today | Subtitle, another day |
|---|---|---|---|
| Arrivals | `Arrivals` | `Stays due to check in today, and any earlier stay that nobody has marked yet.` | `Stays due to check in on <Tuesday, 8 December>.` |
| In house | `In house` | `Guests marked as checked in who have not checked out yet.` | `Guests whose stay covers <Tuesday, 8 December>.` |
| Departures | `Departures` | `Stays due to check out today, and any earlier stay that nobody has marked yet.` | `Stays due to check out on <Tuesday, 8 December>.` |
| All | `All stays` | `Every stay that touches this day.` | same |

#### 5.6.2 Stay card (`StayCard`, W < 1060)

```
DecoratedBox(shadow: AppShadows.e1 (+ flagged: BoxShadow(cc.warning at 12 %, spreadRadius 3))) ›
OpsFocusRing › Material(color cc.surface, shape: RoundedRectangleBorder(radius 16,
    side: focused ? BorderSide(cc.ink500, 2) : flagged ? BorderSide(cc.warning at 60 %, 1.5) : BorderSide(cc.line))) ›
InkWell(customBorder: the same shape, onTap: open stay dialog) › Padding(16)         // S12, as the trip card
└ Column(start)[
   Semantics(button, label: <row semantics of 5.6.1>, excludeSemantics: true) › Column(start)[
   (flags or pills) Wrap(spacing 6, runSpacing 6)[
       OpsFlag(amber when overdue, grey before 03:00 PKT, Icons.flag_outlined, <not-marked text>),   // data C9
       OpsFlag(amber, Icons.warning_amber_outlined, 'No confirmation number'),
       supplier pill (Draft or Waitlisted only), booking pill ] · 12,
   Row(start)[ Expanded(Column[ guest 16/600 (2 lines max, ellipsis + Tooltip), '<n> guests' 13 muted ]),
               Column(end)[ StatusChip(step), 4, stamp 11.5 muted ] ],
   10 · Row[ Icon(Icons.bed_outlined, 16, muted), 8, Expanded(Text('<hotel> · <city>', 14/500 cc.textPrimary, 2 lines max)) ],
   12 · top rule · 12 · facts on a 6-column grid (label 12 muted over value 13.5/500 cc.textPrimary, one line):
        'Check-in' (2) | 'Check-out' (2) | 'Nights' (2)      (check-in value amber 600 when not marked)
        'Room' (3) | 'Meal plan' (3)                          (room and meal plan may end in '…', with a Tooltip)
        'Confirmation no.' (2) | 'Booking ref' (4)            ('None yet' in 400 muted; the chip above carries the warning;
                                                               a long confirmation number wraps to a second line)
   ]                                                          // end of the information part
   (button) 12 · full-width FilledButton / OutlinedButton (44 high when layout.phone, 40 otherwise) ]
```
- The booking reference is never cut (S02, S18): at 13.5/500 it measures about 163 px. The picture's
  3 + 3 split gave it 127 px on the narrowest two-across card (W 608); four grid columns give it 173 px
  there and 193 px on a W 328 phone. Confirmation no. keeps two columns (81 px at W 608): `None yet`
  fits, and a longer number wraps onto a second line instead of being cut.
- Check-in and check-out keep their weekday (`Wed 30 Dec`, 80 px at 13.5/600, in two columns of 81 px
  at W 608). With no margin left there, each date value sits in `FittedBox(fit: BoxFit.scaleDown,
  alignment: Alignment.centerLeft)`, so a font difference of a pixel or two shrinks it instead of cutting it.

### 5.7 Hotel dialogs

#### 5.7.1 Stay dialog (`showStayDialog`, ideal width 640)

Live like the trip dialog (it reads `opsBookingsProvider((rangeKey, Department.hotels))`). If the stay is
gone: title `Stay`, `This stay is no longer on the board.`, `Close`.

```
AlertDialog
├ title: Column(start)[ Wrap[ StatusChip(step), stamp, OpsFlag(s), pills ],
│                      8 · Text(guest, AppType.h3()), 4 · Text('<n> guests · <number>', bodySmall muted) ]
├ content: Column(start)[
│   DetailRow('Hotel', '<hotel>, <city>'),
│   OpsDetailRow('Check-in', '<Mon 7 Dec 2026>',            // S20: DetailRow takes a plain string only
│       valueStyle: not marked ? 600 cc.warning : null),
│   DetailRow('Check-out', '<Sat 12 Dec 2026>' | 'Not set'),
│   DetailRow('Nights', '<n>' | '—'),
│   DetailRow('Room', room), DetailRow('Meal plan', mealPlan | '—'),
│   DetailRow('Confirmation no.', number | 'None yet'),
│   DetailRow('Supplier', supplierName | '—'),
│   DetailRow('Booking', '<number> · <stage label>'),
│   (checkedInAt)  DetailRow('Checked in', '<Tue 8 Dec, 14:10> by <Sana K.>'),       // Pakistan clock
│   (checkedOutAt) DetailRow('Checked out', '<Sat 12 Dec, 11:05> by <Sana K.>'),
│   (leftOn)       DetailRow('Left on', '<Wed 10 Dec 2026>'),
│   (reason)       DetailRow('Reason', reason),
│   (rescheduled, C14) 8 · Text('Marked <step> on <d MMM> before the check-in date was moved to <d MMM> on the booking. The board starts it again from <current step>.', 12 muted),
│   notes as in 5.4.1, 'OTHER ACTIONS', 'HISTORY' ]
└ actions: [ TextButton('Open booking'), TextButton('Close'), (primary) FilledButton('Mark checked in' | 'Mark checked out') ]
```
The primary action follows the step, not the tab: a not-marked stay offers `Mark checked in` (from its
check-in day), a checked-in stay `Mark checked out`. So a stay on the Departures list that nobody checked
in (no row button there, 3.6.5) is closed from here in two presses, `Mark checked in` and then
`Mark checked out`; the dialog is live and swaps its primary after the first (S13).

Secondary actions (from `stayActions`):

| Action | Button | Reason dialog title / message / button / red |
|---|---|---|
| noShow | `TextButton('Mark no-show')` red | `Mark this stay as no-show?` / `Use this when the guest did not arrive.` / `Mark no-show` / yes |
| cancel | `TextButton('Cancel stay')` red | `Cancel this stay?` / `The hotel line on booking <number> is marked Cancelled.` / `Cancel stay` / yes |
| leftEarly | `OutlinedButton('Mark left early')` | left-early dialog (5.7.3) |
| undoCheckIn | `TextButton('Undo check-in')` | `Undo the check-in?` / `The stay goes back to <Reserved / Confirmed>.` / `Undo check-in` / no |
| undoCheckOut | `TextButton('Undo check-out')` | `Undo the check-out?` / `The stay goes back to Checked in.` / `Undo check-out` / no |
| undoNoShow | `TextButton('Undo no-show')` | `Undo the no-show?` / `The stay goes back to <Reserved / Confirmed>.` / `Undo no-show` / no |
| undoLeftEarly | `TextButton('Undo left early')` | `Undo left early?` / `The stay goes back to Checked in.` / `Undo left early` / no |
| undoCancel | `TextButton('Undo cancel')` | `Undo the cancel?` / `The line goes back to <status> with the hotel.` / `Undo cancel` / no |
| addNote | `OutlinedButton.icon(Icons.edit_note_outlined, 'Add a note')` | note dialog |

History phrases: `Marked checked in`, `Marked checked out`, `Marked no-show`, `Marked left early (left on 10 Dec)`,
`Check-in undone`, `Check-out undone`, `No-show undone`, `Left early undone`, `Cancelled`, `Cancel undone`.
Success texts: `Checked in · 14:10`, `Checked out · 11:05` (Pakistan clock), `Marked no-show`,
`Stay cancelled`, `Marked left early`, `Check-in undone`, `Check-out undone`, `No-show undone`,
`Left early undone`, `Cancel undone`, `Note added`.

#### 5.7.2 Pressing "Mark checked in" or "Mark checked out" on a row or card

A direct press (`runBoardPress`), except "Mark checked out" when today is before the booked check-out
day, which asks first (5.7.4).

#### 5.7.3 Left early (`showLeftEarlyDialog`, ideal width 440)

Title `Mark left early?`; text `Record the day the guest really left and why. It is needed if a refund
is discussed.`; a `Left on` row: `OutlinedButton.icon(Icons.calendar_today_outlined, '<Wed 10 Dec 2026>')`
opening `showDatePicker(firstDate: check-in day, lastDate: min(today, check-out − 1 day), initialDate: lastDate)`;
`Reason (one short line)`; actions `[TextButton('Go back'), FilledButton('Mark left early')]`.
The action is not offered when `lastDate` is before the check-in day.

#### 5.7.4 Early check-out question

```
AlertDialog(
  title: Text('Check out before the booked date?'),
  content: Text('The booking says check-out on <Sat 12 Dec>. If the guest left early, choose Mark left early so the real leaving date and the reason are kept.'),
  actions: [ TextButton('Go back'), OutlinedButton('Mark left early'), FilledButton('Mark checked out') ])
```

### 5.8 States

| State | Transport | Hotel |
|---|---|---|
| Loading (`opsBookingsProvider` loading) | band with `—` / `Loading…`; the status box and controls; then `ConsoleTableSkeleton(rows: 6)` | same |
| Window error (no data) | band as loading; below the controls `AsyncSection(value: <the error>, what: 'the trips', onRetry: invalidate confirmedBookingsProvider and opsRangeBookingsProvider)`; a permission error reads `Your account does not have access to this data. Ask an admin to grant it under User Management.` (`admin_ui.dart:505-508`) | `what: 'the stays'` |
| Range error (window fine) | `OpsNoticeRow` (amber icon, 13 px): `Could not load the trips of older bookings: <short error>. The board shows only the bookings changed most recently.` + `TextButton('Try again')` (invalidates the range provider) | `… the stays of older bookings …` |
| Range full (600, L7) | `OpsNoticeRow`: `The board loaded its limit of 600 bookings. Trips of bookings that end after <d MMM> may be missing, including long packages travelling now. Search the Booking CRM if a trip is missing.` (`<d MMM>` = `rangeLastEnd`, the latest end date loaded, 3.10; S5) | `… Stays of bookings that end after <d MMM> may be missing, … if a stay is missing.` |
| A trip after midnight is urgent (Today only, 3.3.2) | `OpsNoticeRow`: `1 trip after midnight starts within 2 hours and has no driver.` / `<n> trips after midnight start within 2 hours and have no driver.` + `TextButton('Show tomorrow')` | — |
| Scoped login (`OpsBookings.scoped`: not an owner, System Admin or Accounts login, and not this board's desk, C11) | a quiet line under the controls, always, `bodySmall(cc.textSecondary)`: `You see the bookings of <Department label> and the ones assigned to you. The figures count these only.` (S15) | same |
| No trips / stays on the day | the band (zeros), status box and controls stay; instead of the tiers and the timeline, one `AdminPanel` holding `EmptyState.noneExist(icon: Icons.directions_bus_outlined, title: 'No transfers on this day', message: 'No booking has a transport line with a pick-up on <Tuesday, 8 December>.')`, no action; a scoped login reads `No booking you can see has …` | per tab: `No arrivals on this day` / `No hotel stay checks in on <Tuesday, 8 December>, and no earlier stay is waiting to be marked.`; `Nobody is in house` / `No guest is marked as checked in.` (other days: `No stay covers <…>.`); `No departures on this day` / `No hotel stay checks out on <…>.`; `No hotel stays on this day` / `No hotel stay touches <…>.`; icon `Icons.bed_outlined`; a scoped login reads `No hotel stay you can see …` |
| Empty column | `No trips` box; on a phone the empty column is left out | empty groups are left out |
| No trips on the timeline | the timeline card is hidden | — |
| Undated lines exist on live bookings | `<n> transport line(s) on live bookings have no pick-up date, so no day shows them. Add the date in the Booking CRM.` (12 muted, under the board) | `<n> hotel stay(s) on live bookings have no check-in date, …` |
| View only | no press button anywhere (cards, rows, dialogs show facts and history; actions `Open booking`, `Close`); the line `View only — changes need "bookings.update".` under the controls | same |
| Owner | `Manage drivers` button in the controls row | — |
| Permission denied on a press | snackbar of 2.6 | same |
| Conflict | snackbar of 2.6; the board already shows the new state (live stream) | same |

### 5.9 Every other text, verbatim

| Where | Text |
|---|---|
| Menu | `Transport dispatch`, `Hotel check-ins`; tag `New` |
| Band titles | `Transport dispatch` · `Hotel check-ins` |
| Band subtitles | `Every transfer of the day in one place, so that no trip is missed.` · `Who arrives today, who is in house and who leaves today.` |
| Band chip | `Operations` (shown `OPERATIONS`) |
| Day buttons | `Today` · `Tomorrow` · `Pick a date` |
| Band date line | transport `<Tuesday, 8 December 2026> · Saudi date`; hotel `<Tuesday, 8 December 2026>` |
| Status sentences | `Every change is made by a staff member and is stamped with who and when.` · `A status changes only when a member of staff presses the button. Nothing changes by itself when a date passes.` |
| Legend words | `Status steps` · `When needed` |
| View switch | `Board` · `List` · `Calendar` |
| Hotel tabs | `Arrivals` · `In house` · `Departures` · `All` |
| Hotel hint | `Stays that need attention come first.` |
| Tiers | `Open trips` / `Earliest pick-up first. Press a trip to open it.` · `Finished or closed` / `A dropped trip waits here until someone marks it completed.` |
| Card labels | `Pick-up` · `Pick-up · Pakistan time` · `Pick-up · UAE time` · `Pick-up · Pakistan time · Wed 9 Dec` (1.9) · `Time not set` · `No driver assigned` · `<name> was removed by a booking edit` · `No driver was assigned` · `Add the driver's name` · `Driver name removed by a booking edit` · `Hotel to hotel · no flight` · `Flight number not entered yet` · `Note by <name> · <time>` |
| Pills | trips `COMPANY: ON REQUEST` · `COMPANY: DRAFT` · `COMPANY: WAITLISTED`; stays `SUPPLIER: DRAFT` · `SUPPLIER: WAITLISTED` (the stay dialog's `Supplier` row); both `BOOKING ON HOLD` · `BOOKING COMPLETED` · `BOOKING CANCELLED` |
| Stamps | section 3.3.4 (including `Rescheduled since marked <step> on <d MMM>`, `Driver removed by a booking edit`, `Driver name removed by a booking edit`); hotel `by <name> · <time>`, and `Rescheduled since marked <step> on <d MMM>` |
| Notices | section 5.8: range error, range full, the cross-midnight notice and `Show tomorrow`, the scoped line |
| Trip dialog | `name not entered` · `phone not entered` · the guessed-zone, rescheduled and older-line notes of 5.4.1 · `The booking was changed after this cancel, so the board cannot undo it safely. Change it on the booking.` |
| Assign dialog | `Add the driver's name` · `The phone <phone> is on this trip. Choose the driver it belongs to, or write the name.` · `Save driver` · `Driver name saved · <name>` |
| Refusals | the table of 2.6, the refusals of 3.8 (data C8) and 3.9.5, and `Only the owner can change the saved drivers.` |
| Timeline | `Day timeline` · `One row per driver, 00:00 to 24:00, Saudi time.` · `Press a bar to open the trip.` · `No driver` · `name not entered` (lane caption) · `Now <HH:MM>` · `No time set: <n> trip(s)` · legend 5.3.3 |
| Copy | `Copy driver phone` (tooltip) · `Phone number copied.` |
| Clock | `Saudi time now <HH:MM> · Lahore <HH:MM>` |

Plural rule everywhere: `1 trip`, `2 trips`; `1 guest`; `1 night`; `1 passenger`.

### 5.10 Keyboard, screen readers, dark mode

- Tab order follows reading order: band buttons, view switch or tabs, (Manage drivers), then cards
  column by column (rows in the table), then the timeline bars (lanes when stacked). Every card, row and
  bar is focusable (`InkWell`) and opens on Enter or Space; the card's own button is a separate focus
  stop.
- Focus: buttons keep the console theme's 2 px ring (`app_theme.dart:178-234`), which belongs to the
  button themes only; cards, rows, bars and lanes draw their own 2 px `cc.ink500` edge through
  `OpsFocusRing` (5.1.3, S12), because an `InkWell` has no ring of its own. The band's day buttons keep
  `HeroButtons`' rings and, being one widget type, keep focus when pressed (5.1.1).
- Reason, note and driver fields autofocus when their dialog opens; Enter in the reason field submits.
- Screen readers: the spoken summaries of 5.3.1 and 5.6.1, each the label of ONE node over the
  information part (`excludeSemantics: true`), with the press button a separate node after it, so
  nothing is read twice and the button is still found; `›` and `·` replaced by words; durations spoken
  in full; decorative dots (`HeroStat.warn`, `StatCard.warn`) are excluded; the band's day buttons
  announce `selected`; the clock pill reads `Saudi time 14:20, Lahore time 16:20`.
- Tap targets: 44 px minimum on phones (buttons, segmented filter, lanes in the phone calendar) and, below
  W 925, every timeline lane is one tap target of at least 44 px (3.5, S21).
- Dark mode: everything off the band paints with `cc`; the band and `HeroStat` stay navy
  (`AppColors`); every text on a filled `cc.info` or `cc.ink800` ground (bars, the `Now` pill, filled
  buttons) uses `onFill()` / the theme's `onAccent`, never a hard-coded white: white on the night
  `cc.info` (`#93CBF8`) is 1.73:1, `onFill()` there is 10.7:1 (UX S11). The amber outline and flags use
  `cc.warning` (`#E9B44C` at night). Widget tests run both brightnesses (`setConsoleBrightness(true)` and
  back in a tear-down) and, at night, assert the colour of the `Now` pill's text and of a navy and a blue
  bar's label against `onFill()` (6.1).

### 5.11 Shell changes

#### 5.11.1 Menu

In `_sections` (`admin_dashboard.dart:176-317`), directly after the Booking CRM entry (line 191):

```dart
  // The two operations boards (owner approval 2026-12-08): the day's
  // transfers and hotel stays, read from the same bookings as the
  // Booking CRM and gated the same way.
  _Section(Icons.directions_bus_outlined, 'Transport dispatch',
      () => const TransportDispatchSection(), _perm('bookings.view'),
      group: 'OPERATIONS'),
  _Section(Icons.bed_outlined, 'Hotel check-ins',
      () => const HotelCheckinsSection(), _perm('bookings.view'),
      group: 'OPERATIONS'),
```
- Both icons are outlined and unused in the menu (`Icons.hotel_outlined` is the Procurement Desk's,
  shell.md §1.4).
- Sales & Operations and CEO show them with no extra code; an Accounts login holding `bookings.view`
  would see them under SALES RECORDS, exactly like Booking CRM (shell.md §1.2).
- The breadcrumb reads `Operations › Transport dispatch` by itself (shell.md §1.6).
- The same two entries are mirrored into `kAdminNavItems` after Booking CRM
  (`builderKey: 'transportDispatch'` / `'hotelCheckins'`, `permissionKey: 'bookings.view'`).

#### 5.11.2 The "New" tag

```dart
// admin_nav_config.dart
/// Shown through 22 Dec 2026 in Pakistan; gone from 00:00 PKT on 23 Dec.
final kOpsNewTagUntil = DateTime.utc(2026, 12, 22, 19);
String? navTagFor(String label, DateTime nowUtc) =>
    (label == 'Transport dispatch' || label == 'Hotel check-ins') &&
            nowUtc.isBefore(kOpsNewTagUntil)
        ? 'New'
        : null;
```
`_NavRow` (expanded rail only), after the label's `Expanded` and before the badge: a pill with padding
7 × 1, `cc.gold100` ground, text `New` 11/700 in `cc.gold600` (the `StatusChip.sent` pair, which measures
at least 4.7:1, `console_components.dart:66-75`), then 6 px. The collapsed rail shows nothing extra.
The row's accessible name becomes `Transport dispatch, New`.

#### 5.11.3 Operations today

In `_OperationsToday` (`admin_dashboard_home.dart:1162-1258`), in both the loading branch and the data
branch, after the last child:

```dart
        if (links.isNotEmpty) ...[
          const SizedBox(height: AppSpace.sm),
          Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.xs, children: links),
        ],
```
where `links` holds `TextButton.icon(icon: const Icon(Icons.directions_bus_outlined, size: 16),
label: const Text('Open Transport dispatch'), onPressed: () => onOpenSection!('Transport dispatch'))`
when `canOpenSection('Transport dispatch')`, and the same for `Open Hotel check-ins` with
`Icons.bed_outlined`. The header `Row` and its single `Open Booking CRM` stay as they are.

The tile above these buttons, `CHECK-INS TODAY`, and the hotel board's `ARRIVING TODAY` count different
things (S17): the tile counts BOOKINGS through the CRM's `checkInsToday` lens (device calendar, live
stages, cancelled lines included, `admin_booking_crm.dart:175-183`), and the board counts STAYS (one per
hotel line, Pakistan calendar, cancelled lines excluded, on-hold bookings included). The dashboard's
"can never disagree" comment (`admin_dashboard_home.dart:380-384`) is about the tile and the CRM lens,
and that stays true. The tile is not changed: its label and count are pinned
(`test/operations_today_test.dart:128-150`) and are the CRM lens's own, and putting the board's figure on
the dashboard would open the 600-booking range listener on every dashboard visit. Instead the
`Open Hotel check-ins` button has `Tooltip(message: 'The board counts each hotel stay. This panel counts
bookings.')`, and the difference is told to the owner (R20).

#### 5.11.4 Copy flight number (service editor)

```dart
/// booking_detail.dart (public, pure, tested)
List<({String label, String value})> flightNumberChoices(ConfirmedBooking b) => [
  for (final c in b.components)
    if (c.kind == 'flight' || c.kind == 'groupTicket') ...[
      if ('${c.fields['flightNo'] ?? ''}'.trim().isNotEmpty)
        (label: '<flightNo> · outbound · <spec label> <cid>', value: '<flightNo trimmed>'),
      if ('${c.fields['returnFlightNo'] ?? ''}'.trim().isNotEmpty)
        (label: '<returnFlightNo> · return · <spec label> <cid>', value: '<returnFlightNo trimmed>'),
    ],
];   // duplicates by value removed, first kept
```
- `_editComponent` passes `flightNumbers: flightNumberChoices(b)` to `_ComponentEditor`
  (new optional parameter, default `const []`).
- In `_field(f)`: when `_kind == 'transport' && f.key == 'flightNo' && widget.flightNumbers.isNotEmpty`,
  return a `Column(crossAxisAlignment: start)` of the existing `TextField` and
  `TextButton.icon(icon: const Icon(Icons.content_copy_outlined, size: 15), label: const Text('Copy flight number'))`.
  One choice: it fills the field. Several: `showMenu` at the button lists their labels; the chosen
  value fills the field. The copy is a one-off value; it does not follow later changes to the flight
  (data.md §4).
- Nothing else in the editor changes; the save path and the R14 pins stay byte for byte.

---

## 6. Tests

Baseline first: before any change, on the build checkout, record `flutter analyze` (39 issues),
`flutter test --exclude-tags golden` (the passing count and the list of failing tests),
`node tool/build/check_density.mjs` (68 findings, the list), `node tool/build/check_indexes.mjs`, the
plain-Node rigs, and the sha256 of the frozen files (6.4 item 12). Every later run is compared with it.

### 6.1 Test files and what each proves

| File | Stream | Proves |
|---|---|---|
| `test/ops_time_test.dart` | A | Reads `tool/rules/opstime.fixtures.json` (as `test/news_slug_test.dart:22` reads its fixture). Its token tables equal the fixture's, both ways. Every `zone`, `today`, `trip`, `stay` case. Dart-only: `durationWords`/`durationSpoken` (0, 1, 59, 60, 61, 100, 365, 1439), `dayWords`, `longDate`, `shortDate`, `stampWhen` (same day, other day, across midnight in the zone), `fullStamp`, `shortName` (two words, one word, CEO, empty name, empty both), `OpsDay` parsing (rejects `2026-02-30`, `2026-1-5`, text), `addDays` across months and years. Every trip case's `boardDay` (3.1.7). `hasDriverPhone` (`N/A`, `-`, 6 digits, 7 digits, `+92 300 0000000`) and `driverKey`. `alarmDay` at 02:59 and 03:00 PKT. |
| `test/ops_model_test.dart` | A | `LineOps.fromMap` never throws (non-map, list, number, missing keys, unknown status → '', bad dates → null, history items that are not maps skipped); `day`; `lastChange`, `latestNote`, `freshness`. `ConfirmedBooking.fromMap` reads `ops`, and reads `ops: 'x'`, `ops: 3` and `ops: [1]` as an empty map without throwing (data C3); `copyWith(...)` and `rollUp()` carry it; `toMap()` has no `ops` key (behavioural). `SavedDriver.listFrom` (missing doc, bad items). |
| `test/ops_trip_logic_test.dart` | A | Every row of the derivation in 2.1, including precedence (booking cancelled beats ops; line cancelled beats ops; ops beats driver), the phone-only trip (C9: Driver assigned, `driverPhoneOnly`, not urgent, in its own phone lane) and a stored step with another `day` (C14: ignored, `rescheduledFrom` set). `tripsOn` keeps the trips whose `boardDay` is the day (the 00:30 PKT pick-up is on the previous Saudi day). `crossMidnightUrgent`. Chips at −1, 0, 120, 121, 1439, 1440 minutes, On the way past and future, Picked up before and after its drop-off, no chip for closed steps. `tripIsUrgent` including a past pick-up. `compareForColumn` / `compareForList`. The first-card property on 200 generated days with `now` spread over the whole day, including the two hours before Saudi midnight and the hours around Pakistan midnight (3.3.2). Figures and captions (each part, singular and plural, today and other days, nothing loaded, the warn flag only above 0). Timeline: No driver lane first, driver order, captions, vehicle choice, overlapping bars in sub-rows, the one `No time set` strip, every timed trip inside the axis, no now line on other days. `tripActions` and `cardAction` for every step × (today, tomorrow < 6 h, tomorrow > 6 h, past) × canEdit, and the `Add the driver's name` action on a phone-only trip. `tripStamp` for every verb, the data C1 rule (a history stamp only when its `to` is the current step), `Rescheduled since marked …`, both removed-name stamps and each no-history case. `driverOptions`: saved before recent, inactive left out, recent drivers only from lines with a name AND a phone, de-duplicated by name and by phone digits, `busyAt` at 89 and 91 minutes computed from an unscoped list that includes another department's trip (S23), the search filter. Flight row words. `tripNeedsDriverAlert` against the fixture's `needsDriver`. |
| `test/ops_stay_logic_test.dart` | A | Derivation of 2.3, including a stored step whose `day` is not the check-in day (C14). `stayFlags` and both texts (yesterday, older); at 02:59 PKT the flag is grey and the button white, at 03:00 amber and dark, and list membership is the same at both (data C9). Every group of 3.6.4 for today and for another day, table-driven over one invented set of 20 stays; the order rules; tab counts; figures and captions; `stayButton` dark / white / none per tab, and none on Departures for a stay never checked in (S13); the supplier pill only for Draft and Waitlisted; day gates; `stayStamp` (data C1 rule, rescheduled); `stayUnmarkedYesterday` against the fixture's `unmarked`. |
| `test/ops_plan_test.dart` | A | For every row T1-T16 and H1-H11: the exact `opsSet` (including `day`), `opsDelete`, `historyEntry`, `noteEntry`, `nextBooking` (or null), `atIso` and `timeline` map; every refusal of 2.6 returned as `Refused` with its exact message, and `planOps` never throws, for any command against any fresh booking (a property test over generated bookings and commands, M1). T15/H10: offered and planned while `updatedAt` equals the cancel entry's `at`, refused after any later save (data C2). T2 on a phone-only trip; the driver check compares name and phone digits; a choice without a phone is refused. Invariants over all actions: a line press never sets `ops.status`; an ops-only plan never returns `nextBooking`; a line press writes `updatedAt == atIso`; the only component statuses ever written are `cancelled` and a restored one of `draft`/`requested`/`confirmed`/`waitlisted`; `nextBooking` keeps every other line, `tasks`, `otherCosts`, `cancellation`, `vouchers`, `invoiceNumber`, the other lines' `ops`; `travelEndAt` is recomputed when a line is cancelled; timeline maps have `componentId` and an ISO `at`. |
| `test/booking_line_merge_test.dart` | A | The nine merge cases of 3.8 (untouched editor keeps cost, status, driver, reference and deadlines from the fresh line; editor change wins; both changed → mine and a conflict; a removed field key stays removed; a key added meanwhile is kept; `fields` merged per key; 3 equals 3.0; untouched clock text keeps the fresh text; the meal-plan artefact is written as today). The date group (S2): the editor changed only the pick-up hour while the fresh line moved the date → the whole group is the editor's, one `dates` conflict, and `startAt`, `serviceDate` and `pickupTime` agree; the editor changed nothing in the group → the whole group is the fresh one. data C8: the fresh line is cancelled and the editor changed the status → `refusal` with the exact words; the fresh line is cancelled and the editor did not touch the status → no refusal, still cancelled. `nextComponentId`: `c1..c3 → c4`, `c1, c2, c5 → c6`, empty → `c1`, odd ids ignored. |
| `test/booking_repo_ops_test.dart` | A | Source guards on `booking_repo.dart`: `updateComponent`, `addComponent` and `saveFresh` bodies call `runTransaction` and return a `TxOutcome` from it; `mergeLine(` (update) and `nextComponentId(` (add); `save()` calls `rederiveBooking(`; no ledger call. `rederiveBooking` gives the same booking as today's `save()` derivation on the fixtures of `test/booking_crm_test.dart`. The six pure changes of 3.9.5 (`withCancellation` refuses a second cancel and keeps the first one's reason; `withTaskState` by code, refused for a missing code; `withStage` refused on a booking cancelled meanwhile; `withRefundPaid` refused when nothing is owed; `withCostAdded` appends to the FRESH list, so a cost typed meanwhile stays; `withCostRemoved` removes the first equal cost and refuses when none is left), each keeping every line and its driver untouched. |
| `test/ops_sources_test.dart` | A | `rangeKey`: today, tomorrow and a future day of EITHER board share one key, across both midnights (C4); a past day does not. `rangeLowerBoundIso`. `mergeBookingSources`: window only, range only, newer `updatedAt` wins, equal `updatedAt` with a fresher `ops` wins, range wins exact ties. `opsBookingsProvider` keeps the previous range result while a new key loads (never `AsyncLoading` once loaded) and reports `rangeFull` and `rangeLastEnd`. `opsVisibleBookings`: a Transport login sees every booking's trips on the Transport board and is scoped on the Hotel board, a Hotels login the reverse, a Sales login is scoped on both, an owner, a System Admin and an Accounts login see all; `scoped` follows (C11). `isOwnerLogin` needs both the department and the address (uses `kSuperAdminEmails.first`, never printed); `seesAllBookings`. Providers give empty or loading when Firebase is not initialised. `OpsDayPickNotifier.pick` maps today and tomorrow to their buttons. |
| `test/ops_source_guards_test.dart` | A | Section 6.4. |
| `test/ops_ui_test.dart` | S | `OpsLayout.of` at every threshold of 5.1 and one pixel either side. `OpsBand` at every W of the width list below, light and dark: no overflow; 4 `HeroStat`s, always 2 × 2, in the band at W ≥ 560; below 560 none, and 4 `StatCard`s after the band, two per row, tile width from the band's own box; every day button is an `OutlinedButton`, the selected one announces `selected` and KEEPS keyboard focus after it is pressed (S21); no day-button label wraps at W 358 and 328; the warn dot shows only when the figure is warned, above 0 and loaded, on `HeroStat` and on `StatCard` (S07). `OpsFocusRing` draws its 2 px edge on focus. `OpsDetailRow` draws a styled value. `OpsFlag` keeps sentence case. `OpsStatusBox` hides the steps when told and paints `cc.ink50`. `OpsClockPill` text and semantics. The reason and note dialogs refuse empty input and return trimmed text. At their defaults `HeroStat` (`warn`, `captionLines`), `StatCard` (`warn`, `textLines`), `SegmentedFilter` (`compact`) and `SegmentedOption` (`icon`) build exactly the widget tree they build today (the dashboards and the 135 filters are unchanged); `compact` shows four two-digit tabs whole at W 358. |
| `test/transport_dispatch_widget_test.dart` | B | The sample day (6.3) at every W of the width list, light and dark: no overflow and no exception; figures `12`, `2`, `3`, `2` with the captions of the picture; four columns above W 1064, two below; the urgent card is first and outlined; chip texts (`Starts in 1 h 40 min`, `Starts in 1 h 45 min`, `Starts in 6 h 05 min`, `Pick-up in 30 min`, `Drop-off about 14:30`) and, at W 1065, the longest chip under the time, not beside it (S08); nothing cut (below); `Assign driver` is a `FilledButton`, the others `OutlinedButton`s; a view-only login sees no button and the view-only line; `Mark on the way` sends the right command and the fake's raw document keeps its `updatedAt`; a conflict and a permission denial show their snackbars; the List view is the table at W ≥ 1060 with 12 rows whose row button is fully on screen without scrolling sideways at W 1060 and 1070, for an editor and for a viewer (S03), and the cards in list order at W 1059; the Calendar view shows `No driver` first and a bar opens the dialog, and below W 925 a lane is one tap target of at least 44 px; `Pick a date` opens a `DatePickerDialog` whose current date is the Saudi today, and picking tomorrow lights `Tomorrow` and changes the first label to `TRIPS TOMORROW`; the date line ends `· Saudi date`; an empty day shows its empty state; loading shows `—` and `Loading…`; the range error notice and `Try again`; the range-full notice names the date; at 22:30 Saudi time the cross-midnight notice appears and `Show tomorrow` selects Tomorrow (C10); a phone-only trip shows its phone, `Add the driver's name`, no amber block and no outline; `Manage drivers` only for an owner login (an owner-department record with another address, and a System Admin login, do not see it); a department-scoped Sales login sees the scoped line and only its trips, a Transport login sees every trip and no scoped line (C11, S15); no movement button on a future day; a time-not-set card. At night: the `Now` pill's text and the labels of a navy and a blue bar are `onFill()` (UX S11). |
| `test/transport_dialogs_widget_test.dart` | B | The trip dialog's actions for every step, the guessed-zone note on a trip with no known place, and the rescheduled note; every reason dialog needs a reason; assign dialog: saved, recent and new driver, the validation texts (a typed driver without a phone is refused), recent drivers only from lines with a phone, the owner check box, the busy hint counting another department's trip; name mode on a phone-only trip opens with the phone filled and the matching saved driver selected; change and remove driver; manage drivers add, edit, active switch and delete reach `editDrivers`, and a denied write shows `Only the owner can change the saved drivers.`; the note dialog sends `addNote`; `Open booking` is present; Undo cancel is offered only while nothing saved the booking since. |
| `test/hotel_checkins_widget_test.dart` | D | The sample hotel day at every W of the width list, light and dark: the table at W ≥ 1060 (weekdays from W 1125), cards below; group rows and counts; `Not marked: was due yesterday` on the flag line under the row, not in a cell, grey at 02:30 PKT and amber at 03:30 (data C9); `None yet`; dark and white buttons, sized by their text; no button on Departures for a stay never checked in; the supplier pill only for Draft and Waitlisted; tab switching and counts, all four tabs whole at W 358 and 328; `Mark checked in` sends the command; view only; the scoped line for a Sales login, none for a Hotels login; the empty state of each tab; no check-in button on a future day; loading and error; focus shows on a row and a card. |
| `test/hotel_dialogs_widget_test.dart` | D | The stay dialog's actions per step; the amber check-in date; a never-checked-in Departures stay is checked in and then out from the dialog; the early check-out question; the left-early date limits and reason; every undo; cancel stay. |
| `test/booking_quick_add_duplicate_test.dart` | E | `Duplicate` and `Save & Duplicate` of a booking with a transport line: the copy has no `driverName` and no `driverContact`, keeps airport, terminal, flight number and flight time, and still clears `supplierRef` (S8). |
| `test/ops_notify_events_test.dart` | C | The two events sit right after `booking.voucher` in `kNotifyEvents`, in-app only, group `Bookings`, priorities `high` and `normal`, `about` not empty; `notifyChannelLive` is false for WhatsApp, push and email by default and true for in-app. |
| `test/ops_nav_test.dart` | E | With a sales login holding `bookings.view` and `bookings.update`: the menu lists `Transport dispatch` and `Hotel check-ins` directly after `Booking CRM`; `navTagFor` before and after `kOpsNewTagUntil`; the tag shows in the rail; a login without `bookings.view` (HR) does not get the entries; an Accounts login holding `bookings.view` gets them under SALES RECORDS, like Booking CRM; tapping one opens the board (top bar title); Operations today shows the two buttons when allowed and they open the boards, and `Open Hotel check-ins` carries its tooltip (S17); exactly one `Open Booking CRM` remains. |
| `test/booking_editor_flight_copy_test.dart` | E | `flightNumberChoices` (none, outbound only, outbound and return, two flights, duplicates); source guard that `booking_detail.dart` passes `flightNumbers:` and draws `Copy flight number`; the R14 pins (`test/booking_transfer_clock_test.dart:403-424`) are still present. |
| `tool/rules/opstime.test.mjs` | C | The fixture against `functions/ops-time.js`: tables, zone, today, trip, `needsDriver` (against `tripNeedsDriver`), stay, `unmarked` (against `stayUnmarkedYesterday`). |
| `tool/rules/boardalerts.test.mjs` | C | 6.5. |
| `tool/rules/boardwrites.test.mjs` | C | 6.5 (emulator). |
| `tool/rules/bookingvoucher.test.mjs` (added cases) | C | A transport line with `driverName` and `driverContact` gives the rows `Driver` and `Driver mobile`; a line with `airport`, `terminal`, `flightNo`, `flightTime` gives the same rows and notes as without them; a booking with an `ops` map gives the same voucher model as without it. |
| `tool/rules/bookingmirror.test.mjs` (added cases) | C | A booking with an `ops` map gives the same booking row and service rows as without it. |

The width list (S04, S18). Widget tests set the window; the W each window gives (5.1) is what is tested:

| W | Window | Why |
|---|---|---|
| 1144 | 1440 | the approved picture |
| 1125 / 1124 | 1421 / 1420 | full detail on / off |
| 1070 | 1366 | the common laptop |
| 1065 / 1064 | 1361 / 1360 | four columns on / off |
| 1060 / 1059 | 1356 / 1355 | tables on / off |
| 985 / 984 | 1281 / 1280 | band side by side on / off |
| 976 | 1024 | tablet landscape (drawer) |
| 925 / 924 | 973 / 972 | timeline full on / off |
| 772 | 820 | tablet portrait |
| 608 / 607 | 656 / 639 | phone arrangement off / on |
| 560 / 559 | 592 / 591 | band phone rule off / on |
| 358 | 390 | the approved phone picture |
| 328 | 360 | small phones |

Nothing cut (S06, S18): at every width, each figure label, figure value and caption, every step chip,
time chip and flag, every booking number and every button label is found and its `RenderParagraph`
has `didExceedMaxLines == false` (the console's own `_cut` check, `test/console_dashboards_test.dart:133-135`);
the sample days use real-format numbers (`MF-BKG-261208-123450`), long names and hotels, and the longest
chip of each kind (6.3). Each board test file starts with the "the type under test is the real Inter"
check of `test/console_dashboards_test.dart:138`, because every width above depends on it.

### 6.2 The shared fixture: `tool/rules/opstime.fixtures.json`

Stream A writes exactly this file; stream C's rig and stream A's test both read it. Times are UTC.

```json
{
  "about": "Shared clock cases for the Transport dispatch and Hotel check-ins boards. Read by test/ops_time_test.dart and tool/rules/opstime.test.mjs. Change both implementations together; both suites must pass.",
  "tokens": {
    "PK": {
      "words": ["lahore", "karachi", "islamabad", "rawalpindi", "peshawar", "multan", "sialkot", "faisalabad", "quetta", "gwadar", "sukkur", "gujranwala", "bahawalpur", "abbottabad", "murree", "gilgit", "skardu", "sahiwal", "sargodha", "mardan", "jhelum", "gujrat", "okara", "kasur", "sheikhupura", "rahim yar khan", "dera ghazi khan", "dera ismail khan", "hyderabad", "larkana", "nawabshah", "mirpur", "muzaffarabad", "chiniot", "jhang", "khanewal", "vehari", "attock", "chakwal", "mianwali", "kohat", "bannu", "swat", "mingora", "nowshera", "mandi bahauddin", "hafizabad", "wazirabad", "kharian", "pakpattan", "taxila", "allama iqbal", "jinnah international", "dha", "gulberg", "johar town", "bahria town", "model town", "clifton", "cantt"],
      "codes": ["LHE", "KHI", "ISB", "PEW", "MUX", "SKT", "LYP", "UET", "GWD", "SKZ", "RYK", "BHV", "DEA", "GIL", "KDU", "TUK", "WNS", "DSK", "CJL", "PJG", "MJD"]
    },
    "AE": {
      "words": ["dubai", "abu dhabi", "sharjah", "ajman", "ras al khaimah", "fujairah", "al ain", "deira", "bur dubai", "jumeirah"],
      "codes": ["DXB", "DWC", "AUH", "SHJ", "RKT", "FJR", "AAN"]
    },
    "SA": {
      "words": ["jeddah", "jedda", "makkah", "mecca", "makka", "madinah", "medina", "madina", "taif", "riyadh", "dammam", "khobar", "abha", "yanbu", "tabuk", "alula", "al ula", "aziziyah", "aziziya", "ajyad", "misfalah", "al haram", "nabawi", "quba"],
      "codes": ["JED", "MED", "TIF", "RUH", "DMM", "AHB", "YNB", "TUU", "ULH", "ELQ"]
    }
  },
  "zone": [
    {"name": "nothing typed", "fields": {}, "zone": "SA", "source": "default"},
    {"name": "Saudi airport words", "fields": {"pickupPoint": "Jeddah Airport"}, "zone": "SA", "source": "pickupPoint"},
    {"name": "Lahore airport name", "fields": {"pickupPoint": "Allama Iqbal International Airport, Lahore"}, "zone": "PK", "source": "pickupPoint"},
    {"name": "Lahore code", "fields": {"airport": "LHE"}, "zone": "PK", "source": "airport"},
    {"name": "Dubai code", "fields": {"airport": "DXB"}, "zone": "AE", "source": "airport"},
    {"name": "place says nothing, airport decides", "fields": {"pickupPoint": "Hilton hotel", "airport": "JED"}, "zone": "SA", "source": "airport"},
    {"name": "pick-up place before route", "fields": {"pickupPoint": "Makkah hotel", "route": "Makkah to Dubai"}, "zone": "SA", "source": "pickupPoint"},
    {"name": "UAE route", "fields": {"route": "Dubai Mall - Abu Dhabi"}, "zone": "AE", "source": "route"},
    {"name": "Pakistan route", "fields": {"route": "Lahore to Islamabad motorway"}, "zone": "PK", "source": "route"},
    {"name": "drop-off last", "fields": {"dropPoint": "Karachi airport"}, "zone": "PK", "source": "dropPoint"},
    {"name": "lower-case code outside the airport field is no code", "fields": {"pickupPoint": "med center"}, "zone": "SA", "source": "default"},
    {"name": "a name is not a place", "fields": {"pickupPoint": "Emirates Palace hotel"}, "zone": "SA", "source": "default"},
    {"name": "Karachi airport name", "fields": {"airport": "Jinnah International"}, "zone": "PK", "source": "airport"},
    {"name": "code at the start of a route", "fields": {"route": "MED - Madinah hotel"}, "zone": "SA", "source": "route"},
    {"name": "airport field codes in any case", "fields": {"airport": "isb"}, "zone": "PK", "source": "airport"},
    {"name": "Sharjah", "fields": {"pickupPoint": "Sharjah"}, "zone": "AE", "source": "pickupPoint"},
    {"name": "earliest place wins", "fields": {"route": "Ajman to Makkah"}, "zone": "AE", "source": "route"},
    {"name": "blank texts skipped", "fields": {"pickupPoint": "  ", "airport": "", "route": "Riyadh"}, "zone": "SA", "source": "route"},
    {"name": "word boundary", "fields": {"pickupPoint": "Hotel Al Aini"}, "zone": "SA", "source": "default"},
    {"name": "hyphen is a boundary", "fields": {"route": "Dubai-Abu Dhabi"}, "zone": "AE", "source": "route"},
    {"name": "words ignore case", "fields": {"pickupPoint": "MAKKAH CLOCK TOWER"}, "zone": "SA", "source": "pickupPoint"},
    {"name": "the Airport field beats the pick-up place", "fields": {"airport": "JED T1", "pickupPoint": "Lahore office"}, "zone": "SA", "source": "airport"},
    {"name": "a holy-city name in a Pakistani address, airport set", "fields": {"pickupPoint": "Madina Town, Faisalabad", "airport": "LYP"}, "zone": "PK", "source": "airport"},
    {"name": "a holy-city name in a Pakistani address", "fields": {"pickupPoint": "Madina Town, Faisalabad"}, "zone": "PK", "source": "pickupPoint"},
    {"name": "a hotel named after Madinah, in Lahore", "fields": {"pickupPoint": "Hotel Madina, Lahore"}, "zone": "PK", "source": "pickupPoint"},
    {"name": "a smaller Pakistani city", "fields": {"pickupPoint": "House 12, Sahiwal"}, "zone": "PK", "source": "pickupPoint"},
    {"name": "a UAE district beats a Saudi word", "fields": {"pickupPoint": "Al Madina Hypermarket, Deira"}, "zone": "AE", "source": "pickupPoint"},
    {"name": "Pakistan and UAE in one text: the earliest", "fields": {"route": "Dubai to Lahore"}, "zone": "AE", "source": "route"},
    {"name": "a Makkah district is a known Saudi place", "fields": {"pickupPoint": "Aziziyah building 7"}, "zone": "SA", "source": "pickupPoint"},
    {"name": "Abu Dhabi is not DHA", "fields": {"pickupPoint": "Abu Dhabi hotel"}, "zone": "AE", "source": "pickupPoint"}
  ],
  "today": [
    {"now": "2026-12-08T20:30:00.000Z", "saudi": "2026-12-08", "pakistan": "2026-12-09"},
    {"now": "2026-12-08T21:00:00.000Z", "saudi": "2026-12-09", "pakistan": "2026-12-09"},
    {"now": "2026-12-08T18:59:00.000Z", "saudi": "2026-12-08", "pakistan": "2026-12-08"},
    {"now": "2026-12-31T19:30:00.000Z", "saudi": "2026-12-31", "pakistan": "2027-01-01"}
  ],
  "trip": [
    {"name": "text, Saudi, typed in Lahore",
     "line": {"id": "c1", "kind": "transport", "status": "confirmed", "startAt": "2026-12-08T11:00:00.000Z", "endAt": "2026-12-08T12:30:00.000Z",
              "fields": {"serviceDate": "2026-12-08", "pickupTime": "16:00", "dropoffTime": "17:30", "pickupPoint": "Jeddah Airport", "dropPoint": "Makkah · Al Safa Heights", "airport": "JED"}},
     "day": "2026-12-08", "clock": "16:00", "fromText": true, "zone": "SA", "zoneSource": "airport",
     "pickupAt": "2026-12-08T13:00:00.000Z", "dropoffAt": "2026-12-08T14:30:00.000Z", "dropoffText": "17:30", "boardDay": "2026-12-08"},
    {"name": "text, Lahore, after midnight",
     "line": {"id": "c2", "kind": "transport", "status": "confirmed", "startAt": "2026-12-08T20:30:00.000Z",
              "fields": {"serviceDate": "2026-12-09", "pickupTime": "01:30", "pickupPoint": "Hotel Pearl Continental", "airport": "LHE"}},
     "day": "2026-12-09", "clock": "01:30", "fromText": true, "zone": "PK", "zoneSource": "airport",
     "pickupAt": "2026-12-08T20:30:00.000Z", "dropoffAt": null, "dropoffText": null, "boardDay": "2026-12-08"},
    {"name": "text, date only",
     "line": {"id": "c3", "kind": "transport", "status": "requested", "startAt": "2026-12-07T19:00:00.000Z",
              "fields": {"serviceDate": "2026-12-08", "pickupPoint": "Makkah hotel"}},
     "day": "2026-12-08", "clock": null, "fromText": true, "zone": "SA", "zoneSource": "pickupPoint",
     "pickupAt": null, "dropoffAt": null, "dropoffText": null, "boardDay": "2026-12-08"},
    {"name": "older line, Lahore desk, Saudi pick-up (C2)",
     "line": {"id": "c4", "kind": "transport", "status": "confirmed", "startAt": "2026-12-08T09:30:00.000Z", "endAt": "2026-12-08T11:00:00.000Z",
              "fields": {"pickupPoint": "Makkah · Marwa Crown", "dropPoint": "Jeddah Airport"}},
     "day": "2026-12-08", "clock": "14:30", "fromText": false, "zone": "SA", "zoneSource": "pickupPoint",
     "pickupAt": "2026-12-08T11:30:00.000Z", "dropoffAt": "2026-12-08T13:00:00.000Z", "dropoffText": "16:00", "boardDay": "2026-12-08"},
    {"name": "older line picked with no hour",
     "line": {"id": "c5", "kind": "transport", "status": "confirmed", "startAt": "2026-12-07T19:00:00.000Z",
              "fields": {"route": "Madinah hotel to MED"}},
     "day": "2026-12-08", "clock": null, "fromText": false, "zone": "SA", "zoneSource": "route",
     "pickupAt": null, "dropoffAt": null, "dropoffText": null, "boardDay": "2026-12-08"},
    {"name": "older line, Dubai",
     "line": {"id": "c6", "kind": "transport", "status": "confirmed", "startAt": "2026-12-10T05:00:00.000Z",
              "fields": {"airport": "DXB", "dropPoint": "Dubai Marina hotel"}},
     "day": "2026-12-10", "clock": "10:00", "fromText": false, "zone": "AE", "zoneSource": "airport",
     "pickupAt": "2026-12-10T06:00:00.000Z", "dropoffAt": null, "dropoffText": null, "boardDay": "2026-12-10"},
    {"name": "text, drop-off the next day",
     "line": {"id": "c7", "kind": "transport", "status": "confirmed", "startAt": "2026-12-08T18:10:00.000Z", "endAt": "2026-12-08T21:15:00.000Z",
              "fields": {"serviceDate": "2026-12-08", "pickupTime": "23:10", "dropoffTime": "2026-12-09 02:15", "pickupPoint": "Makkah", "dropPoint": "Madinah"}},
     "day": "2026-12-08", "clock": "23:10", "fromText": true, "zone": "SA", "zoneSource": "pickupPoint",
     "pickupAt": "2026-12-08T20:10:00.000Z", "dropoffAt": "2026-12-08T23:15:00.000Z", "dropoffText": "9 Dec, 02:15", "boardDay": "2026-12-08"},
    {"name": "unreadable date text falls back to the instant",
     "line": {"id": "c8", "kind": "transport", "status": "confirmed", "startAt": "2026-12-08T05:00:00.000Z",
              "fields": {"serviceDate": "tomorrow", "pickupTime": "10am", "pickupPoint": "Taif"}},
     "day": "2026-12-08", "clock": "10:00", "fromText": false, "zone": "SA", "zoneSource": "pickupPoint",
     "pickupAt": "2026-12-08T07:00:00.000Z", "dropoffAt": null, "dropoffText": null, "boardDay": "2026-12-08"},
    {"name": "nothing at all",
     "line": {"id": "c9", "kind": "transport", "status": "confirmed", "fields": {}},
     "day": null, "clock": null, "fromText": false, "zone": "SA", "zoneSource": "default",
     "pickupAt": null, "dropoffAt": null, "dropoffText": null, "boardDay": null},
    {"name": "Islamabad, lower-case airport code",
     "line": {"id": "c10", "kind": "transport", "status": "confirmed", "startAt": "2026-12-08T06:00:00.000Z",
              "fields": {"serviceDate": "2026-12-08", "pickupTime": "11:00", "airport": "isb"}},
     "day": "2026-12-08", "clock": "11:00", "fromText": true, "zone": "PK", "zoneSource": "airport",
     "pickupAt": "2026-12-08T06:00:00.000Z", "dropoffAt": null, "dropoffText": null, "boardDay": "2026-12-08"},
    {"name": "older line, drop-off after Pakistan midnight",
     "line": {"id": "c11", "kind": "transport", "status": "confirmed", "startAt": "2026-12-08T17:00:00.000Z", "endAt": "2026-12-08T19:30:00.000Z",
              "fields": {"pickupPoint": "Jeddah"}},
     "day": "2026-12-08", "clock": "22:00", "fromText": false, "zone": "SA", "zoneSource": "pickupPoint",
     "pickupAt": "2026-12-08T19:00:00.000Z", "dropoffAt": "2026-12-08T21:30:00.000Z", "dropoffText": "9 Dec, 00:30", "boardDay": "2026-12-08"},
    {"name": "text date, unreadable time",
     "line": {"id": "c12", "kind": "transport", "status": "confirmed", "startAt": "2026-12-08T11:00:00.000Z",
              "fields": {"serviceDate": "2026-12-08", "pickupTime": "4pm", "pickupPoint": "Jeddah"}},
     "day": "2026-12-08", "clock": null, "fromText": true, "zone": "SA", "zoneSource": "pickupPoint",
     "pickupAt": null, "dropoffAt": null, "dropoffText": null, "boardDay": "2026-12-08"},
    {"name": "text, UAE, just after midnight (C10)",
     "line": {"id": "c13", "kind": "transport", "status": "confirmed", "startAt": "2026-12-08T19:30:00.000Z",
              "fields": {"serviceDate": "2026-12-09", "pickupTime": "00:30", "airport": "DXB", "dropPoint": "Dubai Marina hotel"}},
     "day": "2026-12-09", "clock": "00:30", "fromText": true, "zone": "AE", "zoneSource": "airport",
     "pickupAt": "2026-12-08T20:30:00.000Z", "dropoffAt": null, "dropoffText": null, "boardDay": "2026-12-08"}
  ],
  "needsDriver": [
    {"name": "no driver, live", "booking": {"number": "B1", "stage": "confirmed", "ops": {}}, "line": {"id": "c1", "kind": "transport", "status": "confirmed", "fields": {}}, "expected": true},
    {"name": "driver named", "booking": {"number": "B1", "stage": "confirmed", "ops": {}}, "line": {"id": "c1", "kind": "transport", "status": "confirmed", "fields": {"driverName": "Naveed Akhtar"}}, "expected": false},
    {"name": "already on the way", "booking": {"number": "B1", "stage": "confirmed", "ops": {"c1": {"status": "onTheWay"}}}, "line": {"id": "c1", "kind": "transport", "status": "confirmed", "fields": {}}, "expected": false},
    {"name": "line cancelled", "booking": {"number": "B1", "stage": "confirmed", "ops": {}}, "line": {"id": "c1", "kind": "transport", "status": "cancelled", "fields": {}}, "expected": false},
    {"name": "booking on hold", "booking": {"number": "B1", "stage": "onHold", "ops": {}}, "line": {"id": "c1", "kind": "transport", "status": "confirmed", "fields": {}}, "expected": false},
    {"name": "unknown ops word ignored", "booking": {"number": "B1", "stage": "confirmed", "ops": {"c1": {"status": "bogus"}}}, "line": {"id": "c1", "kind": "transport", "status": "confirmed", "fields": {}}, "expected": true},
    {"name": "declined", "booking": {"number": "B1", "stage": "confirmed", "ops": {}}, "line": {"id": "c1", "kind": "transport", "status": "declined", "fields": {}}, "expected": false},
    {"name": "blank driver name", "booking": {"number": "B1", "stage": "confirmed", "ops": {}}, "line": {"id": "c1", "kind": "transport", "status": "confirmed", "fields": {"driverName": "   "}}, "expected": true},
    {"name": "travelling stage is live", "booking": {"number": "B1", "stage": "travelling", "ops": {}}, "line": {"id": "c1", "kind": "transport", "status": "requested", "fields": {}}, "expected": true},
    {"name": "not a transfer", "booking": {"number": "B1", "stage": "confirmed", "ops": {}}, "line": {"id": "c1", "kind": "hotel", "status": "confirmed", "fields": {}}, "expected": false},
    {"name": "driver phone only (C9)", "booking": {"number": "B1", "stage": "confirmed", "ops": {}}, "line": {"id": "c1", "kind": "transport", "status": "confirmed", "fields": {"driverContact": "+92 300 0000000"}}, "expected": false},
    {"name": "a contact that is no phone", "booking": {"number": "B1", "stage": "confirmed", "ops": {}}, "line": {"id": "c1", "kind": "transport", "status": "confirmed", "fields": {"driverContact": "N/A"}}, "expected": true},
    {"name": "six digits are no phone", "booking": {"number": "B1", "stage": "confirmed", "ops": {}}, "line": {"id": "c1", "kind": "transport", "status": "confirmed", "fields": {"driverContact": "300-000"}}, "expected": true},
    {"name": "no-show marked on another day is ignored (C14)", "booking": {"number": "B1", "stage": "confirmed", "ops": {"c1": {"status": "noShow", "day": "2026-12-07"}}}, "line": {"id": "c1", "kind": "transport", "status": "confirmed", "fields": {"serviceDate": "2026-12-08"}}, "expected": true},
    {"name": "no-show marked on this day", "booking": {"number": "B1", "stage": "confirmed", "ops": {"c1": {"status": "noShow", "day": "2026-12-08"}}}, "line": {"id": "c1", "kind": "transport", "status": "confirmed", "fields": {"serviceDate": "2026-12-08"}}, "expected": false}
  ],
  "stay": [
    {"name": "Lahore-picked dates", "line": {"id": "h1", "kind": "hotel", "status": "confirmed", "startAt": "2026-12-06T19:00:00.000Z", "endAt": "2026-12-11T19:00:00.000Z", "fields": {}}, "checkIn": "2026-12-07", "checkOut": "2026-12-12", "nights": 5},
    {"name": "Saudi-picked dates", "line": {"id": "h2", "kind": "hotel", "status": "confirmed", "startAt": "2026-12-07T21:00:00.000Z", "endAt": "2026-12-10T21:00:00.000Z", "fields": {}}, "checkIn": "2026-12-08", "checkOut": "2026-12-11", "nights": 3},
    {"name": "no check-out", "line": {"id": "h3", "kind": "hotel", "status": "confirmed", "startAt": "2026-12-08T09:00:00.000Z", "fields": {}}, "checkIn": "2026-12-08", "checkOut": null, "nights": null},
    {"name": "check-out before check-in is ignored", "line": {"id": "h4", "kind": "hotel", "status": "confirmed", "startAt": "2026-12-10T19:00:00.000Z", "endAt": "2026-12-09T19:00:00.000Z", "fields": {}}, "checkIn": "2026-12-11", "checkOut": null, "nights": null},
    {"name": "no dates", "line": {"id": "h5", "kind": "hotel", "status": "confirmed", "fields": {}}, "checkIn": null, "checkOut": null, "nights": null}
  ],
  "unmarked": [
    {"name": "due yesterday, nobody marked", "now": "2026-12-09T04:23:00.000Z", "booking": {"number": "B2", "stage": "confirmed", "ops": {}}, "line": {"id": "h1", "kind": "hotel", "status": "confirmed", "startAt": "2026-12-07T19:00:00.000Z", "endAt": "2026-12-10T19:00:00.000Z", "fields": {}}, "expected": true},
    {"name": "checked in", "now": "2026-12-09T04:23:00.000Z", "booking": {"number": "B2", "stage": "confirmed", "ops": {"h1": {"status": "checkedIn"}}}, "line": {"id": "h1", "kind": "hotel", "status": "confirmed", "startAt": "2026-12-07T19:00:00.000Z", "endAt": "2026-12-10T19:00:00.000Z", "fields": {}}, "expected": false},
    {"name": "due the day before yesterday", "now": "2026-12-09T04:23:00.000Z", "booking": {"number": "B2", "stage": "confirmed", "ops": {}}, "line": {"id": "h1", "kind": "hotel", "status": "confirmed", "startAt": "2026-12-06T19:00:00.000Z", "endAt": "2026-12-10T19:00:00.000Z", "fields": {}}, "expected": false},
    {"name": "line cancelled", "now": "2026-12-09T04:23:00.000Z", "booking": {"number": "B2", "stage": "confirmed", "ops": {}}, "line": {"id": "h1", "kind": "hotel", "status": "cancelled", "startAt": "2026-12-07T19:00:00.000Z", "endAt": "2026-12-10T19:00:00.000Z", "fields": {}}, "expected": false},
    {"name": "booking cancelled", "now": "2026-12-09T04:23:00.000Z", "booking": {"number": "B2", "stage": "cancelled", "ops": {}}, "line": {"id": "h1", "kind": "hotel", "status": "confirmed", "startAt": "2026-12-07T19:00:00.000Z", "endAt": "2026-12-10T19:00:00.000Z", "fields": {}}, "expected": false},
    {"name": "no-show marked", "now": "2026-12-09T04:23:00.000Z", "booking": {"number": "B2", "stage": "confirmed", "ops": {"h1": {"status": "noShow"}}}, "line": {"id": "h1", "kind": "hotel", "status": "confirmed", "startAt": "2026-12-07T19:00:00.000Z", "endAt": "2026-12-10T19:00:00.000Z", "fields": {}}, "expected": false},
    {"name": "reserved counts too", "now": "2026-12-09T04:23:00.000Z", "booking": {"number": "B2", "stage": "confirmed", "ops": {}}, "line": {"id": "h1", "kind": "hotel", "status": "requested", "startAt": "2026-12-07T19:00:00.000Z", "endAt": "2026-12-10T19:00:00.000Z", "fields": {}}, "expected": true},
    {"name": "late evening in Lahore", "now": "2026-12-08T18:59:00.000Z", "booking": {"number": "B2", "stage": "confirmed", "ops": {}}, "line": {"id": "h1", "kind": "hotel", "status": "confirmed", "startAt": "2026-12-06T19:00:00.000Z", "endAt": "2026-12-10T19:00:00.000Z", "fields": {}}, "expected": true},
    {"name": "checked in for an earlier check-in date (C14)", "now": "2026-12-09T04:23:00.000Z", "booking": {"number": "B2", "stage": "confirmed", "ops": {"h1": {"status": "checkedIn", "day": "2026-12-05"}}}, "line": {"id": "h1", "kind": "hotel", "status": "confirmed", "startAt": "2026-12-07T19:00:00.000Z", "endAt": "2026-12-10T19:00:00.000Z", "fields": {}}, "expected": true},
    {"name": "checked in on its check-in day", "now": "2026-12-09T04:23:00.000Z", "booking": {"number": "B2", "stage": "confirmed", "ops": {"h1": {"status": "checkedIn", "day": "2026-12-08"}}}, "line": {"id": "h1", "kind": "hotel", "status": "confirmed", "startAt": "2026-12-07T19:00:00.000Z", "endAt": "2026-12-10T19:00:00.000Z", "fields": {}}, "expected": false}
  ]
}
```
Both suites check `checkIn` and `checkOut`; the Dart suite also checks `nights`. Both check every trip
case's `boardDay` (the Saudi date of `pickupAt`, else `day`). A Dart case builds the booking with
`ConfirmedBooking.fromMap(number, {...booking, 'components': [line]})`.

### 6.3 Widget-test seams and the sample days

- `test/support/ops_sample_days.dart` (stream A) builds invented bookings relative to a fixed clock:
  - `kTransportNow = DateTime.utc(2026, 12, 8, 11, 20)` (14:20 Saudi, 16:20 Lahore), and
    `sampleTransportDay(kTransportNow)`: the twelve trips of the picture (proto.md §2.15) with the same
    steps and times (Requested 16:00 urgent and 20:25; Driver assigned 16:05 and 18:30; On the way 14:50
    and 15:15; Picked up 09:30 with drop-off 14:30; Dropped 10:30; Completed 02:40 and 06:30; Cancelled
    12:30 with a reason; No-show 10:15 with a reason), one note `Flight delayed`, drivers on five
    lanes; plus one trip with no time, one Lahore pick-up, one booking on hold and one declined line
    for the other tests (kept out of the picture-count tests), and for the C9, C10 and C14 tests a
    phone-only trip, a trip whose name a booking edit removed, a 00:30 PKT pick-up of tomorrow with
    no driver (urgent at 22:30 Saudi time) and a No-show marked before its date was moved.
  - Every booking number has the real format `MF-BKG-YYMMDD-NNNNNd` (`doc_numbers.dart:60-74`; widest
    digits, for example `MF-BKG-261208-123450`), never the pictures' `MF-BKG-SAMPLE-014`; lead
    passengers and hotels include long names (`Muhammad Abdullah Khan`, `Swissotel Al Maqam Makkah`);
    every chip and flag kind appears once in its longest form (`Drop-off was due 9 Dec, 02:15`,
    `Not marked: was due to leave on Wed 30 Dec`, `Driver name removed by a booking edit`) (S18).
  - Each booking carries a department: most are `sales` and `umrah`, at least two trips belong to a
    `transport` booking and one stay to a `hotels` booking, so the scoped and desk tests see a real
    split (S19).
  - `kHotelNow = DateTime.utc(2026, 12, 8, 9, 10)` (14:10 Lahore) and `sampleHotelDay(kHotelNow)`: one
    stay not marked from 7 Dec, eight arrivals today (one with no confirmation number, two already
    checked in by `Sana K.` and `Omar F.`), stays in house, departures today, a no-show and a cancelled one.
  - Staff: `opsEditor` (sales, `bookings.view` + `bookings.update`), `opsViewer` (sales, `bookings.view`),
    `opsOwner` (`Department.superAdmin`, email `kSuperAdminEmails.first`, never printed),
    `superDeptNotOwner` (`Department.superAdmin`, an `@example.test` address), `opsSystemAdmin`
    (System Admin: sees everything, no `Manage drivers`), `opsAccounts` (Accounts with `bookings.view`:
    sees everything, view only), `transportDesk` (transport, `bookings.view` only, as its department
    defaults), `hotelsDesk` (hotels, `bookings.view` + `bookings.update`).
  - All names, numbers and phones are invented; phones are zeros, as `tool/shots/portal_shot_test.dart` does.
- `test/support/fake_ops_writer.dart` (4.4).
- The pump helper (each widget test file has its own copy, as the existing tests do): a `ProviderScope`
  overriding `staffSelfProvider`, `staffListProvider`, `confirmedBookingsProvider` (the fake's stream),
  `opsRangeBookingsProvider` (`overrideWith((ref, key) => Stream.value(OpsRangeResult(<same list>, full: false)))`),
  `transportDriversProvider`, `opsClockProvider`, `opsWriterProvider`; then
  `MaterialApp(theme: consoleTheme(...), home: Scaffold(body: SizedBox(width: pane, child: <Section>())))`,
  `t.view.physicalSize = Size(pane, 3000)`, `devicePixelRatio = 1`, where `pane` is the pane that gives
  the W under test (W + 48 when that is at least 640, else W + 32; the drawer windows of the width list
  in 6.1). No overflow is ignored in these files. Dark runs call `setConsoleBrightness(true)` and reset
  it in `addTearDown`.
- The whole-console tests (`test/ops_nav_test.dart`) pump `AdminDashboard` like
  `test/operations_today_test.dart:58-90`, with the new providers overridden as above.

### 6.4 Source guards (`test/ops_source_guards_test.dart`)

1. The bodies of `ConfirmedBooking.toMap()` and `BookingComponent.toMap()` in `booking_crm.dart` contain no
   `'ops'`.
2. In `ops_plan.dart`, `copyWith(status:` appears exactly twice: once with `ComponentStatus.cancelled`,
   once with the value returned by `_restorableStatus(`, whose body accepts only
   `draft`, `requested`, `confirmed`, `waitlisted`. (`_restorableStatus` and `_withDriver` in item 4
   are private helpers; stream A gives them exactly these names so that the guard can find them.)
3. No file in `lib/features/admin/ops/` contains `'components'` (lines are changed only through
   `ConfirmedBooking.copyWith`), `'vouchers'`, `'costPkr'`, `'sellPkr'`, `'otherCosts'`, `'cancellation'`
   or `'invoiceNumber'`.
4. The only `fields` keys written by `ops_plan.dart` are `driverName` and `driverContact`, through one
   helper `_withDriver(`; the file contains no `'notes'` key inside a fields map.
5. No `autoPost(`, `FinTxn(`, `collection('finTxns')`, `partyIdFor(` in any new file, in
   `booking_line_merge.dart` or in `booking_repo.dart`.
6. No `pushNotification(`, `collection('notifications')`, `'notificationOutbox'` or
   `settings/notifications` in `lib/features/admin/ops/` (bell alerts come only from the server).
7. `ops_sources.dart` holds exactly one `confirmedBookings` query and it is one chain starting at
   `.collection('confirmedBookings')`, filtering and ordering only on `travelEndAt`.
8. No `serverTimestamp` in any new Dart file or in `booking_repo.dart`.
9. `kTransportSpec` holds the five keys of 1.7 once each, after `driverContact`, none `required`,
   `summary` or `choice`.
10. No string literal in `lib/features/admin/ops/` contains `@` (no addresses at all in board code);
    inside that folder `kSuperAdminEmails` appears only in `ops_sources.dart` (`isOwnerLogin`).
11. `functions/board-alerts.js` and `functions/ops-time.js` contain no `settings/notifications`, no
    `whatsapp`, no `channels` key (the catalogue decides the channels) and no id of an event that was
    already in `functions/notify-events.js`; the only `event` values they build are
    `transfer.noDriver` and `stay.unmarked`.
12. Frozen files: at integration, `git diff --name-only <branch point>` names none of 4.2's "MUST NOT
    change" files (`server/app.js` and `server/index.js` are never opened or hashed, only absent from
    that list); and in this test the sha256 of each file below equals the value recorded at the branch
    point. At `d0ad7486` (main when this was written; identical to `57749449` for every
    file here except `app_table.dart`, which was 2669c3cd…ced9 there): `firestore.rules` 71b7a92e…41c8, `firestore.indexes.json`
    88ff6290…edb69, `functions/booking-alerts.js` 05fda9f1…82e3, `functions/booking-voucher.js`
    4b1a6a3e…38d0, `functions/voucher-model.js` af6f3cbd…f7d1, `functions/voucher-pdf.js` 9dfb8931…5c58,
    `functions/booking-mirror.js` 6d5cfae1…e75d, `functions/notify-outbox.js` a2298beb…6a3e,
    `server/triggers.js` 08639932…c31a, `lib/features/admin/booking_providers.dart` f77e1a72…561a,
    `lib/features/admin/widgets/app_table.dart` ef941bd4…fa55 (full values in the test; recompute them at
    the branch point if `main` moved). `admin_ui.dart` is no longer frozen: stream S adds `StatCard.warn`
    and `textLines` (4.2); its other lines are compared with the branch point in review (7.5).
13. The web refusal rule (M1). In `ops_writer.dart` and `booking_repo.dart`, every `runTransaction` call is
    `runTransaction<TxOutcome>(`, its body is one `try { … } catch (e, st) { return TxFailed(e, st); }`, and
    the text between the call's opening and closing brackets contains no `throw`, `rethrow` or
    `Error.throwWithStackTrace` (they appear only after the call, in the `switch` on the outcome). The
    test finds each body by bracket matching from `runTransaction<TxOutcome>(`.
14. Fresh writes (C12). `booking_costing.dart` contains no `repo.save(` and no `_write(`; in
    `booking_repo.dart` the bodies of `cancel`, `setTask`, `setStage`, `markRefundPaid`, `addCost` and
    `removeCost` each call `saveFresh(` and contain no `.set(` of their own.

### 6.5 Server rigs

`tool/rules/boardalerts.test.mjs` (plain Node, a fake `db` like `tool/rules/bookingalerts.test.mjs:279-283`):
- Trip 1 h 59 min away, no driver → one alert for the booking's department and one `_transport` copy,
  with the exact key, title and body of 3.11; a booking whose department is `transport` → one; an empty
  department → only the `transport` copy.
- 2 h 01 min away → none; pick-up passed → none; a driver name set → none; a driver phone only (C9) →
  none; `N/A` as the contact → alert; a trip `ops` status marked on the trip's day → none; the same
  status marked on another day (the trip was moved, C14) → alert; dormant stages → none; cancelled or
  declined line → none.
- No time set (C13c): no alert at 05:59 at the pick-up place on its day; an alert at 06:00 with the
  title `Trip today with no driver and no time — <number>` and the body `Pick-up time not set · …`;
  none the next day; the same key all day.
- The body: `16:00 pick-up (Saudi time, guessed)` for a trip with no known place (S11), `(Pakistan
  time)` for an LHE trip; it starts `Driver removed by a booking edit` when the history named a driver
  and the line has none (S10).
- Same sweep twice → the same keys (one document each).
- Stays: check-in day yesterday (Pakistan) and unmarked → alert and `_hotels` copy; marked, today or the
  day before yesterday → none; checked in with a `day` that is not the current check-in day → alert.
- Paging (C13a): every page is the same chain, `collection('confirmedBookings')`, two `where` on
  `travelEndAt` (`>=`, `<=`), `orderBy('travelEndAt')`, `limit(400)`, and pages after the first add
  `startAfter(<the last document>)`. A fake holding 813 bookings is read in three pages and every booking
  is checked; a fake that fills 10 pages stops there with `full: true`, and the cron's log receives
  one ERROR line. A failing `queue` is counted as dropped and logged; a failing query returns `{ error }`.
- The catalogue: both ids present in `EVENTS` right after `booking.voucher`, `channels` exactly
  `["inApp"]`, `resolveChannels(id)` is `["inApp"]`.
- `server/crons.js` contains `"23 4-8 * * *"`, `runStayUnmarkedSweep`, `stayAlertsRunning`, and
  `runTransferNoDriverSweep` after `runBookingAlertSweep` inside the `"7-59/15 * * * *"` job; running
  the stay job five times in one morning raises each alert once (the later runs refresh it).

`tool/rules/boardwrites.test.mjs` (emulator; `@firebase/rules-unit-testing` as `tool/rules/rules.test.mjs`
does; the rules file from `RULES_FILE`, default `firestore.rules`; run twice: with the repository file and
with `git show 266e489:firestore.rules`):
- An editor (`bookings.update`, verified email) can run the transaction of 3.9.2 both ways (ops-only
  field-path update; line press set-merge) and create the timeline entry.
- A viewer (`bookings.view` only) is refused all three.
- Staff read `settings/transportDrivers`; an editor's write is refused; an owner login's write
  succeeds. The owner address is taken at run time from `kSuperAdminEmails`, checked against the
  rules' `isSuperAdmin()`, and never printed (log lines say `owner`).

### 6.6 The end-to-end run (away from the live database)

Everything lives under `<scratchpad>/master/boards/e2e/`; nothing is installed in the repository. Output
goes to `e2e/out/<ruleset>/` (screenshots and `result.json`).

1. **Tools.** `npm install --prefer-offline --no-audit --no-fund firebase-tools@15.38.1 firebase-admin@12.7.0`
   in `e2e/` (firebase-tools 15.38.1 is in the npm cache, backend.md §6; firebase-admin 12.7.0, the
   version `server/package.json:14` asks for, is in the same cache, checked 8 Dec). Playwright from
   `/opt/node22/lib/node_modules/playwright`, Chromium from `/opt/pw-browsers`, Flutter at
   `/root/flutter-sdk`, Java 21.
2. **Rules.** `e2e/rules/repo.rules` = the build checkout's `firestore.rules` (sha256 must equal the
   frozen value); `e2e/rules/live-estimate.rules` = `git show 266e489:firestore.rules` (sha256
   0660892b…1455).
3. **Build.** In the build checkout:
   `flutter build web --release --dart-define=FIRESTORE_EMULATOR=127.0.0.1:8080 --dart-define=AUTH_EMULATOR=127.0.0.1:9099`
   (`firebase_bootstrap.dart:110-137`). This build is never deployed.
4. **For each ruleset** (`repo`, then `live-estimate`):
   1. Firestore: `java -jar /root/.cache/firebase/emulators/cloud-firestore-emulator-v1.22.0.jar --host 127.0.0.1 --port 8080 --project_id mavensfly --single_project_mode true --rules e2e/rules/<ruleset>.rules`.
   2. Auth: `npx firebase emulators:start --only auth --project mavensfly --config e2e/firebase.json`,
      with `{"emulators": {"auth": {"host": "127.0.0.1", "port": 9099}, "ui": {"enabled": false}, "singleProjectMode": true}}`.
      Emulators need no sign-in. Never run `firebase login` or give the CLI live credentials; if it will
      not start the Auth emulator offline, stop and report instead of connecting it to the real project.
   3. Seed (`seed.mjs`, firebase-admin with `FIRESTORE_EMULATOR_HOST` and `FIREBASE_AUTH_EMULATOR_HOST`):
      - users created with `emailVerified: true` (the rules require it, backend.md §6):
        `ops.editor@example.test` (sales; `bookings.view`, `bookings.update`),
        `ops.viewer@example.test` (sales; `bookings.view`), `transport.desk@example.test` (transport;
        an explicit `{bookings.view: true}`, S7), `transport.defaults@example.test` (transport;
        `permsConfigured: true` and an EMPTY permission map, as real Transport accounts may be),
        `hotels.desk@example.test` (hotels; `bookings.view`, `bookings.update`), and one owner login whose
        address is taken at run time from `kSuperAdminEmails`, checked against the rules file's
        `isSuperAdmin()`, kept in memory, never logged or written to disk;
      - `staff/{email}` documents for the five staff logins (`enabled: true`, `permsConfigured: true`)
        and one for the owner login (department `superAdmin`, C7);
      - the sample transport and hotel days built relative to the real clock, including text-mode and
        older lines, a Lahore and a Dubai pick-up, one urgent Requested trip at now + 100 min, a
        phone-only trip at now + 90 min (`driverContact` and no name, C9), an on-hold booking, a
        cancelled booking and a declined line; the bookings carry the departments `sales`, `umrah`,
        `transport` (two trips) and `hotels` (one stay), so the desk and scoped checks see a real split
        (S19);
      - one trip booking, called `old` below, whose `updatedAt` is 40 days ago, and 305 filler bookings
        (no transport or hotel lines) with newer `updatedAt`, so that `old` is outside the 300-booking
        window and can only arrive through the range query;
      - `settings/transportDrivers` with three drivers, one inactive;
      - a snapshot of every seeded document, for the final diff.
   4. Serve `build/web` on `127.0.0.1:5180` with a small static server that falls back to
      `index.html` for `/admin`.
   5. Drive Chromium (`run.mjs`). Turn on Flutter's semantics tree (click the hidden
      `flt-semantics-placeholder` once the first frame is up) and act by accessible names with
      Playwright's `getByRole` and `getByLabel`. Do not reuse `tool/demo/admin-shot.mjs`: it signs in
      with an owner address (backend.md §6). Steps and checks (each check reads the emulator with
      firebase-admin):
      1. Sign in as the editor, choose Sales & Operations, open Transport dispatch from the menu.
      2. The band's figures match the seed; the urgent card is first and outlined; the `old` booking's
         trip is on the board.
      3. `Assign driver` on the urgent card, choose the first saved driver, `Assign driver` →
         `fields.driverName` and `driverContact` set; `updatedAt` moved; last history entry
         `assignDriver`; one new timeline document with `componentId` and
         `what == 'Trip <cid> › Driver assigned'`.
      4. `Mark on the way` → `ops.<cid>.status == 'onTheWay'`; `updatedAt` unchanged; `components`
         deep-equal to before; one new timeline document.
      5. Conflict: set another trip's `ops.<cid>.status` with firebase-admin, then press its stale
         `Mark on the way` → the snackbar starts `This trip changed while you were looking` (plain
         words, not `Failed: Error: Dart exception…`: this is the web path of M1, which no widget test
         reaches); no new timeline document; the document holds only the admin's write.
      5a. The phone-only trip shows its phone and `Add the driver's name`, sits under Driver assigned,
         and is not outlined; `Add the driver's name` → the dialog opens with the phone filled → a name
         and `Save driver` → `fields.driverName` set, `driverContact` unchanged, history `changeDriver`.
      6. Trip dialog: `Mark no-show` with a reason, then `Undo no-show` with a reason → status and reason
         written, then removed.
      7. `Cancel trip` with a reason → line `status == 'cancelled'`, `prevLineStatus` in history,
         `updatedAt` equal to the cancel entry's `at`, `travelEndAt` recomputed; `Undo cancel` → the
         previous status is back. Cancel again, then change the booking's notes with firebase-admin
         through a `set(merge)` that bumps `updatedAt` → the dialog no longer offers `Undo cancel` and
         says `The booking was changed after this cancel…` (data C2).
      8. `Add a note` → `ops.<cid>.notes` has it; `updatedAt` unchanged.
      9. List view: one row per trip, a row button works; Calendar view: `No driver` lane first, a bar
         opens the trip dialog; `Pick a date` → tomorrow → the first figure's label reads `TRIPS TOMORROW`.
      10. Hotel check-ins: the Arrivals list has `Not marked from an earlier day` with
          `Not marked: was due yesterday`; `Mark checked in` → `status == 'checkedIn'` and
          `checkedInAt`; In house shows it; `Mark left early` with a date and a reason → `leftEarly`,
          `leftOn`, `reason`; `Undo left early` → back to `checkedIn`, `leftOn` gone.
      11. Three-way merge: open the booking detail, `Edit transport` on a line; meanwhile firebase-admin
          changes that line's `fields.driverName`, the booking's `otherCosts`, another line's `status`;
          change Vehicle in the editor and Save → the vehicle is the editor's, the driver, the other costs
          and the other line are the admin's; timeline `Updated Transport`.
      11a. Date group (S2): `Edit transport` on a text-mode line, change only the pick-up hour; meanwhile
          firebase-admin moves the line to the next day (`startAt` and `serviceDate`); Save → `startAt`,
          `serviceDate` and `pickupTime` are all the editor's and agree; the timeline detail names the
          `dates` conflict.
      11b. Cancel versus editor (data C8): `Edit transport` on a line, cancel that line from the board in a
          second tab, then change its status in the editor and Save → the editor shows `This service was
          cancelled while you were editing…`; the line is still cancelled.
      11c. Cost dialog versus board (C12): open the costing panel's add-cost dialog and type a cost;
          meanwhile assign a driver on the board in a second tab; save the cost → the cost is added and
          the driver is still on the line; timeline `Booking updated`.
      12. `Add a service` while firebase-admin appends a line with the id the editor would choose → the
          new line gets the next free id and no line is lost.
      13. `Copy flight number` on a booking with a flight line fills the transport line's field.
      14. Sign in as the viewer: only the sales bookings' trips and the scoped line; no press button
          anywhere; the view-only line shows; dialogs offer only `Open booking` and `Close`. Sign in as the
          transport desk: EVERY booking's trips, including the `transport` and `sales` ones, no scoped
          line (C11), no press button, the view-only line (S7, S19).
      14a. Sign in as `transport.defaults` (empty permission map): under `repo` the board is view only, as
          for the desk; under `live-estimate` the board shows the access error (`Your account does not have
          access to this data…`). This difference is expected and is reported to the owner (R24); it is
          the only check whose expected result differs between the two rulesets.
      14b. Sign in as the hotels desk: the Hotel board shows the `sales` booking's stay and the `hotels`
          one; `Mark checked in` on the `sales` stay → `ops.<cid>.status == 'checkedIn'` (C11).
      15. Sign in as the owner: `Manage drivers` shows; add a driver → `settings/transportDrivers` holds
          it and `updatedBy` equals the owner address (compared in memory; the log says `owner`). The
          editor does not see the button, and an SDK write with the editor's token is refused.
      16. Screenshots of both boards at the windows 1440, 1366, 1024, 820 and 390, light and dark, every
          view (Board, List, Calendar; the four hotel tabs) and the main dialogs, for the owner's look
          before the push (7.6, S24).
      The cross-midnight notice (C10) depends on the hour of the run and is proved by the widget tests
      with a fixed clock (6.1), not here.
   6. Alerts (`alerts.mjs`): call `runTransferNoDriverSweep` and `runStayUnmarkedSweep` from the build
      checkout's `functions/` with the emulator `db` and `queueStaffNotification` → `notifications`
      and `notificationOutbox` documents with the keys of 3.11 (and the desk copies), `event` set,
      outbox `channels == ['inApp']`; none for trips with a driver name or a driver phone (the
      phone-only trip raises nothing); a second run adds no document.
   7. Final diff (`assert-db.mjs`): root collections ⊆ {`confirmedBookings`, `staff`, `settings`,
      `notifications`, `notificationOutbox`}; `settings/notifications` does not exist; every line
      `status` is one of the six; no line holds an `ops` key; each line's `fields` keys ⊆ seeded keys ∪
      {`driverName`, `driverContact`}; `costPkr`, `sellPkr`, `cancellation`, `vouchers`,
      `invoiceNumber` equal the seed (and `otherCosts` equals the admin's step-11 value).
   8. Stop both emulators.
5. **Pass** means every check passes under both rulesets, with step 14a's two different expected results
   (nothing else may be weakened to make a ruleset pass).

### 6.7 Release checks

| Check | Expected |
|---|---|
| `flutter analyze` | the same 39 issues as the baseline, line for line (the GitHub job must keep stopping at this step, so "Deploy Firestore rules" stays skipped, backend.md §1) |
| `flutter test --exclude-tags golden` | baseline failures unchanged, nothing new failing, every new test passing |
| plain-Node rigs (`node --test tool/rules/<rig>.test.mjs` for each rig that needs no emulator; `NODE_PATH=$PWD/server/node_modules` for the PDF rigs, `tool/rules/README.md`) | the baseline's results, plus `opstime` and `boardalerts` green |
| emulator rigs (`bookingdocs`, `costingprivacy`, `quotationnative5`, `quotationnumber`, `rules`, `server`, `voucherroute`; under `npx firebase-tools@15.38.1 emulators:exec --only firestore --project mavensfly-rules-test`, as the README runs them) | the baseline's results |
| `boardwrites` (the same way, once without `RULES_FILE` and once with `RULES_FILE` = the `266e489` file) | green both times |
| `tool/rules/bookingvoucher.test.mjs` | its 37 existing checks pass, plus the new cases |
| `check_toolbars`, `check_glyphs`, `check_contrast`, `check_motion`, `check_dialog_actions`, `check_deadfields` | pass |
| every other `tool/build/check_*` the baseline ran | the baseline's result |
| `check_indexes` | `0 needing a composite index` (at `d0ad7486` it scans 94 queries; the three new queries each filter and order on `travelEndAt` alone) |
| `check_density` | exactly the baseline's 68 findings (same list) |
| `flutter build web --release` (no emulator defines) and `check_bundle_size` | builds; `main.dart.js` within budget (the boards are in the deferred library) |
| frozen-file hashes | unchanged |
| E2E (6.6) | pass under both rulesets |

---

## 7. Build streams

Six build streams (A, S, C, B, D, E), then integration (I), review and repair (R), the end-to-end run
(T) and one release (L14). Each stream is one builder with its own branch and its own files; no two
streams edit the same file.

### 7.1 Where and how to build

- Make a fresh clone; never a worktree of `/home/user/mf-portal` (that would write into its `.git`):
  `git clone /home/user/mf-portal /home/user/mf-boards`, then point `origin` at the remote that
  `/home/user/mf-portal` uses and fetch. The branch point is the newest GitHub `main` when stream A
  starts (`d0ad7486` or later; release 9 may still add commits). Create the integration branch
  `boards/ops` there; every stream branches from it (`boards/a-data`, `boards/s-ui`, `boards/c-server`,
  `boards/b-transport`, `boards/d-hotel`, `boards/e-shell`).
- Tools: `export PATH=/root/flutter-sdk/bin:$PATH FLUTTER_ROOT=/root/flutter-sdk`; in `tool/rules` and
  `server` of the clone run `npm ci --prefer-offline --no-audit --no-fund` (the tarballs are in the npm
  cache, backend.md §6; if one is missing, stop and report). Java 21 and the emulator jar are present.
- Before any change, on `boards/ops`, record the baseline of section 6 (analyzer issue list, test
  failures, density findings, rig results, frozen hashes) in `<scratchpad>/master/boards/baseline/`.
  Every stream compares against that one baseline.
- Before editing a file this document cites, open the cited lines in the clone. If a line moved, the
  code wins and the builder follows it. If the code behaves differently from what this document says,
  the builder stops and reports to the lead instead of improvising.
- Never: push to or merge into `main` (only the release step does, 7.8); run `firebase deploy`,
  `firebase login` or anything against the live project; edit a file in 4.2's MUST NOT list; open
  `server/app.js` or `server/index.js`; print an owner address; add an `// ignore:` comment or fix one
  of the 39 existing analyzer issues.
- Commit messages end with the attribution lines the builder's own session is given.

### 7.2 The streams

| Stream | Starts | Owns (new files, 4.1) | Changes (4.2) | Adds the tests | Done when |
|---|---|---|---|---|---|
| A: data and logic | first | `booking_line_merge.dart`; `ops/ops_time`, `ops_model`, `trip_logic`, `stay_logic`, `ops_plan`, `ops_writer`, `ops_press`, `ops_sources`; the stubs `transport_dispatch.dart` and `hotel_checkins.dart`; `tool/rules/opstime.fixtures.json`; `test/support/*` | `booking_crm.dart`, `booking_spec.dart`, `booking_repo.dart` | `ops_time`, `ops_model`, `ops_trip_logic`, `ops_stay_logic`, `ops_plan`, `booking_line_merge`, `booking_repo_ops`, `ops_sources`, `ops_source_guards` | its tests pass; every existing test still has its baseline result (`booking_crm_test`, `booking_transfer_clock_test`, `booking_lens_test`, `booking_lifecycle_test`, `booking_reports_test` included); analyzer list and density list equal the baseline |
| S: shared board widgets | with A | `ops/ops_ui.dart` | `console_hero.dart` (`HeroStat.warn`, `captionLines`), `console_components.dart` (`SegmentedOption.icon`, `SegmentedFilter.compact`), `admin_ui.dart` (`StatCard.warn`, `textLines`) | `ops_ui` | its test passes; the dashboards' existing tests (`console_dashboards_test` included) and every other test that pumps a `StatCard` or a `SegmentedFilter` keep their baseline results; guards of 6.7 pass |
| C: server, catalogues, rigs | with A | `functions/ops-time.js`, `functions/board-alerts.js`, `tool/rules/opstime.test.mjs`, `boardalerts.test.mjs`, `boardwrites.test.mjs` | `functions/notify-events.js`, `lib/data/models/notify_events.dart`, `server/crons.js`; new cases in `bookingvoucher.test.mjs` and `bookingmirror.test.mjs` | `ops_notify_events` (Dart), the three rigs | rigs green (both rule files for `boardwrites`); `notifyevents.test.mjs` parity green; `check_indexes` shows both server chains need no composite index |
| B: Transport dispatch | after A and S merge | `transport_dispatch.dart` (body), `transport_board`, `transport_card`, `transport_list`, `transport_timeline`, `transport_dialogs`, `drivers_dialog` | none | `transport_dispatch_widget`, `transport_dialogs_widget` | tests pass at every W of the width list (6.1) in light and dark, with nothing cut; guards pass |
| D: Hotel check-ins | after A and S merge | `hotel_checkins.dart` (body), `hotel_stays_table`, `hotel_stay_card`, `hotel_dialogs` | none | `hotel_checkins_widget`, `hotel_dialogs_widget` | as B |
| E: shell and editor | after A merges | none | `admin_dashboard.dart`, `admin_nav_config.dart`, `admin_sidebar.dart`, `admin_dashboard_home.dart`, `booking_detail.dart`, `booking_costing.dart` (C12), `booking_quick_add.dart` (S8) | `ops_nav`, `booking_editor_flight_copy`, `booking_quick_add_duplicate` | its tests pass; `operations_today_test`, `admin_menu_drawer_test`, `booking_quick_add_widget_test`, `booking_costs_test` and the R14 pins of `booking_transfer_clock_test` and `booking_days_local_test` keep their baseline results |

Stream A's stubs are `const` public widgets whose `build` returns `const SizedBox.shrink()`. They exist
only so E can compile its menu entries. B and D replace the bodies before the release, so a stub never
reaches `main`.

### 7.3 What each stream may rely on

- A → B, D: the public API of 4.3.1-4.3.7 and the fake of 4.4, exactly as written. Once A has merged,
  a signature changes only with the lead's approval and an update of this document. B and D never copy
  or patch A's code; a missing function is asked for.
- S → B, D: 4.3.8 only. `ops_ui.dart` imports no board logic, so S cannot wait on A.
- A ↔ C: the fixture of 6.2 and the data shapes of 1.2-1.6. A owns the fixture file. C works against a
  byte-identical copy of the 6.2 text until A merges; at integration `cmp` must find no difference.
  `tripNeedsDriverAlert` / `tripNeedsDriver` and `stayUnmarkedYesterday` (Dart / JS) must agree on
  every fixture case.
- A → E: `TransportDispatchSection()`, `HotelCheckinsSection()` and `BookingRepo.addCost` /
  `removeCost` (3.9.5), nothing else.
- Every visible string comes verbatim from section 5 (B and D) or 5.11 (E); a string that is missing
  there is asked for, not invented.

### 7.4 Merge order and integration (I)

1. Into `boards/ops`: A, then S, then C. Each is rebased onto `boards/ops` first and passes the rows of
   6.7 that apply to its files.
2. Then B, D and E in any order (their files do not overlap).
3. Integration on `boards/ops` only: run all of 6.7; fix only what the merge broke; compare the two
   fixture copies; re-hash the frozen files; record the analyzer and density lists.

### 7.5 Review and repair (R)

- Two independent reviewers per stream, each given this document and the stream's diff. One checks
  behaviour against sections 1-3 and 5 (strings letter for letter). The other hunts defects: a write
  outside `ops` or the two driver keys, a press without a transaction, a time read in the wrong zone,
  a button that cannot succeed, an overflow, a dark-mode colour, an address in a log.
- Every finding is reproduced before it is repaired. Repairs are reviewed again by a second reviewer:
  earlier releases found defects inside the fixes themselves.
- Then all of 6.7 again.

### 7.6 End-to-end (T)

Section 6.6 under both rule files, on the integration build, away from the live database. The
screenshots go to the owner (`PROPOSAL.md:242`: "You see them once more before anything goes live"),
with the list of deliberate differences from the pictures (section 5's opening paragraph) beside them,
including the 1366 laptop and the views the pictures never drew (List, Calendar, In house, Departures,
All, the dialogs and the empty states) (S24). Default, unless the lead decides otherwise (9.3): they are
sent before the push, and the push, already asked for by the owner's "finish everything and make it
live", does not wait for a reply; an objection received before the push stops it.

### 7.7 Before go-live

- Someone with access to the Firebase console reads the LIVE rules for `confirmedBookings` update,
  `confirmedBookings/{n}/timeline` create, `settings/{id}` write and `hasPerm` (backend.md §7 item 1),
  and compares them with the two files the emulator runs proved. A difference that refuses a board write
  stops the release (R8).
- Prepare the undo commit locally before pushing, as in the earlier releases: a revert of the release
  merge that KEEPS the two catalogue entries (`functions/notify-events.js`, `notify_events.dart`), so an
  outbox document of `transfer.noDriver` or `stay.unmarked` still waiting out quiet hours is resolved
  as in-app only by the reverted API instead of falling back to `general`, whose channels the owner may
  have widened (`notify-events.js:241-243`, `notify-outbox.js:58-63, 128-150`; data C6, R25).
- Tell the owner, in the release note, what the first day looks like: every trip with neither a
  driver name nor a driver phone shows as Requested and is alerted within 2 hours of its pick-up
  (from 06:00 when it has no time), which is the alert's purpose; trips with a driver phone show the
  phone and `Add the driver's name` and are not alerted (C9, M2).

### 7.8 The release (L14)

- One push to `main` with everything; Coolify rebuilds the API and the console from it. Never a force
  push. The GitHub job keeps stopping at `flutter analyze` (39 issues), so its hosting and rules steps
  stay skipped (R9).
- Live checks are read only: open both boards as an editor and as a view-only login, compare the
  figures with the Booking CRM, open and close dialogs, confirm the two events in the notification
  catalogue, read the API log for `transfer alerts` lines. No test press on live data and no test
  booking (that would mint a real number). The first real press is made by staff on real work and is
  checked afterwards: one timeline entry, `updatedAt` unchanged for an ops-only press.
- Count, read only, on the live Transport board (Today, Tomorrow and the next five days with
  `Pick a date`), how many trips are Requested, how many are Driver assigned with a phone only, and
  how many have a named driver; send the numbers to the owner the same day (M2).
- Tell staff to reload every open console tab (R1). If the release-10 repair (the console reloads itself
  after an update) is confirmed live before this release, old tabs also reload by themselves; the
  message to staff goes out either way.
- Undo: push the prepared revert (7.7: the two catalogue entries stay). Data written by the boards stays
  and is harmless to the old build (`ops` is never read or written by it; the five fields are ordinary
  `fields` keys; `settings/transportDrivers` and the bell items are ordinary documents).

---

## 8. Risks and what each decision costs

Each risk says what can happen, why, and what was decided. "Owner" marks a decision the owner may want
to take; those are repeated in the open questions of the hand-off.

**R1. Old console tabs.** A tab opened before the release keeps the old build until it is reloaded
(`web/index.html:294-309` reloads only when a new service worker takes control). Saving a transport line
there drops that line's five new fields, the driver name included, and writes the whole line array back
from its snapshot, which can undo a board Cancel or a board driver change (data.md §8,
`booking_detail.dart:1030-1044, 1431-1448`). `ops` is safe (top level, never in `toMap()`). What the
board then shows (S10): the driver phone survives (`driverContact` is an old field), so a trip the board
assigned stays Driver assigned with the amber `Driver name removed by a booking edit` and raises no alert
(every board driver has a phone, C9, S9); a trip left with neither name nor phone falls back to Requested,
with `<name> was removed by a booking edit` on the card and `Driver removed by a booking edit` at the head
of the alert. The history keeps what happened. Decided: tell staff to reload (7.8); no server flag to hold
the alert back, because with C9 a stripped name alone never raises it. The release-10 repair, if live
first, makes tabs reload by themselves.

**R2. The service editor needs a connection (L3).** Its save is now a transaction: offline it shows its
existing error (`Not saved — nothing was written. <error>`) and keeps the dialog open instead of queuing
the write. Each save also costs one read. Accepted: a queued write from a stale screen is exactly what
silently reverted other people's work.

**R3. Two presses at once.** Firestore retries a losing transaction up to five times; each retry plans
again from the fresh document, so the second press either lands on top of the first or is refused with
the conflict message (2.6). Each press costs one read and two writes (booking and timeline).

**R4. Whole-document writes (C12).** The earlier claim that the other writers "write from the live
stream" was wrong: cancel, task waiver, stage, refund paid and the costing panel all write the booking
as it was when their dialog or menu opened, for as long as it stays open (S1). With C12 they apply their
own change to the fresh booking in a transaction (3.9.5), as the editor does (3.8). `save()` stays as it
is with no caller left in the console; `create()` writes a new booking. What remains: the old build in
an unreloaded tab (R1). If the lead narrows C12 back to L3, those dialogs can revert a line press made
while they are open (a driver, a Cancel, an undo), however long they are open, and a reverted driver
re-arms the no-driver alert; `ops` cannot be reverted either way.

**R5. Reads and caps.** Opening a board reads up to 600 bookings once (the range listener, shared by
both boards for today and later days and kept 10 minutes), then only changes; the 300-booking window is
the CRM's own. When the 600 cap is reached, the bookings cut are the ones that END LATEST, which can
include long packages travelling on the chosen day; the board says so and names the date (3.10, 5.8,
S5). A realtime listener is not paged; if the notice is ever seen on live, raising the cap is the lead's
call (9.3). The server reads every booking ending in the next 60 days every 15 minutes in pages of 400
(about 9,600 reads a day for 100 bookings), and the stay job reads its range five times each morning.
A run that stops at the 10-page cap (4,000 bookings) is logged as an error (C13). On the Blaze plan this
is cents a day, and both sweeps are metered (`cron:transfer-no-driver`, `cron:stay-unmarked`). If it is
too much: R13.

**R6. What the boards cannot see.** Stated on screen where it applies (5.8):
- hotels inside Umrah, Hajj or tour packages, which have no dates of their own (data.md §7), and stays
  confirmed only through the Hotel desk's `hotelRequests`, which are not booking lines (data.md §10);
- trips and stays of bookings whose travel ended more than 15 days before the earliest day shown;
  unmarked stays older than that leave the Arrivals list silently (L7);
- more than 600 bookings in the range (notice shown, naming the date after which bookings may be
  missing); lines with no date (counted, on no day);
- the server alert misses trips in bookings that end more than 60 days ahead (C1); the board still
  shows them.

**R7. Who sees and moves trips (Owner, lead decision C11).** Built by default: the Transport desk sees
every booking's trips on the Transport board and the Hotels desk every booking's stays on the Hotel
board; every other login sees exactly what the Booking CRM shows (L12), with a line saying so and that
the figures count only those (S15). The widening sits in `ops_sources.dart` (`opsVisibleBookings`);
`visibleBookings` in the frozen `booking_providers.dart` is not touched. The rules already let any
`bookings.view` holder read every booking (`firestore.rules:1065`), so nothing new is exposed to the
database; the desks also already open any booking from the bell, which calls `showBookingDetail`
(`admin_dashboard.dart:1018-1026`) — the earlier wording here that they "cannot open the booking" was
wrong (S16). The Transport department's default permissions lack `bookings.update`
(`permissions.dart:400-406`), so its staff are view only until an admin grants it (backend.md §7 item 5);
the owner is told. If the lead keeps L12 strictly instead, `opsVisibleBookings` returns `visibleBookings`
for everyone and the alerts send no desk copy (C11).

**R8. The live rules are unknown.** Every write is proved against the repository rules and the
2 October file (`266e489`). If the live rules are stricter, a button could be refused on live. Each
refusal shows plain words (2.6) and a transaction never half-writes. Decided: read the live rules
before go-live (7.7).

**R9. The pipeline must not turn green.** The GitHub job stops at the analyzer's 39 issues; a green run
would publish the repository rules over the live ones (backend.md §7 item 2). This release adds no
issue and fixes none. Whoever later clears the 39 issues needs the owner's decision on the rules first.

**R10. Zone guesses.** The clock's zone comes from the Airport field first, then from place words and
codes, with a Pakistani or UAE place beating a Saudi word in the same text (3.1.2, S6); the Pakistan
table now holds 60 place words and 21 airport codes (S11). An unknown place still reads as Saudi, so
a Pakistan or UAE trip typed without any known place counts down, and is alerted, 1 or 2 hours late.
The card's clock label (`Pick-up · Pakistan time`) shows which zone was used, and the trip dialog and the
alert say when the zone was guessed, for every guessed trip; filling the Airport field fixes it. Making
that note depend on the booking's department or the customer's phone pointing to Pakistan was considered
and rejected: the departments are teams of the one Lahore office and nearly every customer is a
Pakistani traveller with a Pakistani number, including on the Saudi transfers that are most of the
trips, so the condition would be true almost always and says nothing about where a trip starts. A new
word goes into both tables and the fixture together.

**R11. The cost of C2.** An older line saved from a device set to Saudi time already prints a wrong hour
on its voucher (data.md §2). The board shows and counts down to that same hour, and the trip dialog says
so (5.4.1). Re-saving the date in the editor fixes the voucher and the board together.

**R12. Alerts.**
- Owners and System Admins see two copies of an alert when the booking's department is not the desk
  (3.11). Accepted cost of L9's audience.
- The stay job runs five times each morning (04:23-08:23 UTC); a day's alerts are lost only if all five
  runs fail, and the board's amber flag stays regardless (4.5.4, C13).
- First day (M2): every live trip with neither a driver name nor a driver phone is Requested and is
  alerted within 2 hours of its pick-up, or from 06:00 when it has no time. Trips whose driver is known
  by phone are Driver assigned and silent (C9). The owner is told before the push and gets the counts
  after it (7.7, 7.8).
- Pre-existing and unchanged (C5): cleared roll-up dates are never removed (data.md §11, P1), so a booking
  whose only dated line was cancelled keeps its old `travelStartAt`/`travelEndAt`. The range queries
  still load it (a few extra reads) and the existing `booking.approaching` alert can still count it.

**R13. A cheaper alert sweep, if R5's meter says so.** First step: narrow the upper bound from 60 to
30 days (trips in longer bookings lose the alert). Second step: replace the 15-minute query by one
server listener on the same range, re-opened each day at 00:05 UTC with new bounds, keeping the
bookings in memory and evaluating the rule every 15 minutes without reading; reads fall to about one
per booking per day plus one per change. Cost: more code in the API server and a reconnect path. Adopt
only if the meter shows a problem.

**R14. Visible side effects of the five fields (Owner).** The Transport report gains five columns at its
end, and the register's "Details" cell shows the new keys once a line is next saved (1.7). No existing
column moves.

**R15. Two things called "Hotel check-ins" (Owner).** The Booking reports already have a report with
that title (`booking_reports.dart:169`). The menu entry and the report can be confused. This release
keeps both names (the approved one for the board); renaming the report is a small later change.

**R16. The New tag reads the device clock.** `kOpsNewTagUntil` (5.11.2) is compared with the device's
time; a wrong clock shows or hides the tag wrongly. Harmless. While the tag shows, 'Transport dispatch' is cut with an
ellipsis in the 248 px menu at a browser text scale of 1.05 or more (L19); nothing is cut at 1.0.

**R17. Chips in capitals (Owner).** The console's `StatusChip` writes steps in capitals with a dot (L10),
unlike the pictures' sentence case. The owner sees it in the screenshots; changing it means a second
chip style in the console.

**R18. No movement buttons on a future day (Owner).** On a later day the card shows no movement button
unless the pick-up is less than 6 hours away (2.7), so nobody marks tomorrow's trip "on the way" by
mistake. The owner may prefer otherwise.

**R19. The code moves under the build.** `main` moved during this design (`d0ad7486`, release 9) and may
move again. The builders branch from the newest `main`, re-check every citation in their own files, and
re-hash the frozen files (7.1). The List view is checked at a phone width with the new `AppTable`.

**R20. Two "today" counts one click apart (Owner, S17).** The dashboard tile `CHECK-INS TODAY` counts
bookings (device calendar, live stages, cancelled lines included); the board's `ARRIVING TODAY` counts
stays (Pakistan calendar, cancelled excluded, on-hold included). A booking with two hotel lines is 1 on
the tile and 2 on the board. The tile is pinned and is the CRM lens's own; the button carries a tooltip
that says which counts what (5.11.3). Relabelling the tile is a later, owner-approved change.

**R21. Copies no longer carry the driver (Owner, S8, L6).** `Duplicate`, `Save & Duplicate` and `Save & New`
used to carry the driver name and phone into the next booking; they now leave both empty (1.7, L6), so a
copied transfer starts as Requested and is alerted like any trip without a driver. Flight details are
still copied. `Save & Duplicate` still copies the supplier reference as it does today; on a hotel line that is
the Hotel confirmation number, so the copy's stay shows that number as its own (no 'No confirmation number'
flag) and its voucher prints it: staff must change it on the copy. This changes an existing behaviour and is
told to the owner.

**R22. Departures and never-checked-in stays (Owner, S13).** The approved text says the Departures list's
button is `Mark checked out`. A stay nobody checked in cannot be checked out first, so on Departures it
shows no button, carries its not-marked flag and is closed from its dialog (`Mark checked in`, then
`Mark checked out`) (3.6.5, 5.7.1). Listed among the differences shown to the owner.

**R23. The owner's look before go-live (Owner, S24).** `PROPOSAL.md:239-243` promised the owner a look
before anything goes live, and large parts were never drawn. The screenshots of 6.6 step 16 and the list
of differences go to the owner before the push (7.6). Whether the push waits for an explicit reply is the
lead's call (9.3); the default is that the owner's "finish everything and make it live" stands unless an
objection arrives first.

**R24. Accounts with an empty permission map (Owner, S7).** Under the 2 October rules (`266e489`, the
best estimate of live) an account with `permsConfigured: true` and an empty map holds no permission, so
it gets the access error on both boards (and in the Booking CRM) where the console expects department
defaults; the unpublished repository rules give it the defaults. The E2E proves both results (6.6 step
14a) and the owner is told; the cure is to give such accounts an explicit permission set, or to publish
the M17 rules, both outside this release.

**R25. Undo and queued alerts (data C6).** After a revert, an outbox document of the two new events still
held by quiet hours would be resolved by the old API as `general`, whose channels the owner may have
widened to WhatsApp or push. The prepared revert therefore keeps the two catalogue entries (7.7).

**R26. A board cancel near travel can trigger an existing push (Owner, data C5).** `Cancel trip` and
`Cancel stay` bump `updatedAt`, so the server's booking listener re-runs `bookingDueAlerts`, whose
`booking.approaching` rule counts a cancelled line as unconfirmed (`booking-alerts.js:259-285`). Within
2 days of travel a board cancel can therefore raise "not ready — 1 service(s) unconfirmed", in-app and
by push. The rule is pre-existing and `booking-alerts.js` is frozen in this release (C5); the same
already happens when a line is cancelled on the booking form. Excluding cancelled lines from that rule
is a later, owner-approved change.

---

## 9. Review log

Two independent reviewers checked this design against the code: a data reviewer (24 points: M1-M3,
S1-S11, C1-C10) and a UX reviewer (24 points: S01-S24). Every point was checked against the code at
`57749449` (and the pinned package sources for M1) before it was accepted or rejected. None was rejected
outright; six were accepted in part, with the part not taken explained.

How the ids are written in the body of this document: a bare `C<n>` is a correction of section 0.2; a
data reviewer's C-point is written `data C<n>`. `S1`-`S11` are the data reviewer's points and `S01`-`S24`
the UX reviewer's; the two ids both reviewers used are written `S10`, `S11` (data) and `UX S10`,
`UX S11` (UX).

### 9.1 Data reviewer

| Id | Verdict | Why, and where it is fixed |
|---|---|---|
| M1 | accepted | Confirmed in the pinned sources (`firebase_core_web` 3.9.1 boxes the Dart error in a JS `Error`, `guardWebExceptions` maps only Firebase messages, `cloud_firestore` 6.7.1 returns the handler's value): transaction bodies now return a `TxOutcome` and every refusal is raised after the transaction (0.1, 2.6, 3.9.2-3.9.5); source guard 6.4 item 13; E2E step 5 kept as the web proof. |
| M2 | accepted | `driverName` is on no line today while `driverContact` prints as "Driver mobile": a driver phone of 7+ digits now counts as a driver in Dart and JS, shown with an amber `Add the driver's name`, never alerted, never replaced by nothing (0.2 C9, 2.1, 2.2, 3.11, 5.4.2, fixture); the owner is told the first-day picture and gets the counts (7.7, 7.8). |
| M3 | accepted | A 00:00-01:59 PKT pick-up lies in the previous Saudi day: the transport board places a trip on the Saudi date of its pick-up moment (`boardDay`), keeps the local clock and date on the card, adds the after-midnight notice, and the fixture and the first-card property test cover Saudi midnight (0.2 C10, 3.1.7, 3.3.2). |
| S1 | accepted (lead to confirm) | Confirmed at `booking_detail.dart:214, 303, 489, 672` and `booking_costing.dart:205-238`: cancel, task waiver, stage, refund paid and the costing panel now apply their change to the fresh booking in a transaction (`saveFresh`, 3.9.5); R4 corrected. This extends L3 (0.2 C12). |
| S2 | accepted | The date group (`startAt`, `endAt` and the kind's clock keys) is merged as one unit with one `dates` conflict (3.8); merge test and E2E step 11a. |
| S3 | accepted | Every state-changing press stamps `ops.<cid>.day`; a stored step from another day is ignored in Dart and JS and the stamp says `Rescheduled since marked …` (0.2 C14, 1.2, 1.3, 2.1, 2.3, 3.11, fixture). |
| S4 | accepted (lead decision) | L9 and L12 do contradict. Built by default: each desk sees its own board in full through `opsVisibleBookings` (`booking_providers.dart` untouched), desk copies kept; strict L12 is a two-line fallback; the owner is told the Transport defaults lack `bookings.update` (0.2 C11, 3.10, 3.11, R7). |
| S5 | accepted in part | The server sweeps now page with `startAfter` (400 a page, at most 10) and log a cap at ERROR level (3.11, 4.5.4). The board keeps L7's single 600-document realtime listener, because a live query cannot be paged stably; its wording is corrected and the notice names the date after which bookings may be missing (3.10, 5.8, R5). |
| S6 | accepted | The Airport field is read first, and a Pakistani or UAE place beats a Saudi word in the same text; the reviewer's cases are in the fixture (3.1.2, 6.2). |
| S7 | accepted | The desk is seeded with an explicit `{bookings.view: true}`; a separate empty-map account expects the access error under `266e489` and view only under the repository rules, and the owner is told (6.6 seed and step 14a, R24). |
| S8 | accepted in part | Copies now drop `driverName` and `driverContact` (1.7, R21, a widget test). Flight details are kept on purpose (a group usually shares the flight), and the claim that the copy prints the other trip's flight number is wrong: no transport voucher row reads it (docs.md §1.4, `voucher-model.js:378-393`). |
| S9 | accepted | Every option carries a phone: recent drivers come only from lines with a name and a phone and a typed phone is required, so a stored phone is never replaced by nothing (2.2 T1-T2, 4.3.2, 4.3.3, 5.4.2). |
| S10 | accepted in part | The card says `Driver name removed by a booking edit` and the alert body starts with the same words (1.9, 3.3.4, 3.11). No settings flag holds the sweep back: with C9 a stripped name leaves the phone, so a board-assigned trip is never alerted by an old tab's save (R1). |
| S11 | accepted in part | The tables are widened (60 Pakistani place words and 21 airport codes, and the main Dubai, Makkah and Madinah districts) and the trip dialog and the alert say "guessed" for every guessed zone (3.1.2, 5.4.1, 3.11). The department or customer-phone condition is rejected: it is true for nearly every booking, so it says nothing about where a trip starts (R10). |
| C1 | accepted | The history stamp shows only when its `to` is the current step, otherwise the "on the booking" phrase, on both boards (3.3.4, 4.3.4). |
| C2 | accepted | A line press writes `updatedAt` equal to its history entry's `at`, and Undo cancel is offered only while the booking's `updatedAt` still equals the cancel entry's `at` (2.2 T15, 2.4 H10, 2.6, E2E step 7). |
| C3 | accepted | `fromMap` reads `ops` only when it is a map, with a test for `'x'`, `3` and `[1]` (1.8). |
| C4 | accepted | One key for both boards from the Pakistan date, and the provider keeps the previous range result while a new key loads (0.2 C4, 3.10). |
| C5 | accepted (owner note) | Confirmed at `booking-alerts.js:259-285`; the file is frozen in this release and a form cancel already triggers the same push, so the owner is told and the rule change is left for later (R26). |
| C6 | accepted | The prepared revert keeps the two catalogue entries, so queued outbox documents stay in-app only (7.7, R25). |
| C7 | accepted | The stay job runs at minute 23 of 04-08 UTC; the keys make the repeats harmless (0.2 C13, 4.5.4, 6.5). |
| C8 | accepted | When the fresh line is cancelled and the editor changed the status, the save is refused in plain words and nothing is written (3.8, 3.9.3, E2E step 11b). |
| C9 | accepted | The first of the two fixes: the amber flag and the dark button start at 03:00 PKT, the flag is grey before, list membership is unchanged (3.6.3, 4.3.4). A per-city Saudi date was not taken: a second day rule on one board, for a gap the 3-hour delay already covers. |
| C10 | accepted | A trip with no time and no driver is alerted from 06:00 at its pick-up place on its day, same key scheme (0.2 C13, 3.11, 6.5). |

### 9.2 UX reviewer

| Id | Verdict | Why, and where it is fixed |
|---|---|---|
| S01 | accepted | Same finding as M2, fixed as there: the phone shows on the card with an amber `Add the driver's name`, the trip is out of the alert and the urgent outline in Dart and JS (shared fixture), the Assign dialog opens with the phone filled, and only Remove driver removes a phone (C9). |
| S02 | accepted | Measured: fixed Stay, Booking ref, Status and Action columns and flex minimums that sum to 1,058 px at W 1060, the not-marked flag on its own line under the cells, names cut only with a tooltip, cards below W 1060, buttons sized by their text (5.6.1), and nothing-cut tests with real-format numbers (6.1). |
| S03 | accepted | Confirmed at `app_table.dart:400-410, 569-605, 1258-1278`: columns re-sized to 1,042 px including an `actionsWidth` of 188 that holds the Open icon, Flight hidden by default, cards below W 1060, and a test that the row button is on screen at W 1060 and 1070 (5.3.2). |
| S04 | accepted | Every threshold is now a value of W, the width inside the padding, as proto.md measured them, with a window-to-W table and tests one pixel either side of each (5.1, 6.1). |
| S05 | accepted | `OpsLayout.of(W)` is computed once at the root and passed to `OpsBand`; phone tiles take their width from the band's own box, as the dashboard does (4.3.8, 5.1.1). |
| S06 | accepted | Figures are always 2 × 2; `HeroStat.captionLines` and `StatCard.textLines` (default 1, so the dashboards do not change) allow two lines; captions put the urgent part first; `didExceedMaxLines` is asserted for every figure, chip and number (3.4, 3.7, 4.2, 5.1.1, 6.1). |
| S07 | accepted | `StatCard` gains an optional warn dot, off by default, tested below W 560 (4.2, 5.1.1). |
| S08 | accepted | The card's top row is a `Wrap`, so a long chip moves under the time; tested at W 1065 (5.3.1). |
| S09 | accepted | Phone day buttons use flex 7/9/10, 12 px padding, no icon and labels that scale down; no label wraps at W 358 or 328 (5.1.1). |
| S10 | accepted | `SegmentedFilter` gains an optional compact mode, off by default (the other call sites are unchanged); all four tabs fit whole at W 358 and scale slightly at 328 (4.2, 5.5.4). |
| S11 | accepted | The `Now` pill, bar labels and every text on `cc.info` or `cc.ink800` use `onFill()`, and the night colour is asserted (5.3.3, 5.10, 6.1). |
| S12 | accepted | Cards and rows paint on a `Material` with the `InkWell` inside and draw focus with `OpsFocusRing`; one semantics node covers the information part and the button stays a separate node (5.1.3, 5.3.1, 5.6.1, 5.6.2, 5.10). |
| S13 | accepted | On Departures a never-checked-in stay has no button and is closed from its dialog (`Mark checked in`, then `Mark checked out`); listed among the differences shown to the owner (3.6.5, 5.7.1, R22). |
| S14 | accepted | Non-Saudi clocks carry their zone in the List cell and in its CSV text, with a tooltip holding both clocks (5.3.2). |
| S15 | accepted | A scoped login always sees a line naming its department and saying the figures count only those; widget test with a scoped login (5.8, 6.1). |
| S16 | accepted (lead decision) | Same contradiction as data S4, resolved by C11. R7 is corrected: the desks can open the booking, because the bell calls `showBookingDetail` (`admin_dashboard.dart:1018-1026`) and they hold `bookings.view`. |
| S17 | accepted in part | The two numbers do differ, but the dashboard's "never disagree" comment is about the tile and the CRM lens, which stays true. The pinned tile is kept, the button gets a tooltip that says which counts what, and the owner is told (5.11.3, R20). Putting the board's figure on the dashboard was rejected: it would open the 600-booking listener on every dashboard visit. |
| S18 | accepted | Width list at every threshold ± 1 plus 1070, 976, 772, 358 and 328; real-format numbers, long names and the longest chips; `didExceedMaxLines`; night colours; scoped, System Admin and Accounts logins (6.1, 6.3). |
| S19 | accepted | The seed holds `transport` and `hotels` bookings; the desk sees and opens them with no press button, and a hotels desk presses on a sales stay (6.6 seed and steps 14 and 14b). |
| S20 | accepted | Status box on `cc.ink50`; `AppTable` directly on the page; `OpsDetailRow` for styled values; the export name carries the board day once (5.1.2, 5.2.1, 5.3.2, 5.7.1). |
| S21 | accepted | The drivers list has its own denied text; the day buttons keep one widget type; the warn dot shows only above 0 and when loaded; below W 925 a whole lane is one tap target (2.6, 3.4, 3.5, 5.1.1, 5.4.3). |
| S22 | accepted | The trip pill reads `COMPANY: ON REQUEST` (the trip dialog's words); stays show a pill only for Draft and Waitlisted; the transport date says `Saudi date` and the picker rings the board's today (1.9, 2.1, 2.3, 5.1.1). |
| S23 | accepted | The busy hint is computed from the unscoped list and shows only times and counts (4.3.3, 5.4.2). |
| S24 | accepted in part (lead decision) | Screenshots at 1440, 1366, 1024, 820 and 390 of every view, the undrawn ones included, go to the owner with the list of differences before the push (6.6 step 16, 7.6, R23). Whether the push waits for a reply is the lead's call; the default is that it does not, and an objection received before the push stops it. |

### 9.3 Still open for the lead

1. **C11 (data S4, UX S16): desk visibility.** Built by default: the Transport and Hotels desks see their
   own board in full; everyone else is scoped as the CRM. The alternative, strict L12, is two lines:
   `opsVisibleBookings` returns `visibleBookings` and the alerts send no desk copy.
2. **C12 (data S1): extend L3's fresh-booking protection** to cancel, task waiver, stage, refund paid and
   the costing panel (3.9.5). If narrowed back to the editor, R4 tells the owner the window is "as long
   as the dialog is open".
3. **S24: does the push wait** for the owner's reply to the screenshots? Default: no; an objection before
   the push stops it.
4. **L7's 600 cap.** Kept for the realtime listener (data S5). If the range-full notice is ever seen on
   live, raise the cap or narrow the range (R5).
5. **Corrections to lead decisions, built unless the lead objects:** L4 (C9, a driver phone is a driver),
   L6 (C10, the transport board day is the Saudi date of the pick-up), L1 (C14, `ops.<cid>.day`), L9
   (C13, paging, five morning runs, alerts for trips with no time).

For the owner (told in the release note; no decision needed before the build): the Transport
department's defaults lack `bookings.update` (R7); accounts with an empty permission map get the access
error under the 2 October rules (R24); a board cancel near travel can trigger the existing "not ready"
push (data C5, R26); the dashboard tile and the board count check-ins differently (UX S17, R20); copies
in Add booking (Duplicate, Save & Duplicate, Save & New) no longer carry the driver, and Save & Duplicate
still copies a hotel confirmation number (data S8, L6, R21); never-checked-in stays on Departures have no
button (UX S13, R22).

### 9.x Lead decisions during the build (8 Dec, round 1). These override earlier text.

L1 (from S-W328-CUT, stream S, affects D). A `StatCard` with `warn: true` hangs its 8 px warning dot in the
card's left padding, outside the label's text room, on every warn card (one line or several), centred on the
label's first line. The label keeps its full width; the hotel phone tiles keep `textLines: 2`; nothing is cut
at W 328. `StatCard` with `warn: false` (the default) is unchanged. `HeroStat.warn` stays as 4.2 says.
Tests: delete `_reportedCut` from `test/ops_ui_test.dart` and un-skip the two-line test (line 705 at commit
3746f771). Stream D's nothing-cut check at W 328 applies to this tile with no exemption.

L2 (from A-1, stream A). Amends 2.2 and 2.4. When a state-changing line press (T1 Assign, T2 Change,
T3 Remove driver, T14 Cancel, T15 Undo cancel, H4 Cancel stay, H10 Undo cancel) writes `ops.<cid>.day` and
the stored `ops.<cid>.status` is non-empty but was marked on another day (`!markedOn(day)`), the same
transaction also deletes `status`, and for a stay also `checkedInAt`, `checkedOutAt` and `leftOn`. A press
that sets its own status overwrites it as before. The timeline keeps the old step. The property-test
invariant becomes: "a line press never sets ops.status, and deletes it only when it was marked on another
day". New plan tests: T1, T2, T3 and T14 then T15 on a rescheduled trip; H4 then H10 on a rescheduled stay.
The server only reads `ops`, so stream C needs no change; its rig keeps passing.

L3 (from A-5, stream A, affects B and D; decided after round 1). Spoken and stamp wording is plain English:
(a) `durationSpoken(m)`: 0 › 'less than a minute'; 1 › '1 minute'; m < 60 › '<m> minutes'; otherwise
'<h> hour' or '<h> hours', then, only when the remaining minutes are not 0, ' <n> minute' or ' <n> minutes'
with no leading zero ('1 hour', '1 hour 1 minute', '1 hour 40 minutes', '6 hours 5 minutes'). `durationWords`
(the visible chip, '1 h 05 min') is unchanged. (b) `fullStamp` leaves out the bracketed Lahore part when the
zone is Pakistan ('Tue 8 Dec 2026, 16:15 Pakistan time'); Saudi and UAE keep it ('… 14:15 Saudi time (16:15
Lahore)'). (c) The `Leaving <day>` caption is not shown when both parts are 0; otherwise it shows both parts as
3.7 says ('0 still to leave, 3 checked out').

L4 (from RV2-1 and C-P1, streams A and C). Design 1.2 holds on both sides: a stored `ops.<cid>.status` that is
not a string is ignored when read. Dart `LineOps.statusText` is the stored value when it is a string, else ''.
JavaScript `liveOpsStatus` reads `typeof o.status === 'string' ? o.status : ''`. L2's stale-step deletion keys on
that same reading. The shared fixture gains no case for it (the boards only write strings); each side has its
own unit test with a list, a map, a number and true.

L5 (minor items fixed before round 2). `OpsColumnHeader`'s step-number circle grows with the text scale instead
of a fixed 22 x 22 (S-R1-COLHEAD-TEXTSIZE). The server rigs gain day-boundary cases at Pakistan midnight and UAE
midnight, and the two over-claiming test names are corrected (C-T1).

### 9.y As built after round 1 (these override 4.3 and 4.4 where they differ)

Written for the round-2 builders: B (transport board UI), D (hotel board UI) and E (shell and editor).
Every public item of 4.3.1-4.3.8 and 4.4 was compared with the merged code at `de06e205` (`boards/ops`:
streams A, S and C, with L1 and L2 applied), taking L3-L5 of 9.x as written. Their fix (`fa26139a`, made
on `boards/r1-fix`) is now merged: `boards/ops` is at `fa26139a`, the round-2 branch point of B, D and E.
It changes no public signature; Y5, Y6, Y7, Y27 and Y37 describe its code. `file:line` is at `fa26139a`,
re-cited from `de06e205` because the fix moved lines in `ops_time.dart`, `ops_model.dart`,
`ops_plan.dart`, `trip_logic.dart`, `stay_logic.dart` and `ops_ui.dart`. A file named without a folder
is in `lib/features/admin/ops/`, except `admin_ui.dart` (`lib/features/admin/widgets/`),
`booking_detail.dart` and `booking_costing.dart` (`lib/features/admin/`). An item that matches the design
is not listed; where 4.3 or 4.4 says nothing different, it stands. No return type of 4.3 changed; the one
designed value that never reaches the screen is `OpsPlan.successText` (Y29).

#### 9.y.1 `ops_time.dart` (4.3.1)

Y1 (4.3.1 `OpsDay`, and helpers 4.3.1 does not list). As built: `OpsDay` also has `<`, `<=`, `>`, `>=`
(ops_time.dart:87-90), and `boundedIndexOf(hay, needle)` (215-226), the word match of 3.1.2, is public.
B, D: compare days with the operators; never match place words in the UI, read `TripView.zone`,
`zoneSource` and `shortRoute` instead.

Y2 (3.6.3 `alarmDay`, not in 4.3.1). As built: `OpsDay alarmDay(DateTime nowUtc)` = `pakistanToday(now
− 3 h)` (ops_time.dart:124-125), the value `stayFlags` and `stayButton` take (Y25). D: compute it in each
build from `ref.watch(opsClockProvider)()`, next to `pakistanToday(now)`, and never pass `todayPk` in its
place; give the local another name (`final alarm = alarmDay(now);`), because `final alarmDay =
alarmDay(now);` does not compile.

Y3 (1.10 driver name, not in 4.3.1). As built: `bool isDriverName(String name)`, 2-60 characters once
trimmed (ops_time.dart:449-452); `planOps`, `applyDriversEdit` and `driverOptions` all use it together
with `hasDriverPhone` (A-2). B: check the typed name with `isDriverName` and the typed phone with
`hasDriverPhone` in the Assign dialog and in the driver form, so the form's own words (`Write the
driver's name.`, `Write a phone number with at least 7 digits.`) show before a refusal could.

Y4 (1.10 phone characters, 4.3.1 `hasDriverPhone`). As built: the only phone rule anywhere is 7 or
more digits (ops_time.dart:444); no code of stream A refuses a character outside `0-9 + - ( ) space`
(`0300 1234567 ext` passes). B: if B enforces the characters of 1.10, it does so in the typed phone
fields (an input formatter), never as a refusal, and leaves a stored phone pre-filled in name mode (for
example two numbers joined by `/`) as it is.

Y5 (3.2 and 4.3.1 `durationSpoken`). As built, by L3(a) (ops_time.dart:345-352): `less than a minute`,
`1 minute`, `59 minutes`, `1 hour`, `1 hour 1 minute`, `1 hour 40 minutes`, `6 hours 5 minutes`.
`durationWords` (the visible chip, `1 h 05 min`) does not change. B: `TripChip.spoken` and the card's
spoken summary come from it; tests never expect `1 minutes`, `1 hour 00 minutes` or `6 hours 05 minutes`.

Y6 (1.9 and 4.3.1 `fullStamp`). As built, by L3(b) (ops_time.dart:404-409): a Pakistan-zone stamp has no
bracket (`Tue 8 Dec 2026, 16:15 Pakistan time`); Saudi and UAE stamps keep `(16:15 Lahore)`. D: the hotel
tooltips (Pakistan zone) have no bracket. B: the transport tooltips (Saudi zone) keep it.

#### 9.y.2 `ops_model.dart` (4.3.2)

Y7 (4.3.2 `LineOps`, new public fields). As built: a public const constructor (ops_model.dart:190-204)
and two fields more, `statusText` (210-216) and `dayText` (221-225). `dayText` is the stored day as the
server reads it, `String(day || "")` (A-6); by L4 `statusText` is the stored status when it is a string,
else '' (line 255). Both exist for the stale-step check of L2 and for parity with the server. B, D: never
show them and never branch on them.

Y8 (4.3.2 `LineOps.status`). As built: '' unless the stored value is one of the eight board words of
EITHER kind (`noShow` is in both sets; ops_model.dart:78-85, 206-208, 245-249), and a step marked on
another day is still in it. B, D: never read `ops.status` to draw a step or to choose a button; use
`TripView.step` / `StayView.step` and `rescheduledFrom`, which already apply the kind and the day.

Y9 (4.3.2, helpers it does not list). As built: `markedOn(OpsDay? lineDay)` (ops_model.dart:285-286; a
stored step with no day counts as marked), `latestAction(String action)` (292-293) and
`latestTo(String to)` (296), each the entry with the greatest `at`, entries with no `at` skipped. B, D:
use them for the dialog words no helper gives. Undo no-show (B) goes back to On the way when
`t.ops.latestTo('noShow')?.from == 'onTheWay'`, else to Driver assigned when the line still has a
driver name or a phone of 7 or more digits, else to Requested (as ops_plan.dart:423-426, 605-608). The
`<status>` of Undo cancel is `ComponentStatus.byId(ops.latestAction('cancel')!.prevLineStatus).label`
(`On request`, `Confirmed`, …). Undo check-in and Undo no-show (D) go back to Confirmed when the line's
supplier status is confirmed, else to Reserved (ops_plan.dart:684-686).

Y10 (4.3.2 `OpsHistoryEntry`, `OpsNote`). As built: public const constructors, every field optional
(ops_model.dart:119-135, 167-173); `at` is null when it does not parse (89-90). A T1 or T2 entry holds
the new driver in `driverName`, `driverContact` and `driverVehicle` (left out when empty) and the old one
in `prevDriverName` and `prevDriverContact`; a T3 `unassignDriver` entry holds the removed driver ONLY in
`prevDriverName` and `prevDriverContact`, plus `reason` (ops_plan.dart:566-571). No phrase helper exists
(`_verb`, trip_logic.dart:948-965, is private and gives the stamp verbs). B: `Removed driver <old, or the
old phone>` reads the prev fields; `Added the driver's name <new>` is a `changeDriver` entry whose
`prevDriverName` is '' and whose `phoneDigits(prevDriverContact)` equals `phoneDigits(driverContact)`.
B, D: the HISTORY list and `Earlier notes` cope with a null `at` (no time, listed last).

Y11 (4.3.2, not listed: `kRestorableLineStatuses`, `boardCancelUndoable`). As built in
ops_model.dart:339-341 and 348-358; `tripActions` and `stayActions` already offer `undoCancel` only when
it is true. B (and D for stays, 2.5): for a Cancelled line without Undo, choose the sentence of 2.2 this
way: booking stage cancelled, no sentence (only `Add a note` and `Open booking`); no `cancel` entry
(`ops.latestAction('cancel') == null`), `Cancelled on the booking. Change it there.`; a board cancel no
longer undoable, `The booking was changed after this cancel, so the board cannot undo it safely. Change
it on the booking.`; Declined, `The supplier declined this service. Change it on the booking.`

Y12 (4.3.2 `SavedDriver`, `DriverChoice`). As built: `SavedDriver({required id, required name, required
phone, vehicle = '', active = true})` with `copyWith({name, phone, vehicle, active})`
(ops_model.dart:379-385, 408-416); `fromMap` trims and reads `active` as true unless it is exactly false
(392-398); `listFrom` drops items with no id (421-428). `DriverChoice({required name, required phone,
vehicle = '', source = DriverSource.typed, savedId = ''})` (439-445). B: a typed driver is
`DriverChoice(name: …, phone: …, vehicle: …)`; Add a driver sends
`AddDriver(SavedDriver(id: '', name: …, phone: …, vehicle: …))` (the id is required and
`applyDriversEdit` replaces it); Edit sends `UpdateDriver(old.copyWith(…))`, which keeps the id.

Y13 (unmodifiable lists). As built: `SavedDriver.listFrom` returns `const []` for a missing document
(ops_model.dart:423), `transportDriversProvider` emits `const []` without Firebase (ops_sources.dart:241),
and `LineOps.history` and `notes` and the lists of `OpsBookings` default to `const []`
(ops_model.dart:202-203, ops_sources.dart:185-186). B, D: sort or change a copy (`[...list]..sort(…)`),
never the list itself; sorting a const list throws.

#### 9.y.3 `trip_logic.dart` (4.3.3)

Y14 (4.3.3 `TripView`). As built: a public const constructor with defaults (trip_logic.dart:32-65) and
one field more, `removedDriverName` (85-86): the name a booking edit removed (S10), '' unless
`driverNameRemoved`. B: use it for the card's second line `<name> was removed by a booking edit` and the
dialog's `<name> was removed by a booking edit on <d MMM, HH:mm>.`. No field holds the moment of that
edit; the nearest is `booking.updatedAt`, the last whole-booking save, which may be later. B says in its
deviations what it shows there, or leaves the ` on …` part out. Outside unit tests B builds trips with
`tripViewOf`, never with the constructor.

Y15 (single-trip and single-stay lookups, absent). As built: no `tripByKey` and no public `stayViewOf`;
`_allTrips` (trip_logic.dart:325-331) and `_stayViewOf` (stay_logic.dart:93-161) are private. B: the live
trip dialog finds its trip by running `tripViewOf(b, line)` over the transport lines of the booking whose
`'${b.number}#${line.id}'` is the key (not through `tripsOn`, which sees one day only). D: the stay
dialog takes `allStays(bookings).where((s) => s.key == key)`.

Y16 (no adapters between the logic and the widgets). As built: `OpsFigure(label, value, caption, {warn =
false})` is a class (trip_logic.dart:505-512; stay_logic.dart imports it, line 15) while `OpsBand.figures`
takes records (ops_ui.dart:178-179); `TripChip(text, spoken, tone)` uses `ChipTone {amber, grey, blue}`
(trip_logic.dart:367-376), not `OpsTone`; `OpsDayPick.kind` is `today | tomorrow | picked` while
`OpsBand.selected` is `OpsDayButton.today | tomorrow | pick`; there are no loading figures. B, D: map
them in the board: `(label: f.label, value: f.value, caption: f.caption, warn: f.warn)`; ChipTone amber,
grey and blue to OpsTone amber, grey and blue, with `spoken` as `OpsFlag.semanticsLabel`; picked to pick.
Before the data, four records with the figures' own labels (B: `Trips <dayWords>`, `Not assigned`, `On
the road`, `Completed`; D: `Arriving <dayWords>`, `In house`, `Leaving <dayWords>`, `No confirmation
number`), value `—`, caption `Loading…`.

Y17 (4.3.3 `tripFigures`). As built (trip_logic.dart:518-581): `trips` is the day's list from `tripsOn`;
`warn` is set whenever `Not assigned` is above 0 (574-575; the band adds the loaded test); on a day that is
not today, `first pick-up at <HH:MM>` is the voucher clock, in its own zone, of the earliest pick-up
MOMENT (551-560), so a Lahore trip can put a Pakistan clock there. B: pass `todaySa: saudiToday(now)`; a
test with a non-Saudi trip on another day expects that local clock.

Y18 (4.3.3 `undatedTripCount`, 4.3.4 `undatedStayCount`). As built: only bookings whose stage
`alertsLive` (not cancelled, completed or on hold) and lines that are neither cancelled nor declined are
counted (trip_logic.dart:351-365, stay_logic.dart:172-186). B, D: the undated-lines notice shows exactly
that number; a test with an on-hold or completed booking expects none from it.

Y19 (4.3.3 `timelineDay`, `shortRoute`). As built: `TimelineBar(trip, start, end, kind, subRow)` is
positional, `TimelineLane` and `TimelineDay` are named (trip_logic.dart:588-642); every trip with no
pick-up moment goes to `noTime`, whatever its step or driver (678-680); `shortRoute` is '' when either
place is empty (846-851). B: draw the `No time set` strip from `noTime` only; write `<clock>
<shortRoute>` only when `shortRoute` is not empty, else `<clock>`.

Y20 (3.3.4 and 4.3.3 `tripStamp`). As built (trip_logic.dart:968-1019): (a) when the newest entry named
a driver whose name a booking edit has removed (`driverNameRemoved`), the stamp is the step's own words,
`Driver name removed by a booking edit` (Driver assigned, phone kept) or `Driver removed by a booking
edit` (Requested), not `Driver changed on the booking` (978-984; the S10 row of 1.9); (b) `Booking
cancelled by <who>` has no ` · <when>` when `cancellation.at` is null, and `<who>` is
`shortName(namesByEmail[by] ?? '', by)` (1004-1012); (c) it returns text only. B: tests expect (a) and
(b); `namesByEmail` comes from `staffListProvider` (address to name); the fullStamp tooltip takes the
instant the text came from: the newest entry's `at` for `<verb> by …`, `booking.createdAt` for `Booking
made by …`, `cancellation.at` for `Booking cancelled by … · …`; the other step words and `Rescheduled
since …` carry no tooltip.

Y21 (4.3.3 `DriverOption`, `driverOptions`). As built: `DriverOption(choice, {tripsThatDay = const [],
busyAt})` (trip_logic.dart:1022-1033); `query` matches the name, the vehicle or the phone digits
(1050-1057); saved drivers that fail `isDriverName` or `hasDriverPhone` are skipped, and inactive saved
drivers are never offered yet still keep their name and phone out of RECENT DRIVERS (1062-1083);
`tripsThatDay` leaves out this trip and cancelled or declined trips (1126-1134); `busyAt` is the other
trip's voucher clock `t.clock`, in that trip's own zone, not a Saudi clock (1142). B: pass `bookings:
ops.all` and `dayTrips: tripsOn(ops.all, trip.boardDay!)` (unscoped, S23); build `<k> trip(s) that day ·
06:30, 10:30` from the same `clock` values, so it agrees with `Busy at`.

#### 9.y.4 `stay_logic.dart` (4.3.4)

Y22 (4.3.4 `StayView`, `StayGroup`, `StayButton`). As built: a public const constructor for `StayView`
(stay_logic.dart:20-41); `guest` is '' when the booking has no customer name, `guests` null when not
recorded, `room` '' when neither type nor count is stored, `hotel` falls back to `supplierName`
(93-161); `reasonTitle` also covers `Left early` (125). `StayGroup(title, stays)` and
`StayButton(text, action, {dark = false})` are positional (261, 551). D: show `—` for an empty guest and
`Guests not recorded` for null guests (1.9); take the dialog's Reason from `s.reasonText`, which is ''
unless the step is closed or Left early (H2 Mark checked out also deletes `ops.reason`,
ops_plan.dart:715, as T2 and T3 do on trips, 514 and 565).

Y23 (4.3.4 list functions). As built: `stayGroups`, `stayTabCounts` and `stayFigures` take EVERY stay and
choose the day themselves (stay_logic.dart:322, 437, 446), unlike the trip functions, which take the
day's `tripsOn` list. D: pass `allStays(opsBookings.bookings)` (scoped), never a list already cut to the
day: the not-marked groups need the earlier days.

Y24 (4.3.4 `stayStamp`). As built: returns text only (stay_logic.dart:622-635). D: the fullStamp tooltip
(Pakistan zone, Y6) takes `s.ops.lastChange!.at` when the text starts with `by `; `Changed on the
booking` and `Rescheduled since …` carry no tooltip.

Y25 (4.3.4 `stayButton`, `StayFlags`). As built: `stayButton(s, tab, {required canEdit, required todayPk,
required alarmDay})` (stay_logic.dart:563-566; A-3), and null on a cancelled booking too. `StayFlags` has a
public const constructor with every field named and optional (`StayFlags({notMarkedArrival = false,
notMarkedDeparture = false, noConfirmation = false, overdue = false, flagText})`, 191-197). D: always pass
`alarmDay: alarm` (Y2), the same value given to `stayFlags`, so the button turns dark and the flag amber
together at 03:00 PKT; outside unit tests D takes a stay's flags only from `stayFlags(…)`, never from the
constructor.

Y26 (5.7.3, not in 4.3.4: `leftEarlyLastDay`). As built: `OpsDay leftEarlyLastDay(StayView s, OpsDay
todayPk)` = the earlier of `todayPk` and check-out − 1 day, or `todayPk` with no check-out
(stay_logic.dart:584-589); `stayActions` leaves `leftEarly` out when that day is before the check-in day
(606); `planOps` refuses a date outside check-in to that day (ops_plan.dart:748-756). D: the left-early
picker uses `firstDate` the check-in day and `lastDate` and `initialDate` `leftEarlyLastDay(s,
todayPk)`; the early check-out question (5.7.4) shows `Mark left early` only when `stayActions` holds it.

Y27 (3.7 and 4.3.4 `stayFigures`, the `Leaving <day>` caption). As built, by L3(c)
(stay_logic.dart:491-493): the caption is '' when both parts are 0, otherwise both (`0 still to leave,
3 checked out`). D: draw the caption `stayFigures` gives; tests never expect `0 still to leave,
0 checked out`.

Y28 (5.7.1 `Checked in`, `Checked out`, `Left on`). As built: a step marked on another day keeps its
moments (`checkedInAt`, `checkedOutAt`, `leftOn`) until a line press (L2) or a new Mark checked in clears
them, and H3 Mark no-show clears none (ops_plan.dart:722-739; stay_logic.dart:109-117). D: show `Checked
in …` only when the step is Checked in, Checked out or Left early, `Checked out …` only when it is
Checked out, and `Left on` only when it is Left early, never just because the value is stored.

#### 9.y.5 `ops_plan.dart` (4.3.5)

Y29 (3.9.1 `OpsPlan` and its `successText`). As built: `OpsPlan` has a public const constructor, every
argument named (`number`, `cid`, `timeline`, `atIso` and `successText` required; ops_plan.dart:91-102),
and only `planOps` builds one. `successText` is filled for every press (129-130; for example
`Marked on the way · 14:15`, 549-550, and `Checked in · 14:10`, 703-704), but `OpsWriter.run` returns
`Future<void>` (ops_writer.dart:26), so it never reaches the screen. B, D: give `runBoardPress` its
`success:` text from 5.3.1, 5.4.1, 5.4.2 and 5.7.1; the clocked ones use `clockOf(now, 3)` (trips) or
`clockOf(now, 5)` (stays) of the press.

Y30 (4.3.5 commands). As built: `OpsCommand` has a public const constructor (ops_plan.dart:49-60), but
`tripCommand` and `stayCommand` (835-899) stay the only way the UI builds one. Remove driver is
`tripCommand(t, TripAction.removeDriver, reason: r)`, which becomes `OpsAction.tripBack` from Driver
assigned with `expectedDriver` (851-857, 556-578); Mark checked in, Mark no-show and Cancel stay accept
Reserved or Confirmed as the shown step (C8, 665-670). B, D: never build an `OpsCommand` by hand; a note
goes in `headline:` and `text:`.

Y31 (2.6, refusals the table does not list). As built: `Write a headline first.` for an empty note
headline (ops_plan.dart:334); `Write the driver's name.` for a choice whose name is not 2-60 characters
(435-437); a missing `driver:` gets `Write a phone number with at least 7 digits.` (431-433); a trip
action on a stay or the reverse gets the line-missing message (206-208); an action the fresh step does
not offer gets `This trip (stay) changed while you were looking…`; a note headline is clipped to 80
characters and its text to 300 (333-335). B, D: refusal tests expect these words; the dialogs prevent
all of them.

Y32 (2.6, the ` — Sana K. · 14:12` part). As built: added whenever the newest history entry's `to` is
the fresh step, in Saudi time for trips and Pakistan time for stays (ops_plan.dart:292-298, 456-458,
660-662), not when `ops.statusAt` is newer than the screen's copy. B, D: a conflict test in which the
fake made the newer change sees the suffix with the fake's actor (Y43).

#### 9.y.6 `ops_writer.dart` and `ops_press.dart` (4.3.6)

Y33 (4.3.6 `runBoardPress`). As built (ops_press.dart:24-45): the `<2.6 bookings.update text>` is the
public const `kOpsDeniedText` (11-12); no constant holds the drivers sentence; the snackbar goes through
`ScaffoldMessenger.of(context)` only while `context` is mounted (40-43, and `runGuarded`'s own,
admin_ui.dart:1036-1052). B: every `editDrivers` press passes `denied: 'Only the owner can change the
saved drivers.'`. B, D: run a dialog's press with a context that outlives the dialog, or await it before
`Navigator.pop`; after `await runBoardPress(…)` check `context.mounted` before using the context again,
or the analyzer's `use_build_context_synchronously` adds a 40th issue.

Y34 (3.9.4 and 4.3.6 `applyDriversEdit`). As built (ops_writer.dart:203-266): the refusals are `Write
the driver's name.`, `Write a phone number with at least 7 digits.`, `A driver with this name and phone
is already saved.` (checked against every saved driver, inactive ones included) and `This driver was
changed by someone else. Close the list and open it again.`; the vehicle is clipped to 60 characters; a
new id is `d_` and the creation microseconds in base 36 (196-197). B: the driver form checks first (Y3);
a refusal arrives as the plain snackbar of `runBoardPress`.

#### 9.y.7 `ops_sources.dart` (4.3.7)

Y35 (4.3.7 `OpsRangeResult`, `lastOpsRangeProvider`). As built: `OpsRangeResult(bookings, {full =
false, lastEnd})`, positional (ops_sources.dart:63-73); `LastOpsRangeNotifier.record(result)` (81) is how
the real range provider remembers each result (C4, 103-106). B, D tests: build `OpsRangeResult(list)`;
an override of `opsRangeBookingsProvider` that must keep C4's "never blank while a new key loads"
records each result as test/ops_sources_test.dart:298-302 does.

Y36 (4.3.7 selections, `opsBookingsProvider` and `OpsBookings`). As built:
`TransportViewNotifier.show(TransportView)` (ops_sources.dart:310) and `StayTabNotifier.show(StayTab)`
(322); `OpsDayPick` has value equality (273-277); `opsBookingsProvider` is loading until the window has a
value and the range has one (or a remembered one), an error only when the window failed with no value,
and otherwise data with `rangeError` set (218-236). It is the only code that builds an `OpsBookings`,
whose public const constructor is `OpsBookings({bookings = const [], all = const [], rangeError,
rangeFull = false, scoped = false, rangeLastEnd})`, every argument named (184-191). B, D: change the
view and the tab with `.show(…)`; `Try again` invalidates `opsRangeBookingsProvider(key)` (5.8); the key
is `rangeKey(chosen, pakistanToday(now))` on BOTH boards (C4), dialogs included; tests feed the sources
as Y44 says instead of building an `OpsBookings`.

#### 9.y.8 `ops_ui.dart` (4.3.8)

Y37 (4.3.8, shapes it leaves open). As built: `OpsLegendCard({required steps, required whenNeeded})`,
titled `Status steps` inside (ops_ui.dart:634-643); `OpsTierHeader(title, count, hint, {hintBelow =
false})` (909-921); `OpsColumnHeader({required title, required count, required tone, number, icon})`
(969-983; by L5 its circle grows with the text size); `OpsEmptyColumn()`, showing `No trips`
(1028-1045); `OpsGroupRow(title, count)` (1050-1054); `OpsLayout` only through `OpsLayout.of(w)`, equal
when `w` is (64-128); `OpsStatusBox` writes `Status steps` and `When needed` itself (609, 615);
`OpsNoticeRow` needs a bounded width (871). B, D: use these shapes; pass `hintBelow: layout.phone` and
`showSteps: !layout.phone`; inside a `Row` put `OpsNoticeRow` in an `Expanded`.

Y38 (5.1 and shell.md 3.10, no const). As built: every ops widget that paints `cc` keeps its day colours
when it is built const (ops_ui.dart:16-17; S-HANDOFF-CONST): `OpsDetailRow`, `OpsStatusBox`,
`OpsLegendCard`, `OpsFlag`, `OpsCountPill`, `OpsClockPill`, `OpsNoticeRow`, `OpsTierHeader`,
`OpsColumnHeader`, `OpsEmptyColumn`, `OpsGroupRow`, `OpsNoteBlock`, `OpsReasonBlock`. B, D: build them
without `const` (`OpsEmptyColumn()`); the lint set has no `prefer_const_constructors`, so the analyzer
does not ask for it.

Y39 (4.3.8 `OpsFocusRing`, 5.1.3). As built: the edge shows only while the primary focus's parent is the
ring's own node (ops_ui.dart:468-471; S-FOCUS-WITHIN). B, D: the card's or row's `InkWell` is the first
focus node under the ring (`OpsFocusRing › Material › InkWell`, as 5.3.1, 5.6.1 and 5.6.2 draw it); a
`Focus`, a `FocusScope` or any focusable widget between them keeps the edge from ever showing.

Y40 (4.3.8 `OpsBand`). As built (ops_ui.dart:151-420): `assert(figures.length == 4)` (197); a dot shows
only when `warn` is set and the value text, commas removed, reads as a whole number above 0, so `—` and
`0` never get one (188-193); the chip is always `Operations` (279-280); each day button sits in
`MergeSemantics(Semantics(selected: …))`, so the button's own node carries `selected` (343-344). B, D:
pass `dateLabel` ready made (B `'${longDate(day)} · Saudi date'`, D `longDate(day)`, 5.9); tests read
`selected` from the button's node.

Y41 (4.3.8 `OpsNoteBlock`, `OpsDetailRow` and the two dialogs). As built: `OpsNoteBlock` puts `Note by `
before `stamp` unless the stamp already starts with it (ops_ui.dart:1104-1107); `OpsDetailRow` draws
nothing for a blank value and shows the value as `SelectableText` (500, 513); `showOpsReasonDialog` and
`showOpsNoteDialog` return trimmed values or null, at ideal width 440, with `Go back` (1259-1450). B, D:
pass the note stamp as `<shortName(byName, by)> · <stampWhen(at, now, zone)>`; give `OpsDetailRow` an
explicit `—` or `None yet` instead of an empty value.

Y42 (measured limits for the width tests; the 4.2 widgets used through 4.3.8). As built: a two-line
`StatCard` label or `HeroStat` caption can stand up to 0.75 px taller than its fixed box, because every
line is laid out at a whole pixel (S, repair round 1); the compact `SegmentedFilter` draws the four hotel
tabs whole at W 358 and at 100, 96, 95.3 and 89 % at W 328 (`All 38` at 89 %, where 5.5.4 estimated
about 95 %); a warn `StatCard` keeps its full label width (L1). B, D: test cuts with `didExceedMaxLines`
(or allow 1 px, as test/ops_ui_test.dart does), expect more than 85 % at W 328, and apply D's W 328
nothing-cut check to the `NO CONFIRMATION NUMBER` tile with no exemption.

#### 9.y.9 The test seams (4.4, 6.3)

Y43 (4.4 `FakeOpsWriter`). As built (test/support/fake_ops_writer.dart): the constructor is as 4.4 says
(24-32), plus `current` (57-60), `timeline(number)` (76-77) and the static `rawOf(b)` (124-135);
`bookings` and `savedDrivers` give each new listener the current list first, then every change (64-69,
212-223); `drivers` starts empty and assigning it later emits nothing; `failNext` is thrown once by the
next `run` OR `editDrivers` (82-86, 107-111); the default actor's name is `Test User` (stamps read `Test
U.`); added drivers get the ids `d_test1`, `d_test2`, … (113). `planOps` takes its `now` from the writer,
never from `opsClockProvider` (ops_writer.dart:49-50; the fake's `clock`, real time by default). B, D:
build it as `FakeOpsWriter(list, clock: () => kTransportNow)` (or `kHotelNow`), the very instant
`opsClockProvider` returns, or the stamps it writes and the Pakistan today it checks a check-in against
follow the real clock; pass `actor: OpsActor(opsEditor.email, opsEditor.name)` when a stamp must read
`Sana K.`; set `fake.drivers = [...sampleSavedDrivers]` before pumping; a permission test sets
`failNext` to an error whose text holds `permission-denied`.

Y44 (4.4 and 6.3, the pump helper). As built: Riverpod is 3.3.2, which by default retries a provider
that failed with an `Exception` (not an `Error`) on a timer, 200 ms doubling, up to 10 times
(`ProviderContainer.defaultRetry`); test/ops_sources_test.dart:292-293 turns that off with `retry: (_, _)
=> null`. B, D: give the `ProviderScope` `retry: (_, _) => null` in every test that feeds an error (the
range-error notice, the window error), or the retry timers stay pending at the end of the test; always
override `opsWriterProvider` (otherwise `OfflineOpsWriter` answers `The console is not connected.`); for
`opsRangeBookingsProvider`, 6.3's `Stream.value(OpsRangeResult(list))` works with the fake (after a
press the window's copy is fresher and wins, ops_sources.dart:141-155), and `(ref, key) =>
fake.bookings.map((l) => OpsRangeResult(l))` keeps both copies live.

Y45 (6.3 sample days). As built (test/support/ops_sample_days.dart): `sampleTransportDay(now, {bool
extras = false})` (309, 583) and `sampleTransportExtras(now)` (585-605); every list holds 8 Dec 2026
whatever `now` is; the 12-trip picture is Sales and Umrah bookings only (the Umrah ones assigned to
`opsEditor`), and the one Transport-department booking (`MF-BKG-261217-123466`: `c1` phone only, `c2`
name removed) is in the extras; the extras also hold `MF-BKG-261219-123468` (00:20 Saudi time on 9 Dec,
on Tomorrow's board, which makes Today's after-midnight notice at 22:30 Saudi time) beside the 00:30 PKT
trip `MF-BKG-261218-123467`, which is on Today's board, the longest drop-off chip `9 Dec, 02:15`
(`MF-BKG-261221-123470`) and `Pick-up was 1 h 05 min ago` (`MF-BKG-261222-123471`); the named keys are
`kUrgentTrip`, `kNotedTrip`, `kBoardCancelledTrip` (287-293) and `kBoardCancelledStay` (755);
`sampleSavedDrivers` (260-277: Naveed and Usman active, Imran inactive); `sampleStaff()` (92-101);
`opsOwner` is `final`, not const (43). B: the desk and scoped tests need `extras: true`, and the
picture-count tests must not use it. B, D: a test booking with board state is built with the
constructor or `fromMap`, because `copyWith` cannot set `ops` (lib/data/models/booking_crm.dart:1162-1163).

#### 9.y.10 Running and checking a round-2 branch

Y46 (6.4, the guards over new files). As built: items 3, 5, 6, 8 and 10 read EVERY `.dart` file in
`lib/features/admin/ops/` (test/ops_source_guards_test.dart:22-29), so B's and D's new files are held to
them: no string literal that is exactly `'components'`, `'vouchers'`, `'costPkr'`, `'sellPkr'`,
`'otherCosts'`, `'cancellation'` or `'invoiceNumber'` (item 3, comments ignored, 344-352); no ledger or
notification call (items 5 and 6, 368-394); the word `serverTimestamp` nowhere, comments included (item
8 reads the raw file, 415-425); no string literal holding an at sign, and `kSuperAdminEmails` only in
`ops_sources.dart` (item 10, 443-466). B, D: owner checks go through `isOwnerLogin`.

Y47 (6.4 items 11 and 14, and the full suite). As built (test/ops_source_guards_test.dart:265-273,
537-565): with `BOARDS_STREAM_PHASE` set to any value, only the costing half of item 14 skips, and only
while `lib/features/admin/booking_costing.dart` does not contain `.addCost(`; item 11 always runs now that
stream C is merged. B and D run `BOARDS_STREAM_PHASE=merged-r1 bash
/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/console/b01/fl.sh
test --no-pub --exclude-tags golden`, once with `TZ=UTC` and once with `TZ=Asia/Karachi`, and expect
`+N ~1` in both, N being the count at the branch point (2210 at `fa26139a`, where B, D and E branch)
plus their own tests, and the one skip `booking_costing.dart moves to addCost/removeCost with stream
E…`; any other skip or failure is theirs. Without the switch the same branch shows that test as `-1`;
never touch `booking_costing.dart` to silence it. E's branch runs the costing half even with the switch
as soon as the file calls `.addCost(`, so E expects `~0` and leaves no `repo.save(` and no `_write(` in
that file's code. Integration (7.4) runs without the switch and expects no skip.

Y48 (the analyzer and the other checks). As built: the analyzer list must equal
`/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/master/boards/baseline/analyze.norm`
(39 issues), and round 1 tripped on three lints: `use_null_aware_elements` (stream A's 40th issue: `if
(x != null) 'k': x` must be `'k': ?x`), `unnecessary_underscores` (`(_, __)` must be `(_, _)`) and
`use_build_context_synchronously` (Y33). B, D, E: a new file adds no issue, and never through an
`// ignore:` comment; `sha256sum -c` of `baseline/frozen.sha256` passes with `--quiet`; `git status`
shows nothing but the two `node_modules` links.

#### 9.y.11 Outside 4.3 and 4.4, for E

Y49 (3.9.5, the refusals that reach `booking_detail.dart`). As built: `withCancellation` refuses with
`This booking was already cancelled by <the part of the first canceller's address before the at sign>
on <d MMM, Pakistan date>. Nothing was saved.`, leaving out ` on …` when that cancel has no date
(lib/features/admin/booking_repo.dart:102-114); the refusals of `cancel`, `setTask`, `setStage` and
`markRefundPaid` reach the `runGuarded` calls of `booking_detail.dart` as `BookingSaveRefused`, so the
red snackbar reads `Failed: ` and the message (admin_ui.dart:1050). E: keep those calls as they are
(4.2); E's tests expect these words.

Y50 (from the L3-L5 fix, fa26139a; lead accepted). `HeroStat` with `captionLines` above 1 keeps its fixed caption
box even when the caption is '' (the Leaving tile when both parts are 0, L3 c), so the tiles in a row stay level
(S06); at the default of one line it builds the same tree as before (`console_hero.dart`, fa26139a). An empty caption
is intended: stream D's nothing-cut checks must not count an empty caption box as cut or missing text.
Y51 (L5 as built; lead accepted). `OpsColumnHeader`'s circle is `22 × max(1, scale(11.5) / 11.5)` px: 22 at text scale
1.0, 44 at 2.0, with no upper cap (a capped circle would cut the number at 2.0); an icon's circle grows the same way
while the icon stays 12 px (`ops_ui.dart`, fa26139a). B and D use `OpsColumnHeader` as is.

L6 (from E-BEH-1/E-R1 and E-BEH-2/E-R2, stream E; decided 9 Dec 02:20 UTC). These override 4.2, 6.1 and 1.7 where
they differ. (a) "Save & New" in Add booking also drops `driverName` and `driverContact` from the service lines it
carries to the next customer's booking, exactly as Duplicate and "Save & Duplicate" do (S8's purpose: no driver is
carried to another customer). Every other field "Save & New" carries today stays as it is. (b) The supplier reference
keeps today's behaviour on every path: Duplicate clears it as today, "Save & Duplicate" keeps it as today. The
duplicate test proves exactly that, and that all three paths drop the driver; 6.1's sentence that both copies clear
`supplierRef` is withdrawn.

### 9.z Lead decisions after round 2 (9 Dec). These override earlier text.

B, D and E were merged into `boards/ops` at `392d8cb6` (9 Dec 03:22 UTC). These decisions are applied on `boards/int-fix`,
branched there, then reviewed again before `boards/ops` takes them.

From stream B (transport board):

L7 (B-DEF-6). A press button that shows `Saving…` (disabled) swallows taps: a tap on it does nothing, and never
reaches the card or the table row underneath (no trip dialog opens). Same for the row button in the List view.

L8 (B-A11Y-1, B-A11Y-2, B-STR-1 e). The card's spoken summary (a) carries the date part whenever the card's
visible pick-up label carries one (the C10 after-midnight pick-up: '00:30 pick-up, Pakistan time, Wed 9 Dec',
the same date words as the label); (b) names a named driver's phone after the name: ', driver Naveed Akhtar,
phone +92 312 0000000'; a phone-only trip keeps ', driver phone +92 312 0000000' as built. The copy button stays
where 5.3.1 draws it, inside the summary node: it is a pointer and touch convenience, and a screen-reader user
hears the number. 5.3.1's tree is kept and recorded here.

L9 (A-OUT-1, stream A code). `driverOptions` matches a phone only when the query has no letters and at least 3
digits; the match compares digits only (ignoring '+', spaces, dashes and brackets). Any other query matches names
as today. Tests: 'Driver 3', 'Number3' and 'H1' list only the drivers whose names match; '1110003' and
'0300 111' still find by phone.

L10 (B-DEF-1 follow-up, B-LANE-TITLE, stream A code). In `timelineDay`, lanes with the same title (trimmed,
ignoring case) are one lane: a phone-only trip whose phone matches a saved driver joins that driver's named lane
when there is one. Lane keys stay unique; the 'No driver' lane stays first; the trips in a lane keep time order,
so a clash between a named trip and a phone-only trip of the same driver shows in one lane.

L11 (RV-B-1). The 'No time set' strip chips get a 44 px minimum tap height on phones (5.10); their drawing does
not change.

L12 (RV-B-2). A dialog's press result is always shown: the success, refusal or failure message goes through the
page's messenger captured before the write starts, so closing the dialog while the write runs no longer drops it.
'Close' and 'Go back' stay enabled.

L13 (B-PROC-1). Accepted as built: the trip dialog's 'Airport and terminal' row keeps its own copy of the terminal
rule. Its output equals stream A's. Moving it onto `TripView` is a later tidy-up, not a release item.

L14 (B-STR-1 a, c, d, f; and B's recorded deviations). Accepted as built: (a) the singular undated sentence
'1 transport line on live bookings has no pick-up date, so no day shows it. Add the date in the Booking CRM.';
(c) the range-full notice without its date sentence when the last loaded document has no readable end date;
(d) ' Press a bar to open the trip.' left out of the stacked Calendar, where a lane is the target;
(f) 'Changed driver to <new> (was <old phone>)' when no old name was recorded, and 'Changed driver to <new>' when
no old driver was recorded. Also accepted: the table stamp tooltip in two lines (the stamp's words, then the full
form); the phone-only table row's amber wording; the phone-only flag starting at the card's content edge; the copy
button at 24 x 24 off phones and 44 x 44 on phones; 'No driver was assigned' in the trip dialog for a closed trip
that never had a driver.

From stream D (hotel board):

L15 (D-BEH2-1). The stay dialog's where-to-change sentence for a closed stay with no Undo (2.2, Y11:
'Cancelled on the booking. Change it there.' / 'The supplier declined this service. Change it on the booking.')
shows to every login, view-only included, as the transport board already does. Only the press buttons stay
editor-only.

L16 (D-RV2-1 and the measurement rows of 5.6.1). The widest real booking number is `MF-BKG-260404-444444`
(about 161.0 px at 13 px Inter), not `MF-BKG-270404-444444`; the test fixture, its comment and the code comment use
it, and the test keeps asserting it is drawn whole (scale 98-100 %). 5.6.1's measurement rows are corrected to:
widest weekday pair 'Mon 24 May to Wed 26 May' (170.8 px), widest pair without weekdays '20 May to 30 May'
(109.6 px), widest booking number about 161 px. The table's Stay and Booking ref cells use FittedBox(scaleDown),
the remedy 5.6.2 gives the card's dates (accepted as built).

L17 (D's recorded deviations). Accepted as built: `None yet` amber on every stay with no number, cancelled and
declined included (5.6.1's literal drawing; the flag, edge, card chip, spoken words and figure still leave those out);
the keyed Wrap of two-across cards; the check-in date amber 600 from midnight while flag, edge and button wait for
03:00; the singular and plural undated sentences; the view-only line waiting for the login; StayDialog.host; the
range-full date as the Pakistan date; the 'Earlier notes' line format; the early check-out question 440 wide; the
left-early picker reopening at the last allowed day; '<in> to —' with no nights line; the extra spoken parts; the
clamped day picker.

From stream E (menu and editor):

L18 (E-N1-hint). The empty run-of-work panel in Add booking (`booking_quick_add.dart`, shown on windows 1080 px or
wider before the first save) reads, verbatim:
'Bookings you save here stay listed, so you can check the run of work without closing the form. "Save & New" keeps
the service's own answers, such as the vehicle and the route, and empties the rest; "Save & Duplicate" keeps every
answer. Neither copies the driver.'

L19 (E-BEH-3, E-BEH-4). Accepted as built: while the New tag shows (until 22 Dec), 'Transport dispatch' is cut with
an ellipsis in the 248 px menu at a browser text scale of 1.05 or more (nothing is cut at 1.0); R16 tells the owner.
The Duplicate test's intrinsic-size switch predates stream E and stays.

L20 (owner notes, document only). R21 and the owner line of 9.3 now name all three copy paths and the hotel
reference (edited in place).
