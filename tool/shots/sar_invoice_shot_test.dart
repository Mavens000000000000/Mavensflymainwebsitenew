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
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/repositories.dart' show paymentSettingsProvider;
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

/// Pictures of the SAR invoice for the owner (made-up customer). Run:
///   `OUT=dir flutter test --no-pub tool/shots/sar_invoice_shot_test.dart`
final _out = Platform.environment['OUT'] ?? 'build/shots';

Future<void> _fonts() async {
  const weights = {
    'Regular': 400,
    'Medium': 500,
    'SemiBold': 600,
    'Bold': 700,
    'ExtraBold': 800,
  };
  for (final e in weights.entries) {
    final file = File('assets/google_fonts/Inter-${e.key}.ttf');
    final bytes = file.readAsBytesSync();
    for (final name in ['Inter_${e.value}', 'Inter', if (e.value == 400) 'Roboto']) {
      final l = FontLoader(name)..addFont(Future.value(ByteData.view(bytes.buffer)));
      await l.load();
    }
  }
  final icons = File(
      '/root/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  final l = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.view(icons.readAsBytesSync().buffer)));
  await l.load();
}


class _Fx extends FxApi {
  const _Fx();
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      currency == 'PKR'
          ? const FxStamp()
          : FxStamp(currency: currency, rate: '77', source: 'daily',
              canOverride: true);
}

const _accounts = StaffMember(
  email: 'accounts.desk@example.test',
  name: 'Nida Akram',
  department: Department.accounts,
  enabled: true,
  perms: {
    'invoices.view': true,
    'invoices.create': true,
    'invoices.edit': true,
    'accounts.view': true,
  },
  permsConfigured: true,
);

final _frame = GlobalKey();

Future<void> _open(WidgetTester t) async {
  const size = Size(1440, 1500);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
  final container = ProviderContainer(overrides: [
    staffSelfProvider.overrideWith((ref) => Stream.value(_accounts)),
    partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
    docSettingsProvider.overrideWith((ref) => Stream.value(null)),
    paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
    fxApiProvider.overrideWithValue(const _Fx()),
  ]);
  addTearDown(container.dispose);
  container.listen(staffSelfProvider, (_, _) {});
  await t.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: RepaintBoundary(
      key: _frame,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(cc, AppTheme.console),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showInvoiceEditor(context, container),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  ));
  await GoogleFonts.pendingFonts();
  await t.pump();
  await t.tap(find.text('open'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.enterText(find.widgetWithText(TextField, 'Customer name *'), 'Bilal Ahmed');
}

Future<void> _shoot(WidgetTester t, String name) async {
  await t.pumpAndSettle();
  final b = _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await b.toImage(pixelRatio: 1.5);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory(_out).createSync(recursive: true);
    File('$_out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _sar(WidgetTester t) async {
  await t.ensureVisible(find.byKey(const ValueKey('invoice-currency')));
  await t.tap(find.byKey(const ValueKey('invoice-currency')));
  await t.pumpAndSettle();
  await t.tap(find.text('SAR').last);
  await t.pumpAndSettle();
}

Future<void> _pickDay(WidgetTester t, String key, String day) async {
  await t.tap(find.byKey(ValueKey('svc-$key')));
  await t.pumpAndSettle();
  await t.tap(find.text(day).last);
  await t.tap(find.text('OK'));
  await t.pumpAndSettle();
}

Future<void> _hotel(WidgetTester t, {bool add = true}) async {
  await t.ensureVisible(find.byKey(const ValueKey('invoice-add-hotel')));
  await t.tap(find.byKey(const ValueKey('invoice-add-hotel')));
  await t.pumpAndSettle();
  await t.enterText(find.byKey(const ValueKey('svc-hotel')), 'Swissotel Al Maqam');
  await t.enterText(find.byKey(const ValueKey('svc-city')), 'Makkah');
  await _pickDay(t, 'checkIn', '20');
  await _pickDay(t, 'checkOut', '25');
  await t.enterText(find.byKey(const ValueKey('svc-roomType')), 'Quad');
  await t.enterText(find.byKey(const ValueKey('svc-rooms')), '2');
  await t.enterText(find.byKey(const ValueKey('svc-guests')), '8');
  await t.ensureVisible(find.byKey(const ValueKey('svc-rate')));
  await t.enterText(find.descendant(
      of: find.byKey(const ValueKey('svc-rate')),
      matching: find.byType(TextField)), '450');
  await t.pumpAndSettle();
  if (add) {
    await t.tap(find.byKey(const ValueKey('svc-add')));
    await t.pumpAndSettle();
  }
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await _fonts();
  });

  testWidgets('1 rate box', (t) async {
    await _open(t);
    await _sar(t);
    await _shoot(t, '1-sar-invoice-rate');
  });

  testWidgets('2 hotel form in SAR', (t) async {
    await _open(t);
    await _sar(t);
    await _hotel(t, add: false);
    await _shoot(t, '2-hotel-form-sar');
  });

  testWidgets('3 lines in SAR at the Daily ROE', (t) async {
    await _open(t);
    await _sar(t);
    await _hotel(t);
    await _shoot(t, '3-sar-invoice-lines');
  });

  testWidgets('4 one rate typed for the whole invoice', (t) async {
    await _open(t);
    await _sar(t);
    await _hotel(t);
    await t.ensureVisible(find.byKey(const ValueKey('invoice-fx-rate')));
    await t.enterText(find.byKey(const ValueKey('invoice-fx-rate')), '75');
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('invoice-fx-reason')), 'Agreed with the agent');
    await t.pumpAndSettle();
    await _shoot(t, '4-typed-rate');
  });
}
