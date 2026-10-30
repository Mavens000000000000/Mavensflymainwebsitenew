/// Golden renders of the Mavens Live backend redesign (2026-10-30).
///
/// Renders the NEW chrome and quotation module to PNG so the redesign can
/// be LOOKED at. Not pixel-comparison goldens — read by a human.
/// Content policy: empty states and generic component labels only; no
/// business figures are invented for these screenshots.
@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/dashboard/dashboard_kpi_card.dart';
import 'package:mavensfly/features/admin/dashboard/dashboard_panel.dart';
import 'package:mavensfly/features/admin/dashboard/dashboard_section_header.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_bookings.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_builder.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/widgets/admin_nav_config.dart';
import 'package:mavensfly/features/admin/widgets/admin_quotation_button.dart';
import 'package:mavensfly/features/admin/widgets/admin_sidebar.dart';
import 'package:mavensfly/features/admin/widgets/admin_topbar.dart';

/// Demo identity for screenshots only — never a real staff record.
const _demoUser = StaffMember(
  email: 'demo@example.invalid',
  name: 'Demo User',
  department: Department.superAdmin,
);

/// The brand mark is a bundled asset decoded asynchronously; make sure it
/// is in the image cache before a golden capture, otherwise the header
/// renders empty on a cold cache (the first test to need it loses).
Future<void> _precacheBrand(WidgetTester t) async {
  await t.runAsync(() async {
    await precacheImage(
      const AssetImage('assets/images/logo.png'),
      t.element(find.byType(Scaffold)),
    );
  });
  await t.pumpAndSettle();
}

Future<void> _loadFonts() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  Future<void> load(String family, Map<int, String> byWeight) async {
    for (final e in byWeight.entries) {
      final loader = FontLoader('${family}_${e.key}');
      final bytes =
          await File('assets/google_fonts/${e.value}').readAsBytes();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
    }
  }

  await load('Montserrat', {
    400: 'Montserrat-Regular.ttf',
    500: 'Montserrat-Medium.ttf',
    600: 'Montserrat-SemiBold.ttf',
    700: 'Montserrat-Bold.ttf',
    800: 'Montserrat-ExtraBold.ttf',
  });
  await load('Nunito', {
    400: 'Nunito-Regular.ttf',
    500: 'Nunito-Medium.ttf',
    600: 'Nunito-SemiBold.ttf',
    700: 'Nunito-Bold.ttf',
    800: 'Nunito-ExtraBold.ttf',
  });
  for (final dir in [
    '${Platform.environment['FLUTTER_ROOT'] ?? ''}'
        '/bin/cache/artifacts/material_fonts',
    '${Platform.environment['HOME'] ?? ''}'
        '/flutter-sdk/bin/cache/artifacts/material_fonts',
  ]) {
    final f = File('$dir/MaterialIcons-Regular.otf');
    if (!f.existsSync()) continue;
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(await f.readAsBytes())));
    await loader.load();
    break;
  }
}

Widget _frame(Widget child, {Color? bg}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      // The console's REAL theme — AppTheme.light, exactly what the app
      // applies in production (brand faces, ink800 primary, navy
      // FilledButtons) — so default-styled controls render the way the
      // owner will actually see them.
      theme: AppTheme.light,
      home: Scaffold(
        backgroundColor: bg ?? cc.paper,
        body: child,
      ),
    );

void main() {
  setUpAll(_loadFonts);

  testWidgets('redesign: sidebar expanded', (t) async {
    await t.binding.setSurfaceSize(const Size(300, 900));
    await t.pumpWidget(_frame(ProviderScope(
      child: AdminSidebar(
        items: kAdminNavItems,
        selected: 1,
        onSelect: (_) {},
        collapsed: false,
        onToggleCollapse: () {},
        me: _demoUser,
      ),
    )));
    await t.pumpAndSettle();
    await _precacheBrand(t);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/redesign-sidebar-expanded.png'));
  });

  testWidgets('redesign: sidebar collapsed', (t) async {
    await t.binding.setSurfaceSize(const Size(120, 900));
    await t.pumpWidget(_frame(ProviderScope(
      child: AdminSidebar(
        items: kAdminNavItems,
        selected: 1,
        onSelect: (_) {},
        collapsed: true,
        onToggleCollapse: () {},
        me: _demoUser,
      ),
    )));
    await t.pumpAndSettle();
    await _precacheBrand(t);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/redesign-sidebar-collapsed.png'));
  });

  testWidgets('redesign: top bar', (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 64));
    await t.pumpWidget(_frame(AdminTopBar(
      title: 'Quotations',
      group: 'OPERATIONS',
      me: _demoUser,
      showMenuButton: false,
      onMenuPressed: () {},
      dueCount: 3,
      onOpenNotifications: () {},
      isDark: false,
      onToggleBrightness: () {},
      onViewWebsite: () {},
      onSignOut: () {},
    )));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/redesign-topbar.png'));
  });

  testWidgets('redesign: dashboard components', (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 700));
    await t.pumpWidget(_frame(SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const DashboardSectionHeader(
              icon: Icons.dashboard_outlined, title: 'Sample section'),
          const SizedBox(height: 16),
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: const [
              SizedBox(
                  width: 280,
                  child: DashboardKpiCard(
                      label: 'Sample KPI',
                      value: '—',
                      color: Color(0xFF004577),
                      icon: Icons.insights_outlined)),
              SizedBox(
                  width: 280,
                  child: DashboardKpiCard(
                      label: 'Sample KPI',
                      value: '—',
                      color: Color(0xFF102748),
                      icon: Icons.people_alt_outlined)),
            ],
          ),
          const SizedBox(height: 24),
          const DashboardPanel(
              title: 'Sample panel',
              child: Text('Panel body renders here.')),
        ],
      ),
    )));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/redesign-dashboard.png'));
  });

  testWidgets('redesign: quotation list (empty state)', (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 800));
    await t.pumpWidget(
        _frame(const AdminQuotationList(viewer: _demoUser)));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/redesign-quotation-list.png'));
  });

  testWidgets('redesign: quotation builder', (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 900));
    await t.pumpWidget(_frame(const AdminQuotationBuilder(
      viewer: _demoUser,
      header: QuotationHeader(),
    )));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/redesign-quotation-builder.png'));
  });

  testWidgets('redesign: quotation review — readiness buttons', (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 1000));
    await t.pumpWidget(_frame(const AdminQuotationBuilder(
      viewer: _demoUser,
      header: QuotationHeader(),
    )));
    await t.pumpAndSettle();
    // Jump to the review step via the step rail, then scroll the
    // readiness checklist into view. Demo header: 1 check ready (B2C
    // default), 4 pending — both button states render.
    await t.tap(find.text('Payments & review'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Readiness check'),
      400,
      scrollable: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axis == Axis.vertical,
      ),
    );
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/redesign-quotation-review.png'));
  });

  testWidgets('redesign: vouchers — scope buttons', (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 800));
    await t.pumpWidget(
        _frame(const AdminQuotationBookings(viewer: _demoUser)));
    await t.pumpAndSettle();
    await t.tap(find.text('VOUCHERS'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/redesign-vouchers-scope.png'));
  });

  testWidgets('redesign: quotation button', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 160));
    await t.pumpWidget(_frame(Center(
      child: AdminQuotationButton(onOpen: () {}),
    )));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/redesign-quotation-button.png'));
  });
}
