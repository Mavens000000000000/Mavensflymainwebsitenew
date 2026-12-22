/// The two optional travel dates of a visa: going and coming back, with
/// the planned stay counted as they are picked.
library;

import 'package:flutter/material.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/visa_travel.dart';

class TravelDatesEditor extends StatelessWidget {
  const TravelDatesEditor({
    super.key,
    required this.departure,
    required this.returnDate,
    required this.onChanged,
    this.enabled = true,
    this.halves = false,
  });

  /// `YYYY-MM-DD` or ''. A text from a sheet that is not a date is shown
  /// as it stands, to be replaced or cleared.
  final String departure;
  final String returnDate;
  final void Function(String departure, String returnDate) onChanged;

  /// False while the dates picked are being saved.
  final bool enabled;

  /// Side by side at half the width each, where there is no room for the
  /// two boxes at their own (a phone).
  final bool halves;

  static const _slim = BoxConstraints(minWidth: 40, minHeight: 40);

  /// Why these two cannot be saved, or null.
  static String? problem(String departure, String returnDate) {
    final a = ymdDate(departure), b = ymdDate(returnDate);
    for (final (date, typed, what) in [
      (a, departure, 'departure'),
      (b, returnDate, 'return'),
    ]) {
      if (typed.isNotEmpty && date == null) {
        return 'The $what date "$typed" is not a date. Pick the right one '
            'or clear it.';
      }
    }
    if (a != null && b != null && b.isBefore(a)) {
      return 'The return date cannot be before the departure date.';
    }
    return null;
  }

  Future<void> _pick(BuildContext context, bool going) async {
    final current = ymdDate(going ? departure : returnDate);
    final other = ymdDate(going ? returnDate : departure);
    final first = DateTime(2020), last = DateTime(2100);
    final start = current ?? other ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: start.isBefore(first)
          ? first
          : start.isAfter(last)
              ? last
              : start,
      firstDate: first,
      lastDate: last,
      helpText: going ? 'Departure date' : 'Return date',
    );
    if (picked == null) return;
    going
        ? onChanged(ymdOf(picked), returnDate)
        : onChanged(departure, ymdOf(picked));
  }

  @override
  Widget build(BuildContext context) {
    final stay = plannedStay(departure, returnDate);
    final wrong = problem(departure, returnDate);
    final half = departure.isEmpty != returnDate.isEmpty;
    Widget field(String key, String label, String value, bool going) =>
        SizedBox(
          width: halves ? null : 210,
          child: InkWell(
            key: ValueKey(key),
            onTap: enabled ? () => _pick(context, going) : null,
            child: InputDecorator(
              decoration: InputDecoration(
                isDense: true,
                enabled: enabled,
                labelText: label,
                // Half a phone has no room for a wide icon: the date
                // stays in one piece.
                suffixIconConstraints: halves ? _slim : null,
                suffixIcon: value.isEmpty
                    ? const Icon(Icons.calendar_today_outlined, size: 16)
                    : IconButton(
                        tooltip: 'Clear',
                        constraints: halves ? _slim : null,
                        style: halves
                            ? IconButton.styleFrom(
                                padding: EdgeInsets.zero,
                                tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap)
                            : null,
                        icon: const Icon(Icons.close, size: 16),
                        onPressed: !enabled
                            ? null
                            : () => going
                                ? onChanged('', returnDate)
                                : onChanged(departure, ''),
                      ),
              ),
              child: Text(value.isEmpty ? 'Not set' : travelDate(value),
                  style: AppType.body(
                      color: value.isEmpty
                          ? cc.textTertiary
                          : ymdDate(value) == null
                              ? cc.error
                              : cc.textPrimary)),
            ),
          ),
        );
    final going = field('travel-departure', 'Departure date', departure, true);
    final back = field('travel-return', 'Return date', returnDate, false);
    final stayed = stay == null
        ? null
        : Text('Planned stay: $stay Day${stay == 1 ? '' : 's'}',
            key: const ValueKey('travel-stay'),
            style: AppType.body(color: cc.textPrimary)
                .copyWith(fontWeight: FontWeight.w700));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (halves) ...[
          Row(children: [
            Expanded(child: going),
            const SizedBox(width: AppSpace.sm),
            Expanded(child: back),
          ]),
          if (stayed != null) ...[const SizedBox(height: AppSpace.xs), stayed],
        ] else
          Wrap(
              spacing: AppSpace.md,
              runSpacing: AppSpace.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [going, back, ?stayed]),
        if (wrong != null || half)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xs),
            child: Text(
                wrong ??
                    'Travel information is incomplete: the stay is counted '
                        'once both dates are in.',
                key: const ValueKey('travel-note'),
                style: AppType.bodySmall(
                    color: wrong != null ? cc.error : cc.textTertiary)),
          ),
      ],
    );
  }
}
