/// The date filter every report shares: quick presets and a custom
/// range, as calendar days `YYYY-MM-DD`.
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/typography.dart';

enum DatePreset {
  all('All dates'),
  today('Today'),
  yesterday('Yesterday'),
  last7('Last 7 Days'),
  last15('Last 15 Days'),
  last30('Last 30 Days'),
  thisMonth('This Month'),
  lastMonth('Last Month'),
  thisQuarter('This Quarter'),
  thisYear('This Year'),
  custom('Custom Range');

  const DatePreset(this.label);
  final String label;

  static DatePreset byName(String? n) => DatePreset.values
      .firstWhere((p) => p.name == n, orElse: () => DatePreset.thisMonth);
}

String _ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// The first and last day of [preset] counted from [today]; ('', '')
/// for all dates. Custom answers what was typed.
({String from, String to}) presetRange(DatePreset preset, DateTime today,
    {String customFrom = '', String customTo = ''}) {
  final t = DateTime(today.year, today.month, today.day);
  DateTime back(int days) => t.subtract(Duration(days: days));
  switch (preset) {
    case DatePreset.all:
      return (from: '', to: '');
    case DatePreset.today:
      return (from: _ymd(t), to: _ymd(t));
    case DatePreset.yesterday:
      return (from: _ymd(back(1)), to: _ymd(back(1)));
    case DatePreset.last7:
      return (from: _ymd(back(6)), to: _ymd(t));
    case DatePreset.last15:
      return (from: _ymd(back(14)), to: _ymd(t));
    case DatePreset.last30:
      return (from: _ymd(back(29)), to: _ymd(t));
    case DatePreset.thisMonth:
      return (from: _ymd(DateTime(t.year, t.month)), to: _ymd(t));
    case DatePreset.lastMonth:
      return (
        from: _ymd(DateTime(t.year, t.month - 1)),
        to: _ymd(DateTime(t.year, t.month, 0))
      );
    case DatePreset.thisQuarter:
      return (
        from: _ymd(DateTime(t.year, ((t.month - 1) ~/ 3) * 3 + 1)),
        to: _ymd(t)
      );
    case DatePreset.thisYear:
      return (from: _ymd(DateTime(t.year)), to: _ymd(t));
    case DatePreset.custom:
      return (from: customFrom, to: customTo);
  }
}

const _m = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov',
  'Dec'
];

/// `2026-12-05` → `05 Dec 2026`.
String showYmd(String ymd) => ymd.length < 10
    ? ''
    : '${ymd.substring(8, 10)} ${_m[int.parse(ymd.substring(5, 7)) - 1]} '
        '${ymd.substring(0, 4)}';

/// Preset menu, with From and To pickers when the range is custom.
class DateRangeFilter extends StatelessWidget {
  const DateRangeFilter(
      {super.key,
      required this.preset,
      required this.from,
      required this.to,
      required this.onChanged});
  final DatePreset preset;
  final String from, to;
  final void Function(DatePreset preset, String from, String to) onChanged;

  Future<void> _pick(BuildContext context, bool isFrom) async {
    final cur = DateTime.tryParse(isFrom ? from : to) ?? DateTime.now();
    final d = await showDatePicker(
        context: context,
        initialDate: cur,
        firstDate: DateTime(2020),
        lastDate: DateTime(DateTime.now().year + 2));
    if (d == null) return;
    var f = isFrom ? _ymd(d) : from, t = isFrom ? to : _ymd(d);
    // A range typed backwards is put the right way round.
    if (f.isNotEmpty && t.isNotEmpty && f.compareTo(t) > 0) {
      final x = f;
      f = t;
      t = x;
    }
    onChanged(DatePreset.custom, f, t);
  }

  @override
  Widget build(BuildContext context) {
    Widget date(String label, String v, bool isFrom) => OutlinedButton.icon(
          key: ValueKey('date-${isFrom ? 'from' : 'to'}'),
          onPressed: () => _pick(context, isFrom),
          icon: const Icon(Icons.event_outlined, size: 16),
          label: Text(v.isEmpty ? label : '$label ${showYmd(v)}'),
        );
    return Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          PopupMenuButton<DatePreset>(
            key: const ValueKey('date-preset'),
            tooltip: 'Period',
            onSelected: (p) {
              final r = presetRange(p, DateTime.now(),
                  customFrom: from, customTo: to);
              onChanged(p, r.from, r.to);
            },
            itemBuilder: (_) => [
              for (final p in DatePreset.values)
                PopupMenuItem(value: p, child: Text(p.label)),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                  color: cc.surface,
                  border: Border.all(color: cc.line),
                  borderRadius: BorderRadius.circular(8)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.date_range_outlined, size: 16, color: cc.ink700),
                const SizedBox(width: 8),
                Text(preset.label,
                    style: AppType.bodySmall(color: cc.textPrimary)
                        .copyWith(fontWeight: FontWeight.w600)),
                Icon(Icons.arrow_drop_down, size: 18, color: cc.textSecondary),
              ]),
            ),
          ),
          if (preset == DatePreset.custom) ...[
            date('From', from, true),
            date('To', to, false),
          ] else if (from.isNotEmpty)
            Text(
                from == to
                    ? showYmd(from)
                    : '${showYmd(from)} to ${showYmd(to)}',
                style: AppType.bodySmall(color: cc.textTertiary)),
        ]);
  }
}
