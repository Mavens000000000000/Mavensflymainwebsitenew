/// Masters UI — mirrors the Sheets system's five rate masters + service
/// catalog + quotation types. ADMIN ONLY: rates are edited in the Admin
/// workbook; staff workspaces hold a read-only copy re-applied on every
/// sync. This screen shows the master vocabulary and the rate-change log;
/// it never edits rates (that would bypass the workbook's locks + audit).
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/typography.dart';
import '../../../data/models/cms_models.dart';
import '../widgets/admin_ui.dart';
import 'admin_quotation_models.dart';

/// Masters browser. `viewer` must be ADMIN; staff see an explanatory note
/// (their workspace copy is read-only by design).
class AdminQuotationMasters extends StatelessWidget {
  const AdminQuotationMasters({required this.viewer, super.key});

  final StaffMember viewer;

  bool get _isAdmin => viewer.department == Department.superAdmin;

  @override
  Widget build(BuildContext context) {
    if (!_isAdmin) {
      return const EmptyState(
        icon: Icons.lock_outline,
        title: 'Masters are admin-only',
        message: 'Rate masters live in the ADMIN workbook. Your workspace '
            'carries a read-only copy, refreshed automatically on sync.',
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
          ),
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
              'Rates edited here would bypass the workbook\'s locks, the '
              'rate-change log, and the sync fingerprints — so this screen '
              'is intentionally read-only. Edit in the Admin workbook; '
              'staff copies refresh on sync (~2 min, or SYNC ALL).',
              style: AppType.bodySmall(color: cc.ink700),
            ),
          ),
          TabBar(
            isScrollable: true,
            labelColor: cc.ink800,
            unselectedLabelColor: cc.textSecondary,
            indicatorColor: cc.ink500,
            tabs: const [
              Tab(text: 'HOTEL'),
              Tab(text: 'VISA'),
              Tab(text: 'TRANSPORT + ZIYARAT'),
              Tab(text: 'SERVICE CATALOG'),
              Tab(text: 'QUOTATION TYPES'),
              Tab(text: 'RATE CHANGE LOG'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _masterTab(
                    'HOTEL — rate master', QuotationMasters.hotelColumns),
                _masterTab(
                    'VISA — rate master', QuotationMasters.visaColumns),
                _masterTab('TRANSPORT + ZIYARAT — rate master',
                    QuotationMasters.transportColumns),
                _masterTab('SERVICE CATALOG',
                    QuotationMasters.catalogColumns),
                _typesTab(),
                _changeLogTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _masterTab(String title, List<String> columns) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppType.h3()),
          const SizedBox(height: 4),
          Text('Columns, in workbook order:',
              style: AppType.bodySmall(color: cc.textTertiary)),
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
                title: Text('${t.label} (${t.code})',
                    style: AppType.body(color: cc.textPrimary)
                        .copyWith(fontWeight: FontWeight.w600)),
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
        message: 'Every master edit in the Admin workbook is logged here with '
            'who, what, and when. Staff cannot edit or clear this log.',
      ),
    );
  }
}
