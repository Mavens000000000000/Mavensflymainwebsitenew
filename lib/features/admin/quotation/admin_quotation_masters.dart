/// Masters UI — mirrors the Sheets system's five rate masters + service
/// catalog + quotation types. ADMIN ONLY: rates are edited in the Admin
/// workbook; staff workspaces hold a read-only copy re-applied on every
/// sync. This screen shows the master vocabulary and the rate-change log;
/// it never edits rates (that would bypass the workbook's locks + audit).
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../data/models/cms_models.dart';
import '../widgets/admin_ui.dart';
import '../widgets/console_components.dart';
import 'admin_quotation_models.dart';
import 'quotation_adapter.dart';

/// Masters browser. `viewer` must be ADMIN; staff see an explanatory note
/// (their workspace copy is read-only by design). Rows come from the
/// adapter (Phase 1) — the ADMIN workbook's masters, with rates — not
/// from static column chips alone.
class AdminQuotationMasters extends StatefulWidget {
  AdminQuotationMasters({
    required this.viewer,
    QuotationAdapter? adapter,
    this.tabControl,
    super.key,
  }) : adapter = adapter ?? LiveQuotationAdapter();

  final StaffMember viewer;
  final QuotationAdapter adapter;

  /// The module tab bar, rendered in this screen's header row.
  final Widget? tabControl;

  @override
  State<AdminQuotationMasters> createState() => _AdminQuotationMastersState();
}

class _AdminQuotationMastersState extends State<AdminQuotationMasters> {
  bool _loading = true;
  String? _error;
  final Map<MasterKind, List<MasterRow>> _masters = {};

  bool get _isAdmin => widget.viewer.department == Department.superAdmin;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    // The four kinds load in parallel (Console UX Phase 1, item 5):
    // each fetch keeps its own error so one failing tab never hides
    // the others, and the first error in MasterKind order is the one
    // reported — exactly as the sequential load behaved.
    final results = await Future.wait([
      for (final kind in MasterKind.values) _fetchMaster(kind),
    ]);
    if (!mounted) return;
    String? firstError;
    for (final (kind, rows, error) in results) {
      if (rows != null) _masters[kind] = rows;
      firstError ??= error;
    }
    setState(() {
      _loading = false;
      _error = firstError;
    });
  }

  Future<(MasterKind, List<MasterRow>?, String?)> _fetchMaster(
      MasterKind kind) async {
    try {
      final rows = await widget.adapter.getMasters(kind);
      return (kind, rows, null);
    } on QuotationAdapterException catch (e) {
      return (kind, null, e.message);
    } catch (_) {
      return (
        kind,
        null,
        'Could not load the rate masters. Check the connection and try again.'
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isAdmin) {
      // The module tab bar still renders here — without it a staff
      // user who lands on this tab has no way back to Quotations.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.tabControl != null) widget.tabControl!,
          const Expanded(
            child: EmptyState(
              icon: Icons.lock_outline,
              title: 'Masters are admin-only',
              message:
                  'Rate masters live in the ADMIN workbook. Your workspace '
                  'carries a read-only copy, refreshed automatically on sync.',
            ),
          ),
        ],
      );
    }
    return DefaultTabController(
      length: 6,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionToolbar(
            title: 'Rate masters',
            subtitle: 'Single source of truth — edited in the ADMIN workbook',
            control: widget.tabControl,
          ),
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: cc.ink50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: cc.line),
            ),
            child: Text(
              'Rates edited here would bypass the workbook\'s locks, the '
              'rate-change log, and the sync fingerprints — so this screen '
              'is intentionally read-only. Edit in the Admin workbook; '
              'staff copies refresh on sync (~2 min, or SYNC ALL).',
              style: AppType.bodySmall(color: cc.ink700),
            ),
          ),
          // The live masters read is deploy-gated (contract §7.5): until
          // it lands the adapter serves labelled sample rows. Say so
          // above the tabs — never present samples as real rates.
          if (widget.adapter.mastersIsMock)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cc.ink50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: cc.line),
              ),
              child: Text(
                'Sample rows for now — the live masters need the approved '
                'script update. Rates shown are 0 (no rate stored).',
                style: AppType.bodySmall(color: cc.ink700),
              ),
            ),
          ConsoleTabBar(
            tabs: const [
              'Hotel',
              'Visa',
              'Transport + Ziyarat',
              'Service catalog',
              'Quotation types',
              'Rate change log',
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Expanded(
            child: TabBarView(
              children: [
                _masterTab(
                  'HOTEL — rate master',
                  MasterKind.hotel,
                  QuotationMasters.hotelColumns,
                ),
                _masterTab(
                  'VISA — rate master',
                  MasterKind.visa,
                  QuotationMasters.visaColumns,
                ),
                _masterTab(
                  'TRANSPORT + ZIYARAT — rate master',
                  MasterKind.transport,
                  QuotationMasters.transportColumns,
                ),
                _masterTab(
                  'SERVICE CATALOG',
                  MasterKind.service,
                  QuotationMasters.catalogColumns,
                ),
                _typesTab(),
                _changeLogTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _rate(double v) =>
      v > 0 ? v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2) : '—';

  /// One master tab: the column vocabulary on top, the real rows below.
  /// A rate of 0 in the workbook shows as "—" (no rate stored), never as
  /// an invented price.
  Widget _masterTab(String title, MasterKind kind, List<String> columns) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Could not load masters',
          message: _error!,
          action: FilledButton(
            onPressed: _load,
            child: const Text('Try again'),
          ),
        ),
      );
    }
    final rows = _masters[kind] ?? const <MasterRow>[];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppType.h3()),
          const SizedBox(height: 4),
          Text(
            rows.isEmpty
                ? 'No rows in this master yet. Rows are edited in the '
                      'ADMIN workbook.'
                : '${rows.length} rows from the ADMIN workbook — '
                      'read-only here.',
            style: AppType.bodySmall(color: cc.textTertiary),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final c in columns)
                Chip(
                  label: Text(c, style: AppType.bodySmall()),
                  backgroundColor: cc.surface,
                  side: BorderSide(color: cc.line),
                ),
            ],
          ),
          const SizedBox(height: 12),
          for (final row in rows) _masterRowCard(row),
          const SizedBox(height: 12),
          Text(
            'Rows sync from the Admin workbook. Every service carries '
            'Adult / Child / Infant × B2B / B2C (6 rate columns) and a '
            'child/infant rule: Own rate, Same as adult, Free, or Not '
            'available.',
            style: AppType.bodySmall(color: cc.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _masterRowCard(MasterRow row) {
    final detail = switch (row.kind) {
      MasterKind.hotel => '${row.city} · ${row.stars} · ${row.roomType}'.trim(),
      MasterKind.visa => row.duration,
      MasterKind.transport => '${row.route} · ${row.vehicle}'.trim(),
      MasterKind.service => row.route,
    };
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: cc.line),
      ),
      child: ListTile(
        title: Text(
          row.name,
          style: AppType.body(
            color: cc.textPrimary,
          ).copyWith(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          [
            if (detail.trim().isNotEmpty) detail,
            'B2C adult: ${row.currency} ${_rate(row.rateB2CAdult)} · '
                'B2B adult: ${row.currency} ${_rate(row.rateB2BAdult)}'
                '${row.extraBedRateSar > 0 ? ' · Extra bed: ${row.currency} ${_rate(row.extraBedRateSar)}' : ''}',
          ].join('\n'),
          style: AppType.bodySmall(color: cc.textSecondary),
        ),
        isThreeLine: true,
      ),
    );
  }

  Widget _typesTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Quotation types', style: AppType.h3()),
          const SizedBox(height: 4),
          Text(
            'Quotation types are DATA (QUOTATION TYPES tab): a new business '
            'line is a new row, not new code.',
            style: AppType.bodySmall(color: cc.textTertiary),
          ),
          const SizedBox(height: 12),
          for (final t in QuotationType.values)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(
                  '${t.label} (${t.code})',
                  style: AppType.body(
                    color: cc.textPrimary,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Sections: ${_sectionsLabel(t.sections)}',
                  style: AppType.bodySmall(color: cc.textSecondary),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _sectionsLabel(String s) {
    const names = {
      'H': 'Hotel',
      'V': 'Visa',
      'T': 'Transport & Ziyarat',
      'O': 'Flights / Tours / Other',
    };
    return s.split('').map((c) => names[c] ?? c).join(' · ');
  }

  Widget _changeLogTab() {
    return const Padding(
      padding: EdgeInsets.all(16),
      child: EmptyState(
        icon: Icons.history,
        title: 'Rate change log',
        message:
            'Every master edit in the Admin workbook is logged here with '
            'who, what, and when. Staff cannot edit or clear this log.',
      ),
    );
  }
}
