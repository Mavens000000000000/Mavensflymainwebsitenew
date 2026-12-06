/// Did the request actually reach the supplier, and did anything come
/// back?
///
/// Every fan-out writes `requestFanout/<id>` — who was told, whether their
/// sheet accepted the row, whether the WhatsApp sent. Every scheduled pull
/// writes `vendorPulls/<id>` — how many rows came back and the reason any
/// sheet could not be read. Both have been correct and **invisible**: the
/// data was written and nothing anywhere displayed it.
///
/// That gap is the whole reason "vendor sheets not working" was a hunch
/// rather than a diagnosis. A supplier whose Apps Script is deployed with
/// the wrong access setting, or who is still running the write-only
/// version, or who has no endpoint configured at all, looks exactly like a
/// supplier who simply has not replied yet.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import '../../data/models/vendor.dart';
import 'admin_hotel_desk.dart' show vendorsProvider;

/// One attempt to reach the suppliers for one request.
class FanoutRecord {
  const FanoutRecord({
    required this.id,
    required this.reference,
    required this.at,
    required this.service,
    required this.vendors,
    required this.master,
    this.held = '',
    this.error = '',
    this.piiField = '',
  });

  final String id;
  final String reference;
  final DateTime? at;
  final String service;

  /// `{vendor, name, sheet}` per supplier. `sheet` is `ok`,
  /// `not configured`, or `failed <status>: <body>`.
  final List<Map<String, dynamic>> vendors;
  final String master;

  /// Why the server declined to send at all — 'pipeline off', 'service
  /// X disabled', 'awaiting manual send', 'missing required fields'.
  /// Empty when a delivery was actually attempted. A held attempt used
  /// to write no record here at all, so a decision the desk needed to
  /// see was invisible and the Send dialog waited forever for it.
  final String held;

  /// A named failure of the whole attempt (pii_in_payload,
  /// empty_requirement_payload), as opposed to one supplier failing.
  final String error;

  /// Which field carried the customer's own contact details, when the
  /// failure was `pii_in_payload`. The badge used to say only that the
  /// request had gone nowhere, so the one action that fixes it — edit
  /// that field and press resend — was not discoverable from the desk.
  final String piiField;

  /// The failure, in words an operator can act on.
  String get errorExplained {
    if (error.isEmpty) return '';
    if (error == 'pii_in_payload') {
      final where = piiField.isEmpty ? 'one of the request fields'
          : '"$piiField"';
      return 'nothing was sent — $where carries the customer\'s own '
          'phone, email or name, and a supplier must never receive it. '
          'Edit that field and press resend.';
    }
    if (error == 'empty_requirement_payload') {
      return 'nothing was sent — the request has no requirement a '
          'supplier could quote against. Fill the service fields and '
          'press resend.';
    }
    return error;
  }

  int get delivered => vendors.where((v) => v['sheet'] == 'ok').length;
  int get failed =>
      vendors.where((v) => '${v['sheet']}'.startsWith('failed')).length;
  int get unconfigured =>
      vendors.where((v) => v['sheet'] == 'not configured').length;

  factory FanoutRecord.fromMap(String id, Map<String, dynamic> m) =>
      FanoutRecord(
        id: id,
        // Stringified, not cast: one non-string field from the
        // server threw inside the stream map and blanked the
        // whole distributions section (az-audit 2026-12-07).
        reference: '${m['reference'] ?? m['requestId'] ?? id}',
        at: DateTime.tryParse('${m['at'] ?? ''}')?.toLocal(),
        service: '${m['service'] ?? ''}',
        vendors: [
          for (final v in (m['vendors'] as List? ?? const []))
            if (v is Map) Map<String, dynamic>.from(v),
        ],
        master: '${m['master'] ?? ''}',
        held: '${m['held'] ?? ''}',
        error: '${m['error'] ?? ''}',
        piiField: '${m['piiField'] ?? ''}',
      );
}

final fanoutRecordsProvider = StreamProvider<List<FanoutRecord>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  // Ordered at the query: limit() alone returns document-id order, so
  // past 200 records this screen froze on an arbitrary slice while
  // calling itself "delivery health". 'at' is server-written on every
  // fan-out record.
  return FirebaseFirestore.instance
      .collection('requestFanout')
      .orderBy('at', descending: true)
      .limit(200)
      .snapshots()
      .map((s) => [
            for (final d in s.docs) FanoutRecord.fromMap(d.id, d.data())
          ]);
});

/// One scheduled pull: which suppliers answered, how many rows came
/// back, and the exact reason any sheet could not be read.
class PullRecord {
  const PullRecord({required this.at, required this.vendors});

  final DateTime? at;

  /// `{vendor, name, result, rows?, written?}` — `result` is `ok`,
  /// `not configured`, or `failed: <reason>`.
  final List<Map<String, dynamic>> vendors;

  int get failed =>
      vendors.where((v) => '${v['result']}'.startsWith('failed')).length;
  // num, not int: a double-typed count from the server threw on
  // the cast and errored the whole pulls stream (az-audit
  // 2026-12-07).
  int get written => vendors.fold(
      0, (total, v) => total + ((v['written'] as num?)?.toInt() ?? 0));

  factory PullRecord.fromMap(Map<String, dynamic> m) => PullRecord(
        at: DateTime.tryParse('${m['at'] ?? ''}')?.toLocal(),
        vendors: [
          for (final v in (m['vendors'] as List? ?? const []))
            if (v is Map) Map<String, dynamic>.from(v),
        ],
      );
}

final vendorPullsProvider = StreamProvider<List<PullRecord>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  // Same ordering fix as fanoutRecordsProvider — and 40 is all the
  // screen shows, so 300 was 260 documents downloaded to be thrown
  // away on every snapshot.
  return FirebaseFirestore.instance
      .collection('vendorPulls')
      .orderBy('at', descending: true)
      .limit(40)
      .snapshots()
      .map((s) =>
          [for (final d in s.docs) PullRecord.fromMap(d.data())]);
});

/// A tolerant date format: these come from the server as ISO strings.
String _when(DateTime? d) =>
    d == null ? '—' : DateFormat('d MMM, HH:mm').format(d);

/// Delivery health: one screen that answers "is the pipeline working".
class AdminDeliveryTab extends ConsumerWidget {
  const AdminDeliveryTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vendorsAsync = ref.watch(vendorsProvider);
    final fanoutsAsync = ref.watch(fanoutRecordsProvider);
    final pullsAsync = ref.watch(vendorPullsProvider);
    final vendors = vendorsAsync.value ?? const <Vendor>[];
    final fanouts = fanoutsAsync.value ?? const <FanoutRecord>[];
    final pulls = pullsAsync.value ?? const <PullRecord>[];
    // A stream that has not landed yet is not an empty desk: the
    // sections below say "loading" instead of "nothing here"
    // until their first snapshot arrives (slice-10 T-M5).
    final loading = vendorsAsync.isLoading ||
        fanoutsAsync.isLoading ||
        pullsAsync.isLoading;

    // Per-section stream errors with retry (close-out): the three
    // streams are independent, so one failing must not blank the
    // other two — each section names its own failure and offers
    // its own Retry (invalidate = re-subscribe). Previously an
    // error rendered as "empty", indistinguishable from no data.
    Widget errorBanner(String what, Object error, VoidCallback retry) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(
          color: cc.error.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: cc.error.withValues(alpha: .4)),
        ),
        child: Row(children: [
          Icon(Icons.error_outline, size: 18, color: cc.error),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text('$what could not be loaded. $error',
                style: AppType.bodySmall(color: cc.error)),
          ),
          const SizedBox(width: AppSpace.sm),
          OutlinedButton.icon(
            onPressed: retry,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Retry'),
          ),
        ]),
      );
    }

    return ListView(
      children: [
        if (loading) _loadingRow(),
        _sectionHead(
            Icons.health_and_safety_outlined, 'Supplier health'),
        const SizedBox(height: 4),
        Text(
            'Every supplier, whether their sheet is reachable, and the '
            'exact reason if it is not. A supplier with no endpoint looks '
            'the same as one who has not replied — until you look here.',
            style: AppType.bodySmall(color: cc.textSecondary)
                .copyWith(fontSize: 12)),
        const SizedBox(height: AppSpace.md),
        if (vendorsAsync.hasError)
          errorBanner('Supplier health', vendorsAsync.error!,
              () => ref.invalidate(vendorsProvider))
        else if (vendors.isEmpty && !vendorsAsync.isLoading)
          _empty('No suppliers yet. Add them under Vendors.')
        else
          for (final v in vendors) _vendorHealth(v),
        const SizedBox(height: AppSpace.xl),
        _sectionHead(
            Icons.outbox_outlined, 'Recent distributions'),
        const SizedBox(height: 4),
        Text(
            'One row per request that went out. "Delivered" means that '
            'supplier\'s sheet accepted the row.',
            style: AppType.bodySmall(color: cc.textSecondary)
                .copyWith(fontSize: 12)),
        const SizedBox(height: AppSpace.md),
        if (fanoutsAsync.hasError)
          errorBanner('Recent distributions', fanoutsAsync.error!,
              () => ref.invalidate(fanoutRecordsProvider))
        else if (fanouts.isEmpty && !fanoutsAsync.isLoading)
          _empty(
              'Nothing distributed yet. This fills in once the Cloud '
              'Functions are deployed and a request comes in.')
        else
          for (final f in fanouts.take(50)) _fanoutTile(f),
        const SizedBox(height: AppSpace.xl),
        _sectionHead(Icons.cloud_download_outlined, 'Recent pulls'),
        const SizedBox(height: 4),
        Text(
            'Every scheduled read of the supplier sheets. A quiet '
            'supplier and a broken sheet look identical on the desk — '
            'this is where they differ.',
            style: AppType.bodySmall(color: cc.textSecondary)
                .copyWith(fontSize: 12)),
        const SizedBox(height: AppSpace.md),
        if (pullsAsync.hasError)
          errorBanner('Recent pulls', pullsAsync.error!,
              () => ref.invalidate(vendorPullsProvider))
        else if (pulls.isEmpty && !pullsAsync.isLoading)
          _empty('No pulls recorded yet. The server pulls on the '
              'schedule set in Vendor pipeline › Pull every.')
        else
          for (final p in pulls) _pullTile(p),
      ],
    );
  }

  Widget _loadingRow() => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.md),
        child: Row(children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
                strokeWidth: 2, color: cc.gold600),
          ),
          const SizedBox(width: AppSpace.sm),
          Text('Loading delivery data…',
              style: AppType.bodySmall(color: cc.textSecondary)),
        ]),
      );

  /// Section header in the console's card grammar: icon chip +
  /// title. The explanation sentence stays under it.
  Widget _sectionHead(IconData icon, String title) {
    return Row(children: [
      Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: cc.gold100,
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
        child: Icon(icon, size: 16, color: cc.gold600),
      ),
      const SizedBox(width: AppSpace.sm),
      Text(title, style: AppType.h3().copyWith(fontSize: 15)),
    ]);
  }

  Widget _empty(String message) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(
          color: cc.paper,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: cc.line),
        ),
        child: Text(message,
            style: AppType.bodySmall(color: cc.textSecondary)),
      );

  Widget _vendorHealth(Vendor v) {
    // Three distinct states, and the distinction is the point: an
    // unconfigured supplier is a setup task, a failing one is a broken
    // sheet, and a quiet one is working.
    final (icon, colour, line) = switch (v) {
      _ when !v.enabled => (
          Icons.pause_circle_outline,
          cc.textTertiary,
          'Disabled — receives nothing',
        ),
      _ when v.sheetWebhookUrl.isEmpty => (
          Icons.link_off,
          cc.gold700,
          'No sheet endpoint set — requests reach them by WhatsApp only, '
              'and no quote can come back',
        ),
      // A client/transport abort ("status 0", AbortError) is a
      // connection blip on OUR side — the supplier's sheet may be
      // perfectly healthy, and the scheduled pull retries it anyway.
      // Neutral, never red: only a server-CONFIRMED failure (real HTTP
      // status or error body) may claim the vendor is broken.
      _ when isTransientVendorError(v.lastError) => (
          Icons.sync_problem,
          cc.textTertiary,
          'Unknown — the last read was cut off mid-flight (connection '
              'blip, not the supplier). Retries automatically on the '
              'next pull.',
        ),
      _ when v.lastError.isNotEmpty => (
          Icons.error_outline,
          cc.error,
          v.lastError,
        ),
      _ when v.lastSyncAt == null => (
          Icons.schedule,
          cc.textTertiary,
          'Configured, not yet contacted',
        ),
      _ => (
          Icons.check_circle_outline,
          cc.success,
          'Reachable — last read ${_when(v.lastSyncAt)}',
        ),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: colour),
        const SizedBox(width: AppSpace.sm2),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: Text(v.name.isEmpty ? v.id : v.name,
                      style: AppType.h3().copyWith(fontSize: 13.5)),
                ),
                if (v.serviceKeys.isNotEmpty)
                  Flexible(
                    child: Text(v.serviceKeys.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style:
                            AppType.bodySmall(color: cc.textTertiary)
                                .copyWith(fontSize: 11)),
                  ),
              ]),
              const SizedBox(height: 2),
              // The supplier's endpoint URL is a bearer credential and is
              // never rendered — only whether one exists, and what
              // happened when it was last used.
              Text(line,
                  style: AppType.bodySmall(color: colour)
                      .copyWith(fontSize: 11.5)),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _pullTile(PullRecord p) {
    final bad = p.failed > 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: bad ? cc.error.withValues(alpha: .07) : cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: bad ? cc.error : cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(
                  '${p.vendors.length} supplier'
                  '${p.vendors.length == 1 ? '' : 's'} checked · '
                  '${p.written} new quote${p.written == 1 ? '' : 's'}',
                  style: AppType.h3().copyWith(fontSize: 13)),
            ),
            Text(_when(p.at),
                style: AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(fontSize: 11, fontFeatures: const [
                  FontFeature.tabularFigures()
                ])),
          ]),
          // Same rule as distributions: only the failures expand.
          for (final v in p.vendors)
            if ('${v['result']}'.startsWith('failed')) ...[
              const SizedBox(height: 3),
              Text('  ${v['name'] ?? v['vendor']}: ${v['result']}',
                  style: AppType.bodySmall(color: cc.error)
                      .copyWith(fontSize: 11)),
            ],
        ],
      ),
    );
  }

  Widget _fanoutTile(FanoutRecord f) {
    final bad = f.failed > 0 || f.error.isNotEmpty ||
        (f.delivered == 0 && f.vendors.isNotEmpty);
    // Held is not a failure — it is a decision, usually the admin's own
    // — so it reads amber and says what to change, rather than red.
    final heldOnly = f.held.isNotEmpty && !bad;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: bad
            ? cc.error.withValues(alpha: .07)
            : heldOnly ? cc.gold100 : cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: bad
            ? cc.error
            : heldOnly ? cc.gold500 : cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(
                  '${f.reference}'
                  '${f.service.isEmpty ? '' : ' · ${f.service}'}',
                  style: AppType.h3().copyWith(fontSize: 13)),
            ),
            Text(_when(f.at),
                style: AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(fontSize: 11, fontFeatures: const [
                  FontFeature.tabularFigures()
                ])),
          ]),
          const SizedBox(height: 4),
          if (f.held.isNotEmpty)
            Text('HELD — nothing sent: ${f.held}',
                style: AppType.bodySmall(color: cc.gold700)
                    .copyWith(fontSize: 11.5, fontWeight: FontWeight.w700))
          else if (f.error.isNotEmpty)
            Text('FAILED: ${f.errorExplained}',
                style: AppType.bodySmall(color: cc.error)
                    .copyWith(fontSize: 11.5, fontWeight: FontWeight.w700))
          else
          Text(
              '${f.delivered} delivered'
              '${f.failed > 0 ? ' · ${f.failed} failed' : ''}'
              '${f.unconfigured > 0 ? ' · ${f.unconfigured} unconfigured' : ''}'
              '${f.master.isEmpty ? '' : ' · master sheet ${f.master}'}',
              style: AppType.bodySmall(
                      color: bad ? cc.error : cc.textSecondary)
                  .copyWith(fontSize: 11.5)),
          // Only the failures are expanded. A list of twelve "ok" lines
          // buries the one that matters.
          for (final v in f.vendors)
            if ('${v['sheet']}'.startsWith('failed')) ...[
              const SizedBox(height: 3),
              Text('  ${v['name'] ?? v['vendor']}: ${v['sheet']}',
                  style: AppType.bodySmall(color: cc.error)
                      .copyWith(fontSize: 11)),
            ],
        ],
      ),
    );
  }
}
