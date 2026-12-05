/// The inputs for one service's own fields — built once, used twice.
///
/// ── ONE BUILDER, TWO SCREENS ───────────────────────────────────────────
///
/// The quick "Add booking" form and the component editor ask for exactly
/// the same thing: whatever [BookingSpec.fields] says this service needs.
/// Two hand-written copies of that loop is the recurring defect in this
/// codebase wearing a form's clothes — the day somebody adds a field to
/// the hotel spec, one of the two screens would quietly not have it.
///
/// So the controllers, the widgets and the "what is still missing" answer
/// all live here, and both screens hold one of these.
library;

import 'package:flutter/material.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/booking_spec.dart';

/// Holds a text controller per field and the chosen value per dropdown.
///
/// Not a widget: the two screens lay their fields out differently (a
/// dialog column, a two-up grid) and only the INPUTS need to be shared.
class BookingFieldInputs {
  BookingFieldInputs(this.spec, {Map<String, dynamic> initial = const {}}) {
    _load(initial);
  }

  BookingSpec spec;
  final _text = <String, TextEditingController>{};
  final _choices = <String, String>{};

  /// Fills the inputs from a map, for "duplicate this record". Values
  /// the current spec does not have a field for are ignored — a hotel's
  /// meal plan means nothing on an air ticket.
  void load(Map<String, dynamic> initial) => _load(initial);

  void _load(Map<String, dynamic> initial) {
    for (final f in spec.fields) {
      final v = '${initial[f.key] ?? ''}';
      if (f.kind == BookingFieldKind.choice) {
        // Only a value the spec still offers. A choice removed from the
        // spec would otherwise sit in the dropdown as an option of one,
        // and Flutter asserts on a value that is not in its items.
        if (f.choices.contains(v)) _choices[f.key] = v;
      } else if (_text.containsKey(f.key)) {
        // Re-loading into inputs that already exist — "duplicate the
        // last record" — sets the text rather than leaking a second
        // controller for the same field.
        _text[f.key]!.text = v;
      } else {
        _text[f.key] = TextEditingController(text: v);
      }
    }
  }

  /// The service changed. Keeps whatever the two specs have in common —
  /// somebody who typed a supplier reference and then realised they
  /// picked "Hotel" instead of "Umrah package" should not lose it.
  void switchTo(BookingSpec next) {
    final carried = values();
    dispose();
    _text.clear();
    _choices.clear();
    spec = next;
    _load(carried);
  }

  Map<String, dynamic> values() => {
        for (final e in _text.entries)
          if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
        for (final e in _choices.entries)
          if (e.value.isNotEmpty) e.key: e.value,
      };

  /// The labels of the required fields still empty. Empty list = ready.
  List<String> missing() {
    final v = values();
    return [
      for (final f in spec.fields)
        if (f.required && '${v[f.key] ?? ''}'.trim().isEmpty) f.label,
    ];
  }

  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
  }

  /// One input per field, in spec order. [onChanged] is the caller's
  /// `setState` — a dropdown cannot repaint itself.
  List<Widget> widgets(VoidCallback onChanged, {bool dense = true}) => [
        for (final f in spec.fields)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.xxs),
            child: field(f, onChanged, dense: dense),
          ),
      ];

  Widget field(BookingField f, VoidCallback onChanged,
      {bool dense = true}) {
    final label = f.required ? '${f.label} *' : f.label;
    if (f.kind == BookingFieldKind.choice) {
      return DropdownButtonFormField<String>(
        initialValue: _choices[f.key],
        decoration: InputDecoration(
            labelText: label,
            helperText: f.hint.isEmpty ? null : f.hint,
            helperMaxLines: 3,
            isDense: dense),
        items: [
          for (final c in f.choices)
            DropdownMenuItem(value: c, child: Text(c)),
        ],
        onChanged: (v) {
          _choices[f.key] = v ?? '';
          onChanged();
        },
      );
    }
    return TextField(
      controller: _text[f.key],
      maxLines: f.kind == BookingFieldKind.longText ? 3 : 1,
      keyboardType: f.kind == BookingFieldKind.integer
          ? TextInputType.number
          : f.kind == BookingFieldKind.phone
              ? TextInputType.phone
              : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        helperText: f.hint.isEmpty ? null : f.hint,
        helperMaxLines: 3,
        isDense: dense,
      ),
    );
  }
}

/// How many nights [start] to [end] is, or null when either is missing.
///
/// Derived, never typed. A hotel booking carrying a nights figure that
/// disagrees with its own dates is a booking somebody will argue about
/// at a front desk in Makkah, and the dates are the half the hotel can
/// see.
int? nightsBetween(DateTime? start, DateTime? end) {
  if (start == null || end == null) return null;
  final a = DateTime(start.toLocal().year, start.toLocal().month,
      start.toLocal().day);
  final b = DateTime(end.toLocal().year, end.toLocal().month,
      end.toLocal().day);
  final n = b.difference(a).inDays;
  return n < 0 ? null : n;
}

/// A one-line date/time control, shared by both forms.
class BookingDateField extends StatelessWidget {
  const BookingDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onSet,
    this.withTime = true,
  });

  final String label;
  final DateTime? value;
  final void Function(DateTime?) onSet;

  /// A visa submission is a day; a departure is a moment. Asking for
  /// 00:00 on something that has a real clock time is how a ticketing
  /// deadline ends up half a day out.
  final bool withTime;

  @override
  Widget build(BuildContext context) {
    final l = value?.toLocal();
    final shown = l == null
        ? 'Not set'
        : '${l.day.toString().padLeft(2, '0')}/'
            '${l.month.toString().padLeft(2, '0')}/${l.year}'
            '${withTime ? ' ${l.hour.toString().padLeft(2, '0')}:'
                '${l.minute.toString().padLeft(2, '0')}' : ''}';
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(label,
          style: AppType.bodySmall(color: cc.textTertiary)
              .copyWith(fontSize: 12)),
      subtitle: Text(shown,
          style: AppType.body().copyWith(
              fontSize: 13,
              fontFeatures: const [FontFeature.tabularFigures()])),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (value != null)
          IconButton(
              tooltip: 'Clear date',
              icon: const Icon(Icons.close, size: 15),
              onPressed: () => onSet(null)),
        IconButton(
          tooltip: 'Pick date',
          icon: const Icon(Icons.calendar_today_outlined, size: 15),
          onPressed: () => _pick(context),
        ),
      ]),
    );
  }

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 730)),
      initialDate: value?.toLocal() ?? now,
    );
    if (d == null || !context.mounted) return;
    if (!withTime) {
      onSet(DateTime(d.year, d.month, d.day).toUtc());
      return;
    }
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(value?.toLocal() ?? now),
    );
    if (!context.mounted) return;
    onSet(DateTime(d.year, d.month, d.day, t?.hour ?? 0, t?.minute ?? 0)
        .toUtc());
  }
}
