import 'dart:io';
import 'dart:ui' as ui;

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_cost_providers.dart';
import 'package:mavensfly/features/admin/booking_detail.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

/// Pictures of the costing fixes for the owner (made-up customer,
/// vendors and amounts). Run:
///   `OUT=dir flutter test --no-pub tool/shots/calc_costing_shot_test.dart`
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

// ── The Firebase app the booking page names (nothing leaves the test) ──

const _core =
    'dev.flutter.pigeon.firebase_core_platform_interface.FirebaseCoreHostApi';

class _App {
  const _App();
}

class _Options {
  const _Options();
}

class _CoreCodec extends StandardMessageCodec {
  const _CoreCodec();
  @override
  void writeValue(WriteBuffer buffer, Object? value) {
    if (value is _App) {
      buffer.putUint8(130);
      writeValue(buffer, <Object?>[
        defaultFirebaseAppName,
        const _Options(),
        null,
        <String, Object?>{},
      ]);
    } else if (value is _Options) {
      buffer.putUint8(129);
      writeValue(buffer, <Object?>[
        'test-api-key',
        'test-app',
        'test-sender',
        'test-project',
        ...List<Object?>.filled(11, null),
      ]);
    } else {
      super.writeValue(buffer, value);
    }
  }
}

class _Fx extends FxApi {
  const _Fx();
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      currency == 'PKR'
          ? const FxStamp()
          : FxStamp(currency: currency, rate: '74.92', source: 'daily');
}

class _Writer implements InvoiceCostWriter {
  @override
  Future<void> post(FinTxn txn, {required String logAs}) async {}
}

const _ceo = StaffMember(
  email: 'ceo.desk@example.test',
  name: 'Made-up CEO',
  department: Department.superAdmin,
  enabled: true,
  permsConfigured: true,
);

const _safwa = Party(id: 'VE1', name: 'Al Safwa Hotels (test)', type: 'vendor');
const _noor = Party(id: 'VE2', name: 'Noor Madinah Hotels (test)', type: 'vendor');

final _frame = GlobalKey();

/// The empty page the booking is opened over.
final _home = GlobalKey();

Future<void> _size(WidgetTester t, Size size) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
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

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await _fonts();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
            '$_core.initializeCore',
            (_) async => const _CoreCodec().encodeMessage(<Object?>[
                  <Object?>[const _App()],
                ]));
    // A list the page reads straight from Firestore (its timeline)
    // opens and stays empty: no event ever arrives on it.
    const firestore = 'dev.flutter.pigeon.cloud_firestore_platform_interface.'
        'FirebaseFirestoreHostApi';
    for (final call in ['querySnapshot', 'documentReferenceSnapshot']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(
              '$firestore.$call',
              (_) async => const StandardMessageCodec()
                  .encodeMessage(<Object?>['calc-shot/quiet']));
    }
    for (final kind in ['query', 'document']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(
              'plugins.flutter.io/firebase_firestore/$kind/calc-shot/quiet',
              (_) async =>
                  const StandardMethodCodec().encodeSuccessEnvelope(null));
    }
    await Firebase.initializeApp();
  });

  testWidgets('1 a SAR bill with halalas, and the profit it leaves',
      (t) async {
    await _size(t, const Size(1100, 1250));
    const invoice = InvoiceDoc(
      id: 'i1',
      number: 'MF-INV-261218-0007',
      customerName: 'Bilal Ahmed (test)',
      phone: '',
      dept: 'hotels',
      items: [
        InvoiceItem(title: 'Hotel · Makkah Grand (test), Makkah', unitPkr: 150000),
        InvoiceItem(title: 'Hotel · Madinah Inn (test), Madinah', unitPkr: 90000),
      ],
    );
    final ledger = [
      FinTxn(
        id: 'sale',
        voucher: VoucherType.sale,
        date: DateTime.utc(2026, 12, 18),
        debitAccountId: kAccountsReceivableId,
        creditAccountId: 'sales_hotels',
        amountPkr: 240000,
        refNo: invoice.number,
      ),
      FinTxn(
        id: '${invoice.number}-COST-1',
        voucher: VoucherType.bill,
        date: DateTime.utc(2026, 12, 18),
        debitAccountId: 'cos_hotels',
        creditAccountId: kAccountsPayableId,
        amountPkr: 60000,
        partyId: 'VE2',
        description: 'Cost of invoice ${invoice.number} — Hotel — Noor '
            'Madinah Hotels (test) — Line 2: Hotel · Madinah Inn (test), Madinah',
        refNo: '${invoice.number}-COST-1',
        approved: true,
      ),
    ];
    await t.pumpWidget(ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
        finTxnsProvider.overrideWith((ref) => Stream.value(ledger)),
        partiesProvider.overrideWith((ref) => Stream.value(const [_safwa, _noor])),
        invoiceCostWriterProvider.overrideWithValue(_Writer()),
        fxApiProvider.overrideWithValue(const _Fx()),
      ],
      child: RepaintBoundary(
        key: _frame,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(cc, AppTheme.console),
          home: const Scaffold(body: InvoiceCostsDialog(invoice: invoice)),
        ),
      ),
    ));
    await GoogleFonts.pendingFonts();
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('cost-line-0')));
    await _settle(t);
    await t.tap(find.byWidgetPredicate(
        (x) => x is SearchPickerField && '${x.key}'.contains('cost-vendor')));
    await _settle(t);
    await t.tap(find.text('Al Safwa Hotels (test)').last);
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('cost-currency')));
    await _settle(t);
    await t.tap(find.text('SAR').last);
    await _settle(t);
    await t.enterText(find.byKey(const ValueKey('cost-amount')), '1,234.50');
    await t.enterText(find.byKey(const ValueKey('cost-note')), 'Vendor invoice AS-4471');
    await _settle(t);
    expect(
        (t.widget(find.byKey(const ValueKey('cost-preview'))) as Text).data,
        'Posts PKR 92,488.74 to the vendor. Profit on this invoice becomes '
        'PKR 87,511.26.');
    await _shoot(t, 'calc-cost-1-costs-dialog-decimal');
  });

  testWidgets('2 a booking\'s profit leaves the invoice tax out', (t) async {
    // The booking page's documents list trips a debug-only ListTile
    // check of its own (a ListTile on a coloured card), outside this
    // change: set aside here, every other error still fails the run.
    final reportError = FlutterError.onError;
    FlutterError.onError = (d) {
      if (!'${d.exception}'.contains('ListTile background color')) {
        reportError!(d);
      }
    };
    try {
      await _bookingShot(t);
    } finally {
      FlutterError.onError = reportError;
    }
  });
}

Future<void> _bookingShot(WidgetTester t) async {
  await _size(t, const Size(1100, 1500));
  const invoice = InvoiceDoc(
    id: 'i2',
    number: 'MF-INV-261218-0011',
    customerName: 'Bilal Ahmed (test)',
    phone: '',
    dept: 'umrah',
    items: [
      InvoiceItem(title: 'Hotel · Makkah Grand (test), Makkah', unitPkr: 130000),
      InvoiceItem(title: 'Hotel · Madinah Inn (test), Madinah', unitPkr: 70000),
    ],
    taxPkr: 12000,
    status: 'unpaid',
  );
  final booking = ConfirmedBooking(
    number: 'MF-BKG-261218-11',
    invoiceNumber: invoice.number,
    customerName: 'Bilal Ahmed (test)',
    dept: 'umrah',
    components: [
      BookingComponent(
          id: 'inv1',
          kind: 'hotel',
          status: ComponentStatus.confirmed,
          supplierId: 'VE1',
          supplierName: 'Al Safwa Hotels (test)',
          supplierRef: 'AS-88231',
          startAt: DateTime.utc(2027, 1, 10, 12),
          endAt: DateTime.utc(2027, 1, 15, 12),
          sellPkr: 130000,
          fields: const {'hotelName': 'Makkah Grand (test)', 'city': 'Makkah'}),
      BookingComponent(
          id: 'inv2',
          kind: 'hotel',
          status: ComponentStatus.confirmed,
          supplierId: 'VE2',
          supplierName: 'Noor Madinah Hotels (test)',
          supplierRef: 'NM-55102',
          startAt: DateTime.utc(2027, 1, 15, 12),
          endAt: DateTime.utc(2027, 1, 19, 12),
          sellPkr: 70000,
          fields: const {'hotelName': 'Madinah Inn (test)', 'city': 'Madinah'}),
    ],
  );
  const served = BookingCosts(
    components: {'inv1': 110000, 'inv2': 45000},
    otherCosts: [
      CostLine(description: 'Courier', vendor: 'Quick Courier (test)',
          amountPkr: 3000),
    ],
    links: {
      'inv1': (
        txnId: 'MF-INV-261218-0011-COST-1',
        refNo: 'MF-INV-261218-0011-COST-1',
        vendorId: 'VE1',
        vendorName: 'Al Safwa Hotels (test)',
        posted: true,
      ),
    },
  );
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      bookingProvider(booking.number)
          .overrideWith((ref) => Stream.value(booking)),
      invoicesProvider.overrideWith((ref) => Stream.value([invoice])),
      finTxnsProvider.overrideWith((ref) => Stream.value(const <FinTxn>[])),
      partiesProvider.overrideWith((ref) => Stream.value(const [_safwa, _noor])),
      bookingCostsProvider
          .overrideWith((ref) async => {booking.number: served}),
      fxApiProvider.overrideWithValue(const _Fx()),
    ],
    child: RepaintBoundary(
      key: _frame,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(cc, AppTheme.console),
        // Nothing of the test's own on the page: the booking is opened
        // from code, not by a button the picture would show.
        home: Scaffold(body: SizedBox.shrink(key: _home)),
      ),
    ),
  ));
  await GoogleFonts.pendingFonts();
  await _settle(t);
  showBookingDetail(_home.currentContext!, booking.number);
  await _settle(t);
  // The booking's costs come from the server: a moment to arrive.
  await t.pump(const Duration(seconds: 1));
  await t.pump();
  // Selling 212,000 includes tax of 12,000; the margin is on 200,000,
  // which the costing panel names "Sale without tax", not a second
  // "Selling".
  expect(find.text('Rs 212,000'), findsWidgets);
  expect(find.textContaining('includes tax Rs 12,000'), findsOneWidget);
  expect(find.text('open'), findsNothing);
  expect(
      find.descendant(
          of: find.byKey(const ValueKey('booking-costing-selling')),
          matching: find.text('SALE WITHOUT TAX')),
      findsOneWidget);
  expect(
      find.descendant(
          of: find.byKey(const ValueKey('booking-cost')),
          matching: find.text('Rs 158,000')),
      findsOneWidget);
  expect(
      find.descendant(
          of: find.byKey(const ValueKey('booking-margin')),
          matching: find.text('Rs 42,000')),
      findsOneWidget);
  await _shoot(t, 'calc-cost-2-booking-profit');
}
