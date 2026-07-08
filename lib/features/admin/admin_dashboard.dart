import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/brand_logo.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import 'admin_content_cms.dart';
import 'admin_dashboard_home.dart';
import 'admin_finance.dart';
import 'admin_finance_saas.dart';
import 'admin_invoices.dart';
import 'admin_leads.dart';
import 'admin_packages.dart';
import 'admin_providers.dart';
import 'admin_services_cms.dart';
import 'admin_settings.dart';
import 'admin_staff.dart';

class _Section {
  const _Section(this.icon, this.label, this.builder, this.allowed,
      {this.group = ''});
  final IconData icon;
  final String label;
  final Widget Function() builder;
  final bool Function(Department) allowed;

  /// Sidebar group header (e.g. "ACCOUNTING"); '' = main group.
  final String group;
}

bool _any(Department d) => true;
bool _superOnly(Department d) => d == Department.superAdmin;
bool _contentDepts(Department d) =>
    d == Department.superAdmin ||
    d == Department.umrah ||
    d == Department.tours;
bool _serviceDepts(Department d) =>
    d == Department.superAdmin ||
    d == Department.visas ||
    d == Department.hotels ||
    d == Department.ticketing ||
    d == Department.transport;
bool _accountsOnly(Department d) =>
    d == Department.superAdmin || d == Department.accounts;

final _sections = <_Section>[
  _Section(Icons.dashboard_outlined, 'Dashboard',
      () => const AdminDashboardHome(), _any),
  _Section(Icons.people_alt_outlined, 'Leads',
      () => const AdminLeadsSection(), _any),
  _Section(Icons.receipt_long_outlined, 'Invoices & Receipts',
      () => const AdminInvoicesSection(), _any),
  _Section(Icons.card_travel, 'Packages',
      () => const AdminPackagesSection(), _contentDepts),
  _Section(Icons.miscellaneous_services_outlined, 'Services & Rates',
      () => const AdminServicesCms(), _serviceDepts),
  // ── Accounting: full SaaS finance module, one button per section ──
  _Section(Icons.speed_outlined, 'Finance Dashboard',
      () => const FinanceDashboardScreen(), _accountsOnly,
      group: 'ACCOUNTING'),
  _Section(Icons.account_tree_outlined, 'Chart of Accounts',
      () => const ChartOfAccountsScreen(), _accountsOnly,
      group: 'ACCOUNTING'),
  _Section(Icons.person_outline, 'Customers',
      () => const FinPartiesScreen(type: 'customer'), _accountsOnly,
      group: 'ACCOUNTING'),
  _Section(Icons.support_agent_outlined, 'Agents',
      () => const FinPartiesScreen(type: 'agent'), _accountsOnly,
      group: 'ACCOUNTING'),
  _Section(Icons.storefront_outlined, 'Vendors',
      () => const FinPartiesScreen(type: 'vendor'), _accountsOnly,
      group: 'ACCOUNTING'),
  _Section(Icons.point_of_sale_outlined, 'Posting Center',
      () => const PostingCenterScreen(), _accountsOnly,
      group: 'ACCOUNTING'),
  _Section(Icons.receipt_outlined, 'Vouchers',
      () => const VouchersScreen(), _accountsOnly,
      group: 'ACCOUNTING'),
  _Section(Icons.edit_note_outlined, 'Journal Entries',
      () => const VouchersScreen(only: VoucherType.journal),
      _accountsOnly,
      group: 'ACCOUNTING'),
  _Section(Icons.call_received, 'Receipt Vouchers',
      () => const VouchersScreen(only: VoucherType.receipt),
      _accountsOnly,
      group: 'ACCOUNTING'),
  _Section(Icons.call_made, 'Payment Vouchers',
      () => const VouchersScreen(only: VoucherType.payment),
      _accountsOnly,
      group: 'ACCOUNTING'),
  _Section(Icons.account_balance_outlined, 'Bank & Cash',
      () => const BankCashScreen(), _accountsOnly,
      group: 'ACCOUNTING'),
  _Section(Icons.folder_open_outlined, 'File Costing',
      () => const FileCostingScreen(), _accountsOnly,
      group: 'ACCOUNTING'),
  _Section(Icons.price_change_outlined, 'Service Costing',
      () => const ServiceCostingScreen(), _accountsOnly,
      group: 'ACCOUNTING'),
  _Section(Icons.assessment_outlined, 'Reports & Statements',
      () => const FinanceReportsScreen(), _accountsOnly,
      group: 'ACCOUNTING'),
  _Section(Icons.percent_outlined, 'Tax & Charges',
      () => const TaxChargesScreen(), _accountsOnly,
      group: 'ACCOUNTING'),
  _Section(Icons.branding_watermark_outlined, 'Document Branding',
      () => const DocBrandingScreen(), _accountsOnly,
      group: 'ACCOUNTING'),
  _Section(Icons.manage_accounts_outlined, 'Finance Users',
      () => const FinanceUsersScreen(), _accountsOnly,
      group: 'ACCOUNTING'),
  // ── Site management ──
  _Section(Icons.article_outlined, 'Website Content',
      () => const AdminContentCms(), _superOnly, group: 'MANAGE'),
  _Section(Icons.badge_outlined, 'Staff',
      () => const AdminStaffSection(), _superOnly, group: 'MANAGE'),
  _Section(Icons.settings_outlined, 'Settings',
      () => const AdminSettingsSection(), _superOnly, group: 'MANAGE'),
];

class AdminDashboard extends ConsumerStatefulWidget {
  const AdminDashboard({super.key});

  @override
  ConsumerState<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends ConsumerState<AdminDashboard> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(staffSelfProvider).value;
    if (me == null) {
      // Signed in but not (yet) whitelisted staff.
      return Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.hourglass_top,
                        color: AppColors.gold600, size: 40),
                    const SizedBox(height: AppSpace.md),
                    Text('Awaiting access', style: AppType.h2()),
                    const SizedBox(height: AppSpace.sm),
                    Text(
                      'Your account exists but hasn\'t been assigned a '
                      'department yet. Ask the Super Admin to add '
                      '"${FirebaseAuth.instance.currentUser?.email}" '
                      'under Staff.',
                      textAlign: TextAlign.center,
                      style: AppType.bodySmall(),
                    ),
                    const SizedBox(height: AppSpace.lg),
                    OutlinedButton(
                      onPressed: () => FirebaseAuth.instance.signOut(),
                      child: const Text('Sign out'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final visible = _sections
        .where((s) => s.allowed(me.department))
        .toList(growable: false);
    final index = _index.clamp(0, visible.length - 1);
    final wide = MediaQuery.sizeOf(context).width >= 980;

    final sideNav = _SideNav(
      me: me,
      sections: visible,
      selected: index,
      onSelect: (i) {
        setState(() => _index = i);
        if (!wide) Navigator.of(context).maybePop(); // close drawer
      },
    );

    return Scaffold(
      backgroundColor: AppColors.paper,
      drawer: wide ? null : Drawer(width: 264, child: sideNav),
      body: Row(
        children: [
          if (wide) SizedBox(width: 248, child: sideNav),
          Expanded(
            child: Column(
              children: [
                _TopBar(
                    title: visible[index].label,
                    email: me.email,
                    showMenu: !wide),
                const Divider(height: 1),
                Expanded(child: visible[index].builder()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Slim white header above the content area.
class _TopBar extends StatelessWidget {
  const _TopBar(
      {required this.title, required this.email, required this.showMenu});

  final String title;
  final String email;
  final bool showMenu;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 58,
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
      child: Row(
        children: [
          if (showMenu)
            IconButton(
              onPressed: () => Scaffold.of(context).openDrawer(),
              icon: const Icon(Icons.menu, color: AppColors.ink800),
            ),
          Text(title, style: AppType.h3().copyWith(fontSize: 17)),
          const Spacer(),
          if (MediaQuery.sizeOf(context).width > 640)
            Text(email,
                style: AppType.bodySmall(color: AppColors.textTertiary)),
          IconButton(
            tooltip: 'View website',
            onPressed: () => context.go('/'),
            icon: const Icon(Icons.storefront_outlined,
                color: AppColors.ink800),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => FirebaseAuth.instance.signOut(),
            icon: const Icon(Icons.logout, color: AppColors.ink800),
          ),
        ],
      ),
    );
  }
}

/// Premium dark sidebar: brand at top, gradient-pill selection, staff
/// identity at the bottom. Used full-height on desktop, as a drawer on
/// tablets/phones.
class _SideNav extends StatelessWidget {
  const _SideNav(
      {required this.me,
      required this.sections,
      required this.selected,
      required this.onSelect});

  final StaffMember me;
  final List<_Section> sections;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: AppColors.inkGradient),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.lg, AppSpace.lg, AppSpace.lg, AppSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const BrandLogo(height: 42, onDark: true),
                  const SizedBox(height: AppSpace.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                          color: AppColors.gold400.withValues(alpha: .4)),
                    ),
                    child: Text(me.department.label.toUpperCase(),
                        style: AppType.eyebrow(color: AppColors.gold300)
                            .copyWith(fontSize: 9.5, letterSpacing: 1.4)),
                  ),
                ],
              ),
            ),
            Container(
                height: 1,
                margin:
                    const EdgeInsets.symmetric(horizontal: AppSpace.md),
                color: Colors.white.withValues(alpha: .08)),
            const SizedBox(height: AppSpace.sm),
            Expanded(
              child: ListView(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                children: [
                  for (var i = 0; i < sections.length; i++) ...[
                    if (sections[i].group.isNotEmpty &&
                        (i == 0 ||
                            sections[i - 1].group != sections[i].group))
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                            AppSpace.md, AppSpace.md, AppSpace.md, 6),
                        child: Row(children: [
                          Text(sections[i].group,
                              style: AppType.eyebrow(
                                      color: const Color(0xFF6E8FB5))
                                  .copyWith(
                                      fontSize: 9, letterSpacing: 2)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Container(
                                height: 1,
                                color: Colors.white
                                    .withValues(alpha: .07)),
                          ),
                        ]),
                      ),
                    _NavItem(
                      icon: sections[i].icon,
                      label: sections[i].label,
                      selected: i == selected,
                      onTap: () => onSelect(i),
                    ),
                  ],
                ],
              ),
            ),
            Container(
                height: 1,
                margin:
                    const EdgeInsets.symmetric(horizontal: AppSpace.md),
                color: Colors.white.withValues(alpha: .08)),
            Padding(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor:
                        Colors.white.withValues(alpha: .12),
                    child: Text(
                        me.email.isEmpty
                            ? '•'
                            : me.email[0].toUpperCase(),
                        style: AppType.h3(color: Colors.white)
                            .copyWith(fontSize: 13)),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text(me.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall(
                                color: const Color(0xFF9DB6D4))
                            .copyWith(fontSize: 11)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatefulWidget {
  const _NavItem(
      {required this.icon,
      required this.label,
      required this.selected,
      required this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: AppMotion.fast,
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.md, vertical: 11),
            decoration: BoxDecoration(
              gradient: selected ? AppColors.goldGradient : null,
              color: selected
                  ? null
                  : _hovered
                      ? Colors.white.withValues(alpha: .06)
                      : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              boxShadow: selected ? AppShadows.goldGlow : null,
            ),
            child: Row(
              children: [
                Icon(widget.icon,
                    size: 18,
                    color: selected
                        ? Colors.white
                        : const Color(0xFF9DB6D4)),
                const SizedBox(width: AppSpace.sm + 2),
                Expanded(
                  child: Text(widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.button().copyWith(
                          fontSize: 12.5,
                          letterSpacing: .3,
                          color: selected
                              ? Colors.white
                              : const Color(0xFFC9D9EC))),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
