import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/brand_logo.dart';
import '../../data/models/cms_models.dart';
import 'admin_content_cms.dart';
import 'admin_dashboard_home.dart';
import 'admin_finance.dart';
import 'admin_invoices.dart';
import 'admin_leads.dart';
import 'admin_packages.dart';
import 'admin_providers.dart';
import 'admin_services_cms.dart';
import 'admin_settings.dart';
import 'admin_staff.dart';

class _Section {
  const _Section(this.icon, this.label, this.builder, this.allowed);
  final IconData icon;
  final String label;
  final Widget Function() builder;
  final bool Function(Department) allowed;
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
  _Section(Icons.receipt_long_outlined, 'Invoices',
      () => const AdminInvoicesSection(), _any),
  _Section(Icons.account_balance_outlined, 'Accounting',
      () => const AdminFinanceSection(), _accountsOnly),
  _Section(Icons.card_travel, 'Packages',
      () => const AdminPackagesSection(), _contentDepts),
  _Section(Icons.miscellaneous_services_outlined, 'Services & Rates',
      () => const AdminServicesCms(), _serviceDepts),
  _Section(Icons.article_outlined, 'Website Content',
      () => const AdminContentCms(), _superOnly),
  _Section(Icons.badge_outlined, 'Staff',
      () => const AdminStaffSection(), _superOnly),
  _Section(Icons.settings_outlined, 'Settings',
      () => const AdminSettingsSection(), _superOnly),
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

    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(
        toolbarHeight: 64,
        title: Row(children: [
          const BrandLogo(height: 40),
          const SizedBox(width: 12),
          Text('ADMIN',
              style: AppType.eyebrow(color: AppColors.gold600)),
          const SizedBox(width: 12),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.ink50,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(me.department.label,
                style: AppType.bodySmall(color: AppColors.ink700)
                    .copyWith(fontSize: 11.5)),
          ),
        ]),
        actions: [
          Center(
              child: Text(me.email,
                  style:
                      AppType.bodySmall(color: AppColors.textTertiary))),
          IconButton(
            tooltip: 'View website',
            onPressed: () => context.go('/'),
            icon: const Icon(Icons.storefront_outlined),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => FirebaseAuth.instance.signOut(),
            icon: const Icon(Icons.logout),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: index,
            onDestinationSelected: (i) => setState(() => _index = i),
            labelType: NavigationRailLabelType.all,
            backgroundColor: Colors.white,
            indicatorColor: AppColors.gold100,
            selectedIconTheme:
                const IconThemeData(color: AppColors.gold700),
            destinations: [
              for (final s in visible)
                NavigationRailDestination(
                    icon: Icon(s.icon), label: Text(s.label)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: visible[index].builder()),
        ],
      ),
    );
  }
}
