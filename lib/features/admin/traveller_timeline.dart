/// One traveller's history in date order: imported, allocated,
/// invoiced, paid, and where the visa and travel stand now.
library;

import 'package:flutter/material.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/traveller_lists.dart';

Future<void> showTravellerTimeline(BuildContext context,
        {required String travellerKey,
        required String name,
        Future<TravellerTimeline> Function(String key) load =
            fetchTravellerTimeline}) =>
    showDialog<void>(
      context: context,
      builder: (_) =>
          _TimelineDialog(travellerKey: travellerKey, name: name, load: load),
    );

class _TimelineDialog extends StatefulWidget {
  const _TimelineDialog(
      {required this.travellerKey, required this.name, required this.load});
  final String travellerKey, name;
  final Future<TravellerTimeline> Function(String key) load;

  @override
  State<_TimelineDialog> createState() => _TimelineDialogState();
}

class _TimelineDialogState extends State<_TimelineDialog> {
  late Future<TravellerTimeline> _future = widget.load(widget.travellerKey);

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  String _day(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso.isEmpty ? 'No date' : iso;
    final l = iso.length > 10 ? d.toLocal() : d;
    return '${l.day} ${_months[l.month - 1]} ${l.year}';
  }

  (IconData, Color) _look(String kind) => switch (kind) {
        'import' => (Icons.upload_file_outlined, cc.textSecondary),
        'account' => (Icons.business_outlined, cc.info),
        'invoice' => (Icons.receipt_long_outlined, cc.gold700),
        'payment' => (Icons.payments_outlined, cc.success),
        'released' => (Icons.undo, cc.error),
        'visa' => (Icons.airplane_ticket_outlined, cc.info),
        _ => (Icons.circle_outlined, cc.textSecondary),
      };

  Widget _line(TimelineEvent e, {bool dated = true}) {
    final (icon, color) = _look(e.kind);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.title,
                    style: AppType.bodySmall(color: cc.textPrimary)
                        .copyWith(fontWeight: FontWeight.w700)),
                if (e.detail.isNotEmpty)
                  Text(e.detail,
                      style: AppType.bodySmall(color: cc.textSecondary)),
              ]),
        ),
        if (dated)
          Text(_day(e.at), style: AppType.bodySmall(color: cc.textTertiary)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.name),
      content: SizedBox(
        width: 520,
        child: FutureBuilder<TravellerTimeline>(
          future: _future,
          builder: (context, snap) {
            if (snap.hasError) {
              return Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${snap.error}',
                    style: AppType.bodySmall(color: cc.error)),
                TextButton(
                    onPressed: () => setState(() =>
                        _future = widget.load(widget.travellerKey)),
                    child: const Text('Try again')),
              ]);
            }
            final t = snap.data;
            if (t == null) {
              return const SizedBox(
                  height: 120,
                  child: Center(child: CircularProgressIndicator()));
            }
            return SingleChildScrollView(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (t.passportNumber.isNotEmpty)
                      Text('Passport ${t.passportNumber}',
                          style: AppType.bodySmall(color: cc.textSecondary)),
                    if (t.now.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.sm),
                      Text('WHERE IT STANDS NOW',
                          style: AppType.labelSmall(color: cc.textTertiary)),
                      Container(
                        key: const ValueKey('timeline-now'),
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpace.sm),
                        decoration: BoxDecoration(
                            color: cc.mist,
                            borderRadius:
                                BorderRadius.circular(AppRadius.md)),
                        child: Column(children: [
                          for (final e in t.now) _line(e, dated: false),
                        ]),
                      ),
                    ],
                    const SizedBox(height: AppSpace.md),
                    Text('HISTORY',
                        style: AppType.labelSmall(color: cc.textTertiary)),
                    if (t.events.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text('Nothing is recorded yet.',
                            style:
                                AppType.bodySmall(color: cc.textSecondary)),
                      ),
                    for (final e in t.events) _line(e),
                  ]),
            );
          },
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }
}
