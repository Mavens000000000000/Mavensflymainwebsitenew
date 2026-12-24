/// One trip on the Transport dispatch board: the card (design 5.3.1),
/// and the small pieces the board's list, timeline and dialogs share
/// with it (the step chip, the clock label, the route line, the stamp
/// and its tooltip, the words of each press).
///
/// Presentation only. Every rule (the step, the chip, the button a trip
/// offers, the stamp) is the board logic's (trip_logic.dart); a card
/// reads a [TripView] and never a line's `fields`.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../widgets/admin_ui.dart';
import '../widgets/console_components.dart';
import 'ops_model.dart';
import 'ops_time.dart';
import 'ops_ui.dart';
import 'trip_logic.dart';

/// What every trip widget of the board needs from the section around
/// it: the layout decided once from W (5.1), the clock, the login's
/// right to press, the staff names for the stamps, and what opening a
/// trip and pressing its button do.
@immutable
class TripBoardEnv {
  const TripBoardEnv({
    required this.layout,
    required this.now,
    required this.todaySa,
    required this.canEdit,
    required this.namesByEmail,
    required this.onOpen,
    required this.onAction,
  });

  final OpsLayout layout;

  /// The board's "now" (opsClockProvider), refreshed every 30 seconds.
  final DateTime now;

  /// Today in Saudi Arabia, the transport board's calendar.
  final OpsDay todaySa;

  /// `bookings.update`: without it the board is view only.
  final bool canEdit;

  /// Staff address to name, for `Booking made by …` stamps.
  final Map<String, String> namesByEmail;

  /// Opens the trip dialog.
  final void Function(TripView t) onOpen;

  /// Runs a card or row button: `Assign driver` opens the Assign dialog,
  /// the movement steps write at once (5.3.1).
  final Future<void> Function(TripView t, TripAction a) onAction;
}

// ── Shared words and pieces ───────────────────────────────────────────

String _plural(num n, String one) => n == 1 ? '1 $one' : '$n ${one}s';

/// `6 passengers`, `1 passenger`, or '' when the count is unknown.
String tripPassengerWords(TripView t) {
  final n = t.passengers;
  return n == null ? '' : _plural(n, 'passenger');
}

/// The lead passenger, `—` when the booking has no customer name.
String tripLead(TripView t) => t.leadPassenger.isEmpty ? '—' : t.leadPassenger;

/// What stands where the clock would when there is none: the words that
/// were entered for it (`after Zuhr`), else `Time not set`.
String tripTimeWords(TripView t) =>
    t.timeWords.isEmpty ? 'Time not set' : t.timeWords;

/// What stands where the flight would when no airport is named. Only two
/// places say that a trip goes from a hotel to a hotel; a route (`Makkah
/// ziyarat`) does not.
String tripNoFlightText(TripView t) => t.from.isEmpty && t.to.isEmpty
    ? 'No flight'
    : 'Hotel to hotel · no flight';

/// The amber words of a fact nobody entered yet.
String tripMissingText(TripFact f) => switch (f) {
      TripFact.day => 'Day not entered',
      TripFact.time => 'Time not entered',
      TripFact.route => 'Route not entered',
      TripFact.vehicle => 'Vehicle not entered',
      TripFact.passengers => 'Passengers not entered',
    };

/// `<from> › <to>`, a missing side shown as `—`; the route as typed when
/// both places are empty; `—` when there is nothing at all (1.9).
String tripRouteLine(TripView t) {
  if (t.from.isEmpty && t.to.isEmpty) return t.route.isEmpty ? '—' : t.route;
  return '${t.from.isEmpty ? '—' : t.from} › ${t.to.isEmpty ? '—' : t.to}';
}

/// The label above a card's time (1.9): `Pick-up` in Saudi time,
/// `Pick-up · Pakistan time` or `Pick-up · UAE time` elsewhere, and the
/// local date added when the voucher day is not the board day
/// (`Pick-up · Pakistan time · Wed 9 Dec`, 3.1.7).
String tripPickupLabel(TripView t) {
  final day = t.day;
  return [
    'Pick-up',
    if (t.zone != OpsZone.sa) '${t.zone.word} time',
    if (day != null && t.boardDay != null && day != t.boardDay)
      shortDate(day),
  ].join(' · ');
}

/// The colour of a column, a chip in the legend or the step chip of a
/// trip (2.1).
OpsTone tripStepTone(TripStep s) => switch (s) {
      TripStep.requested => OpsTone.amber,
      TripStep.driverAssigned => OpsTone.grey,
      TripStep.onTheWay || TripStep.pickedUp => OpsTone.blue,
      TripStep.dropped || TripStep.completed => OpsTone.green,
      TripStep.cancelled || TripStep.noShow || TripStep.declined =>
        OpsTone.red,
    };

/// The console's chip for a step (2.1): amber Requested, grey Driver
/// assigned, blue On the way and Picked up, green Dropped and
/// Completed, red Cancelled, No-show and Declined. [text] replaces the
/// step's own label (the legend's `1 Requested`).
Widget tripStepChip(TripStep s, {String? text}) {
  final label = text ?? s.label;
  return switch (s) {
    TripStep.requested => StatusChip.followUp(label),
    TripStep.driverAssigned => StatusChip.draft(label),
    TripStep.onTheWay || TripStep.pickedUp => StatusChip.sent(label),
    TripStep.dropped || TripStep.completed => StatusChip.confirmed(label),
    TripStep.cancelled || TripStep.noShow || TripStep.declined =>
      StatusChip.cancelled(label),
  };
}

/// The board logic's chip tone as the shared widgets' tone.
OpsTone tripChipTone(ChipTone t) => switch (t) {
      ChipTone.amber => OpsTone.amber,
      ChipTone.grey => OpsTone.grey,
      ChipTone.blue => OpsTone.blue,
    };

/// The time chip of design 3.2 as a sentence-case flag, read out in
/// full words.
Widget tripChipFlag(TripChip c) => OpsFlag(
      c.text,
      tone: tripChipTone(c.tone),
      icon: Icons.schedule,
      semanticsLabel: c.spoken,
    );

/// The words on the button of a press.
String tripActionText(TripAction a) => switch (a) {
      TripAction.assignDriver => 'Assign driver',
      TripAction.changeDriver => 'Change driver',
      TripAction.removeDriver => 'Remove driver',
      TripAction.markOnTheWay => 'Mark on the way',
      TripAction.markPickedUp => 'Mark picked up',
      TripAction.markDropped => 'Mark dropped',
      TripAction.markCompleted => 'Mark completed',
      TripAction.backToDriverAssigned => 'Back to Driver assigned',
      TripAction.backToOnTheWay => 'Back to On the way',
      TripAction.backToPickedUp => 'Back to Picked up',
      TripAction.backToDropped => 'Back to Dropped',
      TripAction.noShow => 'Mark no-show',
      TripAction.undoNoShow => 'Undo no-show',
      TripAction.cancel => 'Cancel trip',
      TripAction.undoCancel => 'Undo cancel',
      TripAction.addNote => 'Add a note',
    };

/// The snackbar of a movement step: `Marked on the way · 14:15`, in
/// Saudi time at the press (5.3.1). Null for every other press.
String? tripMoveSuccess(TripAction a, DateTime pressedAt) {
  final clock = clockOf(pressedAt, OpsZone.sa.offsetHours);
  return switch (a) {
    TripAction.markOnTheWay => 'Marked on the way · $clock',
    TripAction.markPickedUp => 'Marked picked up · $clock',
    TripAction.markDropped => 'Marked dropped · $clock',
    TripAction.markCompleted => 'Marked completed · $clock',
    _ => null,
  };
}

/// What a screen reader hears for a trip's button:
/// `Assign driver for the 16:00 trip of Tariq Mahmood` (5.3.1).
String tripActionSpoken(TripView t, TripAction a) {
  final clock = t.clock;
  final trip = clock == null ? 'the trip' : 'the $clock trip';
  return '${tripActionText(a)} for $trip of ${tripLead(t)}';
}

/// A text with `›` and `·` said in words: they are never read out.
String _spoken(String s) => s
    .replaceAll(' › ', ' to ')
    .replaceAll('›', ' to ')
    .replaceAll(' · ', ', ')
    .replaceAll('·', ', ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// The one sentence a screen reader hears for a card (5.3.1):
/// `16:00 pick-up, Jeddah Airport to Makkah, Al Safa Heights. Requested,
/// no driver assigned. Starts in 1 hour 40 minutes. Tariq Mahmood, 6
/// passengers. Booking MF-BKG-261208-123456. Press to open.`
String tripSpokenSummary(TripView t, DateTime now) {
  final clock = t.clock;
  final day = t.day;
  // L8 a: the same date words as the visible label (C10).
  final date = day != null && t.boardDay != null && day != t.boardDay
      ? ', ${shortDate(day)}'
      : '';
  final when = clock == null
      ? tripTimeWords(t)
      : t.zone == OpsZone.sa
          ? '$clock pick-up$date'
          : '$clock pick-up, ${t.zone.word} time$date';
  final route = t.from.isEmpty && t.to.isEmpty
      ? _spoken(t.route)
      : [
          if (t.from.isNotEmpty) _spoken(t.from),
          if (t.to.isNotEmpty) _spoken(t.to),
        ].join(' to ');
  final driver = t.driverName.isNotEmpty
      ? hasDriverPhone(t.driverPhone)
          ? ', driver ${t.driverName}, phone ${t.driverPhone}'
          : ', driver ${t.driverName}'
      : t.driverPhoneOnly
          ? ', driver phone ${t.driverPhone}'
          : t.step == TripStep.requested
              ? ', no driver assigned'
              : '';
  final chip = tripChip(t, now);
  final pax = tripPassengerWords(t);
  final lead = t.leadPassenger;
  final who = [
    if (lead.isNotEmpty) lead,
    if (pax.isNotEmpty) pax,
    if (t.partyLine.isNotEmpty) t.partyLine,
  ].join(', ');
  final parts = [
    route.isEmpty ? when : '$when, $route',
    '${t.step.label}$driver',
    if (chip != null) chip.spoken,
    if (who.isNotEmpty) who,
    if (t.day == null) tripMissingText(TripFact.day),
    if (t.mismatch.isNotEmpty) t.mismatch,
    'Booking ${t.booking.number}',
    'Press to open',
  ];
  return '${parts.join('. ')}.';
}

/// The stamp under a card's booking number (3.3.4) and the instant its
/// time came from, for the tooltip of 1.9 (Y20): the newest history
/// entry's `at` for `<verb> by …`, `createdAt` for `Booking made by …`,
/// `cancellation.at` for `Booking cancelled by … · …`; null for the
/// step's own words and `Rescheduled since …`.
({String text, DateTime? at}) tripStampWithInstant(TripView t,
    {required DateTime now, required Map<String, String> namesByEmail}) {
  final text = tripStamp(t, now: now, namesByEmail: namesByEmail);
  if (t.rescheduledFrom != null || text.isEmpty) return (text: text, at: null);
  final last = t.ops.lastChange;
  final lastAt = last?.at;
  if (last != null &&
      lastAt != null &&
      last.to == t.step.id &&
      text.endsWith(' · ${stampWhen(lastAt, now, OpsZone.sa)}') &&
      !text.startsWith('Booking ')) {
    return (text: text, at: lastAt);
  }
  final created = t.booking.createdAt;
  if (text.startsWith('Booking made by ') && created != null) {
    return (text: text, at: created);
  }
  final cancelAt = t.booking.cancellation.at;
  if (text.startsWith('Booking cancelled by ') &&
      text.contains(' · ') &&
      cancelAt != null) {
    return (text: text, at: cancelAt);
  }
  return (text: text, at: null);
}

/// A stamp line with its full-form tooltip when it names a moment.
Widget tripStampText(TripView t,
    {required DateTime now,
    required Map<String, String> namesByEmail,
    required TextStyle style}) {
  final s = tripStampWithInstant(t, now: now, namesByEmail: namesByEmail);
  if (s.text.isEmpty) return const SizedBox.shrink();
  final text = Text(s.text, style: style);
  final at = s.at;
  if (at == null) return text;
  return Tooltip(message: fullStamp(at, OpsZone.sa), child: text);
}

/// The note stamp `Sana K. · 13:50`, in Saudi time (Y41).
String tripNoteStamp(OpsNote n, DateTime now) {
  final who = shortName(n.byName, n.by);
  final at = n.at;
  return at == null ? who : '$who · ${stampWhen(at, now, OpsZone.sa)}';
}

/// How a trip and its invoice disagree: red when the invoice no longer has
/// the trip, amber when it says something else, as on Hotel check-ins. The
/// words may be long, so they wrap where an [OpsFlag] would shrink them.
class TripMismatchFlag extends StatelessWidget {
  const TripMismatchFlag(this.trip, {super.key});

  final TripView trip;

  @override
  Widget build(BuildContext context) {
    final color = opsToneColor(trip.sold ? OpsTone.amber : OpsTone.red);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(Icons.receipt_long_outlined, size: 12, color: color),
          ),
          const SizedBox(width: AppSpace.xs2),
          Flexible(
            child: Text(
              trip.mismatch,
              style: AppType.bodySmall(color: color).copyWith(
                  fontSize: 12, height: 1.35, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// The amber block of a trip that has no driver (5.3.1): `No driver
/// assigned`, with the name a booking edit removed on a second line
/// (S10).
class TripNoDriverBlock extends StatelessWidget {
  const TripNoDriverBlock({super.key, required this.trip, this.fontSize = 12.5});

  final TripView trip;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final amber = cc.warning;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: amber.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_outlined, size: 16, color: amber),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('No driver assigned',
                    style: AppType.bodySmall(color: amber).copyWith(
                        fontSize: fontSize, fontWeight: FontWeight.w600)),
                if (trip.driverNameRemoved)
                  Text('${trip.removedDriverName} was removed by a booking edit',
                      style: AppType.bodySmall(color: amber)
                          .copyWith(fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The small copy button beside a driver's phone; on a phone it is a
/// 44 px tap target (5.10).
class TripCopyPhoneButton extends StatelessWidget {
  const TripCopyPhoneButton(
      {super.key, required this.phone, this.onPhone = false});

  final String phone;

  /// The phone arrangement (`OpsLayout.phone`).
  final bool onPhone;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Copy driver phone',
      visualDensity: onPhone ? VisualDensity.standard : VisualDensity.compact,
      constraints: onPhone
          ? const BoxConstraints(minWidth: 44, minHeight: 44)
          : const BoxConstraints(minWidth: 32, minHeight: 32),
      padding: EdgeInsets.zero,
      iconSize: 16,
      icon: Icon(Icons.copy, color: cc.textTertiary),
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: phone));
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Phone number copied.')));
      },
    );
  }
}

// ── The card ──────────────────────────────────────────────────────────

/// A trip card (design 5.3.1): the time and its chip, the route, the
/// flight, passengers, vehicle and driver, the latest note, the reason
/// of a closed trip, the booking number and the stamp, and the one
/// button of the trip's next step.
///
/// The card paints its ground on a [Material] with the [InkWell] inside
/// and draws its keyboard focus with [OpsFocusRing] (S12). Its
/// information part is ONE semantics node; the press button stays a
/// separate node after it (5.1.3).
///
/// [compact] is the lane sheet's card (5.2.4): the time, the route, the
/// passengers, the driver and the number, without the note, the reason
/// or a button.
class TripCard extends StatefulWidget {
  const TripCard({
    super.key,
    required this.trip,
    required this.env,
    this.compact = false,
  });

  final TripView trip;
  final TripBoardEnv env;
  final bool compact;

  @override
  State<TripCard> createState() => _TripCardState();
}

class _TripCardState extends State<TripCard> {
  bool _saving = false;

  Future<void> _press(TripAction a) async {
    final t = widget.trip;
    if (a == TripAction.assignDriver) {
      await widget.env.onAction(t, a);
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.env.onAction(t, a);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.trip;
    final env = widget.env;
    final layout = env.layout;
    final urgent = !widget.compact && tripIsUrgent(t, env.now);
    final action = widget.compact
        ? null
        : cardAction(t,
            canEdit: env.canEdit, now: env.now, todaySa: env.todaySa);
    final pad = layout.fullDetail
        ? 14.0
        : layout.phone
            ? 16.0
            : layout.fourColumns
                ? 12.0
                : 14.0;
    final radius = BorderRadius.circular(AppRadius.md);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          ...AppShadows.e1,
          if (urgent)
            BoxShadow(
                color: cc.warning.withValues(alpha: .12), spreadRadius: 3),
        ],
      ),
      child: OpsFocusRing(builder: (focused) {
        final shape = RoundedRectangleBorder(
          borderRadius: radius,
          side: focused
              ? BorderSide(color: cc.ink500, width: 2)
              : urgent
                  ? BorderSide(
                      color: cc.warning.withValues(alpha: .6), width: 1.5)
                  : BorderSide(color: cc.line),
        );
        return Material(
          key: ValueKey('trip-card-${t.key}'),
          color: cc.surface,
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: () => env.onOpen(t),
            child: Padding(
              padding: EdgeInsets.all(pad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    button: true,
                    label: tripSpokenSummary(t, env.now),
                    excludeSemantics: true,
                    child: _info(context),
                  ),
                  if (action != null) ...[
                    const SizedBox(height: AppSpace.smd),
                    _button(action),
                  ],
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _button(TripAction a) {
    final t = widget.trip;
    final label = Text(_saving ? 'Saving…' : tripActionText(a),
        maxLines: 1, semanticsLabel: tripActionSpoken(t, a));
    final onPressed = _saving ? null : () => _press(a);
    return swallowWhileSaving(
      saving: _saving,
      child: SizedBox(
        width: double.infinity,
        height: widget.env.layout.phone ? 44 : 40,
        child: a == TripAction.assignDriver
            ? FilledButton(onPressed: onPressed, child: label)
            : OutlinedButton(onPressed: onPressed, child: label),
      ),
    );
  }

  Widget _info(BuildContext context) {
    final t = widget.trip;
    final env = widget.env;
    final layout = env.layout;
    final detail = layout.phone
        ? 13.0
        : (layout.fourColumns && !layout.fullDetail)
            ? 12.0
            : 12.5;
    final chip = tripChip(t, env.now);
    final clock = t.clock;
    final struck = t.step == TripStep.cancelled;
    final note = t.ops.latestNote;
    final pills = [
      if (t.supplierPill.isNotEmpty) t.supplierPill,
      if (t.bookingPill.isNotEmpty) t.bookingPill,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // S08: the chip stays beside the time when both fit and moves
        // under it when they do not; it is never cut.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.start,
          spacing: AppSpace.sm,
          runSpacing: AppSpace.xs2,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(tripPickupLabel(t),
                    style: AppType.bodySmall(color: cc.textTertiary)
                        .copyWith(fontSize: 12)),
                if (clock != null)
                  Text(clock,
                      style: AppType.price(
                              color: struck ? cc.textTertiary : cc.textPrimary)
                          .copyWith(
                        decoration: struck ? TextDecoration.lineThrough : null,
                        decorationColor: cc.textTertiary,
                        decorationThickness: 2,
                      ))
                else
                  Text(tripTimeWords(t),
                      style: AppType.bodySmall(color: cc.warning).copyWith(
                          fontSize: 15, fontWeight: FontWeight.w600)),
              ],
            ),
            if (chip != null) tripChipFlag(chip),
          ],
        ),
        if (pills.isNotEmpty) ...[
          const SizedBox(height: AppSpace.xs2),
          Wrap(
            spacing: AppSpace.xs2,
            runSpacing: AppSpace.xs2,
            children: [
              for (final p in pills) StatusPill.tone(p, StatusTone.idle),
            ],
          ),
        ],
        if (t.mismatch.isNotEmpty) ...[
          const SizedBox(height: AppSpace.xs2),
          TripMismatchFlag(t),
        ],
        const SizedBox(height: AppSpace.sm2),
        _route(),
        const SizedBox(height: AppSpace.sm2),
        if (!widget.compact) ...[
          if (t.flightGap != FlightGap.unknown) ...[
            _flightRow(detail),
            const SizedBox(height: AppSpace.xs2),
          ],
        ],
        _detailRow(
          Icons.people_alt_outlined,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: tripLead(t),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (tripPassengerWords(t).isNotEmpty)
                    TextSpan(text: ' · ${tripPassengerWords(t)}'),
                ]),
                style: _detailStyle(detail),
              ),
              if (t.partyLine.isNotEmpty)
                Text(t.partyLine,
                    style: AppType.bodySmall(color: cc.textTertiary)
                        .copyWith(fontSize: detail)),
              if (!widget.compact) ?_missing(TripFact.passengers, detail),
            ],
          ),
        ),
        if (!widget.compact)
          if (t.vehicle.isNotEmpty ||
              (t.step.isOpen && t.missing.contains(TripFact.vehicle))) ...[
            const SizedBox(height: AppSpace.xs2),
            _detailRow(
                Icons.directions_car_outlined,
                _missing(TripFact.vehicle, detail) ??
                    Text(t.vehicle, style: _detailStyle(detail))),
          ],
        const SizedBox(height: AppSpace.xs2),
        _driver(detail),
        if (!widget.compact && note != null) ...[
          const SizedBox(height: AppSpace.sm2),
          OpsNoteBlock(
            headline: note.headline,
            text: note.text,
            stamp: tripNoteStamp(note, env.now),
          ),
        ],
        if (!widget.compact && t.reasonTitle.isNotEmpty) ...[
          const SizedBox(height: AppSpace.sm2),
          OpsReasonBlock(title: t.reasonTitle, text: t.reasonText),
        ],
        const SizedBox(height: AppSpace.smd),
        Container(height: 1, color: cc.line),
        const SizedBox(height: AppSpace.sm2),
        Text(t.booking.number,
            style: AppType.bodySmall(color: cc.textSecondary)
                .copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
        if (!widget.compact && t.invoice.isNotEmpty)
          Text(t.invoice,
              style: AppType.bodySmall(color: cc.textTertiary)
                  .copyWith(fontSize: 12)),
        if (!widget.compact)
          tripStampText(t,
              now: env.now,
              namesByEmail: env.namesByEmail,
              style: AppType.bodySmall(color: cc.textTertiary)
                  .copyWith(fontSize: 12)),
      ],
    );
  }

  TextStyle _detailStyle(double size) =>
      AppType.bodySmall(color: cc.textPrimary).copyWith(fontSize: size);

  /// The amber words of [f] while it is missing on an open trip, or null.
  Widget? _missing(TripFact f, double size) {
    final t = widget.trip;
    return t.step.isOpen && t.missing.contains(f)
        ? Text(tripMissingText(f),
            style: AppType.bodySmall(color: cc.warning)
                .copyWith(fontSize: size, fontWeight: FontWeight.w600))
        : null;
  }

  Widget _detailRow(IconData icon, Widget text, {Widget? trailing}) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 15, color: cc.textTertiary),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(child: text),
          ?trailing,
        ],
      );

  /// `<from> ›` / `<to>`, 14/600, each on at most two lines; one line of
  /// the typed route when both places are empty (1.9).
  Widget _route() {
    final t = widget.trip;
    final style = AppType.bodySmall(color: cc.textPrimary)
        .copyWith(fontSize: 14, fontWeight: FontWeight.w600, height: 1.43);
    Widget line(Widget text, String full) =>
        Tooltip(message: full, child: text);
    if (_missing(TripFact.route, 14) case final none?) return none;
    if (t.from.isEmpty && t.to.isEmpty) {
      final r = tripRouteLine(t);
      return line(
          Text(r, maxLines: 2, overflow: TextOverflow.ellipsis, style: style),
          r);
    }
    final from = t.from.isEmpty ? '—' : t.from;
    final to = t.to.isEmpty ? '—' : t.to;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        line(
          Text.rich(
            TextSpan(children: [
              TextSpan(text: from),
              TextSpan(
                  text: ' ›',
                  style: TextStyle(
                      color: cc.textTertiary, fontWeight: FontWeight.w500)),
            ]),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
          from,
        ),
        line(Text(to, maxLines: 2, overflow: TextOverflow.ellipsis, style: style),
            to),
      ],
    );
  }

  Widget _flightRow(double size) {
    final t = widget.trip;
    switch (t.flightGap) {
      case FlightGap.none:
        final row = t.flightRow;
        final cut = row.indexOf(' · ');
        final head = cut < 0 ? row : row.substring(0, cut);
        final tail = cut < 0 ? '' : row.substring(cut);
        return _detailRow(
          Icons.flight,
          Text.rich(
            TextSpan(children: [
              TextSpan(
                  text: head,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              if (tail.isNotEmpty) TextSpan(text: tail),
            ]),
            style: _detailStyle(size),
          ),
        );
      case FlightGap.noFlight:
        return _detailRow(
          t.from.isEmpty && t.to.isEmpty
              ? Icons.airplanemode_inactive
              : Icons.bed_outlined,
          Text(tripNoFlightText(t),
              style: AppType.bodySmall(color: cc.textTertiary)
                  .copyWith(fontSize: size)),
        );
      case FlightGap.unknown:
        return const SizedBox.shrink();
      case FlightGap.numberMissing:
        return Align(
          alignment: Alignment.centerLeft,
          child: OpsFlag('Flight number not entered yet',
              tone: OpsTone.amber, icon: Icons.warning_amber_outlined),
        );
    }
  }

  /// The driver (5.3.1, C9, S10): a named driver with the phone under
  /// it, a phone with no name and its amber flag, the amber block of a
  /// trip with no driver, or a quiet line for a closed trip that never
  /// had one.
  Widget _driver(double size) {
    final t = widget.trip;
    final phone = t.driverPhone;
    final onPhone = widget.env.layout.phone;
    if (t.driverName.isNotEmpty) {
      return _detailRow(
        Icons.person_outline,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(t.driverName,
                style: _detailStyle(size)
                    .copyWith(fontWeight: FontWeight.w600)),
            if (phone.isNotEmpty)
              Text(phone,
                  style: AppType.bodySmall(color: cc.textTertiary)
                      .copyWith(fontSize: size)),
          ],
        ),
        trailing: phone.isEmpty || widget.compact
            ? null
            : TripCopyPhoneButton(phone: phone, onPhone: onPhone),
      );
    }
    if (t.driverPhoneOnly) {
      // The phone and its copy button, then the amber flag on a line of
      // its own at the card's full width: squeezed between the icon and
      // the button, the longest flag shrank to two thirds of its size.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _detailRow(
            Icons.person_outline,
            Text(phone,
                style: _detailStyle(size)
                    .copyWith(fontWeight: FontWeight.w600)),
            trailing: widget.compact
                ? null
                : TripCopyPhoneButton(phone: phone, onPhone: onPhone),
          ),
          const SizedBox(height: AppSpace.xs),
          OpsFlag(
            t.driverNameRemoved
                ? 'Driver name removed by a booking edit'
                : "Add the driver's name",
            tone: OpsTone.amber,
          ),
        ],
      );
    }
    if (t.step.isOpen) return TripNoDriverBlock(trip: t, fontSize: size);
    return _detailRow(
      Icons.person_outline,
      Text('No driver was assigned',
          style: AppType.bodySmall(color: cc.textTertiary)
              .copyWith(fontSize: size)),
    );
  }
}
