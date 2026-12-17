/// System Logs — the ledgers the server has been writing all along,
/// finally on screen.
///
/// Four ledgers, one question each:
///  - EMAIL: did any email leave the building, and via which channel?
///    (`emailLog` — every attempt, success or failure, masked recipient)
///  - GATEWAY JOBS: who pressed which admin Gateway button, and what
///    actually happened? (`gatewayJobs` — the durable async job records)
///  - NOTIFICATIONS: did the staff WhatsApp / push for an event really
///    deliver? (`notificationOutbox` — per-number Twilio results)
///  - INTERNAL QUEUE: the deferred internal WhatsApp pings and their
///    drain results (`internalMessages`).
///
/// Read-only by design: these collections are server-write-only in
/// firestore.rules; this screen only ever observes.
library;

import 'widgets/admin_responsive.dart';
import 'speed_report.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

/// Tolerant timestamp: the ledgers are server-written ISO strings
/// today, but one Timestamp-typed doc used to throw on the
/// `as String?` cast and take the whole tab down with it
/// (az-audit 2026-12-07).
String _when(Object? v) {
  final d = switch (v) {
    String s => DateTime.tryParse(s)?.toLocal(),
    Timestamp t => t.toDate().toLocal(),
    DateTime dt => dt.toLocal(),
    _ => null,
  };
  return d == null ? '—' : DateFormat('d MMM, HH:mm:ss').format(d);
}

/// Client-side text search over one ledger row — every value the
/// row carries, nested lists included (their toString carries the
/// text). The ledgers had no search at all: finding one email in
/// 120 rows meant scrolling (az-audit 2026-12-07).
bool _matches(Map<String, dynamic> r, String query) =>
    query.isEmpty || r.values.join(' ').toLowerCase().contains(query);

Stream<List<Map<String, dynamic>>> _tail(String collection,
    {String orderField = 'at'}) {
  if (!FirebaseBootstrap.initialized) {
    return Stream.value(const []);
  }
  // ORDERED at the query. limit() with no orderBy returns Firestore's
  // document-id order — random auto-ids — so once a ledger passed 300
  // docs this screen showed a frozen arbitrary slice and called it
  // "the latest". The 'at'/'deliveredAt' fields are server-written ISO
  // strings on all four ledgers, so descending order is newest-first.
  return FirebaseFirestore.instance
      .collection(collection)
      .orderBy(orderField, descending: true)
      .limit(120)
      .snapshots()
      .map((s) => [
            for (final d in s.docs) {'id': d.id, ...d.data()}
          ]);
}

final emailLogProvider =
    StreamProvider<List<Map<String, dynamic>>>((ref) => _tail('emailLog'));
final gatewayJobsProvider =
    StreamProvider<List<Map<String, dynamic>>>((ref) => _tail('gatewayJobs'));
final notificationOutboxProvider = StreamProvider<List<Map<String, dynamic>>>(
    (ref) => _tail('notificationOutbox'));
final internalQueueProvider = StreamProvider<List<Map<String, dynamic>>>(
    (ref) => _tail('internalMessages'));

class AdminSystemLogs extends ConsumerStatefulWidget {
  const AdminSystemLogs({super.key});

  @override
  ConsumerState<AdminSystemLogs> createState() => _AdminSystemLogsState();
}

class _AdminSystemLogsState extends ConsumerState<AdminSystemLogs>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 4, vsync: this);
  bool _failedOnly = false;
  String _query = '';

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: TablePageColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionToolbar(
            title: 'System Logs',
            subtitle: 'Every email attempt, Gateway action, and staff '
                'notification delivery — with the exact failure reason '
                'when something did not go out.',
            actions: [
              OutlinedButton.icon(
                key: const ValueKey('logs-speed-report'),
                onPressed: () => showSpeedReport(context),
                icon: const Icon(Icons.speed_outlined, size: 16),
                label: const Text('Speed report'),
              ),
              FilterChip(
                label: const Text('Failures only'),
                selected: _failedOnly,
                onSelected: (v) => setState(() => _failedOnly = v),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          TextField(
            onChanged: (v) =>
                setState(() => _query = v.trim().toLowerCase()),
            decoration: const InputDecoration(
              isDense: true,
              prefixIcon: Icon(Icons.search, size: 18),
              labelText: 'Search these logs',
              hintText: 'Recipient, subject, action, error…',
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          ConsoleTabBar(
            controller: _tabs,
            tabs: const [
              'Email',
              'Gateway jobs',
              'Notifications',
              'Internal queue',
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _EmailLogList(failedOnly: _failedOnly, query: _query),
                _GatewayJobsList(failedOnly: _failedOnly, query: _query),
                _OutboxList(failedOnly: _failedOnly, query: _query),
                _InternalQueueList(failedOnly: _failedOnly, query: _query),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The empty answers a ledger can give (spec §3): nothing has
/// happened yet, things happened and the Failures-only filter is
/// hiding all of them, or the search text matches none of them.
/// They used to share one grey note box.
Widget _emptyState({
  required bool failedOnly,
  required String query,
  required IconData icon,
  required String emptyTitle,
  required String emptyMessage,
  required String noFailTitle,
}) =>
    query.isNotEmpty
        ? EmptyState.noMatch(
            title: 'No rows match "$query"',
            message: 'Rows exist, but none contain that text. Clear '
                'the search to see the full ledger.',
          )
        : failedOnly
            ? EmptyState.noMatch(
                title: noFailTitle,
                message: 'Rows exist, but none of them failed. Turn '
                    'off "Failures only" to see the full ledger.',
              )
            : EmptyState.noneExist(
                icon: icon,
                title: emptyTitle,
                message: emptyMessage,
              );

/// One ledger row. Elevation follows the console decision (S-1):
/// e1 + 1px border, like every other resting panel — the flat
/// border-only tile was the odd one out. The timestamp meta is
/// tabular and right-aligned; below 640 it stacks under the title
/// instead of squeezing it (layout restructure §2.15).
Widget _logTile({
  required bool bad,
  required String title,
  required String meta,
  String detail = '',
}) =>
    Container(
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md, vertical: AppSpace.smd),
      decoration: BoxDecoration(
        color: bad ? cc.error.withValues(alpha: .05) : cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: bad ? cc.error : cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: LayoutBuilder(builder: (context, box) {
        final metaText = Text(meta,
            textAlign: TextAlign.right,
            style: AppType.bodySmall(color: cc.textTertiary).copyWith(
                fontSize: 11,
                fontFeatures: const [FontFeature.tabularFigures()]));
        final titleRow = Row(children: [
          Icon(bad ? Icons.error_outline : Icons.check_circle_outline,
              size: 16, color: bad ? cc.error : cc.success),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(title,
                style: AppType.h3().copyWith(fontSize: 13)),
          ),
          if (box.maxWidth >= 640) metaText,
        ]);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            titleRow,
            if (box.maxWidth < 640) ...[
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.only(left: 24),
                child: Align(
                    alignment: Alignment.centerLeft, child: metaText),
              ),
            ],
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(detail,
                  style: AppType.bodySmall(
                          color: bad ? cc.error : cc.textSecondary)
                      .copyWith(fontSize: 11.5)),
            ],
          ],
        );
      }),
    );

class _EmailLogList extends ConsumerWidget {
  const _EmailLogList({required this.failedOnly, required this.query});
  final bool failedOnly;
  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Loading, denied and genuinely-empty are three different
    // answers. Flattened to `?? const []` they all rendered the empty
    // note — so a log a staff member cannot read said "nothing has
    // happened", which is the most reassuring possible way to be wrong.
    final rowsAsync = ref.watch(emailLogProvider);
    if (!rowsAsync.hasValue) {
      return AsyncSection<List<Map<String, dynamic>>>(
          value: rowsAsync,
          what: 'the email log',
          onRetry: () => ref.invalidate(emailLogProvider),
          builder: (_) => const SizedBox.shrink());
    }
    final rows = rowsAsync.value!;
    final shown = rows
        .where((r) =>
            (!failedOnly || r['ok'] != true) && _matches(r, query))
        .toList();
    if (shown.isEmpty) {
      return _emptyState(
        failedOnly: failedOnly,
        query: query,
        icon: Icons.mark_email_read_outlined,
        emptyTitle: 'No emails attempted yet',
        emptyMessage: 'Quotation emails land here the moment the desk '
            'approves a quote (Settings › integrations must have '
            '"Email customers" on).',
        noFailTitle: 'No failed emails on record',
      );
    }
    return ListView(children: [
      for (final r in shown)
        _logTile(
          bad: r['ok'] != true,
          title: '${r['to'] ?? '—'} · ${r['subject'] ?? ''}',
          meta: '${r['via'] ?? ''} · ${_when(r['at'])}',
          detail: r['ok'] == true
              ? ''
              : '${r['error'] ?? 'send failed'}',
        ),
    ]);
  }
}

class _GatewayJobsList extends ConsumerWidget {
  const _GatewayJobsList({required this.failedOnly, required this.query});
  final bool failedOnly;
  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Loading, denied and genuinely-empty are three different
    // answers. Flattened to `?? const []` they all rendered the empty
    // note — so a log a staff member cannot read said "nothing has
    // happened", which is the most reassuring possible way to be wrong.
    final rowsAsync = ref.watch(gatewayJobsProvider);
    if (!rowsAsync.hasValue) {
      return AsyncSection<List<Map<String, dynamic>>>(
          value: rowsAsync,
          what: 'the Gateway job log',
          onRetry: () => ref.invalidate(gatewayJobsProvider),
          builder: (_) => const SizedBox.shrink());
    }
    final rows = rowsAsync.value!;
    final shown = rows
        .where((r) =>
            (!failedOnly || r['status'] == 'failed') &&
            _matches(r, query))
        .toList();
    if (shown.isEmpty) {
      return _emptyState(
        failedOnly: failedOnly,
        query: query,
        icon: Icons.bolt_outlined,
        emptyTitle: 'No Gateway actions run yet',
        emptyMessage: 'Every admin button that talks to Google Sheets '
            '(create sheet, sync tabs, rotate token, test, email '
            'quotation) is recorded here with who ran it and what '
            'happened.',
        noFailTitle: 'No failed Gateway jobs on record',
      );
    }
    return ListView(children: [
      for (final r in shown)
        _logTile(
          bad: r['status'] == 'failed',
          title: '${r['action'] ?? '—'} · ${r['by'] ?? ''}',
          meta: '${r['status'] ?? ''} · ${_when(r['at'])}',
          detail: r['status'] == 'failed'
              ? '${r['error'] ?? 'failed'}'
              : (r['status'] == 'running'
                  ? 'Still running — the result lands here when the '
                      'Gateway answers.'
                  : ''),
        ),
    ]);
  }
}

class _OutboxList extends ConsumerWidget {
  const _OutboxList({required this.failedOnly, required this.query});
  final bool failedOnly;
  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A DENIED read must not wear the empty state's clothes: for a
    // systemAdmin without the outbox read this tab rendered "no
    // notifications delivered yet" — an all-clear that was actually a
    // locked door. Loading, denied and genuinely-empty are three
    // answers. Flattened to `?? const []` they all rendered the empty
    // note — so a log a staff member cannot read said "nothing has
    // happened", which is the most reassuring possible way to be wrong.
    final rowsAsync = ref.watch(notificationOutboxProvider);
    if (!rowsAsync.hasValue) {
      return AsyncSection<List<Map<String, dynamic>>>(
          value: rowsAsync,
          what: 'the notification ledger',
          onRetry: () => ref.invalidate(notificationOutboxProvider),
          builder: (_) => const SizedBox.shrink());
    }
    final rows = rowsAsync.value!;
    bool anyFailed(Map<String, dynamic> r) {
      // The filter must agree with the tile's own `bad` verdict:
      // it used to look only at the WhatsApp list, so a row that
      // GAVE UP (failed == true) or lost push deliveries vanished
      // under "Failures only" (az-audit 2026-12-07).
      if (r['failed'] == true) return true;
      final wa = r['whatsapp'] as List? ?? const [];
      if (wa.any((x) => x is Map && x['ok'] != true)) return true;
      final push = r['push'] as List? ?? const [];
      return push.any(
          (x) => x is Map && ((x['failed'] as num?) ?? 0) > 0);
    }

    final shown = rows
        .where((r) =>
            (!failedOnly || anyFailed(r)) && _matches(r, query))
        .toList();
    if (shown.isEmpty) {
      return _emptyState(
        failedOnly: failedOnly,
        query: query,
        icon: Icons.notifications_outlined,
        emptyTitle: 'No staff notifications delivered yet',
        emptyMessage: 'Each event\'s WhatsApp and push delivery '
            'results land here — including the exact Twilio error '
            'when a number did not receive its message.',
        noFailTitle: 'No failed deliveries on record',
      );
    }
    return ListView(children: [
      for (final r in shown)
        Builder(builder: (context) {
          final wa = [
            for (final x in (r['whatsapp'] as List? ?? const []))
              if (x is Map) Map<String, dynamic>.from(x)
          ];
          final push = [
            for (final x in (r['push'] as List? ?? const []))
              if (x is Map) Map<String, dynamic>.from(x)
          ];
          final failed = wa.where((x) => x['ok'] != true).toList();
          final okCount = wa.length - failed.length;
          final skipped = r['skipped'] as String? ?? '';
          final recipients = [
            for (final x in (r['recipients'] as List? ?? const [])) '$x'
          ];
          final attempts = (r['attempts'] as num?)?.toInt() ?? 0;
          final held = r['heldFor'] as String? ?? '';
          final sendAfter = r['sendAfter'] as String? ?? '';
          final detail = [
            // The event and its loudness, which is what the operator
            // needs to change the policy rather than chase the symptom.
            if ((r['event'] ?? '') != '')
              '${r['event']}'
                  '${(r['priority'] ?? '') == '' ? '' : ' · ${r['priority']}'}',
            if (recipients.isNotEmpty)
              'To: ${recipients.length} '
                  '${recipients.length == 1 ? 'person' : 'people'} — '
                  '${recipients.take(4).join(', ')}'
                  '${recipients.length > 4 ? '…' : ''}',
            if (skipped.isNotEmpty) 'skipped: $skipped',
            if (wa.isNotEmpty)
              'WhatsApp: $okCount ok'
                  '${failed.isEmpty ? '' : ' · ${failed.length} failed'}',
            for (final f in failed)
              '  ${f['who'] ?? ''} ${_maskPhone('${f['to'] ?? ''}')}: '
                  '${f['error'] ?? 'HTTP ${f['status'] ?? '?'}'}',
            for (final p in push)
              'Push: ${p['sent'] ?? 0} sent'
                  '${(p['failed'] ?? 0) == 0 ? '' : ' · ${p['failed']} failed'}',
            if (attempts > 1) 'attempt $attempts',
            // Held and failed are different answers, and an operator
            // told the wrong one either chases nothing or ignores a
            // real outage.
            if (held.isNotEmpty && r['delivered'] != true)
              'HELD ($held) until ${_when(sendAfter)}',
            if (held.isEmpty && sendAfter.isNotEmpty &&
                r['delivered'] != true)
              'retrying after ${_when(sendAfter)}',
            if (r['failed'] == true)
              'GAVE UP after $attempts attempts',
            if (r['delivered'] != true && sendAfter.isEmpty)
              'not processed yet',
          ].join('\n');
          return _logTile(
            bad: failed.isNotEmpty || r['failed'] == true,
            title:
                '${r['title'] ?? r['type'] ?? '—'}'
                '${(r['dept'] ?? '') == '' ? '' : ' · ${r['dept']}'}',
            meta: _when(r['deliveredAt'] ?? r['at']),
            detail: detail,
          );
        }),
    ]);
  }
}

/// Numbers in this ledger are staff/CEO numbers; show enough to
/// recognise, not enough to harvest.
String _maskPhone(String p) =>
    p.length < 6 ? p : '${p.substring(0, 4)}•••${p.substring(p.length - 3)}';

class _InternalQueueList extends ConsumerWidget {
  const _InternalQueueList(
      {required this.failedOnly, required this.query});
  final bool failedOnly;
  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Same as the notifications tab: denied is not empty.
    // Loading, denied and genuinely-empty are three different
    // answers. Flattened to `?? const []` they all rendered the empty
    // note — so a log a staff member cannot read said "nothing has
    // happened", which is the most reassuring possible way to be wrong.
    final rowsAsync = ref.watch(internalQueueProvider);
    if (!rowsAsync.hasValue) {
      return AsyncSection<List<Map<String, dynamic>>>(
          value: rowsAsync,
          what: 'the internal queue',
          onRetry: () => ref.invalidate(internalQueueProvider),
          builder: (_) => const SizedBox.shrink());
    }
    final rows = rowsAsync.value!;
    final shown = rows
        .where((r) =>
            (!failedOnly ||
                (r['sent'] != true &&
                    '${r['error'] ?? ''}'.isNotEmpty)) &&
            _matches(r, query))
        .toList();
    if (shown.isEmpty) {
      return _emptyState(
        failedOnly: failedOnly,
        query: query,
        icon: Icons.schedule_outlined,
        emptyTitle: 'The internal queue is empty',
        emptyMessage: 'Quote-arrival pings to the office number queue '
            'here (quiet hours hold them) and drain hourly.',
        noFailTitle: 'No failed internal messages on record',
      );
    }
    return ListView(children: [
      for (final r in shown)
        _logTile(
          bad: r['sent'] != true && '${r['error'] ?? ''}'.isNotEmpty,
          title: '${r['body'] ?? '—'}',
          meta:
              '${r['sent'] == true ? 'sent' : 'queued'} · ${_when(r['at'])}',
          detail: '${r['error'] ?? ''}',
        ),
    ]);
  }
}
