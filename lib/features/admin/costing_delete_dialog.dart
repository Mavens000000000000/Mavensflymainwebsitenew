/// Service Costing, the CEO's alone: take rows off the Standard costs
/// list, or delete the package or rate behind a row everywhere.
///
/// Every step is checked with the server first (a dry run that changes
/// nothing), and the server keeps a full copy of whatever goes in
/// `deletedRecords`, so a row can be put back from "Removed rows".
/// Nothing here touches an invoice, a booking or the books.
library;

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/app_messenger.dart';
import '../../core/utils/format.dart' show money2;
import '../../data/api_base.dart';
import '../../data/content/services_data.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/travel_package.dart';
import '../../data/sample_data.dart';
import '../../data/server_status.dart';
import 'widgets/admin_ui.dart';

/// The word the CEO types before "Delete everywhere".
const kCostingConfirmWord = 'DELETE';

/// One Service Costing row: a website package or a website rate.
typedef CostingRowId = ({String type, String id});

/// The packages with a page prerendered for Google: every
/// `/package/<id>` that tool/seo/routes.mjs builds (its `packages`
/// list). Deleting one of these shows "Package not found" on that page.
/// test/service_costing_screen_test.dart fails when the two differ.
const kGooglePagePackageIds = {
  'umrah-economy-15',
  'umrah-executive-10',
  'umrah-vip-7',
  'baku-tour',
  '4-countries-tour',
  'turkey-tour',
  'dubai-tour',
  'maldives-honeymoon',
  'malaysia-tour',
  'thailand-tour',
};

/// The `serviceCosts` document of a row.
String costingKey(String type, String id) => '${type}_$id';

/// The rows the CEO took off Service Costing: their `serviceCosts`
/// document is a marker `{hidden: true, ...}`. Document ids.
final hiddenCostingRowsProvider = StreamProvider<Set<String>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const <String>{});
  return FirebaseFirestore.instance
      .collection('serviceCosts')
      .where('hidden', isEqualTo: true)
      .snapshots()
      .map((s) => {for (final d in s.docs) d.id});
});

// ---------------------------------------------------------------------------
// The server's answers
// ---------------------------------------------------------------------------

int _int(Object? v) => (v as num?)?.toInt() ?? 0;

/// Where one row is used today, as the server's dry run found it.
class CostingPreview {
  const CostingPreview({
    required this.type,
    required this.id,
    this.title = '',
    this.found = false,
    this.enabled = false,
    this.category = '',
    this.hasStandardCost = false,
    this.bookings = 0,
    this.enquiries = 0,
  });

  factory CostingPreview.fromMap(Map<dynamic, dynamic> m) => CostingPreview(
        type: '${m['type'] ?? ''}',
        id: '${m['id'] ?? ''}',
        title: '${m['title'] ?? ''}',
        found: m['found'] == true,
        enabled: m['enabled'] == true,
        category: '${m['category'] ?? ''}',
        hasStandardCost: m['hasStandardCost'] == true,
        bookings: _int(m['bookings']),
        enquiries: _int(m['enquiries']),
      );

  final String type, id, title, category;
  final bool found, enabled, hasStandardCost;
  final int bookings, enquiries;

  bool get isPackage => type == 'package';
  bool get onWebsite => found && enabled;
  /// The invoice Umrah form offers every enabled package that is not a
  /// tour: TravelPackage.fromMap reads any category but 'tour' (missing,
  /// empty or other) as Umrah.
  bool get inUmrahForm => isPackage && onWebsite && category != 'tour';
  bool get hasGooglePage => isPackage && found && kGooglePagePackageIds.contains(id);

  /// Neither the package or rate nor its standard cost is there.
  bool get gone => !found && !hasStandardCost;

  /// Everything a delete everywhere would affect, in plain words.
  List<String> get warnings => [
        if (onWebsite) isPackage ? 'On the website' : 'On the website rate cards',
        if (inUmrahForm) 'In the invoice Umrah form',
        if (hasGooglePage) 'Has a Google page',
        if (bookings > 0)
          '$bookings website booking${bookings == 1 ? ' names' : 's name'} it',
        if (enquiries > 0)
          '$enquiries enquir${enquiries == 1 ? 'y names' : 'ies name'} it',
      ];
}

/// The answer to `POST /admin/costing/delete`.
class CostingDeleteAnswer {
  const CostingDeleteAnswer({
    required this.dryRun,
    required this.mode,
    this.batchId = '',
    this.removed = 0,
    this.deleted = 0,
    this.items = const [],
  });

  factory CostingDeleteAnswer.fromMap(Map<String, dynamic> m) =>
      CostingDeleteAnswer(
        dryRun: m['dryRun'] == true,
        mode: '${m['mode'] ?? ''}',
        batchId: '${m['batchId'] ?? ''}',
        removed: _int(m['removed']),
        deleted: _int(m['deleted']),
        items: [
          for (final i in (m['items'] as List? ?? const []))
            if (i is Map) CostingPreview.fromMap(i),
        ],
      );

  final bool dryRun;
  final String mode, batchId;
  final int removed, deleted;
  final List<CostingPreview> items;
}

/// One row in "Removed rows": a copy the server keeps, not put back yet.
class RemovedCostingRow {
  const RemovedCostingRow({
    required this.id,
    this.batchId = '',
    this.kind = '',
    this.docId = '',
    this.title = '',
    this.mode = '',
    this.reason = '',
    this.by = '',
    this.at = '',
  });

  factory RemovedCostingRow.fromMap(Map<dynamic, dynamic> m) =>
      RemovedCostingRow(
        id: '${m['id'] ?? ''}',
        batchId: '${m['batchId'] ?? ''}',
        kind: '${m['kind'] ?? ''}',
        docId: '${m['docId'] ?? ''}',
        title: '${m['title'] ?? ''}',
        mode: '${m['mode'] ?? ''}',
        reason: '${m['reason'] ?? ''}',
        by: '${m['by'] ?? ''}',
        at: '${m['at'] ?? ''}',
      );

  final String id, batchId, kind, docId, title, mode, reason, by, at;
}

class CostingCleanupFailure implements Exception {
  const CostingCleanupFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Sends one request to the staff API: (status, JSON body).
typedef CostingTransport = Future<({int status, Map<String, dynamic> body})>
    Function(String method, String path, Map<String, dynamic>? body);

/// The signed-in login's request to our own API.
Future<({int status, Map<String, dynamic> body})> httpCostingTransport(
    String method, String path, Map<String, dynamic>? body) async {
  if (!FirebaseBootstrap.initialized) {
    return (status: 401, body: const <String, dynamic>{});
  }
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return (status: 401, body: const <String, dynamic>{});
  final token = await user.getIdToken() ?? '';
  final uri = Uri.parse('$kApiBase$path');
  final headers = {
    'Authorization': 'Bearer $token',
    if (body != null) 'Content-Type': 'application/json',
  };
  final r = await (method == 'GET'
          ? http.get(uri, headers: headers)
          : http.post(uri, headers: headers, body: json.encode(body ?? {})))
      .timeout(const Duration(seconds: 60));
  var map = const <String, dynamic>{};
  try {
    final decoded = json.decode(r.body);
    if (decoded is Map) map = Map<String, dynamic>.from(decoded);
  } catch (_) {}
  return (status: r.statusCode, body: map);
}

/// The three CEO calls behind Service Costing's delete, removed rows
/// and put back. Errors come back in plain words.
class CostingCleanupApi {
  const CostingCleanupApi(this.send);
  final CostingTransport send;

  Future<Map<String, dynamic>> _call(
      String method, String path, Map<String, dynamic>? body,
      {required bool changes, String notFound = '', String clash = ''}) async {
    final nothing = changes ? ' Nothing was changed.' : '';
    ({int status, Map<String, dynamic> body}) r;
    try {
      r = await send(method, path, body);
    } catch (_) {
      noteServerUnreachable();
      throw CostingCleanupFailure(
          'Could not reach the server.$nothing Try again.');
    }
    if (r.status == 200 && r.body['ok'] == true) return r.body;
    final said = '${r.body['error'] ?? ''}'.trim();
    noteGatewayStatus(r.status);
    throw CostingCleanupFailure(switch (r.status) {
      401 => 'Sign in again.$nothing',
      403 => 'Only the CEO can do this.$nothing',
      404 when said.isEmpty =>
        'This needs the latest server. Ask for the API to be deployed.',
      404 when notFound.isNotEmpty => notFound,
      409 when clash.isNotEmpty => clash,
      >= 500 => changes
          ? 'The server had a problem. Look at the list and at Removed rows '
              'before trying again.'
          : 'The server had a problem. Try again in a minute.',
      _ when said.isNotEmpty => said,
      _ => 'That did not work.$nothing',
    });
  }

  /// `POST /admin/costing/delete`. With [dryRun] nothing is changed and
  /// the answer says where each row is used.
  Future<CostingDeleteAnswer> delete(List<CostingRowId> items,
      {required String mode, required bool dryRun, String reason = ''}) async {
    final m = await _call(
        'POST',
        '/admin/costing/delete',
        {
          'items': [
            for (final i in items) {'type': i.type, 'id': i.id},
          ],
          'mode': mode,
          'dryRun': dryRun,
          if (!dryRun) 'confirm': kCostingConfirmWord,
          'reason': reason,
        },
        changes: !dryRun);
    return CostingDeleteAnswer.fromMap(m);
  }

  /// `GET /admin/costing/removed`: newest first, not put back yet.
  Future<List<RemovedCostingRow>> removed() async {
    final m = await _call('GET', '/admin/costing/removed', null,
        changes: false);
    return [
      for (final r in (m['records'] as List? ?? const []))
        if (r is Map) RemovedCostingRow.fromMap(r),
    ];
  }

  /// `POST /admin/costing/restore`: puts one removed row back.
  Future<void> restore(String recordId) => _call(
      'POST', '/admin/costing/restore', {'recordId': recordId},
      changes: true,
      notFound: 'That removed row is not on the list any more. '
          'Nothing was changed.',
      clash: 'It was not put back: it is back already, or a package or '
          'rate with the same name exists again. Nothing was changed.');
}

final costingCleanupProvider = Provider<CostingCleanupApi>(
    (ref) => const CostingCleanupApi(httpCostingTransport));

// ---------------------------------------------------------------------------
// Which rows the website import made
// ---------------------------------------------------------------------------

/// A row offered in the delete dialog; [ticked] is its starting tick.
class CostingCandidate {
  const CostingCandidate({
    required this.type,
    required this.id,
    required this.title,
    this.ticked = true,
    this.note = '',
  });
  final String type, id, title;
  final bool ticked;

  /// Shown under the title, e.g. "Changed since the import".
  final String note;

  CostingRowId get row => (type: type, id: id);
  String get key => costingKey(type, id);
}

/// A rate the website import writes (lib/data/seed_frontend_data.dart):
/// its service's title, its label, price and detail.
typedef _SeedRate = ({String service, String label, num price, String detail});

List<_SeedRate> _seedRates() => [
      for (final h in hotelRates)
        (service: h.name, label: 'Per night', price: h.perNightPkr, detail: h.distance),
      for (final f in flightRoutes)
        (
          service: '${f.from} › ${f.to}',
          label: 'Return fare from',
          price: f.fromPkr,
          detail: f.tag ?? '',
        ),
      for (final t in transportOptions)
        (
          service: '${t.vehicle} (${t.capacity})',
          label: 'From',
          price: t.fromPkr,
          detail: t.route,
        ),
      for (final v in visaRates)
        (service: v.country, label: v.type, price: v.fromPkr, detail: 'Processing ${v.days}'),
    ];

bool _samePrice(num a, num b) => (money2(a) - money2(b)).abs() < 0.005;

/// The rows the "Import website content" button wrote: packages with a
/// sample package's id, and rates that match an imported rate. A row
/// changed since the import is listed but not ticked. Rows already
/// taken off the list ([hidden]) are left out.
List<CostingCandidate> websiteImportCandidates({
  required List<TravelPackage> packages,
  required List<RateOption> rates,
  required List<ServiceItem> services,
  Set<String> hidden = const {},
}) {
  final samples = {for (final p in SampleData.packages) p.id: p};
  final out = <CostingCandidate>[];
  for (final p in packages) {
    final s = samples[p.id];
    if (s == null || hidden.contains(costingKey('package', p.id))) continue;
    final same = p.title == s.title && _samePrice(p.pricePkr, s.pricePkr);
    out.add(CostingCandidate(
        type: 'package',
        id: p.id,
        title: p.title,
        ticked: same,
        note: same ? '' : 'Changed since the import'));
  }
  final seed = _seedRates();
  final serviceTitle = {for (final s in services) s.id: s.title};
  for (final r in rates) {
    if (hidden.contains(costingKey('rate', r.id))) continue;
    final service = serviceTitle[r.serviceId];
    // The same imported rate: same service and label, or, when its
    // service is gone, the same label and detail.
    final mine = [
      for (final x in seed)
        if (x.label == r.label &&
            (service == null ? x.detail == r.detail : x.service == service))
          x,
    ];
    if (mine.isEmpty) continue;
    final same = mine.any(
        (x) => x.detail == r.detail && _samePrice(x.price, r.pricePkr));
    out.add(CostingCandidate(
        type: 'rate',
        id: r.id,
        title: service == null ? r.label : '$service — ${r.label}',
        ticked: same,
        note: same ? '' : 'Changed since the import'));
  }
  return out;
}

// ---------------------------------------------------------------------------
// The delete dialog
// ---------------------------------------------------------------------------

/// Removes [rows] from Service Costing, or deletes them everywhere.
/// Resolves true when something was changed.
Future<bool> showCostingDeleteDialog(
        BuildContext context, List<CostingCandidate> rows,
        {String title = ''}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CostingDeleteDialog(rows: rows, title: title),
    ) ??
    false;

class CostingDeleteDialog extends ConsumerStatefulWidget {
  const CostingDeleteDialog({super.key, required this.rows, this.title = ''});
  final List<CostingCandidate> rows;

  /// What the rows are, for the heading ("Website-import rows").
  final String title;

  @override
  ConsumerState<CostingDeleteDialog> createState() =>
      _CostingDeleteDialogState();
}

class _CostingDeleteDialogState extends ConsumerState<CostingDeleteDialog> {
  late final Map<String, bool> _ticked = {
    for (final r in widget.rows) r.key: r.ticked,
  };
  final _word = TextEditingController();
  final _reason = TextEditingController();
  Map<String, CostingPreview>? _preview;
  String? _previewError;
  bool _everywhere = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void dispose() {
    _word.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() {
      _preview = null;
      _previewError = null;
    });
    try {
      final a = await ref.read(costingCleanupProvider).delete(
          [for (final r in widget.rows) r.row],
          mode: 'costing', dryRun: true);
      if (!mounted) return;
      setState(() => _preview = {
            for (final p in a.items) costingKey(p.type, p.id): p,
          });
    } catch (e) {
      if (!mounted) return;
      setState(() => _previewError = e is CostingCleanupFailure
          ? e.message
          : 'Could not check these rows. Nothing was changed.');
    }
  }

  /// The ticked rows the server still found.
  List<CostingCandidate> get _chosen => [
        for (final r in widget.rows)
          if (_ticked[r.key] == true && !(_preview?[r.key]?.gone ?? true)) r,
      ];

  bool get _ready =>
      !_busy &&
      _preview != null &&
      _chosen.isNotEmpty &&
      (!_everywhere || _word.text.trim() == kCostingConfirmWord);

  Future<void> _go() async {
    final chosen = _chosen;
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      final a = await ref.read(costingCleanupProvider).delete(
          [for (final r in chosen) r.row],
          mode: _everywhere ? 'everywhere' : 'costing',
          dryRun: false,
          reason: _reason.text.trim());
      navigator.pop(true);
      showRootSnack(_everywhere
          ? 'Deleted ${a.deleted}. A copy of each is kept.'
          : 'Removed ${a.removed}. A copy of each is kept.');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is CostingCleanupFailure
            ? e.message
            : 'That did not work. Look at the list before trying again.';
      });
    }
  }

  Widget _row(CostingCandidate r) {
    final p = _preview?[r.key];
    final many = widget.rows.length > 1;
    final warn = p?.warnings ?? const <String>[];
    final tone = _everywhere ? cc.error : cc.textSecondary;
    return Container(
      key: ValueKey('costing-delete-row-${r.type}-${r.id}'),
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      padding: const EdgeInsets.all(AppSpace.sm),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(
            color: _everywhere && warn.isNotEmpty && _ticked[r.key] == true
                ? cc.error.withValues(alpha: .5)
                : cc.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (many)
            Checkbox(
              key: ValueKey('costing-delete-tick-${r.type}-${r.id}'),
              value: _ticked[r.key] == true && !(p?.gone ?? false),
              onChanged: _busy || (p?.gone ?? false)
                  ? null
                  : (v) => setState(() => _ticked[r.key] = v ?? false),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r.title.isEmpty ? (p?.title ?? r.id) : r.title,
                    style: AppType.body(color: cc.textPrimary)
                        .copyWith(fontWeight: FontWeight.w700)),
                Text(
                    [
                      r.type == 'package' ? 'Package' : 'Website rate',
                      if (r.note.isNotEmpty) r.note,
                      if (p != null && p.hasStandardCost) 'has a standard cost',
                    ].join(' · '),
                    style: AppType.bodySmall(color: cc.textTertiary)),
                const SizedBox(height: 4),
                if (_preview == null && _previewError == null)
                  Text('Checking where it is used…',
                      style: AppType.bodySmall(color: cc.textTertiary))
                else if (p == null || p.gone)
                  Text('Already gone. Nothing to do for this one.',
                      style: AppType.bodySmall(color: cc.textTertiary))
                else if (warn.isEmpty)
                  Text('Not used on the website or in any form.',
                      style: AppType.bodySmall(color: cc.textSecondary))
                else
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    for (final w in warn)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: tone.withValues(alpha: .08),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(w,
                            style: AppType.bodySmall(color: tone)
                                .copyWith(fontWeight: FontWeight.w600)),
                      ),
                  ]),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = _chosen.length;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(_everywhere
            ? 'Delete everywhere'
            : widget.title.isEmpty
                ? 'Remove from Service Costing'
                : 'Remove ${widget.title} from Service Costing'),
        content: SizedBox(
          width: dialogWidth(context, 580),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  _everywhere
                      ? 'The package or rate itself is deleted, with its '
                          'standard cost. It leaves the website and the '
                          'invoice Umrah form. A copy of each is kept and '
                          'can be put back. Invoices, bookings and the '
                          'books do not change.'
                      : 'The row leaves the Standard costs list and its '
                          'standard cost is kept as a copy. The package or '
                          'rate stays on the website and in the invoice '
                          'Umrah form. Invoices, bookings and the books do '
                          'not change. It can be put back from Removed rows.',
                  style: AppType.bodySmall(
                      color: _everywhere ? cc.error : cc.textSecondary)),
              const SizedBox(height: AppSpace.sm),
              Text(
                  _everywhere
                      ? 'Where each row is used today. Delete everywhere '
                          'takes it away from all of these.'
                      : 'Where each row is used today. Removing it from '
                          'Service Costing changes none of this.',
                  key: const ValueKey('costing-delete-where'),
                  style: AppType.bodySmall(
                          color: _everywhere ? cc.error : cc.textTertiary)
                      .copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: AppSpace.xs),
              if (_previewError != null) ...[
                Text(_previewError!,
                    key: const ValueKey('costing-delete-check-error'),
                    style: AppType.bodySmall(color: cc.error)),
                TextButton(
                    onPressed: _busy ? null : _check,
                    child: const Text('Check again')),
              ],
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [for (final r in widget.rows) _row(r)],
                  ),
                ),
              ),
              CheckboxListTile(
                key: const ValueKey('costing-delete-everywhere'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _everywhere,
                onChanged: _busy
                    ? null
                    : (v) => setState(() {
                          _everywhere = v ?? false;
                          if (!_everywhere) _word.clear();
                        }),
                title: const Text('Delete everywhere'),
                subtitle: const Text(
                    'Also delete the package or rate itself, so it leaves '
                    'the website. A package with a Google page will then '
                    'show "Package not found" there.'),
              ),
              if (_everywhere)
                TextField(
                  key: const ValueKey('costing-delete-word'),
                  controller: _word,
                  enabled: !_busy,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                      labelText: 'Type $kCostingConfirmWord to confirm'),
                ),
              const SizedBox(height: AppSpace.sm),
              TextField(
                key: const ValueKey('costing-delete-reason'),
                controller: _reason,
                enabled: !_busy,
                maxLength: 300,
                decoration: const InputDecoration(
                    labelText: 'Reason (kept with the copy)',
                    hintText: 'For example: website sample packages nobody '
                        'added'),
              ),
              if (_error != null)
                Text(_error!,
                    key: const ValueKey('costing-delete-error'),
                    style: AppType.bodySmall(color: cc.error)),
            ],
          ),
        ),
        actions: [
          TextButton(
              key: const ValueKey('costing-delete-cancel'),
              onPressed: _busy ? null : () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
            key: const ValueKey('costing-delete-confirm'),
            style: _everywhere
                ? FilledButton.styleFrom(backgroundColor: cc.error)
                : null,
            onPressed: _ready ? _go : null,
            child: Text(_busy
                ? 'Working…'
                : _everywhere
                    ? 'Delete everywhere${n > 1 ? ' ($n)' : ''}'
                    : 'Remove from Service Costing${n > 1 ? ' ($n)' : ''}'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Removed rows, and putting one back
// ---------------------------------------------------------------------------

Future<void> showRemovedCostingRows(BuildContext context) => showDialog<void>(
    context: context, builder: (_) => const RemovedCostingRowsDialog());

class RemovedCostingRowsDialog extends ConsumerStatefulWidget {
  const RemovedCostingRowsDialog({super.key});

  @override
  ConsumerState<RemovedCostingRowsDialog> createState() =>
      _RemovedCostingRowsState();
}

class _RemovedCostingRowsState extends ConsumerState<RemovedCostingRowsDialog> {
  List<RemovedCostingRow>? _rows;
  String? _error;
  String? _busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await ref.read(costingCleanupProvider).removed();
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e is CostingCleanupFailure
          ? e.message
          : 'Could not load the removed rows. Try again.');
    }
  }

  Future<void> _putBack(RemovedCostingRow r) async {
    setState(() {
      _busy = r.id;
      _error = null;
    });
    try {
      await ref.read(costingCleanupProvider).restore(r.id);
      showRootSnack('Put back: ${r.title.isEmpty ? r.docId : r.title}.');
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e is CostingCleanupFailure
          ? e.message
          : 'That did not work. Nothing was changed.');
    }
    if (mounted) setState(() => _busy = null);
  }

  /// The day of a removal in Pakistan time (the server stamps UTC, so
  /// a removal after 19:00 UTC is the next day in Lahore).
  static String _day(String iso) {
    final t = DateTime.tryParse(iso);
    if (t == null) return iso.length >= 10 ? iso.substring(0, 10) : iso;
    final pk = t.toUtc().add(const Duration(hours: 5));
    String two(int n) => n.toString().padLeft(2, '0');
    return '${pk.year}-${two(pk.month)}-${two(pk.day)}';
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return AlertDialog(
      title: const Text('Removed rows'),
      content: SizedBox(
        width: dialogWidth(context, 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                'Rows the CEO took off Service Costing or deleted '
                'everywhere. A full copy of each is kept; Put back brings '
                'the row and its standard cost back as they were.',
                style: AppType.bodySmall(color: cc.textSecondary)),
            const SizedBox(height: AppSpace.sm),
            if (_error != null) ...[
              Text(_error!,
                  key: const ValueKey('costing-removed-error'),
                  style: AppType.bodySmall(color: cc.error)),
              const SizedBox(height: AppSpace.sm),
            ],
            if (rows == null && _error == null)
              const Padding(
                padding: EdgeInsets.all(AppSpace.md),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (rows != null && rows.isEmpty)
              Text('Nothing has been removed.',
                  style: AppType.bodySmall(color: cc.textTertiary))
            else if (rows != null)
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final r in rows)
                      Container(
                        key: ValueKey('costing-removed-${r.id}'),
                        margin: const EdgeInsets.only(bottom: AppSpace.sm),
                        padding: const EdgeInsets.all(AppSpace.sm),
                        decoration: BoxDecoration(
                          color: cc.surface,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          border: Border.all(color: cc.line),
                        ),
                        child: Row(children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(r.title.isEmpty ? r.docId : r.title,
                                    style: AppType.body(color: cc.textPrimary)
                                        .copyWith(fontWeight: FontWeight.w700)),
                                Text(
                                    [
                                      r.kind == 'package'
                                          ? 'Package'
                                          : 'Website rate',
                                      r.mode == 'everywhere'
                                          ? 'Deleted everywhere'
                                          : 'Removed from Service Costing',
                                      if (r.at.isNotEmpty) _day(r.at),
                                      if (r.by.isNotEmpty) 'by ${r.by}',
                                    ].join(' · '),
                                    style: AppType.bodySmall(
                                        color: r.mode == 'everywhere'
                                            ? cc.error
                                            : cc.textTertiary)),
                                if (r.reason.isNotEmpty)
                                  Text('Reason: ${r.reason}',
                                      style: AppType.bodySmall(
                                          color: cc.textSecondary)),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpace.sm),
                          OutlinedButton(
                            key: ValueKey('costing-restore-${r.id}'),
                            onPressed:
                                _busy == null ? () => _putBack(r) : null,
                            child: Text(_busy == r.id ? 'Putting back…' : 'Put back'),
                          ),
                        ]),
                      ),
                  ],
                ),
              ),
          ],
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
