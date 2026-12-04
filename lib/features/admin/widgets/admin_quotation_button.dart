/// Quotation button — shown to EVERY backend user.
///
/// Owner directive: "backend ma quotations ka system set krna h, hr user
/// ma quotation button ho" — every user gets a quotation button. The button
/// itself is permission-blind; the screens it opens are role-aware (ADMIN
/// sees all, STAFF sees their own — see `admin_quotation_list.dart`).
///
/// Integration (for the chrome/nav agent — this file must not be edited to
/// do it, to keep scopes disjoint):
///   // In the console top bar actions:
///   AdminQuotationButton(onOpen: () => _openSection('Quotations')),
/// Or as a sidebar section (OPERATIONS group):
///   _Section(Icons.request_quote_outlined, 'Quotations',
///       () => AdminQuotationModule(viewer: me), _any, group: 'OPERATIONS'),
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/typography.dart';
import '../../../data/models/cms_models.dart';
import '../quotation/admin_quotation_bookings.dart';
import '../quotation/admin_quotation_list.dart';
import '../quotation/admin_quotation_masters.dart';
import '../quotation/quotation_adapter.dart';

/// The full quotation module: list + bookings/vouchers + masters tabs.
/// One widget so the chrome agent has a single entry point.
/// `adapter` is the data seam (Phase 1), shared by all three tabs.
///
/// `initialTab` (redesign B6) lets a second nav entry land straight
/// on a tab — "Bookings & Vouchers" opens the module at tab 1 —
/// without a second copy of the module. It is honoured when the
/// module mounts; callers that switch between two module entries
/// give each a distinct [Key] so the tab actually changes.
class AdminQuotationModule extends StatelessWidget {
  AdminQuotationModule({
    required this.viewer,
    QuotationAdapter? adapter,
    this.initialTab = 0,
    super.key,
  }) : adapter = adapter ?? LiveQuotationAdapter();

  final StaffMember viewer;
  final QuotationAdapter adapter;

  /// 0 = QUOTATIONS, 1 = BOOKINGS & VOUCHERS, 2 = MASTERS.
  final int initialTab;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      initialIndex: initialTab,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TabBar(
            labelColor: cc.ink800,
            unselectedLabelColor: cc.textSecondary,
            indicatorColor: cc.ink500,
            tabs: const [
              Tab(text: 'QUOTATIONS'),
              Tab(text: 'BOOKINGS & VOUCHERS'),
              Tab(text: 'MASTERS'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                AdminQuotationList(viewer: viewer, adapter: adapter),
                AdminQuotationBookings(viewer: viewer, adapter: adapter),
                AdminQuotationMasters(viewer: viewer, adapter: adapter),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Premium navy quotation button for the console chrome.
///
/// Renders in the brand navy (#102748 → cc.ink800; #004577 → cc.ink500 —
/// resolved through ConsolePalette, never hardcoded) with white label text,
/// matching the master prompt's 80/15/5 ratio (navy reserved for key
/// actions). Tapping opens the quotation module via [onOpen], supplied by
/// the chrome that hosts the button.
class AdminQuotationButton extends StatelessWidget {
  const AdminQuotationButton({
    required this.onOpen,
    this.compact = false,
    super.key,
  });

  /// Called when the button is tapped — the host chrome opens the
  /// quotation module (e.g. selects the Quotations section).
  final VoidCallback onOpen;

  /// Compact icon-only variant for narrow chrome.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final style = compact
        ? FilledButton.styleFrom(
            backgroundColor: cc.ink800,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          )
        : FilledButton.styleFrom(
            backgroundColor: cc.ink800,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          );
    return FilledButton.icon(
      style: style,
      onPressed: onOpen,
      icon: const Icon(Icons.request_quote_outlined, size: 18),
      label: compact
          ? const SizedBox.shrink()
          : Text(
              'Quotation',
              style: AppType.labelSmall(
                color: Colors.white,
              ).copyWith(fontSize: 14, fontWeight: FontWeight.w600),
            ),
    );
  }
}
