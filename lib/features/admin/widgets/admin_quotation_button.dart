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
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../data/models/cms_models.dart';
import '../quotation/admin_quotation_bookings.dart';
import '../quotation/admin_quotation_list.dart';
import '../quotation/admin_quotation_masters.dart';
import '../quotation/quotation_adapter.dart';
import 'console_components.dart';

/// The full quotation module: list + bookings/vouchers + masters tabs.
/// One widget so the chrome agent has a single entry point.
/// `adapter` is the data seam (Phase 1), shared by all three tabs.
///
/// `initialTab` (redesign B6) lets a second nav entry land straight
/// on a tab — "Bookings & Vouchers" opens the module at tab 1 —
/// without a second copy of the module. It is honoured when the
/// module mounts; callers that switch between two module entries
/// give each a distinct [Key] so the tab actually changes.
///
/// The tab strip is a contained segmented control (ConsoleTabBar)
/// handed down into each screen's header row, not a full-width text
/// strip floating above the page. Counts ride along once a screen
/// has loaded its rows — the module never fetches for them.
class AdminQuotationModule extends StatefulWidget {
  AdminQuotationModule({
    required this.viewer,
    QuotationAdapter? adapter,
    this.initialTab = 0,
    super.key,
  }) : adapter = adapter ?? LiveQuotationAdapter();

  final StaffMember viewer;
  final QuotationAdapter adapter;

  /// 0 = Quotations, 1 = Bookings & vouchers, 2 = Masters.
  final int initialTab;

  @override
  State<AdminQuotationModule> createState() => _AdminQuotationModuleState();
}

class _AdminQuotationModuleState extends State<AdminQuotationModule>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  /// Reported by the tabs after their own loads; null hides the count.
  int? _quotationCount;
  int? _bookingCount;
  int? _mastersCount;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
        length: 3, vsync: this, initialIndex: widget.initialTab);
    // Bookings count on first landing: prime the register through
    // the same adapter call the bookings tab makes (cache warmed,
    // one small gateway read) instead of waiting for the tab to
    // be opened. Skipped when landing directly on Bookings — the
    // tab loads and reports its own count there.
    if (widget.initialTab != 1) {
      AdminQuotationBookings.primeBookingsCount(widget.adapter)
          .then((n) {
        if (n != null) _setBookingCount(n);
      });
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _setQuotationCount(int n) {
    if (mounted && _quotationCount != n) {
      setState(() => _quotationCount = n);
    }
  }

  void _setBookingCount(int n) {
    if (mounted && _bookingCount != n) {
      setState(() => _bookingCount = n);
    }
  }

  void _setMastersCount(int n) {
    if (mounted && _mastersCount != n) {
      setState(() => _mastersCount = n);
    }
  }

  @override
  Widget build(BuildContext context) {
    final control = ConsoleTabBar(
      controller: _tabs,
      tabs: const ['Quotations', 'Bookings & vouchers', 'Masters'],
      counts: [_quotationCount, _bookingCount, _mastersCount],
    );
    // The same margin every other section of the console has.
    final side = MediaQuery.sizeOf(context).width < 700
        ? AppSpace.smd
        : AppSpace.lg;
    return Padding(
      padding: EdgeInsets.fromLTRB(side, side, side, 0),
      child: TabBarView(
      controller: _tabs,
      children: [
        AdminQuotationList(
          viewer: widget.viewer,
          adapter: widget.adapter,
          tabControl: control,
          onRowsLoaded: _setQuotationCount,
        ),
        AdminQuotationBookings(
          viewer: widget.viewer,
          adapter: widget.adapter,
          tabControl: control,
          onBookingsLoaded: _setBookingCount,
        ),
        AdminQuotationMasters(
          viewer: widget.viewer,
          adapter: widget.adapter,
          tabControl: control,
          onMastersLoaded: _setMastersCount,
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
    // cc.ink800 inverts in the dark console (near-white), so a white
    // label on it measured 1.16:1 there. The foreground flips with
    // the fill — white on navy, paper on near-white.
    final onNavy = cc.dark ? cc.paper : Colors.white;
    final style = compact
        ? FilledButton.styleFrom(
            backgroundColor: cc.ink800,
            foregroundColor: onNavy,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.xs),
            ),
          )
        : FilledButton.styleFrom(
            backgroundColor: cc.ink800,
            foregroundColor: onNavy,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.xs),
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
                color: onNavy,
              ).copyWith(fontSize: 14, fontWeight: FontWeight.w600),
            ),
    );
  }
}
