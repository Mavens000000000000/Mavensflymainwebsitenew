/// Hotel check-ins: one stay as a card, for every width under the
/// stays table (W < 1060, design 5.6.2), and the small pieces a stay
/// shows the same way in the card, the table row and the stay dialog:
/// its status chip, its guests in words, its stamp with the full
/// moment in a tooltip, the sentence a screen reader hears, and the
/// row or card button that says `Saving…` while its press runs.
///
/// Presentation only: what a stay IS (its step, flags, button and
/// stamp) is stay_logic.dart's decision; what a press does is the
/// board's, handed in as callbacks, so this file opens no dialog and
/// writes nothing.
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../widgets/admin_ui.dart';
import '../widgets/console_components.dart';
import 'ops_model.dart';
import 'ops_time.dart';
import 'ops_ui.dart';
import 'stay_logic.dart';

// ── Shared pieces ─────────────────────────────────────────────────────

/// The status chip of a stay, in the tones of design 2.3: Reserved and
/// Checked out grey, Confirmed blue, Checked in green, Left early amber,
/// No-show, Cancelled and Declined red.
Widget stayStepChip(StayStep step) => switch (step) {
      StayStep.reserved => StatusChip.draft(step.label),
      StayStep.confirmed => StatusChip.sent(step.label),
      StayStep.checkedIn => StatusChip.confirmed(step.label),
      StayStep.checkedOut => StatusChip.draft(step.label),
      StayStep.noShow => StatusChip.cancelled(step.label),
      StayStep.leftEarly => StatusChip.followUp(step.label),
      StayStep.cancelled => StatusChip.cancelled(step.label),
      StayStep.declined => StatusChip.cancelled(step.label),
    };

/// `3 guests`, `1 guest`, or `Guests not recorded` (design 1.9).
String stayGuestsWords(StayView s) {
  final n = s.guests;
  if (n == null) return 'Guests not recorded';
  return n == 1 ? '1 guest' : '$n guests';
}

/// The guest's name, or `—` when the booking has none (Y22).
String stayGuestName(StayView s) => s.guest.isEmpty ? '—' : s.guest;

/// `Dar Al Noor · Makkah`; either part alone when the other is empty.
String stayHotelCity(StayView s) {
  final parts = [s.hotel, s.city].where((p) => p.isNotEmpty).toList();
  return parts.isEmpty ? '—' : parts.join(' · ');
}

/// `Monday 7 December`, the way a screen reader says a day.
String staySpokenDay(OpsDay day) {
  final parts = longDate(day).split(', ');
  final dayMonth = parts.last;
  return '${parts.first} ${dayMonth.substring(0, dayMonth.lastIndexOf(' '))}';
}

/// `Tuesday, 8 December`: the long day with no year, as the tab
/// subtitles and the empty states name a day (5.6.1, 5.8).
String stayLongDay(OpsDay day) {
  final s = longDate(day);
  return s.substring(0, s.lastIndexOf(' '));
}

/// `Mon 7 Dec 2026`, the dialog's dates.
String stayDateWithYear(OpsDay day) => '${shortDate(day)} ${day.year}';

/// Whether the check-in date shows in amber, weight 600: a stay nobody
/// marked as arrived by its check-in day (`Late check-in date`, 1.9;
/// "amber 600 when not marked", 5.6.1, 5.6.2, 5.7.1). Only the flag's
/// tone, the amber edge and the dark button wait for 03:00 PKT (3.6.3,
/// data C9); the date is late from midnight.
bool stayCheckInLate(StayFlags f) => f.notMarkedArrival;

/// What a screen reader hears for a row or a card: ONE label over its
/// information part (5.6.1, 5.10), for example `Imtiaz Rana, 3 guests,
/// Dar Al Noor, Makkah, check-in Monday 7 December, not marked, was due
/// yesterday, Confirmed. Press to open.` The marks `›` and `·` are never
/// part of it.
///
/// [reason] when the reason of a closed stay is on the card too.
String staySpokenSummary(StayView s, StayFlags f, {bool reason = false}) {
  final guests = stayGuestsWords(s);
  final flag = f.flagText;
  final parts = [
    if (s.guest.isNotEmpty) s.guest,
    if (s.partyLine.isNotEmpty) _spokenParty(s.partyLine),
    s.guests == null ? guests.toLowerCase() : guests,
    if (s.hotel.isNotEmpty) s.hotel,
    if (s.city.isNotEmpty) s.city,
    'check-in ${staySpokenDay(s.checkIn)}',
    if (flag != null) _spokenFlag(flag),
    if (f.noConfirmation) 'no confirmation number',
    if (s.mismatch.isNotEmpty) _spokenMismatch(s.mismatch),
    if (s.supplierPill.isNotEmpty) s.supplierPill.toLowerCase(),
    if (s.bookingPill.isNotEmpty) s.bookingPill.toLowerCase(),
    s.step.label,
    if (reason && s.reasonText.isNotEmpty) s.reasonText,
  ];
  return '${parts.join(', ')}. Press to open.';
}

/// `Not marked: was due yesterday` read as `not marked, was due
/// yesterday`.
String _spokenFlag(String text) {
  final spoken = text.replaceFirst(': ', ', ');
  return spoken.isEmpty
      ? spoken
      : '${spoken[0].toLowerCase()}${spoken.substring(1)}';
}

/// `Agent: Sample Agency` read as `agent Sample Agency`.
String _spokenParty(String line) {
  final i = line.indexOf(': ');
  return '${line.substring(0, i).toLowerCase()} ${line.substring(i + 2)}';
}

/// `Invoice MF-INV-… now says: rooms 3 · hotel …` read as `invoice
/// MF-INV-… now says rooms 3, hotel …`.
String _spokenMismatch(String text) {
  final spoken = text.replaceFirst(': ', ' ').replaceAll(' · ', ', ');
  return '${spoken[0].toLowerCase()}${spoken.substring(1)}';
}

/// The stamp under a stay's chip (stayStamp, 4.3.4), with the full
/// moment in Pakistan time in a tooltip when the board made the current
/// step (`by Sana K. · 14:10`, Y24). `Changed on the booking` and
/// `Rescheduled since …` carry no tooltip.
Widget stayStampText(StayView s, String stamp, TextStyle style,
    {TextAlign? textAlign, int? maxLines}) {
  final text = Text(
    stamp,
    style: style,
    textAlign: textAlign,
    maxLines: maxLines,
    overflow: maxLines == null ? null : TextOverflow.ellipsis,
  );
  final at = s.ops.lastChange?.at;
  if (!stamp.startsWith('by ') || at == null) return text;
  return Tooltip(message: fullStamp(at, OpsZone.pk), child: text);
}

/// The grey pills of a stay: `SUPPLIER: DRAFT` or `SUPPLIER: WAITLISTED`
/// (never ON REQUEST, which Reserved already says, S22), and the
/// booking's stage when it is on hold, completed or cancelled.
List<Widget> stayPills(StayView s) => [
      if (s.supplierPill.isNotEmpty)
        StatusPill.tone(s.supplierPill, StatusTone.idle),
      if (s.bookingPill.isNotEmpty)
        StatusPill.tone(s.bookingPill, StatusTone.idle),
    ];

/// The not-marked flag: amber once the stay is overdue, grey before
/// 03:00 PKT (data C9).
Widget stayNotMarkedFlag(StayFlags f) => OpsFlag(
      f.flagText!,
      tone: f.flagIsAmber ? OpsTone.amber : OpsTone.grey,
      icon: Icons.flag_outlined,
    );

/// How a stay and its invoice disagree (D17): red when the invoice no
/// longer has the stay, amber when it says something else. The words can
/// be long (`Invoice MF-INV-… now says: check-out 17 Jan 2027 · rooms
/// 3`), so this flag wraps where [OpsFlag] would shrink them; a tooltip
/// holds them whole.
class StayMismatchFlag extends StatelessWidget {
  const StayMismatchFlag(this.stay, {super.key});

  final StayView stay;

  @override
  Widget build(BuildContext context) {
    final gone = stay.link?.gone.isNotEmpty ?? false;
    final color = opsToneColor(gone ? OpsTone.red : OpsTone.amber);
    return Tooltip(
      message: stay.mismatch,
      child: Container(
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
                stay.mismatch,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall(color: color).copyWith(
                    fontSize: 12, height: 1.35, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A row or card press: the board runs it and says when the write
/// itself starts and ends, so the button reads `Saving…` only while it
/// is written (not while a question or a reason dialog is open).
typedef StayPress = Future<void> Function(
    StayView stay, StayButton button, ValueChanged<bool> busy);

/// The one button on a row or a card (design 3.6.5): a plain
/// [FilledButton] when the stay is overdue, a plain [OutlinedButton]
/// otherwise, in the console theme. On a card it spans the card
/// ([fullWidth]); in the table it is sized by its words, 13/600 with
/// 14 px a side. While its press is written it reads `Saving…` and is
/// disabled.
class StayPressButton extends StatefulWidget {
  const StayPressButton({
    super.key,
    required this.stay,
    required this.button,
    required this.onPress,
    this.height = 40,
    this.fullWidth = false,
  });

  final StayView stay;
  final StayButton button;
  final StayPress onPress;
  final double height;
  final bool fullWidth;

  @override
  State<StayPressButton> createState() => _StayPressButtonState();
}

class _StayPressButtonState extends State<StayPressButton> {
  bool _busy = false;

  void _setBusy(bool busy) {
    if (mounted && busy != _busy) setState(() => _busy = busy);
  }

  Future<void> _press() async {
    if (_busy) return;
    await widget.onPress(widget.stay, widget.button, _setBusy);
    _setBusy(false);
  }

  @override
  Widget build(BuildContext context) {
    final label = Text(_busy ? 'Saving…' : widget.button.text, maxLines: 1);
    final onPressed = _busy ? null : _press;
    final style = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(widget.fullWidth
          ? Size.fromHeight(widget.height)
          : Size(0, widget.height)),
      padding: widget.fullWidth
          ? null
          : const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14)),
      textStyle: widget.fullWidth
          ? null
          : WidgetStatePropertyAll(
              AppType.button().copyWith(fontSize: 13)),
    );
    return widget.button.dark
        ? FilledButton(style: style, onPressed: onPressed, child: label)
        : OutlinedButton(style: style, onPressed: onPressed, child: label);
  }
}

// ── The card ──────────────────────────────────────────────────────────

/// One stay as a card (design 5.6.2): its flags and pills, the guest and
/// the step with its stamp, the hotel, the facts on a six-column grid,
/// and the stay's button across the foot when it has one.
///
/// The card paints its own ground on a [Material] with the [InkWell]
/// inside, and [OpsFocusRing] draws its keyboard focus (S12). The
/// information part is one semantics node; the button is a separate
/// one after it (5.1.3).
class StayCard extends StatelessWidget {
  const StayCard({
    super.key,
    required this.stay,
    required this.tab,
    required this.layout,
    required this.now,
    required this.todayPk,
    required this.alarmDay,
    required this.canEdit,
    this.showReason = false,
    required this.onOpen,
    required this.onPress,
  });

  final StayView stay;
  final StayTab tab;
  final OpsLayout layout;
  final DateTime now;
  final OpsDay todayPk;

  /// `alarmDay(now)`, the day the flag and the button turn (Y2, Y25).
  final OpsDay alarmDay;
  final bool canEdit;

  /// The List says why a stay is cancelled, a no-show or left early,
  /// under its status; the board leaves that to the stay's window.
  final bool showReason;
  final ValueChanged<StayView> onOpen;
  final StayPress onPress;

  static const double _radius = AppRadius.md;

  @override
  Widget build(BuildContext context) {
    final s = stay;
    final flags = stayFlags(s, todayPk: todayPk, alarmDay: alarmDay);
    final button = stayButton(s, tab,
        canEdit: canEdit, todayPk: todayPk, alarmDay: alarmDay);
    final flagged = flags.flagged;
    final ground = BoxDecoration(
      borderRadius: BorderRadius.circular(_radius),
      boxShadow: [
        ...AppShadows.e1,
        if (flagged)
          BoxShadow(
              color: cc.warning.withValues(alpha: .12), spreadRadius: 3),
      ],
    );
    return DecoratedBox(
      decoration: ground,
      child: OpsFocusRing(builder: (focused) {
        final shape = RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_radius),
          side: focused
              ? BorderSide(color: cc.ink500, width: 2)
              : flagged
                  ? BorderSide(
                      color: cc.warning.withValues(alpha: .6), width: 1.5)
                  : BorderSide(color: cc.line),
        );
        return Material(
          color: cc.surface,
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: () => onOpen(s),
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    container: true,
                    button: true,
                    label: staySpokenSummary(s, flags, reason: showReason),
                    excludeSemantics: true,
                    child: _info(s, flags),
                  ),
                  if (button != null) ...[
                    const SizedBox(height: AppSpace.smd),
                    StayPressButton(
                      stay: s,
                      button: button,
                      onPress: onPress,
                      height: layout.phone ? 44 : 40,
                      fullWidth: true,
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _info(StayView s, StayFlags flags) {
    final stamp = stayStamp(s, now: now);
    final pills = stayPills(s);
    final hasTop = flags.flagText != null ||
        flags.noConfirmation ||
        s.mismatch.isNotEmpty ||
        pills.isNotEmpty;
    final guestStyle = AppType.bodySmall(color: cc.textPrimary)
        .copyWith(fontSize: 16, fontWeight: FontWeight.w600, height: 1.35);
    final muted =
        AppType.bodySmall(color: cc.textTertiary).copyWith(fontSize: 13);
    final guest = stayGuestName(s);
    final hotel = stayHotelCity(s);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasTop) ...[
          Wrap(
            spacing: AppSpace.xs2,
            runSpacing: AppSpace.xs2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (flags.flagText != null) stayNotMarkedFlag(flags),
              if (flags.noConfirmation)
                OpsFlag('No confirmation number',
                    tone: OpsTone.amber, icon: Icons.warning_amber_outlined),
              if (s.mismatch.isNotEmpty) StayMismatchFlag(s),
              ...pills,
            ],
          ),
          const SizedBox(height: AppSpace.smd),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tooltip(
                    message: guest,
                    child: Text(guest,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: guestStyle),
                  ),
                  if (s.partyLine.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Tooltip(
                      message: s.partyLine,
                      child: Text(s.partyLine,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: muted.copyWith(color: cc.textSecondary)),
                    ),
                  ],
                  const SizedBox(height: 2),
                  Text(stayGuestsWords(s), style: muted),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.smd),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  stayStepChip(s.step),
                  if (stamp.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.xs),
                    stayStampText(
                      s,
                      stamp,
                      AppType.bodySmall(color: cc.textTertiary)
                          .copyWith(fontSize: 11.5),
                      textAlign: TextAlign.end,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (showReason && s.reasonText.isNotEmpty) ...[
          const SizedBox(height: AppSpace.xs2),
          Tooltip(
            message: s.reasonText,
            child: Text(s.reasonText,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: muted.copyWith(color: cc.textSecondary)),
          ),
        ],
        const SizedBox(height: AppSpace.sm2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child:
                  Icon(Icons.bed_outlined, size: 16, color: cc.textTertiary),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Tooltip(
                message: hotel,
                child: Text(
                  hotel,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall(color: cc.textPrimary)
                      .copyWith(fontSize: 14, fontWeight: FontWeight.w500),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.smd),
        Container(height: 1, color: cc.line),
        const SizedBox(height: AppSpace.smd),
        _facts(s, flags),
      ],
    );
  }

  /// The facts on a six-column grid with 12 px gutters: Check-in,
  /// Check-out and Nights two columns each; Room and Meal plan three
  /// each; Confirmation no. two and the booking reference four, so the
  /// reference is never cut (173 px on the narrowest two-across card,
  /// W 608; 193 px on a W 328 phone). A label, a date or a number that is
  /// too wide for its cell shrinks a little instead of being cut: with
  /// large letters "MF-BKG-270103-100022" was "MF-".
  Widget _facts(StayView s, StayFlags flags) {
    const gutter = AppSpace.smd;
    final labelStyle =
        AppType.bodySmall(color: cc.textTertiary).copyWith(fontSize: 12);
    final valueStyle = AppType.bodySmall(color: cc.textPrimary)
        .copyWith(fontSize: 13.5, fontWeight: FontWeight.w500);
    final late = stayCheckInLate(flags);
    final out = s.checkOut;
    return LayoutBuilder(builder: (context, constraints) {
      final col = (constraints.maxWidth - 5 * gutter) / 6;
      double span(int n) => n * col + (n - 1) * gutter;
      Widget fact(int n, String label, Widget value) => SizedBox(
            width: span(n),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _fitted(Text(label, maxLines: 1, style: labelStyle)),
                const SizedBox(height: 2),
                value,
              ],
            ),
          );
      Widget plain(String text, {TextStyle? style}) =>
          Text(text, maxLines: 1, style: style ?? valueStyle);
      Widget named(String text) => Tooltip(
            message: text,
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: valueStyle),
          );
      final confirmation = s.confirmation.isEmpty
          ? plain('None yet',
              style: valueStyle.copyWith(
                  fontWeight: FontWeight.w400, color: cc.textTertiary))
          : Tooltip(
              message: s.confirmation,
              child: Text(s.confirmation,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: valueStyle),
            );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              fact(
                  2,
                  'Check-in',
                  _fitted(plain(shortDate(s.checkIn),
                      style: late
                          ? valueStyle.copyWith(
                              fontWeight: FontWeight.w600, color: cc.warning)
                          : null))),
              const SizedBox(width: gutter),
              fact(2, 'Check-out',
                  _fitted(plain(out == null ? '—' : shortDate(out)))),
              const SizedBox(width: gutter),
              fact(2, 'Nights', plain(s.nights == null ? '—' : '${s.nights}')),
            ],
          ),
          if (stayCountdown(s, todayPk).isNotEmpty) ...[
            const SizedBox(height: AppSpace.xs),
            Row(children: [
              Icon(Icons.hourglass_bottom_outlined,
                  size: 14, color: cc.textSecondary),
              const SizedBox(width: 6),
              Text(stayCountdown(s, todayPk),
                  style: AppType.bodySmall(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w700)),
            ]),
          ],
          const SizedBox(height: AppSpace.sm2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              fact(3, 'Room', named(s.room.isEmpty ? '—' : s.room)),
              const SizedBox(width: gutter),
              fact(3, 'Meal plan',
                  named(s.mealPlan.isEmpty ? '—' : s.mealPlan)),
            ],
          ),
          const SizedBox(height: AppSpace.sm2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              fact(2, 'Confirmation no.', confirmation),
              const SizedBox(width: gutter),
              fact(
                4,
                'Booking ref',
                s.invoice.isEmpty
                    ? _fitted(plain(s.booking.number))
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _fitted(plain(s.booking.number)),
                          _fitted(plain(s.invoice,
                              style: labelStyle.copyWith(fontSize: 12.5))),
                        ],
                      ),
              ),
            ],
          ),
        ],
      );
    });
  }

  static Widget _fitted(Widget child) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: child,
      );
}
