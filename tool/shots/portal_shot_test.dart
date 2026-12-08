// Pictures of the department entrance, for the owner. Lives outside
// test/ (the default `flutter test` never runs it), asserts nothing
// about the app, and never leaves the machine: no Firebase app exists
// and every provider the frames read is an offline fake.
//
//   flutter test tool/shots/portal_shot_test.dart --no-pub \
//     --dart-define=PORTAL_OUT=<folder>
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/notifications.dart';
import 'package:mavensfly/features/admin/admin_dashboard.dart';
import 'package:mavensfly/features/admin/admin_hotel_desk.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/portal/department_portal.dart';
import 'package:mavensfly/features/procurement/desk_metrics.dart';

const _out = String.fromEnvironment('PORTAL_OUT', defaultValue: 'build/shots/portal');

const _faces = {
  'Regular': 400,
  'Medium': 500,
  'SemiBold': 600,
  'Bold': 700,
  'ExtraBold': 800,
};

Future<void> _fonts() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  for (final family in ['Montserrat', 'Nunito', 'Inter']) {
    for (final e in _faces.entries) {
      final file = File('assets/google_fonts/$family-${e.key}.ttf');
      if (!file.existsSync()) continue;
      final bytes = file.readAsBytesSync();
      for (final name in ['${family}_${e.value}', family]) {
        final loader = FontLoader(name)
          ..addFont(Future.value(ByteData.sublistView(bytes)));
        await loader.load();
      }
    }
  }
  final nunito = File('assets/google_fonts/Inter-Regular.ttf');
  final roboto = FontLoader('Roboto')
    ..addFont(Future.value(ByteData.sublistView(nunito.readAsBytesSync())));
  await roboto.load();
  final env = Platform.environment;
  for (final dir in [
    '${env['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts',
    '${env['HOME'] ?? ''}/flutter-sdk/flutter/bin/cache/artifacts/material_fonts',
  ]) {
    final f = File('$dir/MaterialIcons-Regular.otf');
    if (!f.existsSync()) continue;
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    await loader.load();
    break;
  }
}

const _owner = StaffMember(
  email: 'owner@example.test',
  name: 'Owner',
  department: Department.superAdmin,
  role: 'systemAdmin',
);
const _accountant = StaffMember(
  email: 'accounts@example.test',
  name: 'Amna Tariq',
  department: Department.accounts,
);
const _salesAgent = StaffMember(
  email: 'sales@example.test',
  name: 'Bilal Ahmed',
  department: Department.sales,
);

final _boundary = GlobalKey();

Widget _wrap(Widget home, {StaffMember? me}) => RepaintBoundary(
      key: _boundary,
      child: ProviderScope(
        overrides: [
          if (me != null) ...[
            staffSelfProvider.overrideWith((ref) => Stream.value(me)),
            leadsProvider
                .overrideWith((ref) => const AsyncValue.data(<Lead>[])),
            activityProvider
                .overrideWith((ref) => Stream.value(<ActivityEntry>[])),
            notificationsProvider.overrideWith(
                (ref, me) => Stream.value(<AppNotification>[])),
            deskMetricsProvider.overrideWith((ref) => const DeskMetrics(
                  byStatus: {},
                  total: 0,
                  quotesReceived: 0,
                  awaitingVendors: 0,
                  available: 0,
                  notAvailable: 0,
                  responseRate: null,
                  medianResponse: null,
                  lowestQuotePkr: 0,
                  highestQuotePkr: 0,
                )),
            finTxnsProvider.overrideWith((ref) => Stream.value(<FinTxn>[])),
            partiesProvider.overrideWith((ref) => Stream.value(<Party>[])),
            finAccountsProvider
                .overrideWith((ref) => Stream.value(<FinAccount>[])),
          ],
        ],
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            home: Theme(data: AppTheme.console, child: home)),
      ),
    );

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  for (var i = 0; i < 16; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _logo(WidgetTester t) async {
  final context = t.element(find.byType(MaterialApp).first);
  await t.runAsync(
      () => precacheImage(const AssetImage('assets/images/logo.png'), context));
  await _settle(t);
}

Future<void> _shot(WidgetTester t, String name) async {
  final ro = _boundary.currentContext!.findRenderObject()!
      as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await ro.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final f = File('$_out/$name.png')..createSync(recursive: true);
    f.writeAsBytesSync(data!.buffer.asUint8List());
  });
}

void _size(WidgetTester t, double w, double h) {
  t.view.physicalSize = Size(w, h);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  addTearDown(() => portalWorkspace.value = null);
  final prior = FlutterError.onError;
  FlutterError.onError = (d) {
    if (d.exceptionAsString().contains('overflowed')) {
      // ignore: avoid_print
      print('OVERFLOW in ${t.testDescription}: ${d.exceptionAsString().split('\n').first}');
      return;
    }
    prior?.call(d);
  };
  addTearDown(() => FlutterError.onError = prior);
}

ConfirmedBooking _sample(String number, String kind, DateTime at,
    {ComponentStatus status = ComponentStatus.confirmed}) {
  final now = DateTime.now();
  return ConfirmedBooking(
    number: number,
    stage: BookingStage.confirmed,
    dept: 'sales',
    invoiceNumber: 'MF-INV-1',
    components: [
      BookingComponent(
        id: 'c1',
        kind: kind,
        status: status,
        supplierRef: status == ComponentStatus.confirmed ? 'REF1' : '',
        startAt: at,
      ),
    ],
    createdAt: now,
  ).rollUp(now: now);
}

/// A picture test. The test binding paints every shadow as a solid
/// block (so golden files do not depend on blur); staff will see soft,
/// blurred shadows, so the pictures are taken with real ones. The flag
/// is put back before the test ends, or the binding reports it.
void _picture(String description, Future<void> Function(WidgetTester t) body) {
  testWidgets(description, (t) async {
    debugDisableShadows = false;
    try {
      await body(t);
    } finally {
      debugDisableShadows = true;
    }
  });
}

void main() {
  setUpAll(_fonts);

  _picture('sales dashboard with sample bookings (tall)', (t) async {
    _size(t, 1440, 1560);
    final now = DateTime.now();
    final sample = [
      _sample('S1', 'hotel', now),
      _sample('S2', 'hotel', now),
      _sample('S3', 'flight', now),
      _sample('S4', 'flight', now.add(const Duration(days: 1))),
      _sample('S5', 'transport', now.add(const Duration(days: 4)),
          status: ComponentStatus.requested),
    ];
    await t.pumpWidget(RepaintBoundary(
      key: _boundary,
      child: ProviderScope(
        overrides: [
          staffSelfProvider.overrideWith((ref) => Stream.value(_salesAgent)),
          confirmedBookingsProvider
              .overrideWith((ref) => Stream.value(sample)),
          leadsProvider
              .overrideWith((ref) => const AsyncValue.data(<Lead>[])),
          activityProvider
              .overrideWith((ref) => Stream.value(<ActivityEntry>[])),
          notificationsProvider.overrideWith(
              (ref, me) => Stream.value(<AppNotification>[])),
        ],
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            home: Theme(
                data: AppTheme.console, child: const AdminDashboard())),
      ),
    ));
    await _settle(t);
    await _logo(t);
    await _shot(t, '09-sales-dashboard-operations-today-SAMPLE');
  });

  for (final (label, w, h) in [('1440', 1440.0, 900.0), ('390', 390.0, 844.0)]) {
    _picture('entrance $label', (t) async {
      _size(t, w, h);
      await t.pumpWidget(_wrap(const DepartmentGateway()));
      await _settle(t);
      await _logo(t);
      await _shot(t, '01-entrance-$label');

      await t.tap(find.text('Sales & Operations'));
      await _settle(t);
      await _shot(t, '02-sign-in-$label');

      await t.tap(find.text('Sign in to Sales & Operations'));
      await _settle(t);
      await _shot(t, '03-sign-in-empty-$label');
    });

    _picture('owner chooser $label', (t) async {
      _size(t, w, h);
      await t.pumpWidget(_wrap(const AdminDashboard(), me: _owner));
      await _settle(t);
      await _logo(t);
      await _shot(t, '04-owner-chooser-$label');
      await t.tap(find.text('Accounts & Finance'));
      await _settle(t);
      await _shot(t, '05-owner-finance-$label');
    });

    _picture('accounts login $label', (t) async {
      _size(t, w, h);
      await t.pumpWidget(_wrap(const AdminDashboard(), me: _accountant));
      await _settle(t);
      await _logo(t);
      await _shot(t, '06-accounts-login-$label');
    });

    _picture('sales login $label', (t) async {
      _size(t, w, h);
      await t.pumpWidget(_wrap(const AdminDashboard(), me: _salesAgent));
      await _settle(t);
      await _logo(t);
      await _shot(t, '07-sales-login-$label');
    });

    _picture('wrong department $label', (t) async {
      _size(t, w, h);
      portalWorkspace.value = Workspace.finance;
      await t.pumpWidget(_wrap(const AdminDashboard(), me: _salesAgent));
      await _settle(t);
      await _shot(t, '08-wrong-department-$label');
    });

    _picture('owner in the CEO view $label', (t) async {
      _size(t, w, h);
      await t.pumpWidget(_wrap(const AdminDashboard(), me: _owner));
      await _settle(t);
      await _logo(t);
      await t.tap(find.text('CEO'));
      await _settle(t);
      await _shot(t, '10-owner-ceo-view-$label');
    });

    _picture('CEO door sign-in $label', (t) async {
      _size(t, w, h);
      await t.pumpWidget(_wrap(const DepartmentGateway()));
      await _settle(t);
      await _logo(t);
      await t.ensureVisible(find.text('CEO'));
      await _settle(t);
      await t.tap(find.text('CEO'));
      await _settle(t);
      await _shot(t, '11-ceo-sign-in-$label');
    });

    _picture('night mode $label', (t) async {
      _size(t, w, h);
      await t.pumpWidget(_wrap(const AdminDashboard(), me: _owner));
      await _settle(t);
      await _logo(t);
      await t.tap(find.text('CEO'));
      await _settle(t);
      // After the console has read its saved preference, as a person
      // pressing the moon button would.
      consoleBrightness.value = true;
      await _settle(t);
      await _shot(t, '13-ceo-view-night-$label');
      portalWorkspace.value = Workspace.finance;
      await _settle(t);
      await _shot(t, '14-finance-night-$label');
      consoleBrightness.value = false;
      await _settle(t);
    });

    _picture('CEO door refused $label', (t) async {
      _size(t, w, h);
      portalWorkspace.value = Workspace.ceo;
      await t.pumpWidget(_wrap(const AdminDashboard(), me: _salesAgent));
      await _settle(t);
      await _shot(t, '12-ceo-door-refused-$label');
    });
  }
}
