/// The Transport dispatch dialogs (design 5.4.1, 5.4.2): the trip dialog
/// and the dialog that assigns, changes or names a trip's driver.
///
/// The trip dialog finds its trip again on every build, in the same
/// bookings the board reads, so a press shows its result at once and a
/// trip that left the board says so. Every press goes through
/// `runBoardPress` with a command built by `tripCommand`, so a card and
/// its dialog cannot disagree; refusals arrive in plain words.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../data/models/booking_crm.dart';
import '../../../data/models/cms_models.dart';
import '../../../data/models/permissions.dart';
import '../admin_providers.dart';
import '../booking_detail.dart' show showBookingDetail;
import '../widgets/admin_responsive.dart';
import '../widgets/admin_ui.dart';
import 'drivers_dialog.dart';
import 'ops_model.dart';
import 'ops_plan.dart';
import 'ops_press.dart';
import 'ops_sources.dart';
import 'ops_time.dart';
import 'ops_ui.dart';
import 'ops_writer.dart';
import 'stay_reads.dart';
import 'transport_card.dart';
import 'transport_undated.dart';
import 'trip_logic.dart';

String _plural(num n, String one) => n == 1 ? '1 $one' : '$n ${one}s';

/// The trip [key] (`<number>#<cid>`) as the board shows it now, found
/// in [bookings] by running `tripViewOf` over that booking's transport
/// lines (Y15); null when it is no longer there.
TripView? findTrip(Iterable<ConfirmedBooking> bookings, String key,
    {Set<String> cancelledInvoices = const {}}) {
  final hash = key.lastIndexOf('#');
  if (hash < 0) return null;
  final number = key.substring(0, hash);
  final cid = key.substring(hash + 1);
  for (final b in bookings) {
    if (b.number != number) continue;
    for (final c in b.components) {
      if (c.id == cid && c.kind == 'transport') {
        return tripViewOf(b, c, cancelledInvoices: cancelledInvoices);
      }
    }
  }
  return null;
}

/// The bookings key of the Transport board today (C4, Y36).
String _boardKey(WidgetRef ref, DateTime now) {
  final day = ref.watch(transportDayProvider).resolve(saudiToday(now));
  return rangeKey(day, pakistanToday(now));
}

/// Whether the line still holds a driver name or a driver phone: where a
/// removed step falls back to (Driver assigned, else Requested).
bool _hasDriver(TripView t) =>
    t.driverName.isNotEmpty || hasDriverPhone(t.driverPhone);

/// The step a step-back press lands on, as `planOps` decides it.
String _backTarget(TripView t, TripAction a) => switch (a) {
      TripAction.backToDriverAssigned => _hasDriver(t)
          ? TripStep.driverAssigned.label
          : TripStep.requested.label,
      TripAction.backToOnTheWay => TripStep.onTheWay.label,
      TripAction.backToPickedUp => TripStep.pickedUp.label,
      TripAction.backToDropped => TripStep.dropped.label,
      _ => '',
    };

/// Where Undo no-show goes back to (Y9): On the way when the no-show was
/// marked from it, else Driver assigned while the line has a driver,
/// else Requested.
String _undoNoShowTarget(TripView t) {
  if (t.ops.latestTo(TripStep.noShow.id)?.from == TripStep.onTheWay.id) {
    return TripStep.onTheWay.label;
  }
  return _hasDriver(t)
      ? TripStep.driverAssigned.label
      : TripStep.requested.label;
}

/// The reason dialog of a press that needs one (5.4.1), and the words
/// of its snackbar; null for a press with no reason.
({String title, String message, String button, bool red, String success})?
    _reasonSpec(TripView t, TripAction a) {
  switch (a) {
    case TripAction.removeDriver:
      return (
        title: 'Remove the driver?',
        message: "The trip goes back to Requested, and the driver's name and "
            'phone are taken off the booking.',
        button: 'Remove driver',
        red: true,
        success: 'Driver removed',
      );
    case TripAction.backToDriverAssigned ||
          TripAction.backToOnTheWay ||
          TripAction.backToPickedUp ||
          TripAction.backToDropped:
      final step = _backTarget(t, a);
      return (
        title: 'Move back to $step?',
        message: 'Use this to correct a wrong press. The reason is kept in '
            "the trip's history.",
        button: 'Move back',
        red: false,
        success: 'Moved back to $step',
      );
    case TripAction.noShow:
      return (
        title: 'Mark this trip as no-show?',
        message: 'Use this when the driver went and the passengers did not '
            'come.',
        button: 'Mark no-show',
        red: true,
        success: 'Marked no-show',
      );
    case TripAction.undoNoShow:
      return (
        title: 'Undo the no-show?',
        message: 'The trip goes back to ${_undoNoShowTarget(t)}.',
        button: 'Undo no-show',
        red: false,
        success: 'No-show undone',
      );
    case TripAction.cancel:
      return (
        title: 'Cancel this trip?',
        message: 'The transport line on booking ${t.booking.number} is marked '
            'Cancelled, and no voucher can be issued for it.',
        button: 'Cancel trip',
        red: true,
        success: 'Trip cancelled',
      );
    case TripAction.undoCancel:
      final was = ComponentStatus.byId(
              t.ops.latestAction('cancel')?.prevLineStatus)
          .label;
      return (
        title: 'Undo the cancel?',
        message: 'The line goes back to $was with the transport company.',
        button: 'Undo cancel',
        red: false,
        success: 'Cancel undone',
      );
    default:
      return null;
  }
}

/// The order of the dialog's other actions (the table of 5.4.1).
const _secondaryOrder = [
  TripAction.changeDriver,
  TripAction.removeDriver,
  TripAction.backToDriverAssigned,
  TripAction.backToOnTheWay,
  TripAction.backToPickedUp,
  TripAction.backToDropped,
  TripAction.noShow,
  TripAction.undoNoShow,
  TripAction.cancel,
  TripAction.undoCancel,
  TripAction.addNote,
];

/// A history entry in words (5.4.1), or null for an action no trip
/// press writes.
String? _historyPhrase(OpsHistoryEntry e) {
  switch (e.action) {
    case 'assignDriver':
      return 'Assigned ${e.driverName.isEmpty ? e.driverContact : e.driverName}';
    case 'changeDriver':
      final added = e.prevDriverName.isEmpty &&
          phoneDigits(e.prevDriverContact) == phoneDigits(e.driverContact);
      if (added) return "Added the driver's name ${e.driverName}";
      final was = e.prevDriverName.isNotEmpty
          ? e.prevDriverName
          : e.prevDriverContact;
      return was.isEmpty
          ? 'Changed driver to ${e.driverName}'
          : 'Changed driver to ${e.driverName} (was $was)';
    case 'unassignDriver':
      return 'Removed driver ${e.prevDriverName.isNotEmpty ? e.prevDriverName : e.prevDriverContact}';
    case 'advance':
      return switch (e.to) {
        'onTheWay' => 'Marked on the way',
        'pickedUp' => 'Marked picked up',
        'dropped' => 'Marked dropped',
        'completed' => 'Marked completed',
        _ => null,
      };
    case 'back':
      return 'Moved back to ${TripStep.byId(e.to)?.label ?? e.to}';
    case 'noShow':
      return 'Marked no-show';
    case 'undo':
      return 'No-show undone';
    case 'cancel':
      return 'Cancelled';
    case 'undoCancel':
      return 'Cancel undone';
    default:
      return null;
  }
}

// ── The trip dialog ───────────────────────────────────────────────────

/// Opens the trip dialog of [trip] (5.4.1, ideal width 640).
Future<void> showTripDialog(BuildContext context, TripView trip) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => TripDialog(trip: trip),
    );

/// The trip dialog: every fact of the trip, its other actions, and its
/// history. It looks its trip up again on every build.
class TripDialog extends ConsumerStatefulWidget {
  const TripDialog({super.key, required this.trip});

  /// The trip as the board showed it when it was opened.
  final TripView trip;

  @override
  ConsumerState<TripDialog> createState() => _TripDialogState();
}

class _TripDialogState extends ConsumerState<TripDialog> {
  Timer? _tick;

  /// The press being written, if any. Every press button waits for it,
  /// so one tap cannot send a second command, and the primary button
  /// reads `Saving…` while the press is its own (5.1.3).
  TripAction? _running;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  OpsWriter get _writer => ref.read(opsWriterProvider);

  /// Writes press [a] through `runBoardPress`, with every press button
  /// waiting until the write returns.
  Future<void> _write(TripAction a, Future<void> Function() op,
      {required String success}) async {
    setState(() => _running = a);
    try {
      await runBoardPress(context, op, success: success);
    } finally {
      if (mounted) setState(() => _running = null);
    }
  }

  Future<void> _run(TripView t, TripAction a) async {
    if (a == TripAction.assignDriver || a == TripAction.changeDriver) {
      await showAssignDriverDialog(context, t);
      return;
    }
    if (a == TripAction.addNote) {
      final note = await showOpsNoteDialog(context);
      if (note == null || !mounted) return;
      await _write(
        a,
        () => _writer.run(tripCommand(t, TripAction.addNote,
            headline: note.headline, text: note.text)),
        success: 'Note added',
      );
      return;
    }
    final spec = _reasonSpec(t, a);
    if (spec != null) {
      final reason = await showOpsReasonDialog(context,
          title: spec.title,
          message: spec.message,
          actionLabel: spec.button,
          destructive: spec.red);
      if (reason == null || !mounted) return;
      await _write(a, () => _writer.run(tripCommand(t, a, reason: reason)),
          success: spec.success);
      return;
    }
    // A movement step: no question, a press (5.3.1).
    final pressedAt = ref.read(opsClockProvider)();
    await _write(a, () => _writer.run(tripCommand(t, a)),
        success: tripMoveSuccess(a, pressedAt) ?? '');
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(opsClockProvider)();
    final todaySa = saudiToday(now);
    final key = _boardKey(ref, now);
    final ops =
        ref.watch(opsBookingsProvider((key, Department.transport))).value;
    final me = ref.watch(staffSelfProvider).value;
    final canEdit = staffCan(me, 'bookings.update');
    final t = ops == null
        ? widget.trip
        : findTrip(ops.bookings, widget.trip.key,
            cancelledInvoices: cancelledFor(ref, ops.bookings));
    if (t == null) {
      return AlertDialog(
        title: const Text('Trip'),
        content: const Text('This trip is no longer on the board.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      );
    }
    final primary =
        cardAction(t, canEdit: canEdit, now: now, todaySa: todaySa);
    final allowed =
        tripActions(t, canEdit: canEdit, now: now, todaySa: todaySa);
    final secondary = [
      for (final a in _secondaryOrder)
        if (allowed.contains(a) && a != primary) a,
    ];
    final chip = tripChip(t, now);
    final pax = tripPassengerWords(t);
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: AppSpace.xs2,
            runSpacing: AppSpace.xs2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              tripStepChip(t.step),
              if (t.supplierPill.isNotEmpty)
                StatusPill.tone(t.supplierPill, StatusTone.idle),
              if (t.bookingPill.isNotEmpty)
                StatusPill.tone(t.bookingPill, StatusTone.idle),
              if (chip != null) tripChipFlag(chip),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Text(
              '${t.clock ?? tripTimeWords(t)} · '
              '${t.noWay ? tripMissingText(TripFact.route) : tripRouteLine(t)}',
              style: AppType.h3()),
          const SizedBox(height: AppSpace.xs),
          Text(
            [
              [tripLead(t), if (pax.isNotEmpty) pax].join(' · '),
              if (t.partyLine.isNotEmpty) t.partyLine,
              t.booking.number,
              // On a phone each on a line of its own: a number broken in two
              // reads as another one.
            ].join(context.isNarrow && t.partyLine.isNotEmpty ? '\n' : ' · '),
            style: AppType.bodySmall(color: cc.textTertiary),
          ),
          if (t.mismatch.isNotEmpty) ...[
            const SizedBox(height: AppSpace.sm),
            TripMismatchFlag(t),
          ],
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 640),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ..._facts(t),
              ..._invoiceWords(t),
              if (canEdit &&
                  t.missing.isNotEmpty &&
                  t.step.isOpen &&
                  t.booking.stage.alertsLive) ...[
                const SizedBox(height: AppSpace.sm),
                OpsNoticeRow(
                  '${_missingWords(t)}.',
                  actionLabel: 'Fill in',
                  onAction: () => showTripFactsDialog(context, t),
                ),
              ],
              ..._notes(t, now),
              ..._closedWords(t),
              if (t.reasonTitle.isNotEmpty) ...[
                const SizedBox(height: AppSpace.smd),
                OpsReasonBlock(title: t.reasonTitle, text: t.reasonText),
              ],
              if (canEdit && secondary.isNotEmpty) ...[
                const SizedBox(height: AppSpace.md),
                Text('OTHER ACTIONS', style: AppType.eyebrow()),
                const SizedBox(height: AppSpace.sm),
                Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.sm,
                  children: [
                    for (final a in secondary) _secondaryButton(t, a),
                  ],
                ),
              ],
              const SizedBox(height: AppSpace.md),
              Text('HISTORY', style: AppType.eyebrow()),
              const SizedBox(height: AppSpace.sm),
              ..._history(t, now),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await showBookingDetail(context, t.booking.number);
            // What was changed there belongs in the history here.
            if (mounted) {
              ref.invalidate(
                  tripTimelineProvider((t.booking.number, t.line.id)));
            }
          },
          child: const Text('Open booking'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        if (primary != null)
          FilledButton(
            onPressed: _running != null ? null : () => _run(t, primary),
            child: Text(_running == primary
                ? 'Saving…'
                : tripActionText(primary)),
          ),
      ],
    );
  }

  Widget _secondaryButton(TripView t, TripAction a) {
    final press = _running != null ? null : () => _run(t, a);
    switch (a) {
      case TripAction.changeDriver:
        return OutlinedButton.icon(
          icon: const Icon(Icons.person_outline, size: 17),
          label: Text(
              t.driverPhoneOnly ? "Add the driver's name" : 'Change driver'),
          onPressed: press,
        );
      case TripAction.addNote:
        return OutlinedButton.icon(
          icon: const Icon(Icons.edit_note_outlined, size: 17),
          label: const Text('Add a note'),
          onPressed: press,
        );
      case TripAction.noShow || TripAction.cancel:
        return TextButton(
          style: TextButton.styleFrom(foregroundColor: cc.error),
          onPressed: press,
          child: Text(tripActionText(a)),
        );
      default:
        return TextButton(onPressed: press, child: Text(tripActionText(a)));
    }
  }

  /// The detail rows (5.4.1): when and where, the flight, vehicle and
  /// passengers, the driver, the company and the booking, then the notes
  /// on an older line, a guessed zone and a moved trip.
  List<Widget> _facts(TripView t) {
    final day = t.day;
    final clock = t.clock;
    final at = t.pickupAt;
    final open = t.step.isOpen;
    String pickup;
    if (day == null) {
      pickup = open ? tripMissingText(TripFact.day) : '—';
    } else if (clock == null) {
      pickup = '${shortDate(day)}, '
          '${t.timeWords.isEmpty ? 'time not set' : t.timeWords}';
    } else {
      pickup = '${shortDate(day)}, $clock, ${t.zone.word} time';
      if (t.zone != OpsZone.sa && at != null) {
        final saDay = OpsDay.ofInstant(at, OpsZone.sa.offsetHours);
        pickup += ' (${shortDate(saDay)}, '
            '${clockOf(at, OpsZone.sa.offsetHours)} Saudi time)';
      }
    }
    final f = t.line.fields;
    final airport = '${f['airport'] ?? ''}'.trim();
    final terminal = '${f['terminal'] ?? ''}'.trim();
    final terminalText = terminal.isEmpty
        ? ''
        : RegExp(r'^\d+[A-Za-z]?$').hasMatch(terminal)
            ? 'Terminal $terminal'
            : terminal;
    final airportRow = [airport, terminalText].where((s) => s.isNotEmpty).join(' · ');
    final flight = t.flightRow.isEmpty ? 'None' : t.flightRow;
    final n = t.passengers;
    final warn = TextStyle(fontWeight: FontWeight.w600, color: cc.warning);
    final Widget driver;
    if (t.driverName.isNotEmpty) {
      driver = DetailRow(
          'Driver',
          t.driverPhone.isEmpty
              ? '${t.driverName} · phone not entered'
              : '${t.driverName} · ${t.driverPhone}');
    } else if (t.driverPhoneOnly) {
      driver = OpsDetailRow('Driver', '${t.driverPhone} · name not entered',
          valueStyle: warn);
    } else if (t.step.isOpen) {
      driver = OpsDetailRow('Driver', 'None yet', valueStyle: warn);
    } else {
      // Closed with no driver: the card's and the table's muted words
      // (1.9).
      driver = OpsDetailRow('Driver', 'No driver was assigned',
          valueStyle: TextStyle(color: cc.textTertiary));
    }
    final r = t.rescheduledFrom;
    final muted =
        AppType.bodySmall(color: cc.textTertiary).copyWith(fontSize: 12);
    Widget fact(String label, String value, TripFact f) =>
        open && t.missing.contains(f)
            ? OpsDetailRow(label, tripMissingText(f), valueStyle: warn)
            : DetailRow(label, value.isEmpty ? '—' : value);
    return [
      if (open && day == null)
        OpsDetailRow('Pick-up', pickup, valueStyle: warn)
      else
        DetailRow('Pick-up', pickup),
      DetailRow('Drop-off',
          t.dropoffText == null ? 'Not set' : 'about ${t.dropoffText}'),
      DetailRow('From', t.from.isEmpty ? '—' : t.from),
      DetailRow('To', t.to.isEmpty ? '—' : t.to),
      fact('Route', t.route, TripFact.route),
      DetailRow('Flight', flight),
      DetailRow('Airport and terminal', airportRow.isEmpty ? '—' : airportRow),
      fact('Vehicle', t.vehicle, TripFact.vehicle),
      DetailRow('Passengers',
          n == null ? tripLead(t) : '${tripLead(t)} · $n'),
      if (t.names.length > 1) DetailRow('Names', t.names.join('\n')),
      if (t.partyLine.isNotEmpty)
        DetailRow(t.booking.isB2b ? 'Agent' : 'Customer',
            t.booking.customerName.trim()),
      driver,
      if (t.driverNameRemoved)
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.xs),
          child: Text('${t.removedDriverName} was removed by a booking edit.',
              style: AppType.bodySmall(color: cc.warning)
                  .copyWith(fontSize: 12)),
        ),
      DetailRow('Transport company',
          t.line.supplierName.trim().isEmpty ? '—' : t.line.supplierName.trim()),
      DetailRow('Company reference',
          t.line.supplierRef.trim().isEmpty ? 'None yet' : t.line.supplierRef.trim()),
      DetailRow('Status with the company', t.line.status.label),
      DetailRow('Booking', '${t.booking.number} · ${t.booking.stage.label}'),
      if (t.invoice.isNotEmpty) DetailRow('Invoice', t.invoice),
      if (t.words.isNotEmpty) DetailRow('On the invoice', t.words),
      if (t.dayFromWords) ...[
        const SizedBox(height: AppSpace.sm),
        Text(
            'The day is read in the words of the invoice. The voucher does '
            'not print it until the booking has it.',
            style: muted),
      ],
      if (!t.clockFromText && clock != null) ...[
        const SizedBox(height: AppSpace.sm),
        Text(
            'Time as printed on the voucher. This trip was saved before 8 Dec '
            '2026, so the board reads that time as ${t.zone.word} time.',
            style: muted),
      ],
      if (t.zoneSource == 'default') ...[
        const SizedBox(height: AppSpace.sm),
        Text(
            'Saudi time is a guess: no airport and no known place was found '
            'on this trip. Fill in the Airport field on the booking so the '
            'board and the alert use the right clock.',
            style: muted),
      ],
      if (r != null && day != null) ...[
        const SizedBox(height: AppSpace.sm),
        Text(
            'Marked ${r.step.label.toLowerCase()} on '
            '${shortDate(r.day, weekday: false)} before the trip was moved to '
            '${shortDate(day, weekday: false)} on the booking. The board '
            'starts it again from ${t.step.label}.',
            style: muted),
      ],
    ];
  }

  /// `Day, time and vehicle not entered`.
  static String _missingWords(TripView t) {
    final words = [
      for (final f in t.missing)
        switch (f) {
          TripFact.day => 'day',
          TripFact.time => 'time',
          TripFact.route => 'route',
          TripFact.vehicle => 'vehicle',
          TripFact.passengers => 'passengers',
        },
    ];
    final said = words.length == 1
        ? words.single
        : '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}';
    return '${said[0].toUpperCase()}${said.substring(1)} not entered';
  }

  /// The latest note as a block, then the earlier ones as small lines.
  List<Widget> _notes(TripView t, DateTime now) {
    final latest = t.ops.latestNote;
    if (latest == null) return const [];
    final earlier = [
      for (final n in t.ops.notes)
        if (!identical(n, latest)) n,
    ]..sort((a, b) {
        final x = a.at, y = b.at;
        if (x == null && y == null) return 0;
        if (x == null) return 1;
        if (y == null) return -1;
        return y.compareTo(x);
      });
    final small =
        AppType.bodySmall(color: cc.textSecondary).copyWith(fontSize: 12);
    return [
      const SizedBox(height: AppSpace.smd),
      OpsNoteBlock(
        headline: latest.headline,
        text: latest.text,
        stamp: tripNoteStamp(latest, now),
      ),
      if (earlier.isNotEmpty) ...[
        const SizedBox(height: AppSpace.sm),
        Text('Earlier notes',
            style: AppType.bodySmall(color: cc.textTertiary)
                .copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
        for (final n in earlier)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xs),
            child: Text(
              [
                if (n.at != null) stampWhen(n.at!, now, OpsZone.sa),
                n.text.isEmpty ? n.headline : '${n.headline} — ${n.text}',
                shortName(n.byName, n.by),
              ].join(' · '),
              style: small,
            ),
          ),
      ],
    ];
  }

  /// Why the machine left a trip standing although its invoice no longer has
  /// it, or says something else, in the words of Hotel check-ins.
  List<Widget> _invoiceWords(TripView t) {
    final words = t.mismatch.isEmpty ? null : t.link?.keptWords('transfer');
    if (words == null) return const [];
    return [
      const SizedBox(height: AppSpace.smd),
      Text(words,
          style: AppType.bodySmall(color: cc.textSecondary)
              .copyWith(fontSize: 12.5)),
    ];
  }

  /// Why a Cancelled or Declined trip offers no Undo (2.2, Y11).
  List<Widget> _closedWords(TripView t) {
    String? words;
    if (t.step == TripStep.declined) {
      words = 'The supplier declined this service. Change it on the booking.';
    } else if (t.step == TripStep.cancelled &&
        t.booking.stage != BookingStage.cancelled &&
        !boardCancelUndoable(t.booking, t.line, t.ops)) {
      words = t.ops.latestAction('cancel') == null
          ? t.link?.selfCancelWords('transfer') ??
              (t.reasonText.isEmpty
                  ? 'Cancelled on the booking. Change it there.'
                  : null)
          : 'The booking was changed after this cancel, so the board cannot '
              'undo it safely. Change it on the booking.';
    }
    if (words == null) return const [];
    return [
      const SizedBox(height: AppSpace.smd),
      Text(words,
          style: AppType.bodySmall(color: cc.textSecondary)
              .copyWith(fontSize: 12.5)),
    ];
  }

  /// The board's presses and what the booking's history says of this trip,
  /// newest first: `<when> · <what> · <who>`, the reason or the changes
  /// under it. The entries are read once, when the window opens; the
  /// presses show even when that read fails.
  List<Widget> _history(TripView t, DateTime now) {
    final read =
        ref.watch(tripTimelineProvider((t.booking.number, t.line.id)));
    final staff = ref.watch(staffListProvider).value ?? const <StaffMember>[];
    final entries = <({DateTime? at, String what, String who, List<String> more})>[
      for (final e in read.value ?? const <StayTimelineEntry>[])
        (at: e.at, what: e.what, who: stayWho(e, staff), more: e.lines),
      for (final e in t.ops.history)
        if (_historyPhrase(e) case final String phrase)
          (
            at: e.at,
            what: phrase,
            who: shortName(e.byName, e.by),
            more: [if (e.reason.isNotEmpty) e.reason],
          ),
    ]..sort((a, b) {
        final x = a.at, y = b.at;
        if (x == null && y == null) return 0;
        if (x == null) return 1;
        if (y == null) return -1;
        return y.compareTo(x);
      });
    final small = AppType.bodySmall(color: cc.textTertiary);
    return [
      if (read.hasError) ...[
        Text('The changes made on the booking could not be loaded.',
            style: small.copyWith(fontSize: 12, color: cc.warning)),
        const SizedBox(height: AppSpace.xs2),
      ] else if (entries.isEmpty)
        Text(
            read.isLoading ? 'Loading…' : 'No changes from the board yet.',
            style: small.copyWith(fontSize: 12.5)),
      for (final e in entries)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.xs2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                [
                  if (e.at case final DateTime at)
                    stampWhen(at, now, OpsZone.sa),
                  e.what,
                  if (e.who.isNotEmpty) e.who,
                ].join(' · '),
                style: AppType.bodySmall(color: cc.textPrimary)
                    .copyWith(fontSize: 12.5),
              ),
              for (final line in e.more)
                Text(line, style: small.copyWith(fontSize: 12)),
            ],
          ),
        ),
    ];
  }
}

// ── Assign, change or name the driver ─────────────────────────────────

/// What the driver dialog is for (5.4.2).
enum DriverDialogMode {
  /// A Requested trip: `Assign a driver`.
  assign,

  /// A trip with a named driver: `Change the driver`.
  change,

  /// A trip with a driver phone and no name (C9): `Add the driver's
  /// name`.
  name,
}

/// The mode a trip's driver dialog opens in.
DriverDialogMode driverDialogModeOf(TripView t) => t.step == TripStep.requested
    ? DriverDialogMode.assign
    : t.driverPhoneOnly
        ? DriverDialogMode.name
        : DriverDialogMode.change;

/// Opens the dialog that assigns, changes or names [trip]'s driver
/// (5.4.2, ideal width 560).
Future<void> showAssignDriverDialog(BuildContext context, TripView trip) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AssignDriverDialog(trip: trip),
    );

/// The driver dialog: the saved drivers, the recent ones, and a new
/// driver typed in. Every choice carries a phone (S9).
class AssignDriverDialog extends ConsumerStatefulWidget {
  const AssignDriverDialog({super.key, required this.trip});

  final TripView trip;

  @override
  ConsumerState<AssignDriverDialog> createState() => _AssignDriverDialogState();
}

class _AssignDriverDialogState extends ConsumerState<AssignDriverDialog> {
  final _search = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _vehicle = TextEditingController();

  /// The chosen option: `<source>|<name>|<phone digits>`.
  String? _chosen;
  bool _addToSaved = true;
  bool _saving = false;
  bool _prepared = false;
  String? _error;

  late final DriverDialogMode _mode = driverDialogModeOf(widget.trip);

  @override
  void dispose() {
    _search.dispose();
    _name.dispose();
    _phone.dispose();
    _vehicle.dispose();
    super.dispose();
  }

  static String _idOf(DriverChoice c) =>
      '${c.source.name}|${normName(c.name)}|${phoneDigits(c.phone)}';

  bool get _typing =>
      _name.text.trim().isNotEmpty ||
      _phone.text.trim().isNotEmpty ||
      _vehicle.text.trim().isNotEmpty;

  void _choose(DriverOption o) => setState(() {
        _chosen = _idOf(o.choice);
        _name.clear();
        _phone.clear();
        _vehicle.clear();
        _error = null;
      });

  void _typed(String _) {
    if (_chosen != null || _error != null) {
      setState(() {
        if (_typing) _chosen = null;
        _error = null;
      });
    }
  }

  /// Name mode opens with the stored phone in `Phone *`, or with the
  /// saved or recent driver of the same phone chosen instead (5.4.2).
  void _prepare(List<DriverOption> options) {
    if (_prepared) return;
    _prepared = true;
    if (_mode != DriverDialogMode.name) return;
    final digits = phoneDigits(widget.trip.driverPhone);
    for (final o in options) {
      if (phoneDigits(o.choice.phone) == digits) {
        _chosen = _idOf(o.choice);
        return;
      }
    }
    _phone.text = widget.trip.driverPhone;
  }

  Future<void> _submit(List<DriverOption> options, bool owner) async {
    final t = widget.trip;
    DriverChoice? choice;
    var typed = false;
    for (final o in options) {
      if (_idOf(o.choice) == _chosen) choice = o.choice;
    }
    if (choice == null) {
      final name = _name.text.trim();
      final phone = _phone.text.trim();
      final vehicle = _vehicle.text.trim();
      String? error;
      if (!_typing) {
        error = 'Choose a driver, or write a new one.';
      } else if (!isDriverName(name)) {
        error = "Write the driver's name.";
      } else if (!hasDriverPhone(phone)) {
        error = 'Write a phone number with at least 7 digits.';
      }
      if (error != null) {
        setState(() => _error = error);
        return;
      }
      choice = DriverChoice(name: name, phone: phone, vehicle: vehicle);
      typed = true;
    }
    final picked = choice;
    final writer = ref.read(opsWriterProvider);
    final action = _mode == DriverDialogMode.assign
        ? TripAction.assignDriver
        : TripAction.changeDriver;
    final success = switch (_mode) {
      DriverDialogMode.assign => 'Driver assigned · ${picked.name}',
      DriverDialogMode.change => 'Driver changed · ${picked.name}',
      DriverDialogMode.name => 'Driver name saved · ${picked.name}',
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await runBoardPress(
      context,
      () => writer.run(tripCommand(t, action, driver: picked)),
      success: success,
    );
    if (!mounted) return;
    if (!ok) {
      setState(() => _saving = false);
      return;
    }
    if (owner && typed && _addToSaved) {
      await runBoardPress(
        context,
        () => writer.editDrivers(AddDriver(SavedDriver(
            id: '',
            name: picked.name,
            phone: picked.phone,
            vehicle: picked.vehicle))),
        success: 'Saved to the drivers list',
        denied: 'Only the owner can change the saved drivers.',
      );
      if (!mounted) return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.trip;
    final now = ref.watch(opsClockProvider)();
    final todaySa = saudiToday(now);
    final ops = ref
        .watch(opsBookingsProvider((_boardKey(ref, now), Department.transport)))
        .value;
    final saved =
        ref.watch(transportDriversProvider).value ?? const <SavedDriver>[];
    final owner = isOwnerLogin(ref.watch(staffSelfProvider).value);
    final all = ops?.all ?? const <ConfirmedBooking>[];
    final boardDay = t.boardDay;
    final dayTrips = boardDay == null ? const <TripView>[] : tripsOn(all, boardDay);
    final everyOption = driverOptions(
        saved: saved, bookings: all, dayTrips: dayTrips, forTrip: t);
    _prepare(everyOption);
    final options = _search.text.trim().isEmpty
        ? everyOption
        : driverOptions(
            saved: saved,
            bookings: all,
            dayTrips: dayTrips,
            forTrip: t,
            query: _search.text);
    final savedOptions = [
      for (final o in options)
        if (o.choice.source == DriverSource.saved) o,
    ];
    final recentOptions = [
      for (final o in options)
        if (o.choice.source == DriverSource.recent) o,
    ];
    final anySaved = everyOption.any((o) => o.choice.source == DriverSource.saved);
    final title = switch (_mode) {
      DriverDialogMode.assign => 'Assign a driver',
      DriverDialogMode.change => 'Change the driver',
      DriverDialogMode.name => "Add the driver's name",
    };
    final button = switch (_mode) {
      DriverDialogMode.assign => 'Assign driver',
      DriverDialogMode.change => 'Change driver',
      DriverDialogMode.name => 'Save driver',
    };
    // The day words name the board day, unless the local clock falls on
    // another date (a Pakistan or UAE pick-up just after its midnight):
    // that clock then carries its own date, as on the card (3.1.7, C10).
    final local = t.day;
    final board = t.boardDay ?? local;
    final String? dayText = board == null
        ? null
        : local != null && local != board
            ? shortDate(local)
            : dayWords(board, todaySa);
    final eyebrow = AppType.eyebrow();
    // The driver fields take the focus when the dialog opens (5.10): the
    // search when the list is long enough to have one, else the new
    // driver's name.
    final searching = everyOption.length > 8;
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title),
          const SizedBox(height: AppSpace.xs),
          Text(
            [
              t.clock ?? tripTimeWords(t),
              tripRouteLine(t),
              ?dayText,
            ].join(' · '),
            style: AppType.bodySmall(color: cc.textTertiary),
          ),
          if (_mode == DriverDialogMode.name) ...[
            const SizedBox(height: AppSpace.xs),
            Text(
              'The phone ${t.driverPhone} is on this trip. Choose the driver '
              'it belongs to, or write the name.',
              style: AppType.bodySmall(color: cc.textSecondary),
            ),
          ],
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 560),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (searching) ...[
                TextField(
                  controller: _search,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Search drivers',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: AppSpace.smd),
              ],
              Text('SAVED DRIVERS', style: eyebrow),
              const SizedBox(height: AppSpace.xs),
              if (!anySaved) ...[
                Text('No saved drivers yet. The owner keeps this list.',
                    style: AppType.bodySmall(color: cc.textTertiary)),
                if (owner)
                  TextButton(
                    onPressed: () => showManageDriversDialog(context),
                    child: const Text('Manage drivers'),
                  ),
              ] else
                for (final o in savedOptions) _option(o),
              if (recentOptions.isNotEmpty) ...[
                const SizedBox(height: AppSpace.smd),
                Text('RECENT DRIVERS', style: eyebrow),
                const SizedBox(height: AppSpace.xs),
                for (final o in recentOptions) _option(o),
              ],
              const SizedBox(height: AppSpace.smd),
              Text('NEW DRIVER', style: eyebrow),
              const SizedBox(height: AppSpace.sm),
              TextField(
                controller: _name,
                autofocus: !searching,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Driver name *'),
                onChanged: _typed,
              ),
              const SizedBox(height: AppSpace.sm),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-() ]')),
                ],
                decoration: const InputDecoration(labelText: 'Phone *'),
                onChanged: _typed,
              ),
              const SizedBox(height: AppSpace.sm),
              TextField(
                controller: _vehicle,
                decoration:
                    const InputDecoration(labelText: 'Vehicle (optional)'),
                onChanged: _typed,
              ),
              if (owner)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _addToSaved,
                  onChanged: (v) => setState(() => _addToSaved = v ?? false),
                  title: const Text('Also add to saved drivers'),
                ),
              if (_error != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text(_error!, style: AppType.bodySmall(color: cc.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Go back'),
        ),
        FilledButton(
          onPressed: _saving ? null : () => _submit(everyOption, owner),
          child: Text(_saving ? 'Saving…' : button),
        ),
      ],
    );
  }

  Widget _option(DriverOption o) {
    final c = o.choice;
    final selected = _chosen == _idOf(c);
    final clocks = [
      for (final x in o.tripsThatDay)
        if (x.clock != null) x.clock!,
    ];
    final k = o.tripsThatDay.length;
    final busy = o.busyAt;
    final muted = AppType.bodySmall(color: cc.textTertiary).copyWith(fontSize: 12.5);
    return ListTile(
      key: ValueKey('driver-option-${_idOf(c)}'),
      contentPadding: EdgeInsets.zero,
      selected: selected,
      leading: Icon(selected
          ? Icons.radio_button_checked
          : Icons.radio_button_unchecked),
      title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text([c.phone, if (c.vehicle.isNotEmpty) c.vehicle].join(' · '),
              style: muted),
          if (k > 0)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    clocks.isEmpty
                        ? '${_plural(k, 'trip')} that day'
                        : '${_plural(k, 'trip')} that day · ${clocks.join(', ')}',
                    style: muted,
                  ),
                  if (busy != null)
                    OpsFlag('Busy at $busy', tone: OpsTone.amber),
                ],
              ),
            ),
        ],
      ),
      onTap: () => _choose(o),
    );
  }
}
