// Pictures for the owner (22 Dec, hotel rooms everywhere): the same
// six screens on the same data, written as PNGs under
// build/test-output/hotel-rooms/. Run on this branch for the AFTER set;
// run on a checkout of origin/main (with ROOMS_BEFORE=1 in the
// environment, which picks the old button words) for the BEFORE set.
// Nothing here asserts behaviour beyond "it rendered without an
// overflow": the behaviour tests are the other hotel_rooms_* files.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/repositories.dart' show paymentSettingsProvider;
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_cost_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/cost_entry_steps.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/invoice_service_form.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_builder.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart'
    show QuotationRow;
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/quotation/quotation_draft_store.dart';
import 'package:mavensfly/features/admin/traveller_invoice.dart'
    show bookingInvoiceLines;
import 'package:mavensfly/features/admin/widgets/search_picker.dart';
import 'package:mavensfly/features/admin/widgets/vendor_field.dart';

import 'support/test_output.dart';

/// True on the origin/main checkout, where the fourth basis does not
/// exist: the old button words are tapped instead.
final _before = Platform.environment['ROOMS_BEFORE'] == '1';

/// The stay basis where it exists, else per person per night (sharing).
final _stayMode = HotelRateMode.values
    .firstWhere((m) => m.name == 'perPersonStay', orElse: () => HotelRateMode.perPerson);

const _desk = Party(
    id: 'VE-ZZ',
    name: 'ZZ Test Hotel Desk',
    type: 'vendor',
    services: ['hotels']);
const _visaDesk = Party(
    id: 'VE-V',
    name: 'ZZ Test Visa Desk',
    type: 'vendor',
    services: ['visas']);
const _ceo = StaffMember(
    email: 'ceo@example.test',
    name: 'CEO',
    department: Department.superAdmin,
    enabled: true,
    perms: {},
    permsConfigured: true);
const _fin = FinanceUser(email: 'ceo@example.test', admin: true);
const _staff = StaffMember(
    email: 'test@example.test',
    name: 'Test User',
    department: Department.superAdmin);

final _in = DateTime(2027, 1, 10), _out = DateTime(2027, 1, 20);

InvoiceItem _zz(HotelRateMode mode, num rate) => hotelLine(
    hotel: 'ZZ Test Hotel',
    city: 'Makkah',
    roomType: 'Quad',
    checkIn: _in,
    checkOut: _out,
    rooms: 15,
    guests: 60,
    ratePerNightPkr: rate,
    mode: mode);

InvoiceDoc _invoice(List<InvoiceItem> items, {String booking = ''}) =>
    InvoiceDoc(
        id: 'id-9',
        number: 'MF-INV-261222-0009',
        customerName: 'ZZ Test Agency',
        phone: '',
        dept: 'hotels',
        partyType: 'b2b',
        createdBy: 'staff@example.test',
        bookingNumber: booking,
        items: items);

ConfirmedBooking _booking() => ConfirmedBooking(
        number: 'MF-BKG-261222-0009',
        customerName: 'ZZ Test Agency',
        dept: 'hotels',
        invoiceNumber: 'MF-INV-261222-0009',
        components: [
          BookingComponent(
              id: 'c1',
              kind: 'hotel',
              supplierId: _desk.id,
              supplierName: _desk.name,
              supplierRef: 'HCN-1',
              startAt: DateTime.utc(2027, 1, 10),
              endAt: DateTime.utc(2027, 1, 20),
              pax: 4,
              sellPkr: 300000,
              fields: const {
                'hotelName': 'ZZ Test Makkah Hotel',
                'city': 'Makkah',
                'rooms': '2',
                'adults': '4',
              }),
        ]);

class _Writer implements InvoiceCostWriter {
  @override
  Future<void> post(FinTxn txn, {required String logAs}) async {}
}

class _Adapter extends UnconnectedQuotationAdapter {
  const _Adapter();
  @override
  Future<List<MasterRow>> getMasters(MasterKind kind) async => const [];
  @override
  Future<List<QuotationRow>> listQuotations() async => const [];
}

Future<void> _loadFonts() async {
  Future<void> load(String family, String file) async {
    final loader = FontLoader(family)
      ..addFont(File('assets/google_fonts/$file')
          .readAsBytes()
          .then((b) => ByteData.view(b.buffer)));
    await loader.load();
  }

  await load('Inter', 'Inter-Regular.ttf');
  await load('Roboto', 'Inter-Regular.ttf');
  await load('Inter_w400', 'Inter-Regular.ttf');
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
  await loadMaterialIconsFont();
}

Future<void> _shot(WidgetTester t, String name) async {
  final boundary =
      t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    testOutputFile('hotel-rooms/$name.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump(const Duration(milliseconds: 300));
  }
}

void _size(WidgetTester t, int width, int height) {
  t.view.physicalSize = Size(width.toDouble(), height.toDouble());
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Widget _app(Widget home) => RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: home,
      ),
    );

/// [child] under the providers the costing windows read, as the
/// console keeps them loaded behind a window.
Widget _scoped(InvoiceDoc d, _Writer writer, Widget child,
        {List<ConfirmedBooking> bookings = const [],
        Map<String, BookingCosts> costs = const {}}) =>
    ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
        finPermsProvider.overrideWithValue(_fin),
        finTxnsProvider.overrideWith((ref) => Stream.value(const <FinTxn>[])),
        partiesProvider
            .overrideWith((ref) => Stream.value(const [_desk, _visaDesk])),
        invoicesProvider.overrideWith((ref) => Stream.value([d])),
        finAccountsProvider
            .overrideWith((ref) => Stream.value(const <FinAccount>[])),
        invoiceCostWriterProvider.overrideWithValue(writer),
        bookingCostsProvider.overrideWith((ref) async => costs),
        confirmedBookingsProvider
            .overrideWith((ref) => Stream.value(bookings)),
      ],
      child: _app(Consumer(builder: (context, ref, child) {
        ref.watch(finTxnsProvider);
        ref.watch(partiesProvider);
        ref.watch(bookingCostsProvider);
        ref.watch(confirmedBookingsProvider);
        return child!;
      }, child: Scaffold(body: child))),
    );

Future<void> _press(WidgetTester t, String key) async {
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f);
  await _settle(t);
}

Future<void> _pickVendor(WidgetTester t, String keyPart, String name) async {
  final field = find.byWidgetPredicate(
      (w) => w is SearchPickerField && '${w.key}'.contains(keyPart));
  // On a phone the box sits below the fold.
  await t.ensureVisible(field);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(field);
  await _settle(t);
  await t.tap(find.text(name).last);
  await _settle(t);
}

// ── 1. The invoice form ──────────────────────────────────────────────

Future<void> _openForm(WidgetTester t) async {
  await t.pumpWidget(ProviderScope(
    overrides: [
      vendorNamesProvider.overrideWith((ref) async => const <VendorName>[]),
      vendorCanAddProvider.overrideWith((ref) async => true),
    ],
    child: _app(Scaffold(
      body: Builder(
        builder: (ctx) => FilledButton(
          onPressed: () => showInvoiceServiceFormWithCost(
              ctx, InvoiceService.hotel,
              costing: true, vendorLink: true),
          child: const Text('open'),
        ),
      ),
    )),
  ));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

Future<void> _pickDay(WidgetTester t, String key, int day) async {
  await t.ensureVisible(find.byKey(ValueKey(key)));
  await t.tap(find.byKey(ValueKey(key)));
  await t.pumpAndSettle();
  final now = DateTime.now();
  final months = (2027 - now.year) * 12 + (1 - now.month);
  for (var i = 0; i < months; i++) {
    await t.tap(find.byTooltip('Next month'));
    await t.pumpAndSettle();
  }
  await t.tap(find.descendant(
      of: find.byType(DatePickerDialog), matching: find.text('$day')));
  await t.pumpAndSettle();
  await t.tap(find.text('OK'));
  await t.pumpAndSettle();
}

Future<void> _fillForm(WidgetTester t) async {
  Future<void> type(String key, String v) =>
      t.enterText(find.byKey(ValueKey(key)), v);
  await type('svc-hotel', 'ZZ Test Hotel');
  await type('svc-city', 'Makkah');
  await type('svc-roomType', 'Quad');
  await type('svc-guests', '60');
  await t.pumpAndSettle();
  await _pickDay(t, 'svc-checkIn', 10);
  await _pickDay(t, 'svc-checkOut', 20);
  final basis = find.descendant(
      of: find.byKey(const ValueKey('svc-hotel-mode')),
      matching: find.text(_before ? 'Per person (sharing)' : 'Per person / stay'));
  await t.ensureVisible(basis);
  await t.tap(basis);
  await t.pumpAndSettle();
  await t.enterText(
      find.descendant(
          of: find.byKey(const ValueKey('svc-rate')),
          matching: find.byType(TextField)),
      '60000');
  // The vendor and the vendor's own price in the COST AND MARGIN box.
  await t.ensureVisible(find.byKey(const ValueKey('vendor-field')));
  await t.enterText(find.byKey(const ValueKey('vendor-field')), 'ZZ Test Hotel Desk');
  await type('svc-pCost', '700');
  await type('svc-pRate', '75');
  await t.pumpAndSettle();
}

// ── Shared fixtures for the costing windows ──────────────────────────

Future<void> _openWindow(WidgetTester t, int width, int height) async {
  _size(t, width, height);
  final d = _invoice([_zz(_stayMode, 60000)]);
  await t.pumpWidget(_scoped(d, _Writer(), InvoiceCostsDialog(invoice: d)));
  await _settle(t);
  await _press(t, 'cost-line-0');
  await _pickVendor(t, 'cost-vendor', _desk.name);
  // The vendor bills in riyals: SAR 700 per person for the stay at 75.
  await t.tap(find.byKey(const ValueKey('cost-currency')));
  await t.pumpAndSettle();
  await t.tap(find.text('SAR').last);
  await t.pumpAndSettle();
  await t.enterText(find.byKey(const ValueKey('cost-rate')), '75');
  await t.enterText(find.byKey(const ValueKey('cost-amount')), '700');
  await t.pumpAndSettle();
}

Future<void> _openSteps(WidgetTester t, int width, int height) async {
  _size(t, width, height);
  final d = _invoice([
    _zz(HotelRateMode.perRoomNight, 12000),
    visaLine(
        visaType: 'Umrah',
        country: 'Saudi Arabia',
        travellers: 3,
        feePkr: 45000),
  ]);
  await t.pumpWidget(_scoped(d, _Writer(), CostEntrySteps(invoice: d)));
  await _settle(t);
  await _pickVendor(t, 'steps-vendor-0-', _desk.name);
  await _pickVendor(t, 'steps-vendor-1-', _visaDesk.name);
  await t.enterText(find.byKey(const ValueKey('steps-amount-0')), '9000');
  await t.enterText(find.byKey(const ValueKey('steps-amount-1')), '30000');
  await t.pumpAndSettle();
}

QuotationDraft _quote() => QuotationDraft(
      type: QuotationType.umrahFullPackage,
      clientType: QuotationClientType.b2c,
      header: const QuotationHeader(
          customer: 'Test Traveller One', preparedBy: 'Test User'),
      hotels: [
        HotelLine(
          city: 'Makkah',
          hotel: 'ZZ Test Hotel',
          roomType: 'Quad',
          rooms: 1,
          pax: 60,
          checkIn: _in,
          checkOut: _out,
          rateSar: 100,
          basis: RateBasis.perPerson,
        ),
      ],
      visas: const [],
      transport: const [],
      services: const [],
      payments: const [],
      roe: 75,
      discountType: DiscountType.none,
      discountValue: null,
      theme: DocumentTheme.premium,
      language: DocumentLanguage.english,
      preparedBy: 'Test User',
    );

Future<void> _openQuote(WidgetTester t, int width, int height) async {
  _size(t, width, height);
  await t.pumpWidget(_app(Scaffold(
    body: AdminQuotationBuilder(
      viewer: _staff,
      adapter: const _Adapter(),
      header: const QuotationHeader(preparedBy: 'Test User'),
      draftStore: QuotationDraftStore(read: (_) => null, write: (_, _) {}),
      initialDraft: _quote(),
      // Customer, Travellers & dates, then Hotels.
      initialStep: 2,
    ),
  )));
  await t.pumpAndSettle();
  final row = find.textContaining('ZZ Test Hotel');
  await t.ensureVisible(row.first);
  await t.tap(row.first);
  await t.pumpAndSettle();
  // On a phone, scroll the dialog to the Rooms box (where the old code
  // shows none for a per-person line, the top of the dialog stands).
  final rooms = find.byWidgetPredicate(
      (w) => w is TextFormField && '${w.key}'.contains('-rooms'));
  if (width < 600 && rooms.evaluate().isNotEmpty) {
    await t.ensureVisible(rooms);
    await t.pumpAndSettle();
  }
}

void main() {
  setUpAll(() => _loadFonts());

  testWidgets('01 invoice hotel form, 1280', (t) async {
    _size(t, 1280, 1700);
    await _openForm(t);
    await _fillForm(t);
    await _shot(t, 'form-1280');
    // After the one tap that takes the suggestion.
    if (find.byKey(const ValueKey('svc-rooms-use')).evaluate().isNotEmpty) {
      await _press(t, 'svc-rooms-use');
      await _shot(t, 'form-rooms15-1280');
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('01 invoice hotel form, 390', (t) async {
    _size(t, 390, 844);
    await _openForm(t);
    await _fillForm(t);
    await t.ensureVisible(find.byKey(const ValueKey('svc-hotel-mode')));
    await t.pumpAndSettle();
    await _shot(t, 'form-390');
    expect(t.takeException(), isNull);
  });

  testWidgets('02 Costs and vendors on the 15-room line, 1280', (t) async {
    await _openWindow(t, 1280, 1600);
    await _shot(t, 'window-1280');
    expect(t.takeException(), isNull);
  });

  testWidgets('02 Costs and vendors on the 15-room line, 390', (t) async {
    await _openWindow(t, 390, 844);
    // Typing scrolled the amount box into view; bring the basis buttons
    // back so the picture shows them, the facts and the amount together.
    await t.ensureVisible(find.byKey(const ValueKey('cost-hotel-mode')));
    await t.pumpAndSettle();
    await _shot(t, 'window-390');
    expect(t.takeException(), isNull);
  });

  testWidgets('03 Costs and vendors on a booking total with its carried cost',
      (t) async {
    _size(t, 1280, 1600);
    final b = _booking();
    final d = _invoice(bookingInvoiceLines(b), booking: b.number);
    await t.pumpWidget(_scoped(d, _Writer(), InvoiceCostsDialog(invoice: d),
        bookings: [b],
        costs: {b.number: const BookingCosts(components: {'c1': 240000})}));
    await _settle(t);
    await _shot(t, 'window-booking-1280');
    expect(t.takeException(), isNull);
  });

  testWidgets('04 the saved hotel line in the invoice editor, 1280',
      (t) async {
    _size(t, 1280, 1600);
    final d = _invoice([_zz(_stayMode, 60000)]);
    final container = ProviderContainer(overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
      docSettingsProvider.overrideWith((ref) => Stream.value(null)),
      paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
    ]);
    addTearDown(container.dispose);
    container.listen(staffSelfProvider, (_, _) {});
    await t.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: _app(Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                showInvoiceEditor(context, container, existing: d),
            child: const Text('open'),
          ),
        ),
      )),
    ));
    await t.pump();
    await t.tap(find.text('open'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
    await _shot(t, 'editor-1280');
    expect(t.takeException(), isNull);
  });

  testWidgets('05 Enter costs at once with the hotel row, 1280', (t) async {
    await _openSteps(t, 1280, 1000);
    await _shot(t, 'steps-1280');
    expect(t.takeException(), isNull);
  });

  testWidgets('05 Enter costs at once with the hotel row, 390', (t) async {
    await _openSteps(t, 390, 844);
    // The hotel row from its title (three lines on a phone), not from
    // its amount box, so the dates and rooms are in the frame.
    await t.ensureVisible(find.byKey(const ValueKey('steps-row-0')));
    await t.pumpAndSettle();
    await _shot(t, 'steps-390');
    expect(t.takeException(), isNull);
  });

  testWidgets('06 quotation hotel line, 1280', (t) async {
    await _openQuote(t, 1280, 1600);
    await _shot(t, 'quote-1280');
    expect(t.takeException(), isNull);
  });

  testWidgets('06 quotation hotel line, 390', (t) async {
    await _openQuote(t, 390, 844);
    await _shot(t, 'quote-390');
    expect(t.takeException(), isNull);
  });
}
