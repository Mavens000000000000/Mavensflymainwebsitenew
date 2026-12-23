/// Hotel check-ins: the stay dialog, the left-early dialog and the early
/// check-out question (design 5.7), and [runStayAction], the one way a
/// stay press is made, from a row, a card or the dialog.
///
/// The stay dialog is live: it finds its stay by key in the same
/// bookings the board reads on every build, so a press made from it,
/// or by anyone else, shows at once, and its main button follows the
/// step (a stay nobody checked in on the Departures list is closed from
/// here in two presses, S13).
library;

import 'package:flutter/material.dart';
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
import 'hotel_stay_card.dart';
import 'ops_model.dart';
import 'ops_plan.dart';
import 'ops_press.dart';
import 'ops_sources.dart';
import 'ops_time.dart';
import 'ops_ui.dart';
import 'ops_writer.dart';
import 'stay_logic.dart';
import 'stay_reads.dart';

// ── Making a press ────────────────────────────────────────────────────

/// Makes the stay press [action] on [stay]: asks what the press needs
/// first (a reason, a leaving date, a note, or, for a check-out before
/// the booked day, the early check-out question), then writes it with
/// [runBoardPress]. [onBusy] hears when the write itself starts and
/// ends, so a button reads `Saving…` only then.
///
/// [context] must outlive the press (Y33): the board's, which a row, a
/// card and the stay dialog all pass, so a press still says how it went
/// when its row has left the list or its dialog was closed meanwhile.
/// [clock] is the board's clock; the Pakistan clock of the press goes
/// into `Checked in · 14:10` (Y29).
Future<void> runStayAction(
  BuildContext context, {
  required OpsWriter writer,
  required DateTime Function() clock,
  required StayView stay,
  required StayAction action,
  ValueChanged<bool>? onBusy,
}) async {
  final s = stay;
  Future<void> press(OpsCommand cmd, String success) async {
    if (!context.mounted) return;
    onBusy?.call(true);
    try {
      await runBoardPress(context, () => writer.run(cmd), success: success);
    } finally {
      onBusy?.call(false);
    }
  }

  String clockNow() => clockOf(clock(), OpsZone.pk.offsetHours);
  // Where an undo of a first mark lands: the supplier status decides
  // (Y9).
  final notMarked = s.line.status == ComponentStatus.confirmed
      ? StayStep.confirmed.label
      : StayStep.reserved.label;

  Future<void> withReason(String title, String message, String label,
      String success,
      {bool destructive = false}) async {
    final reason = await showOpsReasonDialog(context,
        title: title,
        message: message,
        actionLabel: label,
        destructive: destructive);
    if (reason == null || !context.mounted) return;
    await press(stayCommand(s, action, reason: reason), success);
  }

  switch (action) {
    case StayAction.checkIn:
      await press(stayCommand(s, StayAction.checkIn),
          'Checked in · ${clockNow()}');
    case StayAction.checkOut:
      final out = s.checkOut;
      final todayPk = pakistanToday(clock());
      if (out != null && todayPk < out) {
        final answer = await showEarlyCheckOutQuestion(
          context,
          checkOut: out,
          offerLeftEarly: stayActions(s, canEdit: true, todayPk: todayPk)
              .contains(StayAction.leftEarly),
        );
        if (answer == null || !context.mounted) return;
        if (answer == EarlyCheckOutAnswer.leftEarly) {
          await runStayAction(context,
              writer: writer,
              clock: clock,
              stay: s,
              action: StayAction.leftEarly,
              onBusy: onBusy);
          return;
        }
      }
      await press(stayCommand(s, StayAction.checkOut),
          'Checked out · ${clockNow()}');
    case StayAction.noShow:
      await withReason('Mark this stay as no-show?',
          'Use this when the guest did not arrive.', 'Mark no-show',
          'Marked no-show',
          destructive: true);
    case StayAction.cancel:
      await withReason(
          'Cancel this stay?',
          'The hotel line on booking ${s.booking.number} is marked '
              'Cancelled.',
          'Cancel stay',
          'Stay cancelled',
          destructive: true);
    case StayAction.leftEarly:
      final left = await showLeftEarlyDialog(context,
          stay: s, todayPk: pakistanToday(clock()));
      if (left == null || !context.mounted) return;
      await press(
          stayCommand(s, StayAction.leftEarly,
              reason: left.reason, leftOn: left.leftOn),
          'Marked left early');
    case StayAction.undoCheckIn:
      await withReason('Undo the check-in?',
          'The stay goes back to $notMarked.', 'Undo check-in',
          'Check-in undone');
    case StayAction.undoCheckOut:
      await withReason('Undo the check-out?',
          'The stay goes back to Checked in.', 'Undo check-out',
          'Check-out undone');
    case StayAction.undoNoShow:
      await withReason('Undo the no-show?',
          'The stay goes back to $notMarked.', 'Undo no-show',
          'No-show undone');
    case StayAction.undoLeftEarly:
      await withReason('Undo left early?',
          'The stay goes back to Checked in.', 'Undo left early',
          'Left early undone');
    case StayAction.undoCancel:
      final before = s.ops.latestAction('cancel')?.prevLineStatus ?? '';
      await withReason(
          'Undo the cancel?',
          'The line goes back to ${ComponentStatus.byId(before).label} '
              'with the hotel.',
          'Undo cancel',
          'Cancel undone');
    case StayAction.addNote:
      final note = await showOpsNoteDialog(context);
      if (note == null || !context.mounted) return;
      await press(
          stayCommand(s, StayAction.addNote,
              headline: note.headline, text: note.text),
          'Note added');
  }
}

// ── The early check-out question ──────────────────────────────────────

/// What the early check-out question was answered with; null is
/// `Go back`.
enum EarlyCheckOutAnswer { leftEarly, checkOut }

/// Asked before `Mark checked out` when today is before the booked
/// check-out day (design 5.7.4). `Mark left early` is offered only when
/// the stay can be marked left early (Y26).
Future<EarlyCheckOutAnswer?> showEarlyCheckOutQuestion(
  BuildContext context, {
  required OpsDay checkOut,
  required bool offerLeftEarly,
}) {
  return showDialog<EarlyCheckOutAnswer>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      title: const Text('Check out before the booked date?'),
      content: SizedBox(
        width: dialogWidth(context, 440),
        child: Text(
          'The booking says check-out on ${shortDate(checkOut)}. If the '
          'guest left early, choose Mark left early so the real leaving '
          'date and the reason are kept.',
          style: AppType.body(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Go back'),
        ),
        if (offerLeftEarly)
          OutlinedButton(
            onPressed: () =>
                Navigator.of(context).pop(EarlyCheckOutAnswer.leftEarly),
            child: const Text('Mark left early'),
          ),
        FilledButton(
          onPressed: () =>
              Navigator.of(context).pop(EarlyCheckOutAnswer.checkOut),
          child: const Text('Mark checked out'),
        ),
      ],
    ),
  );
}

// ── Left early ────────────────────────────────────────────────────────

/// Asks for the day the guest really left and why (design 5.7.3), and
/// returns them, or null when the person goes back. The day can be
/// picked from the check-in day to the earlier of today and the day
/// before the booked check-out ([leftEarlyLastDay], Y26), and starts at
/// that last day.
Future<({OpsDay leftOn, String reason})?> showLeftEarlyDialog(
  BuildContext context, {
  required StayView stay,
  required OpsDay todayPk,
}) {
  return showDialog<({OpsDay leftOn, String reason})>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _LeftEarlyDialog(stay: stay, todayPk: todayPk),
  );
}

class _LeftEarlyDialog extends StatefulWidget {
  const _LeftEarlyDialog({required this.stay, required this.todayPk});

  final StayView stay;
  final OpsDay todayPk;

  @override
  State<_LeftEarlyDialog> createState() => _LeftEarlyDialogState();
}

class _LeftEarlyDialogState extends State<_LeftEarlyDialog> {
  final _reason = TextEditingController();
  late final OpsDay _last = leftEarlyLastDay(widget.stay, widget.todayPk);
  late OpsDay _leftOn = _last;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  static DateTime _local(OpsDay d) => DateTime(d.year, d.month, d.day);

  Future<void> _pick() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _local(_last),
      firstDate: _local(widget.stay.checkIn),
      lastDate: _local(_last),
    );
    if (picked == null || !mounted) return;
    setState(() => _leftOn = OpsDay(picked.year, picked.month, picked.day));
  }

  void _submit() {
    final reason = _reason.text.trim();
    if (reason.length < 3) {
      setState(() => _error = 'Write a short reason first.');
      return;
    }
    Navigator.of(context).pop((leftOn: _leftOn, reason: reason));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Mark left early?'),
      content: SingleChildScrollView(child: SizedBox(
        width: dialogWidth(context, 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Record the day the guest really left and why. It is needed '
              'if a refund is discussed.',
              style: AppType.body(),
            ),
            const SizedBox(height: AppSpace.md),
            Wrap(
              spacing: AppSpace.smd,
              runSpacing: AppSpace.xs2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Left on',
                    style: AppType.bodySmall(color: cc.textSecondary)),
                OutlinedButton.icon(
                  onPressed: _pick,
                  icon: const Icon(Icons.calendar_today_outlined, size: 16),
                  label: Text(stayDateWithYear(_leftOn)),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.smd),
            TextField(
              controller: _reason,
              autofocus: true,
              maxLength: 140,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Reason (one short line)',
                errorText: _error,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              // Enter presses the action; a refused reason keeps the
              // focus in the field, where the words under it point.
              onEditingComplete: () {},
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      )),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Go back'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Mark left early'),
        ),
      ],
    );
  }
}

// ── The stay dialog ───────────────────────────────────────────────────

/// Opens the stay dialog of the stay [stayKey] (`<number>#<cid>`).
/// [context] is the board's: the dialog's presses report through it
/// ([StayDialog.host]). [rangeKey] says which bookings the stay stands in
/// when it was opened from the List ([StayDialog.rangeKey]).
Future<void> showStayDialog(BuildContext context, String stayKey,
        {String? rangeKey}) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          StayDialog(stayKey: stayKey, host: context, rangeKey: rangeKey),
    );

/// One stay in full (design 5.7.1): its facts, the moments it was
/// marked, its notes, the presses it offers and its history: the board's
/// presses and what was changed on the booking or its invoice (D17).
class StayDialog extends ConsumerStatefulWidget {
  const StayDialog(
      {super.key, required this.stayKey, this.host, this.rangeKey});

  /// `<booking number>#<line id>`.
  final String stayKey;

  /// The context the dialog's presses run with: the one it was opened
  /// from, the board's, which outlives the dialog. A press that is
  /// still being written when the dialog is closed then still says how
  /// it went (Y33). Null, or no longer mounted: the dialog's own.
  final BuildContext? host;

  /// The bookings the List was reading: a stay of older dates is not in
  /// the board's own. Null: the bookings of the board's chosen day.
  final String? rangeKey;

  @override
  ConsumerState<StayDialog> createState() => _StayDialogState();
}

class _StayDialogState extends ConsumerState<StayDialog> {
  /// The press being written, if any: its button reads `Saving…` and
  /// every press button waits.
  StayAction? _busy;

  Future<void> _run(StayView s, StayAction action) async {
    if (_busy != null) return;
    final host = widget.host;
    await runStayAction(
      host != null && host.mounted ? host : context,
      writer: ref.read(opsWriterProvider),
      clock: ref.read(opsClockProvider),
      stay: s,
      action: action,
      onBusy: (busy) {
        if (mounted) setState(() => _busy = busy ? action : null);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(opsClockProvider)();
    final todayPk = pakistanToday(now);
    final alarm = alarmDay(now);
    final chosen = ref.watch(hotelDayProvider).resolve(todayPk);
    final key = widget.rangeKey ?? rangeKey(chosen, todayPk);
    final data =
        ref.watch(opsBookingsProvider((key, Department.hotels))).value;
    final me = ref.watch(staffSelfProvider).value;
    final canEdit = staffCan(me, 'bookings.update');

    StayView? stay;
    if (data != null) {
      for (final s in allStays(data.bookings)) {
        if (s.key == widget.stayKey) stay = s;
      }
    }
    final close = TextButton(
      onPressed: () => Navigator.of(context).pop(),
      child: const Text('Close'),
    );
    // The window's margin on a phone, as the console's other windows.
    final edge = context.isNarrow ? const EdgeInsets.all(AppSpace.sm) : null;
    if (stay == null) {
      return AlertDialog(
        insetPadding: edge,
        title: const Text('Stay'),
        content: data == null
            ? const SizedBox.shrink()
            : const Text('This stay is no longer on the board.'),
        actions: [close],
      );
    }
    final s = stay;
    final flags = stayFlags(s, todayPk: todayPk, alarmDay: alarm);
    final actions = stayActions(s, canEdit: canEdit, todayPk: todayPk);
    final primary = actions.contains(StayAction.checkIn)
        ? StayAction.checkIn
        : actions.contains(StayAction.checkOut)
            ? StayAction.checkOut
            : null;
    final busy = _busy != null;

    return AlertDialog(
      insetPadding: edge,
      title: _title(s, flags, now),
      content: SizedBox(
        width: dialogWidth(context, 640),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ..._facts(s, flags),
              ..._invoice(s),
              ..._notes(s, now),
              // L15: the where-to-change sentence shows to every login.
              ..._sentence(
                  s, stayActions(s, canEdit: true, todayPk: todayPk)),
              if (canEdit) ..._otherActions(s, actions, primary, busy),
              ..._history(s, now),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await showBookingDetail(context, s.booking.number);
            // What was changed there belongs in the history here.
            if (mounted) ref.invalidate(stayTimelineProvider(_timeline(s)));
          },
          child: const Text('Open booking'),
        ),
        close,
        if (canEdit && primary != null)
          FilledButton(
            onPressed: busy ? null : () => _run(s, primary),
            child: Text(_busy == primary
                ? 'Saving…'
                : primary == StayAction.checkIn
                    ? 'Mark checked in'
                    : 'Mark checked out'),
          ),
      ],
    );
  }

  Widget _title(StayView s, StayFlags flags, DateTime now) {
    final stamp = stayStamp(s, now: now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: AppSpace.xs2,
          runSpacing: AppSpace.xs2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            stayStepChip(s.step),
            if (stamp.isNotEmpty)
              stayStampText(
                  s,
                  stamp,
                  AppType.bodySmall(color: cc.textTertiary)
                      .copyWith(fontSize: 12)),
            if (flags.flagText != null) stayNotMarkedFlag(flags),
            if (flags.noConfirmation)
              OpsFlag('No confirmation number',
                  tone: OpsTone.amber, icon: Icons.warning_amber_outlined),
            if (s.mismatch.isNotEmpty) StayMismatchFlag(s),
            ...stayPills(s),
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        Text(stayGuestName(s), style: AppType.h3()),
        const SizedBox(height: AppSpace.xs),
        Text('${stayGuestsWords(s)} · ${s.booking.number}',
            style: AppType.bodySmall(color: cc.textTertiary)),
      ],
    );
  }

  /// The payment of the stay's invoice, in one word. The row is missing
  /// while it is not known, for a login that may not see invoices, and
  /// for a stay its invoice no longer has: what was paid there is not
  /// for this stay.
  String _payment(StayView s) {
    final link = s.link;
    if (link == null || link.gone == 'removed' || link.gone == 'moved') {
      return '';
    }
    final read = ref.watch(stayPaymentProvider(link.doc));
    return read.hasError ? 'Could not be loaded' : read.value ?? '';
  }

  /// The booking's notes without the line the server starts them with.
  static String _bookingNotes(StayView s) => s.booking.notes
      .replaceFirst(RegExp(r'^\s*Created from invoice \S+\s*'), '')
      .trim();

  List<Widget> _facts(StayView s, StayFlags flags) {
    final out = s.checkOut;
    final hotel = [s.hotel, s.city, s.country]
        .where((p) => p.isNotEmpty)
        .join(', ');
    final step = s.step;
    final checkedInAt = s.ops.checkedInAt;
    final checkedOutAt = s.ops.checkedOutAt;
    final leftOn = s.ops.leftOn;
    final r = s.rescheduledFrom;
    final muted = AppType.bodySmall(color: cc.textTertiary)
        .copyWith(fontSize: 12);
    // On a phone the names stand closer, so that no booking number, no
    // invoice number and no day is broken in two.
    final names = context.isNarrow ? 112.0 : 150.0;
    Widget fact(String label, String value, [TextStyle? style]) =>
        OpsDetailRow(label, value, valueStyle: style, labelWidth: names);
    return [
      fact('Hotel', hotel.isEmpty ? '—' : hotel),
      fact(
          'Check-in',
          stayDateWithYear(s.checkIn),
          stayCheckInLate(flags)
              ? TextStyle(fontWeight: FontWeight.w600, color: cc.warning)
              : null),
      fact('Check-out', out == null ? 'Not set' : stayDateWithYear(out)),
      fact('Nights', s.nights == null ? '—' : '${s.nights}'),
      fact('Room', s.room.isEmpty ? '—' : s.room),
      fact('Guests', s.occupancy.isEmpty ? '—' : s.occupancy),
      fact('Guest names', s.guestNames.join(', ')),
      fact('Meal plan', s.mealPlan.isEmpty ? '—' : s.mealPlan),
      fact('Confirmation no.',
          s.confirmation.isEmpty ? 'None yet' : s.confirmation),
      fact('Supplier', s.supplier.isEmpty ? '—' : s.supplier),
      fact(s.isAgent ? 'Agent' : 'Customer', s.partyName),
      fact(
          'Contact',
          [s.booking.phone.trim(), s.booking.email.trim()]
              .where((p) => p.isNotEmpty)
              .join(' · ')),
      fact('Booking', '${s.booking.number} · ${s.booking.stage.label}'),
      fact('Invoice', s.invoice.isEmpty ? 'No invoice yet' : s.invoice),
      fact('Payment', _payment(s)),
      fact('Special requests',
          '${s.line.fields['specialRequests'] ?? ''}'.trim()),
      fact('Notes', _bookingNotes(s)),
      // The moments show only for the steps that have them (Y28): a
      // step marked on another day keeps its stored moments until a
      // press clears them.
      if (checkedInAt != null &&
          (step == StayStep.checkedIn ||
              step == StayStep.checkedOut ||
              step == StayStep.leftEarly))
        fact('Checked in', _moment(checkedInAt, s.ops.latestAction('checkIn'))),
      if (checkedOutAt != null && step == StayStep.checkedOut)
        fact('Checked out',
            _moment(checkedOutAt, s.ops.latestAction('checkOut'))),
      if (leftOn != null && step == StayStep.leftEarly)
        fact('Left on', stayDateWithYear(leftOn)),
      fact('Reason', s.reasonText),
      if (r != null) ...[
        const SizedBox(height: AppSpace.sm),
        Text(
          'Marked ${r.step.label.toLowerCase()} on '
          '${shortDate(r.day, weekday: false)} before the check-in date was '
          'moved to ${shortDate(s.checkIn, weekday: false)} on the booking. '
          'The board starts it again from ${step.label}.',
          style: muted,
        ),
      ],
    ];
  }

  /// `Tue 8 Dec, 14:10 by Sana K.`, in Pakistan time.
  static String _moment(DateTime at, OpsHistoryEntry? by) {
    final day = OpsDay.ofInstant(at, OpsZone.pk.offsetHours);
    final when = '${shortDate(day)}, ${clockOf(at, OpsZone.pk.offsetHours)}';
    return by == null ? when : '$when by ${shortName(by.byName, by.by)}';
  }

  /// Why the machine left a stay standing although its invoice no longer
  /// has it, in the words of D17.
  List<Widget> _invoice(StayView s) {
    if (s.mismatch.isEmpty) return const [];
    final sentence = switch (s.link?.kept) {
      'desk' => 'Staff made this stay or have worked on it, so it was not '
          'changed by itself. Cancel or correct it on the booking.',
      'bill' => 'A supplier\'s bill for this stay still stands, so it was '
          'not cancelled by itself. Cancel it on the booking when the '
          'supplier has agreed.',
      _ => null,
    };
    if (sentence == null) return const [];
    return [
      const SizedBox(height: AppSpace.smd),
      Text(sentence,
          style: AppType.bodySmall(color: cc.textSecondary)
              .copyWith(fontSize: 12.5)),
    ];
  }

  /// The latest note as a block and the earlier ones as small lines
  /// (5.4.1), newest first; a note with no time comes last.
  List<Widget> _notes(StayView s, DateTime now) {
    final notes = _newestFirst(s.ops.notes, (n) => n.at);
    if (notes.isEmpty) return const [];
    final latest = notes.first;
    final small = AppType.bodySmall(color: cc.textTertiary)
        .copyWith(fontSize: 12);
    String who(OpsNote n) => shortName(n.byName, n.by);
    final latestAt = latest.at;
    return [
      const SizedBox(height: AppSpace.smd),
      OpsNoteBlock(
        headline: latest.headline,
        text: latest.text,
        stamp: latestAt == null
            ? who(latest)
            : '${who(latest)} · ${stampWhen(latestAt, now, OpsZone.pk)}',
      ),
      if (notes.length > 1) ...[
        const SizedBox(height: AppSpace.sm),
        Text('Earlier notes',
            style: small.copyWith(fontWeight: FontWeight.w600)),
        for (final n in notes.skip(1))
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xxs),
            child: Text(
              [
                if (n.at != null) stampWhen(n.at!, now, OpsZone.pk),
                n.text.isEmpty ? n.headline : '${n.headline} — ${n.text}',
                who(n),
              ].join(' · '),
              style: small,
            ),
          ),
      ],
    ];
  }

  /// The presses other than the main one (5.7.1), and, for a Cancelled
  /// or Declined stay the board cannot undo, the sentence that says
  /// where to change it (2.2, Y11).
  List<Widget> _otherActions(StayView s, Set<StayAction> actions,
      StayAction? primary, bool busy) {
    final buttons = <Widget>[];
    VoidCallback? on(StayAction a) => busy ? null : () => _run(s, a);
    Widget label(StayAction a, String text) =>
        Text(_busy == a ? 'Saving…' : text);
    final red = TextButton.styleFrom(foregroundColor: cc.error);
    for (final a in StayAction.values) {
      if (a == primary || !actions.contains(a)) continue;
      switch (a) {
        case StayAction.noShow:
          buttons.add(TextButton(
              style: red, onPressed: on(a), child: label(a, 'Mark no-show')));
        case StayAction.cancel:
          buttons.add(TextButton(
              style: red, onPressed: on(a), child: label(a, 'Cancel stay')));
        case StayAction.leftEarly:
          buttons.add(OutlinedButton(
              onPressed: on(a), child: label(a, 'Mark left early')));
        case StayAction.undoCheckIn:
          buttons.add(TextButton(
              onPressed: on(a), child: label(a, 'Undo check-in')));
        case StayAction.undoCheckOut:
          buttons.add(TextButton(
              onPressed: on(a), child: label(a, 'Undo check-out')));
        case StayAction.undoNoShow:
          buttons.add(TextButton(
              onPressed: on(a), child: label(a, 'Undo no-show')));
        case StayAction.undoLeftEarly:
          buttons.add(TextButton(
              onPressed: on(a), child: label(a, 'Undo left early')));
        case StayAction.undoCancel:
          buttons.add(TextButton(
              onPressed: on(a), child: label(a, 'Undo cancel')));
        case StayAction.addNote:
          buttons.add(OutlinedButton.icon(
              onPressed: on(a),
              icon: const Icon(Icons.edit_note_outlined),
              label: label(a, 'Add a note')));
        case StayAction.checkIn:
        case StayAction.checkOut:
          break;
      }
    }
    return [
      if (buttons.isNotEmpty) ...[
        const SizedBox(height: AppSpace.md),
        Text('OTHER ACTIONS', style: AppType.eyebrow(color: cc.textTertiary)),
        const SizedBox(height: AppSpace.sm),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: buttons,
        ),
      ],
    ];
  }

  List<Widget> _sentence(StayView s, Set<StayAction> editorActions) {
    final sentence = _whereToChange(s, editorActions);
    return [
      if (sentence != null) ...[
        const SizedBox(height: AppSpace.smd),
        Text(sentence,
            style: AppType.bodySmall(color: cc.textSecondary)
                .copyWith(fontSize: 12.5)),
      ],
    ];
  }

  /// Why a Cancelled or Declined stay has no Undo (Y11): nothing for a
  /// cancelled booking; a form cancel; a board cancel the booking has
  /// been saved over since; a supplier's refusal.
  static String? _whereToChange(StayView s, Set<StayAction> actions) {
    if (s.booking.stage == BookingStage.cancelled) return null;
    if (s.step == StayStep.declined) {
      return 'The supplier declined this service. Change it on the booking.';
    }
    if (s.step != StayStep.cancelled ||
        actions.contains(StayAction.undoCancel)) {
      return null;
    }
    // Cancelled by the server, not by anybody (D17): a second record, a
    // sale that moved to another booking, or an invoice that lost the
    // stay (only that one comes back with its line).
    final link = s.link;
    if (link?.by == 'sync' && s.ops.latestAction('cancel') == null) {
      if (link!.twin.isNotEmpty) {
        return 'Cancelled by itself, because it was a second record of the '
            'same stay.';
      }
      if (link.gone == 'moved') {
        return 'Cancelled by itself, because this sale is now on another '
            'booking. Work on that booking.';
      }
      return 'Cancelled by itself, because the invoice no longer has this '
          'stay. If the invoice gets it back, the stay comes back too.';
    }
    return s.ops.latestAction('cancel') == null
        ? 'Cancelled on the booking. Change it there.'
        : 'The booking was changed after this cancel, so the board cannot '
            'undo it safely. Change it on the booking.';
  }

  static (String, String) _timeline(StayView s) =>
      (s.booking.number, s.line.id);

  /// The board's presses and the entries of the booking about this stay,
  /// newest first, each once: a press writes no entry that names a stay.
  /// The entries are read when the window opens; the presses show even
  /// when that read fails.
  List<Widget> _history(StayView s, DateTime now) {
    final read = ref.watch(stayTimelineProvider(_timeline(s)));
    // The booking's entries carry a login's address; the staff list the
    // boards already watch gives the name the presses show (`Sana K.`).
    final staff = ref.watch(staffListProvider).value ?? const <StaffMember>[];
    final small = AppType.bodySmall(color: cc.textTertiary)
        .copyWith(fontSize: 12);
    final entries = _newestFirst<_HistoryLine>([
      for (final e in read.value ?? const <StayTimelineEntry>[])
        (at: e.at, what: e.what, who: stayWho(e, staff), lines: e.lines),
      for (final e in s.ops.history)
        (
          at: e.at,
          what: _phrase(e),
          who: shortName(e.byName, e.by),
          lines: [if (e.reason.trim().isNotEmpty) e.reason.trim()],
        ),
    ], (e) => e.at);
    return [
      const SizedBox(height: AppSpace.md),
      Text('HISTORY', style: AppType.eyebrow(color: cc.textTertiary)),
      const SizedBox(height: AppSpace.sm),
      if (read.hasError) ...[
        Text('The changes made on the booking could not be loaded.',
            style: small.copyWith(color: cc.warning)),
        const SizedBox(height: AppSpace.xs2),
      ] else if (entries.isEmpty)
        Text(read.isLoading ? 'Loading…' : 'No changes yet.', style: small),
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
                    stampWhen(at, now, OpsZone.pk),
                  e.what,
                  e.who,
                ].join(' · '),
                style: AppType.bodySmall(color: cc.textSecondary)
                    .copyWith(fontSize: 12.5),
              ),
              for (final line in e.lines) Text(line, style: small),
            ],
          ),
        ),
    ];
  }

  /// The history phrase of one stay change (5.7.1).
  static String _phrase(OpsHistoryEntry e) {
    switch (e.action) {
      case 'checkIn':
        return 'Marked checked in';
      case 'checkOut':
        return 'Marked checked out';
      case 'noShow':
        return 'Marked no-show';
      case 'leftEarly':
        final left = OpsDay.tryParse(e.leftOn);
        return left == null
            ? 'Marked left early'
            : 'Marked left early (left on ${shortDate(left, weekday: false)})';
      case 'undo':
        return switch (e.from) {
          'checkedIn' => 'Check-in undone',
          'checkedOut' => 'Check-out undone',
          'noShow' => 'No-show undone',
          'leftEarly' => 'Left early undone',
          _ => StayStep.byId(e.to)?.label ?? e.action,
        };
      case 'cancel':
        return 'Cancelled';
      case 'undoCancel':
        return 'Cancel undone';
      default:
        return StayStep.byId(e.to)?.label ?? e.action;
    }
  }
}

/// One line of a stay's history, whoever wrote it.
typedef _HistoryLine = ({
  DateTime? at,
  String what,
  String who,
  List<String> lines,
});

/// [items] newest first by [at]; on a tie the one stored later first,
/// and the ones with no time last, in stored order (Y10).
List<T> _newestFirst<T>(List<T> items, DateTime? Function(T) at) {
  final indexed = [for (var i = 0; i < items.length; i++) (i, items[i])];
  indexed.sort((a, b) {
    final ta = at(a.$2), tb = at(b.$2);
    if (ta == null && tb == null) return a.$1.compareTo(b.$1);
    if (ta == null) return 1;
    if (tb == null) return -1;
    final c = tb.compareTo(ta);
    return c != 0 ? c : b.$1.compareTo(a.$1);
  });
  return [for (final e in indexed) e.$2];
}
