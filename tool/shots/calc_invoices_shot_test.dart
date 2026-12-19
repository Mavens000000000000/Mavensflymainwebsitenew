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
import 'package:mavensfly/core/utils/export/invoice_pdf.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/repositories.dart' show paymentSettingsProvider;
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/combined_receipt_dialog.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart'
    show MoneyField;
import 'package:mavensfly/features/admin/widgets/fx_convert.dart'
    show EntryDateButton;

/// Pictures of the invoice calculation fixes for the owner (made-up
/// customers and agents). Run:
///   `OUT=dir flutter test --no-pub tool/shots/calc_invoices_shot_test.dart`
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

/// The Daily ROE: 78 today (Pakistan), 77 on any earlier day.
class _Fx extends FxApi {
  const _Fx();
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async {
    if (currency == 'PKR') return const FxStamp();
    final today = pkDayOf(DateTime.now());
    final r = date.isEmpty || date == today ? '78' : '77';
    return FxStamp(currency: currency, rate: r, source: 'daily', canOverride: true);
  }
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

Future<void> _app(WidgetTester t, Widget Function(BuildContext) open,
    {required List overrides, Size size = const Size(1440, 1500)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(ProviderScope(
    overrides: [...overrides],
    child: RepaintBoundary(
      key: _frame,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(cc, AppTheme.console),
        home: Scaffold(body: Builder(builder: open)),
      ),
    ),
  ));
  await GoogleFonts.pendingFonts();
  await t.pump();
  await t.tap(find.text('open'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
}

const _pkrInvoice = InvoiceDoc(
    id: 'p1',
    number: 'MF-INV-20261210-0101',
    partyType: 'b2b',
    agentId: 'ag1',
    customerName: 'Karwan Travels Lahore',
    phone: '',
    dept: 'umrah',
    items: [InvoiceItem(title: 'Umrah package', unitPkr: 250000)]);

const _sarInvoice = InvoiceDoc(
    id: 's1',
    number: 'MF-INV-20261212-0102',
    partyType: 'b2b',
    agentId: 'ag1',
    customerName: 'Karwan Travels Lahore',
    phone: '',
    dept: 'hotels',
    currency: 'SAR',
    fxRate: '77',
    totalFx: 3000,
    rateSource: 'daily',
    items: [InvoiceItem(title: 'Hotel', qty: 6, unitPkr: 38500, unitFx: 500)]);

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await _fonts();
  });

  testWidgets('1 a back-dated SAR invoice takes the rate of its own day',
      (t) async {
    late ProviderContainer container;
    container = ProviderContainer(overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_accounts)),
      partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
      docSettingsProvider.overrideWith((ref) => Stream.value(null)),
      paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
      fxApiProvider.overrideWithValue(const _Fx()),
    ]);
    addTearDown(container.dispose);
    container.listen(staffSelfProvider, (_, _) {});
    const size = Size(1440, 1500);
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.binding.setSurfaceSize(size);
    addTearDown(() => t.binding.setSurfaceSize(null));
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
    await t.enterText(
        find.widgetWithText(TextField, 'Customer name *'), 'Bilal Ahmed');
    await t.ensureVisible(find.byKey(const ValueKey('invoice-currency')));
    await t.tap(find.byKey(const ValueKey('invoice-currency')));
    await t.pumpAndSettle();
    await t.tap(find.text('SAR').last);
    await t.pumpAndSettle();
    // The desk sets the invoice date after choosing SAR.
    t
        .widget<EntryDateButton>(find.byKey(const ValueKey('invoice-date')))
        .onPicked(DateTime(2026, 12, 15));
    await t.pumpAndSettle();
    await t.enterText(
        find.widgetWithText(TextField, 'Item 1 description'), 'Umrah visa');
    await t.enterText(find.widgetWithText(TextField, 'Qty'), '2');
    await t.enterText(
        find.descendant(
            of: find.widgetWithText(MoneyField, 'Price SAR'),
            matching: find.byType(TextField)),
        '450');
    await t.pumpAndSettle();
    expect(find.textContaining('the Daily ROE for 15 Dec'), findsOneWidget);
    await t.ensureVisible(find.byKey(const ValueKey('invoice-date')));
    await _shoot(t, 'calc-inv-1-backdated-rate');
  });

  test('2 the SAR invoice PDF, first page', () async {
    final doc = InvoiceDoc(
      number: 'MF-INV-20261215-0007',
      customerName: 'Bilal Ahmed',
      phone: '+92 300 0000000',
      dept: 'umrah',
      serviceCategory: 'Umrah package',
      currency: 'SAR',
      fxRate: '77',
      totalFx: 4250,
      discountFx: 100,
      discountPkr: 7700,
      rateSource: 'daily',
      createdAt: DateTime(2026, 12, 15),
      items: [
        InvoiceItem(
            title: 'Hotel · Swissotel Al Maqam, Makkah',
            qty: 6,
            unitPkr: 38500,
            unitFx: 500,
            details: const [
              ItemDetail('Hotel', 'Swissotel Al Maqam'),
              ItemDetail('City', 'Makkah'),
              ItemDetail('Room type', 'Quad'),
              ItemDetail('Nights', '3'),
              ItemDetail('Rooms', '2'),
              ItemDetail('Calculation', 'SAR 500 × 2 rooms × 3 nights = SAR 3,000'),
            ]),
        InvoiceItem(
            title: 'Visa · Umrah · Saudi Arabia',
            qty: 3,
            unitPkr: 34650,
            unitFx: 450,
            details: const [
              ItemDetail('Visa type', 'Umrah'),
              ItemDetail('Country', 'Saudi Arabia'),
              ItemDetail('Travellers', '3'),
            ]),
        // A complimentary line at SAR 0 keeps the invoice in SAR
        // (review RV-INV-4).
        InvoiceItem(title: 'Ziyarat in Makkah (complimentary)', unitPkr: 0),
      ],
    );
    final bytes = await buildInvoicePdfBytes(doc, docSettings: const {});
    Directory(_out).createSync(recursive: true);
    final pdf = File('${Directory.systemTemp.path}/calc-inv-2.pdf')
      ..writeAsBytesSync(bytes);
    final r = Process.runSync('pdftoppm', [
      '-png', '-r', '110', '-f', '1', '-l', '1', '-singlefile', pdf.path,
      '$_out/calc-inv-2-sar-pdf',
    ]);
    pdf.deleteSync();
    expect(r.exitCode, 0, reason: '${r.stderr}');
  });

  testWidgets('3 the combined receipt says where SAR invoices are paid',
      (t) async {
    await _app(
      t,
      (context) => TextButton(
        onPressed: () => showCombinedReceipt(context, startWith: _pkrInvoice),
        child: const Text('open'),
      ),
      overrides: [
        invoicesProvider.overrideWith(
            (ref) => Stream.value(const [_pkrInvoice, _sarInvoice])),
        partiesProvider.overrideWith((ref) => Stream.value(const [
              Party(id: 'ag1', name: 'Karwan Travels Lahore', type: 'agent'),
            ])),
        finAccountsProvider.overrideWith((ref) => Stream.value(const [
              FinAccount(
                  id: 'bank',
                  name: 'Bank Account',
                  type: AccountType.asset,
                  isCash: true),
            ])),
      ],
    );
    await t.pumpAndSettle();
    expect(find.textContaining('SAR invoices are paid with Receive payment'),
        findsOneWidget);
    await _shoot(t, 'calc-inv-3-combined-receipt');
  });
}
