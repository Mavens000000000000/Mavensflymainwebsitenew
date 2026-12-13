/// The figures above the report cards: sales, collections, what is
/// owed, and where confirmed business comes from. Every number is the
/// server's; a block the login may not see is not sent, so not drawn.
library;

import 'package:flutter/material.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';

Map<String, dynamic> _m(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : const {};
num _n(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;
List<Map<String, dynamic>> _rows(Object? v) =>
    [for (final r in (v is List ? v : const [])) _m(r)];

/// [onOpen]: the report key and the filters a tap opens it with.
class ReportCharts extends StatelessWidget {
  const ReportCharts({super.key, required this.summary, required this.onOpen});
  final Map<String, dynamic> summary;
  final void Function(String report, Map<String, String> filters) onOpen;

  @override
  Widget build(BuildContext context) {
    final sales = _m(summary['sales']);
    final coll = _m(summary['collections']);
    final recv = _m(summary['receivables']);
    final services = _rows(_m(summary['byService'])['rows']);
    final agents = _rows(_m(summary['topAgents'])['rows']);
    final d90 = {
      for (final e in _m(_m(summary['byService'])['range']).entries)
        e.key: '${e.value}',
    };
    final tm = _m(sales['thisMonth']);
    final lm = _m(sales['lastMonth']);
    final tiles = <Widget>[
      if (sales.isNotEmpty) ...[
        _Stat(
            id: 'confirmed',
            label: 'Confirmed this month',
            value: 'PKR ${money(_n(tm['confirmedPkr']))}',
            now: _n(tm['confirmedPkr']),
            before: _n(lm['confirmedPkr']),
            onTap: () => onOpen(
                'quotations', {'preset': 'thisMonth', 'status': 'Confirmed'})),
        _Stat(
            id: 'quoted',
            label: 'Quoted this month',
            value: 'PKR ${money(_n(tm['quotedPkr']))}',
            now: _n(tm['quotedPkr']),
            before: _n(lm['quotedPkr']),
            onTap: () => onOpen('quotations', {'preset': 'thisMonth'})),
        _Stat(
            id: 'conversion',
            label: 'Conversion this month',
            value: '${_n(tm['conversion'])}%',
            note: '${_n(tm['confirmed'])} of ${_n(tm['count'])} quotations',
            onTap: () => onOpen('staffSales', {'preset': 'thisMonth'})),
      ],
      if (coll.isNotEmpty)
        _Stat(
            id: 'collections',
            label: 'Collected this month',
            value: 'PKR ${money(_n(coll['thisMonthPkr']))}',
            now: _n(coll['thisMonthPkr']),
            before: _n(coll['lastMonthPkr']),
            onTap: () => onOpen('collections', {'preset': 'thisMonth'})),
      if (recv.isNotEmpty)
        _Stat(
            id: 'receivables',
            label: summary['collections'] == null
                ? 'My unpaid invoices'
                : 'Outstanding receivables',
            value: 'PKR ${money(_n(recv['totalPkr']))}',
            note: '${_n(recv['count'])} unpaid invoices',
            onTap: () => onOpen('receivables', const {})),
    ];
    final bars = <Widget>[
      if (recv.isNotEmpty && _n(recv['totalPkr']) > 0)
        _Bars(
            id: 'ageing',
            title: 'RECEIVABLES BY AGE',
            rows: _rows(recv['ageing']),
            onTap: (_) => onOpen('receivables', const {})),
      if (services.isNotEmpty)
        _Bars(
            id: 'services',
            title: 'CONFIRMED BY SERVICE · LAST 90 DAYS',
            rows: services,
            onTap: (name) => onOpen('quotations', {...d90, 'service': name})),
      if (agents.isNotEmpty)
        _Bars(
            id: 'agents',
            title: 'TOP AGENTS · LAST 90 DAYS',
            rows: agents,
            onTap: (name) => onOpen('quotations', {...d90, 'agent': name})),
    ];
    if (tiles.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: AppSpace.smd, runSpacing: AppSpace.smd, children: tiles),
      if (bars.isNotEmpty) ...[
        const SizedBox(height: AppSpace.smd),
        Wrap(spacing: AppSpace.smd, runSpacing: AppSpace.smd, children: bars),
      ],
    ]);
  }
}

class _Stat extends StatelessWidget {
  const _Stat(
      {required this.id,
      required this.label,
      required this.value,
      required this.onTap,
      this.now,
      this.before,
      this.note = ''});
  final String id, label, value, note;
  final num? now, before;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Against last month: said only when last month had something.
    var trend = note;
    Color color = cc.textTertiary;
    if (now != null && before != null) {
      if (before! > 0) {
        final pct = ((now! - before!) * 100 / before!).round();
        trend = '${pct >= 0 ? 'Up' : 'Down'} ${pct.abs()}% vs last month';
        color = pct >= 0 ? cc.success : cc.error;
      } else {
        trend = 'Nothing last month';
      }
    }
    return Material(
      color: cc.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        key: ValueKey('chart-stat-$id'),
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: Container(
          width: 232,
          padding: const EdgeInsets.all(AppSpace.smd),
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: cc.line)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label.toUpperCase(),
                style: AppType.eyebrow(color: cc.textTertiary)),
            const SizedBox(height: 6),
            FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value, style: AppType.h3(color: cc.textPrimary))),
            const SizedBox(height: 4),
            Text(trend,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall(color: color)),
          ]),
        ),
      ),
    );
  }
}

class _Bars extends StatelessWidget {
  const _Bars(
      {required this.id,
      required this.title,
      required this.rows,
      required this.onTap});
  final String id, title;
  final List<Map<String, dynamic>> rows;
  final void Function(String name) onTap;

  @override
  Widget build(BuildContext context) {
    final top = rows.fold<num>(0, (a, r) => _n(r['valuePkr']) > a
        ? _n(r['valuePkr'])
        : a);
    return Container(
      key: ValueKey('chart-bars-$id'),
      width: 360,
      padding: const EdgeInsets.all(AppSpace.smd),
      decoration: BoxDecoration(
          color: cc.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: cc.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: AppType.eyebrow(color: cc.textTertiary)),
        const SizedBox(height: AppSpace.sm),
        for (final r in rows)
          InkWell(
            key: ValueKey('chart-bar-$id-${r['name']}'),
            onTap: () => onTap('${r['name']}'),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                          child: Text('${r['name']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.bodySmall(
                                  color: cc.textPrimary))),
                      Text('PKR ${money(_n(r['valuePkr']))}',
                          style:
                              AppType.bodySmall(color: cc.textSecondary)),
                    ]),
                    const SizedBox(height: 3),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                          minHeight: 6,
                          value: top <= 0 ? 0 : _n(r['valuePkr']) / top,
                          backgroundColor: cc.mist,
                          color: cc.ink800),
                    ),
                  ]),
            ),
          ),
      ]),
    );
  }
}
