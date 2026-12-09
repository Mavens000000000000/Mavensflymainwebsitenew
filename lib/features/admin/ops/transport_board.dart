/// The Board view of Transport dispatch: two tiers of columns, one per
/// step, each a header and its trip cards (design 3.3, 5.2).
///
/// Above W 1064 a tier is four columns side by side; down to the phone
/// arrangement it is two rows of two; on a phone the columns stack in
/// the same order and an empty column is left out. Inside a column the
/// order is the board logic's (urgent first, then no time, then the
/// pick-up moment), so the first card in reading order is the earliest
/// urgent trip whenever there is one (3.3.2).
library;

import 'package:flutter/material.dart';

import '../../../core/design/tokens.dart';
import 'ops_model.dart';
import 'ops_ui.dart';
import 'transport_card.dart';
import 'trip_logic.dart';

/// The open tier's columns, left to right.
const kOpenTripColumns = [
  TripStep.requested,
  TripStep.driverAssigned,
  TripStep.onTheWay,
  TripStep.pickedUp,
];

/// The finished-or-closed tier's columns; Declined trips sit under
/// Cancelled.
const kClosedTripColumns = [
  TripStep.dropped,
  TripStep.completed,
  TripStep.cancelled,
  TripStep.noShow,
];

/// The step number in a column's circle; Cancelled and No-show carry
/// an icon instead.
int? _stepNumber(TripStep s) => switch (s) {
      TripStep.requested => 1,
      TripStep.driverAssigned => 2,
      TripStep.onTheWay => 3,
      TripStep.pickedUp => 4,
      TripStep.dropped => 5,
      TripStep.completed => 6,
      _ => null,
    };

IconData? _stepIcon(TripStep s) => switch (s) {
      TripStep.cancelled => Icons.close,
      TripStep.noShow => Icons.person_off_outlined,
      _ => null,
    };

/// The two tiers of one board day, and the compact day timeline under
/// them ([timeline], null when the day has no trip).
class TransportBoard extends StatelessWidget {
  const TransportBoard({
    super.key,
    required this.trips,
    required this.env,
    this.timeline,
  });

  /// The day's trips (`tripsOn`), every step.
  final List<TripView> trips;
  final TripBoardEnv env;
  final Widget? timeline;

  @override
  Widget build(BuildContext context) {
    final layout = env.layout;
    final columns = tripColumns(trips, env.now);
    int count(List<TripStep> steps) =>
        steps.fold(0, (n, s) => n + columns[s]!.length);
    final block = layout.phone ? AppSpace.md : 20.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        OpsTierHeader(
          'Open trips',
          count(kOpenTripColumns),
          'Earliest pick-up first. Press a trip to open it.',
          hintBelow: layout.phone,
        ),
        const SizedBox(height: AppSpace.sm),
        _tier(kOpenTripColumns, columns),
        const SizedBox(height: 28),
        OpsTierHeader(
          'Finished or closed',
          count(kClosedTripColumns),
          'A dropped trip waits here until someone marks it completed.',
          hintBelow: layout.phone,
        ),
        const SizedBox(height: AppSpace.sm),
        _tier(kClosedTripColumns, columns),
        if (timeline != null) ...[
          SizedBox(height: block),
          timeline!,
        ],
      ],
    );
  }

  Widget _tier(List<TripStep> steps, Map<TripStep, List<TripView>> columns) {
    final layout = env.layout;
    Widget column(TripStep s) =>
        _TripColumn(step: s, trips: columns[s]!, env: env);
    if (layout.phone) {
      final shown = [
        for (final s in steps)
          if (columns[s]!.isNotEmpty) s,
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpace.md),
            column(shown[i]),
          ],
        ],
      );
    }
    if (layout.fourColumns) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpace.md),
            Expanded(child: column(steps[i])),
          ],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < steps.length; i += 2) ...[
          if (i > 0) const SizedBox(height: AppSpace.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: column(steps[i])),
              const SizedBox(width: AppSpace.md),
              Expanded(child: column(steps[i + 1])),
            ],
          ),
        ],
      ],
    );
  }
}

/// One column: its header, 4 px, then its cards 12 apart, or the quiet
/// `No trips` box.
class _TripColumn extends StatelessWidget {
  const _TripColumn({
    required this.step,
    required this.trips,
    required this.env,
  });

  final TripStep step;
  final List<TripView> trips;
  final TripBoardEnv env;

  @override
  Widget build(BuildContext context) {
    // One traversal group per column: Tab goes down a column before it
    // moves to the next one (5.10).
    return FocusTraversalGroup(
      child: _column(),
    );
  }

  Widget _column() {
    return Column(
      key: ValueKey('trip-column-${step.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        OpsColumnHeader(
          title: step.label,
          count: trips.length,
          tone: tripStepTone(step),
          number: _stepNumber(step),
          icon: _stepIcon(step),
        ),
        const SizedBox(height: AppSpace.xs),
        if (trips.isEmpty)
          OpsEmptyColumn()
        else
          for (var i = 0; i < trips.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpace.smd),
            TripCard(
                key: ValueKey('card-${trips[i].key}'),
                trip: trips[i],
                env: env),
          ],
      ],
    );
  }
}
