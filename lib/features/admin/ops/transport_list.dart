/// The List view of Transport dispatch (design 5.3.2, L10).
///
/// From W 1060 it is the console's own table (`AppTable`): search, sort,
/// the column chooser and the CSV export are the table's, and a row
/// opens the trip. Narrower than that, real booking numbers and names do
/// not fit the table's columns, so the List view shows the board's trip
/// cards in list order under two group rows (S02, S03).
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../widgets/app_table.dart';
import 'ops_time.dart';
import 'ops_ui.dart';
import 'transport_card.dart';
import 'trip_logic.dart';

/// The table's action slot: the widest row button (`Mark on the way`,
/// 132 px at 13/600 with 14 px sides), 8 px, and the 32 px Open icon
/// the table adds (5.3.2).
const kTripListActionsWidth = 188.0;

/// A column's share of the room above the table's minimum. The table
/// shares that room by flex alone, so a flex in proportion to the
/// column's minimum width keeps every column at least that wide
/// whenever the table is not scrolling sideways; with the same flex
/// for unequal minimums the Status column fell below its 150 px and
/// cut its chip at W 1060.
int _flexOf(double minWidth) => minWidth.round();

/// The List view of one board day.
class TransportList extends StatelessWidget {
  const TransportList({
    super.key,
    required this.trips,
    required this.env,
    required this.day,
  });

  /// The day's trips (`tripsOn`), every step.
  final List<TripView> trips;
  final TripBoardEnv env;

  /// The board day, for the export's file name.
  final OpsDay day;

  @override
  Widget build(BuildContext context) {
    final sorted = [...trips]
      ..sort((a, b) => compareForList(a, b, env.now));
    return env.layout.listTable ? _table(context, sorted) : _cards(sorted);
  }

  Widget _table(BuildContext context, List<TripView> rows) {
    const pickupWidth = 236.0;
    const routeMin = 150.0, paxMin = 168.0, driverMin = 150.0;
    const statusMin = 150.0, flightMin = 170.0;
    return AppTable<TripView>(
      rows: rows,
      rowId: (t) => t.key,
      stateKey: 'ops-transport-list',
      onOpen: env.onOpen,
      rowActions: env.canEdit
          ? (ctx, t) {
              final a = cardAction(t,
                  canEdit: env.canEdit, now: env.now, todaySa: env.todaySa);
              return [if (a != null) TripRowButton(trip: t, action: a, env: env)];
            }
          : null,
      actionsWidth: kTripListActionsWidth,
      searchHint: 'Search trips',
      exportName: day == env.todaySa
          ? 'transport-trips'
          : 'transport-trips-for-${day.iso}',
      emptyTitle: 'No transfers on this day',
      emptyHint: 'Transfers appear here when a transport line with that '
          'pick-up date is added to a booking.',
      dense: false,
      stickyHeader: false,
      columns: [
        AppColumn<TripView>(
          id: 'pickup',
          label: 'Pick-up',
          width: pickupWidth,
          text: (t) => t.clock == null
              ? tripTimeWords(t)
              : t.zone == OpsZone.sa
                  ? t.clock!
                  : '${t.clock} ${t.zone.word} time',
          sortKey: (t) => t.pickupAt?.millisecondsSinceEpoch ?? 1 << 52,
          cell: (ctx, t) => _pickupCell(t),
        ),
        AppColumn<TripView>(
          id: 'route',
          label: 'Route',
          flex: _flexOf(routeMin),
          minWidth: routeMin,
          text: tripRouteLine,
          cell: (ctx, t) => _routeCell(t),
        ),
        AppColumn<TripView>(
          id: 'pax',
          label: 'Passengers and booking',
          flex: _flexOf(paxMin),
          minWidth: paxMin,
          text: (t) => [
            tripLead(t),
            if (tripPassengerWords(t).isNotEmpty) tripPassengerWords(t),
            if (t.partyLine.isNotEmpty) t.partyLine,
            t.booking.number,
            if (t.invoice.isNotEmpty) t.invoice,
          ].join(' · '),
          cell: (ctx, t) => _paxCell(t),
        ),
        AppColumn<TripView>(
          id: 'driver',
          label: 'Vehicle and driver',
          flex: _flexOf(driverMin),
          minWidth: driverMin,
          text: (t) {
            final driver = t.driverName.isNotEmpty
                ? [t.driverName, if (t.driverPhone.isNotEmpty) t.driverPhone]
                    .join(' · ')
                : t.driverPhoneOnly
                    ? t.driverPhone
                    : 'No driver assigned';
            return [if (t.vehicle.isNotEmpty) t.vehicle, driver].join(' · ');
          },
          cell: (ctx, t) => _driverCell(t),
        ),
        AppColumn<TripView>(
          id: 'status',
          label: 'Status',
          flex: _flexOf(statusMin),
          minWidth: statusMin,
          text: (t) => [t.step.label, if (t.mismatch.isNotEmpty) t.mismatch]
              .join(' · '),
          cell: (ctx, t) => _statusCell(t),
        ),
        AppColumn<TripView>(
          id: 'flight',
          label: 'Flight',
          flex: _flexOf(flightMin),
          minWidth: flightMin,
          hiddenByDefault: true,
          text: (t) => switch (t.flightGap) {
            FlightGap.none => t.flightRow,
            FlightGap.noFlight => tripNoFlightText(t),
            FlightGap.numberMissing => 'Flight number not entered yet',
            FlightGap.unknown => '',
          },
        ),
      ],
    );
  }

  Widget _pickupCell(TripView t) {
    final chip = tripChip(t, env.now);
    final clock = t.clock;
    final time = AppType.bodySmall(color: cc.textPrimary).copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    Widget line;
    if (clock == null) {
      line = Text(tripTimeWords(t), style: time.copyWith(color: cc.warning));
    } else if (t.zone == OpsZone.sa) {
      line = Text(clock, style: time);
    } else {
      final at = t.pickupAt;
      line = Text.rich(
        TextSpan(children: [
          TextSpan(text: clock, style: time),
          TextSpan(
              text: ' ${t.zone.word} time',
              style: AppType.bodySmall(color: cc.textTertiary)
                  .copyWith(fontSize: 12)),
        ]),
      );
      if (at != null) {
        line = Tooltip(
          message: '$clock ${t.zone.word} time · '
              '${clockOf(at, OpsZone.sa.offsetHours)} Saudi time',
          child: line,
        );
      }
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          line,
          if (chip != null) ...[
            const SizedBox(height: AppSpace.xs),
            tripChipFlag(chip),
          ],
        ],
      ),
    );
  }

  TextStyle _cellStyle({Color? color}) =>
      AppType.bodySmall(color: color ?? cc.textPrimary).copyWith(fontSize: 13);

  /// The amber words of [f] while it is missing on an open trip, or null.
  Widget? _missing(TripView t, TripFact f) =>
      t.step.isOpen && t.missing.contains(f)
          ? Text(tripMissingText(f),
              style: _cellStyle(color: cc.warning)
                  .copyWith(fontWeight: FontWeight.w600))
          : null;

  Widget _routeCell(TripView t) {
    if (_missing(t, TripFact.route) case final none?) return none;
    final style = _cellStyle().copyWith(fontWeight: FontWeight.w600);
    final full = tripRouteLine(t);
    final Widget body;
    if (t.from.isEmpty && t.to.isEmpty) {
      body = Text(full,
          maxLines: 2, overflow: TextOverflow.ellipsis, style: style);
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text.rich(
            TextSpan(children: [
              TextSpan(text: t.from.isEmpty ? '—' : t.from),
              TextSpan(
                  text: ' ›',
                  style: TextStyle(
                      color: cc.textTertiary, fontWeight: FontWeight.w500)),
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
          Text(t.to.isEmpty ? '—' : t.to,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
        ],
      );
    }
    return Tooltip(message: full, child: body);
  }

  Widget _paxCell(TripView t) {
    final n = t.passengers;
    final muted = AppType.bodySmall(color: cc.textTertiary)
        .copyWith(fontSize: 12, fontWeight: FontWeight.w400);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: [tripLead(t), tripPassengerWords(t)]
              .where((s) => s.isNotEmpty)
              .join(' · '),
          child: Text.rich(
            TextSpan(children: [
              TextSpan(
                  text: tripLead(t),
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              if (n != null) TextSpan(text: ' · $n'),
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _cellStyle(),
          ),
        ),
        if (t.partyLine.isNotEmpty)
          Tooltip(
            message: t.partyLine,
            child: Text(t.partyLine,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
          ),
        Text(t.booking.number, style: muted),
        if (t.invoice.isNotEmpty) Text(t.invoice, style: muted),
      ],
    );
  }

  /// The vehicle, then the driver as 1.9 shows one: the name in bold (a
  /// name may end in `…`, with its tooltip) and the phone on a muted
  /// line of its own; a phone with no name in bold, then the amber words
  /// of the card's flag, wrapping rather than cut.
  Widget _driverCell(TripView t) {
    final Widget driver;
    if (t.driverName.isNotEmpty) {
      driver = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: t.driverName,
            child: Text(t.driverName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _cellStyle().copyWith(fontWeight: FontWeight.w600)),
          ),
          if (t.driverPhone.isNotEmpty)
            Text(t.driverPhone, style: _cellStyle(color: cc.textTertiary)),
        ],
      );
    } else if (t.driverPhoneOnly) {
      driver = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(t.driverPhone,
              style: _cellStyle().copyWith(fontWeight: FontWeight.w600)),
          Text(
              t.driverNameRemoved
                  ? 'Driver name removed by a booking edit'
                  : "Add the driver's name",
              style: AppType.bodySmall(color: cc.warning)
                  .copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      );
    } else if (t.step.isOpen) {
      driver = OpsFlag('No driver assigned', tone: OpsTone.amber);
    } else {
      driver = Text('No driver was assigned',
          style: _cellStyle(color: cc.textTertiary));
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (t.vehicle.isNotEmpty)
            Tooltip(
              message: t.vehicle,
              child: Text(t.vehicle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _cellStyle(color: cc.textSecondary)),
            )
          else
            ?_missing(t, TripFact.vehicle),
          driver,
        ],
      ),
    );
  }

  Widget _statusCell(TripView t) {
    final note = t.ops.latestNote;
    final stamp = tripStampWithInstant(t,
        now: env.now, namesByEmail: env.namesByEmail);
    final (String line, Color color) = note != null
        ? (note.headline, cc.warning)
        : t.reasonTitle.isNotEmpty
            ? (t.reasonText.isEmpty ? t.reasonTitle : t.reasonText, cc.error)
            : (stamp.text, cc.textTertiary);
    // The line may end in `…`, so its tooltip holds its whole words; a
    // stamp that names a moment adds that moment in full (1.9), as the
    // card's stamp tooltip does.
    final at = stamp.at;
    final tip = note == null && t.reasonTitle.isEmpty && at != null
        ? '$line\n${fullStamp(at, OpsZone.sa)}'
        : line;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          tripStepChip(t.step),
          if (t.mismatch.isNotEmpty) ...[
            const SizedBox(height: AppSpace.xs),
            TripMismatchFlag(t),
          ],
          if (line.isNotEmpty) ...[
            const SizedBox(height: AppSpace.xs),
            Tooltip(
              message: tip,
              child: Text(line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall(color: color).copyWith(
                      fontSize: 12,
                      fontWeight: note != null
                          ? FontWeight.w600
                          : FontWeight.w400)),
            ),
          ],
        ],
      ),
    );
  }

  /// Under W 1060: the board's cards in list order, under the group rows
  /// `Open trips` and `Finished or closed`, two across (one on a phone).
  Widget _cards(List<TripView> rows) {
    final open = [for (final t in rows) if (t.step.isOpen) t];
    final closed = [for (final t in rows) if (!t.step.isOpen) t];
    final across = env.layout.phone ? 1 : 2;
    Widget grid(List<TripView> list) {
      Widget card(TripView t) =>
          TripCard(key: ValueKey('list-card-${t.key}'), trip: t, env: env);
      if (across == 1) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < list.length; i++) ...[
              if (i > 0) const SizedBox(height: AppSpace.smd),
              card(list[i]),
            ],
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < list.length; i += 2) ...[
            if (i > 0) const SizedBox(height: AppSpace.smd),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: card(list[i])),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: i + 1 < list.length
                      ? card(list[i + 1])
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (open.isNotEmpty) ...[
          OpsGroupRow('Open trips', open.length),
          const SizedBox(height: AppSpace.smd),
          grid(open),
        ],
        if (open.isNotEmpty && closed.isNotEmpty)
          const SizedBox(height: AppSpace.lg),
        if (closed.isNotEmpty) ...[
          OpsGroupRow('Finished or closed', closed.length),
          const SizedBox(height: AppSpace.smd),
          grid(closed),
        ],
      ],
    );
  }
}

/// A row's own button in the table, sized by its words (13/600, 14 px
/// sides) and never stretched to its column (S02). It shows `Saving…`
/// while its press runs.
class TripRowButton extends StatefulWidget {
  const TripRowButton({
    super.key,
    required this.trip,
    required this.action,
    required this.env,
  });

  final TripView trip;
  final TripAction action;
  final TripBoardEnv env;

  @override
  State<TripRowButton> createState() => _TripRowButtonState();
}

class _TripRowButtonState extends State<TripRowButton> {
  bool _saving = false;

  Future<void> _press() async {
    if (widget.action == TripAction.assignDriver) {
      await widget.env.onAction(widget.trip, widget.action);
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.env.onAction(widget.trip, widget.action);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = Text(
      _saving ? 'Saving…' : tripActionText(widget.action),
      maxLines: 1,
      semanticsLabel: tripActionSpoken(widget.trip, widget.action),
    );
    final style = ButtonStyle(
      padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 14)),
      minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: WidgetStatePropertyAll(
          AppType.button().copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
    );
    final onPressed = _saving ? null : _press;
    return swallowWhileSaving(
      saving: _saving,
      child: widget.action == TripAction.assignDriver
          ? FilledButton(style: style, onPressed: onPressed, child: label)
          : OutlinedButton(style: style, onPressed: onPressed, child: label),
    );
  }
}
