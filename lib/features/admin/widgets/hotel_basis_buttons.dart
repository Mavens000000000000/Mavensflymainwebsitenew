/// The four hotel rate bases as one row of buttons, the same words on
/// the invoice form's selling row, its cost row and in Costs and
/// vendors: Per person / night · Per person / stay · Per room / night ·
/// Total.
library;

import 'package:flutter/material.dart';

import '../../../core/design/tokens.dart';
import '../../../data/invoice_service_lines.dart' show HotelRateMode;

/// The four segments need about 580 px at text size 1; below that (a
/// phone, or the form's cost box on a small screen) a segmented control
/// had to scroll sideways, which hid two of the four bases with no cue
/// and could hide the chosen one. There the same four words become
/// chips that wrap, so every basis and the chosen one are always in
/// sight. Larger letters need more: the width is scaled with the text
/// (at 1.3 the four segments are about 713 px, and a laptop's invoice
/// form offers about 620, so there the chips are drawn too).
const kHotelBasisSegmentsWidth = 580.0;

/// The short button word of each basis; the stored facts and labels say
/// the long form ([HotelRateMode.label]).
String hotelBasisButtonWord(HotelRateMode m) => switch (m) {
      HotelRateMode.perPerson => 'Per person / night',
      HotelRateMode.perPersonStay => 'Per person / stay',
      HotelRateMode.perRoomNight => 'Per room / night',
      HotelRateMode.total => 'Total',
    };

class HotelBasisButtons extends StatelessWidget {
  const HotelBasisButtons({
    super.key,
    required this.controlKey,
    required this.selected,
    required this.onChanged,
  });

  /// Sits on the control itself (the segmented button, or the row of
  /// chips), so `find.byKey(controlKey)` finds a `SegmentedButton` on a
  /// wide screen and a `Wrap` of `ChoiceChip`s on a phone; a tap found
  /// as a text descendant of the key works on both.
  final Key controlKey;
  final HotelRateMode selected;

  /// Called for every press, also on the basis that is chosen already.
  /// Null while the window is busy: the buttons then only show.
  final ValueChanged<HotelRateMode>? onChanged;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, box) {
        final need = MediaQuery.textScalerOf(context)
            .scale(kHotelBasisSegmentsWidth);
        if (box.maxWidth < need) {
          return Wrap(
            key: controlKey,
            spacing: AppSpace.sm,
            runSpacing: AppSpace.xs,
            children: [
              for (final m in HotelRateMode.values)
                ChoiceChip(
                  label: Text(hotelBasisButtonWord(m)),
                  selected: selected == m,
                  onSelected:
                      onChanged == null ? null : (_) => onChanged!(m),
                ),
            ],
          );
        }
        // Kept scrollable for the rare width just under what the four
        // segments need, so the control never overflows.
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SegmentedButton<HotelRateMode>(
            key: controlKey,
            showSelectedIcon: false,
            segments: [
              for (final m in HotelRateMode.values)
                ButtonSegment(
                    value: m, label: Text(hotelBasisButtonWord(m))),
            ],
            selected: {selected},
            // A press on the one that is chosen already is an answer too:
            // without this the control keeps it to itself.
            emptySelectionAllowed: true,
            onSelectionChanged: onChanged == null
                ? null
                : (v) => onChanged!(v.isEmpty ? selected : v.single),
          ),
        );
      });
}
