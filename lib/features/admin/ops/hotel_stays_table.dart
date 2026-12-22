/// Hotel check-ins: the stays table, from W 1060 up (design 5.6.1).
///
/// One card holding the list's title and subtitle, a header row, each
/// group under its group row, and a foot hint. The table never scrolls
/// sideways: its fixed and flexible columns are measured to fit from
/// W 1060 ([stayColumnWidths]), and below that the cards take over.
/// Flags and pills never sit inside a cell: they take a line of their
/// own under the row, from the Stay column on (S02).
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import 'hotel_stay_card.dart';
import 'ops_time.dart';
import 'ops_ui.dart';
import 'stay_logic.dart';

/// The eight columns of the stays table, in pixels, in their order.
typedef StayColumns = ({
  double guest,
  double hotel,
  double room,
  double stay,
  double confirmation,
  double ref,
  double status,
  double action,
});

/// The column widths for an [inner] width (W − 2 for the card's edges
/// − 24 for the row's padding), with or without the weekday in the
/// Stay column and with or without the Action column (only for a login
/// that can edit).
///
/// Fixed: Stay 124 (184 with weekdays), Booking ref 176, Status 132,
/// Action 164. Flexible, each from its minimum: Guest flex 14 min 120,
/// Hotel flex 14 min 104, Room and meals flex 12 min 104, Confirmation
/// no. flex 10 min 108. The width left over is shared in proportion to
/// the flex, so no column is ever below its minimum; the columns add up
/// to [inner] exactly. At W 1060 they need 1,058 px with the action
/// column, and with weekdays (W 1125 and up) 1,118 (design 5.6.1).
StayColumns stayColumnWidths(double inner,
    {required bool weekday, required bool action}) {
  const guestMin = 120.0, hotelMin = 104.0, roomMin = 104.0;
  const confirmationMin = 108.0;
  const guestFlex = 14, hotelFlex = 14, roomFlex = 12, confirmationFlex = 10;
  final stay = weekday ? 184.0 : 124.0;
  const ref = 176.0, status = 132.0;
  final act = action ? 164.0 : 0.0;
  final fixed = stay + ref + status + act;
  final minimums = guestMin + hotelMin + roomMin + confirmationMin;
  final spare = inner - fixed - minimums;
  final share = spare > 0
      ? spare / (guestFlex + hotelFlex + roomFlex + confirmationFlex)
      : 0.0;
  final guest = guestMin + guestFlex * share;
  final hotel = hotelMin + hotelFlex * share;
  final room = roomMin + roomFlex * share;
  // The last flexible column takes what rounding left, so the row is
  // exactly as wide as its box.
  final confirmation = spare > 0
      ? inner - fixed - guest - hotel - room
      : confirmationMin;
  return (
    guest: guest,
    hotel: hotel,
    room: room,
    stay: stay,
    confirmation: confirmation,
    ref: ref,
    status: status,
    action: act,
  );
}

/// The title and subtitle of a list (design 5.6.1).
({String title, String subtitle}) stayTabHeading(
    StayTab tab, OpsDay day, OpsDay todayPk) {
  final today = day == todayPk;
  final named = stayLongDay(day);
  return switch (tab) {
    StayTab.arrivals => (
        title: 'Arrivals',
        subtitle: today
            ? 'Stays due to check in today, and any earlier stay that '
                'nobody has marked yet.'
            : 'Stays due to check in on $named.',
      ),
    StayTab.inHouse => (
        title: 'In house',
        subtitle: today
            ? 'Guests marked as checked in who have not checked out yet.'
            : 'Guests whose stay covers $named.',
      ),
    StayTab.departures => (
        title: 'Departures',
        subtitle: today
            ? 'Stays due to check out today, and any earlier stay that '
                'nobody has marked yet.'
            : 'Stays due to check out on $named.',
      ),
    StayTab.all => (
        title: 'All stays',
        subtitle: 'Every stay that touches this day.',
      ),
  };
}

/// The words under the stays, on the table's foot and under the cards.
const kStayFootHint =
    'Press a stay to open it. No-show, Cancelled and Left early are chosen '
    'there.';

const _cellPad = EdgeInsets.symmetric(horizontal: 8, vertical: 10);
const _rowPad = 12.0;

/// The stays table: the list [tab] for [day], in [groups] (design
/// 5.6.1). [layout] says whether the Stay column carries weekdays
/// (W > 1124).
class StaysTable extends StatelessWidget {
  const StaysTable({
    super.key,
    required this.layout,
    required this.tab,
    required this.day,
    required this.todayPk,
    required this.alarmDay,
    required this.now,
    required this.canEdit,
    required this.groups,
    required this.onOpen,
    required this.onPress,
  });

  final OpsLayout layout;
  final StayTab tab;
  final OpsDay day;
  final OpsDay todayPk;

  /// `alarmDay(now)` (Y2, Y25).
  final OpsDay alarmDay;
  final DateTime now;
  final bool canEdit;
  final List<StayGroup> groups;
  final ValueChanged<StayView> onOpen;
  final StayPress onPress;

  @override
  Widget build(BuildContext context) {
    final columns = stayColumnWidths(layout.w - 2 - 2 * _rowPad,
        weekday: layout.fullDetail, action: canEdit);
    final heading = stayTabHeading(tab, day, todayPk);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: AppSpace.smd,
              runSpacing: AppSpace.xs,
              children: [
                Text(heading.title,
                    style: AppType.h3().copyWith(fontSize: 15)),
                Text(heading.subtitle,
                    style: AppType.bodySmall(color: cc.textTertiary)
                        .copyWith(fontSize: 13)),
              ],
            ),
          ),
          _header(columns),
          for (final g in groups) ...[
            OpsGroupRow(g.title, g.stays.length),
            for (final s in g.stays)
              _StayRow(
                key: ValueKey(s.key),
                stay: s,
                tab: tab,
                columns: columns,
                weekday: layout.fullDetail,
                now: now,
                todayPk: todayPk,
                alarmDay: alarmDay,
                canEdit: canEdit,
                onOpen: onOpen,
                onPress: onPress,
              ),
          ],
          Container(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: cc.line)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 11, 20, 13),
            child: Text(kStayFootHint,
                style: AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(fontSize: 12.5)),
          ),
        ],
      ),
    );
  }

  Widget _header(StayColumns c) {
    final style = AppType.bodySmall(color: cc.textTertiary)
        .copyWith(fontSize: 11.5, fontWeight: FontWeight.w600);
    // A heading a few pixels wider than its column at the narrowest
    // table (`Room and meals` in 88 px at W 1060) shrinks a little
    // instead of being cut.
    Widget cell(double width, String label, {bool end = false}) => SizedBox(
          width: width,
          child: Padding(
            padding: _cellPad,
            child: Align(
              alignment: end ? Alignment.centerRight : Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, maxLines: 1, style: style),
              ),
            ),
          ),
        );
    return Container(
      decoration: BoxDecoration(
        color: cc.paper,
        border: Border(top: BorderSide(color: cc.line)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: _rowPad),
      child: Row(
        children: [
          cell(c.guest, 'Guest'),
          cell(c.hotel, 'Hotel'),
          cell(c.room, 'Room and meals'),
          cell(c.stay, 'Stay'),
          cell(c.confirmation, 'Confirmation no.'),
          cell(c.ref, 'Booking ref'),
          cell(c.status, 'Status'),
          if (canEdit) cell(c.action, 'Action', end: true),
        ],
      ),
    );
  }
}

/// One stay in the table: the cells, then its flags and pills on a line
/// of their own. The row paints on a [Material] with the [InkWell]
/// inside; its decoration is borders only, so the ink shows (S12).
class _StayRow extends StatelessWidget {
  const _StayRow({
    super.key,
    required this.stay,
    required this.tab,
    required this.columns,
    required this.weekday,
    required this.now,
    required this.todayPk,
    required this.alarmDay,
    required this.canEdit,
    required this.onOpen,
    required this.onPress,
  });

  final StayView stay;
  final StayTab tab;
  final StayColumns columns;
  final bool weekday;
  final DateTime now;
  final OpsDay todayPk;
  final OpsDay alarmDay;
  final bool canEdit;
  final ValueChanged<StayView> onOpen;
  final StayPress onPress;

  /// The amber edge on the left of a flagged row.
  static const double _edge = 3;

  @override
  Widget build(BuildContext context) {
    final s = stay;
    final c = columns;
    final flags = stayFlags(s, todayPk: todayPk, alarmDay: alarmDay);
    final button = stayButton(s, tab,
        canEdit: canEdit, todayPk: todayPk, alarmDay: alarmDay);
    final pills = stayPills(s);
    final hasFlagLine = flags.flagText != null ||
        s.mismatch.isNotEmpty ||
        pills.isNotEmpty;
    return OpsFocusRing(
      builder: (focused) => Material(
        color: cc.surface,
        child: InkWell(
          onTap: () => onOpen(s),
          child: Container(
            decoration: BoxDecoration(
              border: Border(
                left: flags.flagged
                    ? BorderSide(color: cc.warning, width: _edge)
                    : BorderSide.none,
                top: BorderSide(color: cc.line),
              ),
            ),
            foregroundDecoration: focused
                ? BoxDecoration(border: Border.all(color: cc.ink500, width: 2))
                : null,
            // The edge sits inside the row's 12 px, so a flagged row's
            // cells line up with every other row's.
            padding: EdgeInsets.only(
                left: flags.flagged ? _rowPad - _edge : _rowPad,
                right: _rowPad),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Semantics(
                    container: true,
                    button: true,
                    label: staySpokenSummary(s, flags),
                    excludeSemantics: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: _cells(s, c, flags),
                        ),
                        if (hasFlagLine)
                          Padding(
                            padding: EdgeInsets.only(
                                left: c.guest + c.hotel + c.room + 8,
                                bottom: 10),
                            child: Wrap(
                              spacing: AppSpace.xs2,
                              runSpacing: AppSpace.xs2,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (flags.flagText != null)
                                  stayNotMarkedFlag(flags),
                                if (s.mismatch.isNotEmpty) StayMismatchFlag(s),
                                ...pills,
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (canEdit)
                  SizedBox(
                    width: c.action,
                    child: Padding(
                      padding: _cellPad,
                      child: Align(
                        alignment: Alignment.topRight,
                        child: button == null
                            ? const SizedBox.shrink()
                            : StayPressButton(
                                stay: s, button: button, onPress: onPress),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _cells(StayView s, StayColumns c, StayFlags flags) {
    final primary = AppType.bodySmall(color: cc.textPrimary)
        .copyWith(fontSize: 13);
    final muted =
        AppType.bodySmall(color: cc.textTertiary).copyWith(fontSize: 12);
    Widget cell(double width, List<Widget> children) => SizedBox(
          width: width,
          child: Padding(
            padding: _cellPad,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: children,
            ),
          ),
        );
    Widget named(String text, TextStyle style) => Tooltip(
          message: text,
          child: Text(text,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
        );
    // A date pair or a booking number a pixel or two wider than its
    // fixed column shrinks a little instead of losing its last word
    // (5.1; the card's dates do the same, 5.6.2). The widest of a year:
    // `20 May to 30 May`, 109.6 px; `Mon 24 May to Wed 26 May`,
    // 170.8 px; `MF-BKG-260404-444444`, about 161 px (L16).
    Widget whole(Widget line) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: line,
        );

    final guest = stayGuestName(s);
    final out = s.checkOut;
    String day(OpsDay d) => shortDate(d, weekday: weekday);
    final late = stayCheckInLate(flags);
    final stamp = stayStamp(s, now: now);

    return [
      cell(c.guest, [
        named(
            guest,
            AppType.bodySmall(color: cc.textPrimary)
                .copyWith(fontSize: 13.5, fontWeight: FontWeight.w600)),
        // Who it is sold to, when that is not the guest above.
        if (s.partyLine.isNotEmpty)
          named(s.partyLine, muted.copyWith(color: cc.textSecondary)),
        Text(stayGuestsWords(s), maxLines: 2, style: muted),
      ]),
      cell(c.hotel, [
        named(s.hotel.isEmpty ? '—' : s.hotel, primary),
        // A long city wraps rather than being cut.
        if (s.city.isNotEmpty) Text(s.city, style: muted),
      ]),
      cell(c.room, [
        named(s.room.isEmpty ? '—' : s.room, primary),
        if (s.mealPlan.isNotEmpty) named(s.mealPlan, muted),
      ]),
      cell(c.stay, [
        whole(Text.rich(
          TextSpan(children: [
            TextSpan(
              text: day(s.checkIn),
              style: late
                  ? primary.copyWith(
                      fontWeight: FontWeight.w600, color: cc.warning)
                  : primary,
            ),
            TextSpan(text: ' to ', style: primary.copyWith(
                color: cc.textTertiary)),
            TextSpan(text: out == null ? '—' : day(out), style: primary),
          ]),
          maxLines: 1,
        )),
        if (s.nights != null)
          Text(s.nights == 1 ? '1 night' : '${s.nights} nights',
              maxLines: 1, style: muted),
        if (stayCountdown(s, todayPk).isNotEmpty)
          whole(Text(stayCountdown(s, todayPk),
              maxLines: 1,
              style: muted.copyWith(
                  fontWeight: FontWeight.w600, color: cc.textSecondary))),
      ]),
      cell(c.confirmation, [
        if (s.confirmation.isNotEmpty)
          Tooltip(
            message: s.confirmation,
            child: Text(s.confirmation,
                maxLines: 2, overflow: TextOverflow.ellipsis, style: primary),
          )
        else
          OpsFlag('None yet',
              tone: OpsTone.amber, icon: Icons.warning_amber_outlined),
      ]),
      cell(c.ref, [
        whole(Text(s.booking.number, maxLines: 1, style: primary)),
        if (s.invoice.isNotEmpty)
          whole(Text(s.invoice, maxLines: 1, style: muted)),
      ]),
      cell(c.status, [
        stayStepChip(s.step),
        if (stamp.isNotEmpty) ...[
          const SizedBox(height: AppSpace.xs),
          stayStampText(
            s,
            stamp,
            AppType.bodySmall(color: cc.textTertiary)
                .copyWith(fontSize: 11.5, height: 18 / 11.5),
            maxLines: stamp.startsWith('by ') ? 2 : null,
          ),
        ],
      ]),
    ];
  }
}
