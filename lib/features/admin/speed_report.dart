/// How long saves and prints took: on this browser in full, and the
/// slow ones from every desk.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import '../../core/utils/speed_log.dart';
import '../../data/models/cms_models.dart';
import 'widgets/admin_ui.dart';

Future<void> showSpeedReport(BuildContext context) => showDialog<void>(
    context: context, builder: (_) => const SpeedReportDialog());

class SpeedReportDialog extends StatefulWidget {
  const SpeedReportDialog({super.key, this.slowAcrossStaff});

  /// The slow actions every desk reported; read from the activity log
  /// when not given (tests give it).
  final Future<List<ActivityEntry>>? slowAcrossStaff;

  @override
  State<SpeedReportDialog> createState() => _SpeedReportState();
}

class _SpeedReportState extends State<SpeedReportDialog> {
  late final Future<List<ActivityEntry>> _slow =
      widget.slowAcrossStaff ?? _load();

  static Future<List<ActivityEntry>> _load() async {
    if (!FirebaseBootstrap.initialized) return const [];
    final QuerySnapshot<Map<String, dynamic>> s;
    try {
      s = await FirebaseFirestore.instance
          .collection('activity')
          .where('action', isEqualTo: 'slow')
          .limit(200)
          .get();
    } on FirebaseException {
      // Across-staff figures are for the owner and Accounts only.
      return const [];
    }
    final out = [
      for (final d in s.docs) ActivityEntry.fromMap(d.id, d.data()),
    ]..sort((a, b) => (b.at ?? DateTime(2000)).compareTo(a.at ?? DateTime(2000)));
    return out.take(40).toList();
  }

  static String _when(DateTime? t) => t == null
      ? ''
      : '${t.toIso8601String().substring(0, 10)} '
          '${t.toIso8601String().substring(11, 16)}';

  Widget _h(String t) => Padding(
        padding: const EdgeInsets.only(top: AppSpace.md, bottom: AppSpace.sm),
        child: Text(t.toUpperCase(),
            style: AppType.eyebrow(color: cc.textSecondary)
                .copyWith(fontWeight: FontWeight.w700)),
      );

  @override
  Widget build(BuildContext context) {
    final entries = speedEntries();
    final summary = speedSummary(entries);
    Color tone(int ms) => ms >= kSlowMs
        ? cc.error
        : ms >= 2000
            ? cc.warning
            : cc.success;
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Speed report', style: AppType.h2Page()),
          const SizedBox(height: AppSpace.xs),
          Text(
              'How long saves and PDFs took. Anything of '
              '${speedLabel(kSlowMs)} or more counts as slow and is '
              'reported from every desk.',
              style: AppType.bodySmall(color: cc.textSecondary)),
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 720),
        child: ListView(
          shrinkWrap: true,
          children: [
            _h('This browser, last ${entries.length} actions'),
            if (summary.isEmpty)
              Text(
                  'Nothing timed yet. Save or print something and open '
                  'this again.',
                  key: const ValueKey('speed-empty'),
                  style: AppType.body(color: cc.textSecondary))
            else
              for (final r in summary)
                Container(
                  key: ValueKey('speed-row-${r.what}'),
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.smd, vertical: AppSpace.sm),
                  decoration: BoxDecoration(
                    color: cc.surface,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(color: cc.line),
                  ),
                  child: Wrap(
                    spacing: AppSpace.md,
                    runSpacing: 2,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(r.what,
                          style: AppType.body(color: cc.textPrimary)
                              .copyWith(fontWeight: FontWeight.w700)),
                      Text(
                          '${r.count} time${r.count == 1 ? '' : 's'}  ·  '
                          'average ${speedLabel(r.avgMs)}  ·  '
                          'slowest ${speedLabel(r.maxMs)}'
                          '${r.slow > 0 ? '  ·  ${r.slow} slow' : ''}',
                          style: AppType.bodySmall(color: tone(r.avgMs))
                              .copyWith(fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
            _h('Slow actions on every desk'),
            FutureBuilder<List<ActivityEntry>>(
              future: _slow,
              builder: (context, snap) {
                if (snap.hasError) {
                  return Text('Could not read the slow-action log.',
                      style: AppType.body(color: cc.error));
                }
                final rows = snap.data;
                if (rows == null) {
                  return const SizedBox(
                      height: 48,
                      child: Center(child: CircularProgressIndicator()));
                }
                if (rows.isEmpty) {
                  return Text('No slow action has been reported.',
                      key: const ValueKey('speed-no-slow'),
                      style: AppType.body(color: cc.textSecondary));
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final a in rows)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                            '${_when(a.at)}  ·  ${a.byEmail}  ·  '
                            '${a.summary}',
                            style:
                                AppType.bodySmall(color: cc.textPrimary)),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
      actions: [
        if (entries.isNotEmpty)
          TextButton(
            key: const ValueKey('speed-clear'),
            onPressed: () => setState(clearSpeedEntries),
            child: const Text('Clear this browser'),
          ),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }
}
