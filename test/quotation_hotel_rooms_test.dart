// Owner, 22 Dec: wherever a hotel is entered, the option for more than
// one room must be there. The quotation's hotel dialog showed Rooms
// only when the basis was Per Room (hidden under "More" otherwise);
// now Rooms and Guests stand side by side in the Price row, with the
// rooms a party of 60 needs in quads suggested. The Booking CRM hotel
// form gets the same suggestion under its Rooms box.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/booking_spec.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/booking_service_form.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_builder.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart'
    show QuotationRow;
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/quotation/quotation_draft_store.dart';

const _staff = StaffMember(
    email: 'test@example.test',
    name: 'Test User',
    department: Department.superAdmin);

/// The quotation system without a server: no masters, no recent list.
class _Adapter extends UnconnectedQuotationAdapter {
  const _Adapter();
  @override
  Future<List<MasterRow>> getMasters(MasterKind kind) async => const [];
  @override
  Future<List<QuotationRow>> listQuotations() async => const [];
}

/// A quotation with one hotel line: 60 guests in quads, one room so
/// far, per person SAR 100, 10 nights.
QuotationDraft _draft({int rooms = 1}) => QuotationDraft(
      type: QuotationType.umrahFullPackage,
      clientType: QuotationClientType.b2c,
      header: const QuotationHeader(
          customer: 'Test Traveller One', preparedBy: 'Test User'),
      hotels: [
        HotelLine(
          city: 'Makkah',
          hotel: 'ZZ Test Hotel',
          roomType: 'Quad',
          rooms: rooms,
          pax: 60,
          checkIn: DateTime(2027, 1, 10),
          checkOut: DateTime(2027, 1, 20),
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

Future<void> _pumpBuilder(WidgetTester t,
    {Size size = const Size(1280, 1600)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: consoleTheme(ConsolePalette.light, AppTheme.console),
    home: Scaffold(
      body: AdminQuotationBuilder(
        viewer: _staff,
        adapter: const _Adapter(),
        header: const QuotationHeader(preparedBy: 'Test User'),
        draftStore: QuotationDraftStore(read: (_) => null, write: (_, _) {}),
        initialDraft: _draft(),
        // Customer, Travellers & dates, then Hotels.
        initialStep: 2,
      ),
    ),
  ));
  await t.pumpAndSettle();
}

Finder _field(String suffix) => find.byWidgetPredicate(
    (w) => w is TextFormField && '${w.key}'.contains('-$suffix'));

Future<void> _openEdit(WidgetTester t) async {
  final row = find.textContaining('ZZ Test Hotel');
  await t.ensureVisible(row.first);
  await t.tap(row.first);
  await t.pumpAndSettle();
  expect(find.text('Edit hotel line'), findsOneWidget);
}

void main() {
  testWidgets(
      'quotation hotel dialog: Rooms and Guests together whichever basis, '
      '60 guests in quads are offered 15 rooms', (t) async {
    await _pumpBuilder(t);
    await _openEdit(t);
    // Both boxes, under the Price heading, with a per-person basis.
    expect(_field('rooms'), findsOneWidget);
    expect(_field('pax'), findsOneWidget);
    expect(find.text('Guests'), findsWidgets);
    expect(find.text('Travellers in room'), findsNothing);
    expect(
        t
            .widget<Text>(find.byWidgetPredicate(
                (w) => w is Text && '${w.key}'.contains('-rooms-needed')))
            .data,
        '60 guests in Quad rooms need 15 rooms');
    final use = find.byWidgetPredicate(
        (w) => w is OutlinedButton && '${w.key}'.contains('-rooms-use'));
    expect(find.descendant(of: use, matching: find.text('Use 15')),
        findsOneWidget);
    await t.ensureVisible(use);
    await t.tap(use);
    await t.pumpAndSettle();
    expect(t.widget<TextFormField>(_field('rooms')).initialValue, '15');
    expect(
        find.byWidgetPredicate(
            (w) => w is Text && '${w.key}'.contains('-rooms-needed')),
        findsNothing);
    // The digest says both counts.
    expect(find.textContaining('SAR 100 × 60 guests × 10 nights · 15 rooms'),
        findsOneWidget);
    // Per Room: the rooms price the line and the guests are still said.
    await t.tap(find.text('Per Room'));
    await t.pumpAndSettle();
    expect(find.textContaining('SAR 100 × 15 rooms × 10 nights · 60 guests'),
        findsOneWidget);
    expect(_field('rooms'), findsOneWidget);
    expect(_field('pax'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a new hotel line has both boxes from the start', (t) async {
    await _pumpBuilder(t);
    final add = find.text('Add hotel line');
    await t.ensureVisible(add.last);
    await t.tap(add.last);
    await t.pumpAndSettle();
    expect(_field('rooms'), findsOneWidget);
    expect(_field('pax'), findsOneWidget);
    expect(find.text('Guests'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('on a phone the hotel dialog does not overflow', (t) async {
    await _pumpBuilder(t, size: const Size(390, 844));
    expect(t.takeException(), isNull);
    await _openEdit(t);
    expect(t.takeException(), isNull);
    expect(_field('rooms'), findsOneWidget);
    expect(_field('pax'), findsOneWidget);
  });

  testWidgets('booking hotel form: 60 adults in quads are offered 15 rooms',
      (t) async {
    final inputs = BookingFieldInputs(bookingSpecFor('hotel'));
    addTearDown(inputs.dispose);
    t.view.physicalSize = const Size(900, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setS) => SingleChildScrollView(
            child: Column(children: inputs.widgets(() => setS(() {}))),
          ),
        ),
      ),
    ));
    expect(find.byKey(const ValueKey('booking-rooms-needed')), findsNothing);
    await t.enterText(find.widgetWithText(TextField, 'Adults'), '60');
    await t.enterText(find.widgetWithText(TextField, 'Room type'), 'Quad');
    await t.pumpAndSettle();
    expect(
        t.widget<Text>(find.byKey(const ValueKey('booking-rooms-needed'))).data,
        '60 guests in Quad rooms need 15 rooms');
    await t.ensureVisible(find.byKey(const ValueKey('booking-rooms-use')));
    await t.tap(find.byKey(const ValueKey('booking-rooms-use')));
    await t.pumpAndSettle();
    expect(inputs.values()['rooms'], '15');
    expect(find.byKey(const ValueKey('booking-rooms-needed')), findsNothing);
    // A type that says nothing about sharing suggests nothing.
    await t.enterText(find.widgetWithText(TextField, 'Room type'), 'Suite');
    await t.enterText(find.widgetWithText(TextField, 'Rooms'), '1');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('booking-rooms-needed')), findsNothing);
    expect(t.takeException(), isNull);
  });
}
