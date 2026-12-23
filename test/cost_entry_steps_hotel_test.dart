// Owner, 22 Dec: "Enter all costs at once" knew no hotel basis (per
// person only, and per person for the whole stay where Costs and
// vendors meant per night). A hotel row now shows the invoice line's
// rooms, nights and persons, opens in the basis the line was sold in,
// and takes the vendor's own basis from a dropdown on the row. A
// figure that arrives as a sum (the booking's cost, a shared-out bill)
// is a Total, as in Costs and vendors.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_cost_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/cost_entry_steps.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

import 'support/shots.dart' show loadConsoleFonts;
import 'support/test_output.dart';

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
const _number = 'MF-INV-261222-0002';
const _bookingNumber = 'MF-BKG-261222-0002';

/// Sold per room per night: 15 quad rooms, 60 guests, 10 nights at
/// PKR 12,000 (PKR 1,800,000), and a visa for three at 45,000.
final _hotel = hotelLine(
    hotel: 'ZZ Test Hotel',
    city: 'Makkah',
    roomType: 'Quad',
    checkIn: DateTime(2027, 1, 10),
    checkOut: DateTime(2027, 1, 20),
    rooms: 15,
    guests: 60,
    ratePerNightPkr: 12000,
    mode: HotelRateMode.perRoomNight);
final _visa = visaLine(
    visaType: 'Umrah', country: 'Saudi Arabia', travellers: 3, feePkr: 45000);

InvoiceDoc _invoice(List<InvoiceItem> items, {String booking = ''}) =>
    InvoiceDoc(
        id: 'id-2',
        number: _number,
        customerName: 'ZZ Test Agency',
        phone: '',
        dept: 'hotels',
        partyType: 'b2b',
        createdBy: 'staff@example.test',
        bookingNumber: booking,
        items: items);

/// No daily rate is known: the operator types the vendor's.
class _NoRate extends FxApi {
  const _NoRate();
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      throw const FxFailure('no rate');
}

class _Writer implements InvoiceCostWriter {
  final posted = <FinTxn>[];
  @override
  Future<void> post(FinTxn txn, {required String logAs}) async =>
      posted.add(txn);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump(const Duration(milliseconds: 300));
  }
}

Future<_Writer> _pump(WidgetTester t, InvoiceDoc d,
    {Size size = const Size(1280, 1200),
    List<ConfirmedBooking> bookings = const [],
    Map<String, BookingCosts> costs = const {}}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final writer = _Writer();
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      finPermsProvider.overrideWith(
          (ref) => const FinanceUser(email: 'ceo@example.test', admin: true)),
      finTxnsProvider.overrideWith((ref) => Stream.value(const <FinTxn>[])),
      invoicesProvider.overrideWith((ref) => Stream.value([d])),
      partiesProvider
          .overrideWith((ref) => Stream.value(const [_desk, _visaDesk])),
      invoiceCostWriterProvider.overrideWithValue(writer),
      fxApiProvider.overrideWithValue(const _NoRate()),
      bookingCostsProvider.overrideWith((ref) async => costs),
      confirmedBookingsProvider.overrideWith((ref) => Stream.value(bookings)),
    ],
    child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Consumer(builder: (context, ref, child) {
          ref.watch(bookingCostsProvider);
          ref.watch(confirmedBookingsProvider);
          return child!;
        }, child: Scaffold(body: CostEntrySteps(invoice: d)))),
  ));
  await _settle(t);
  return writer;
}

String _box(WidgetTester t, String key) =>
    t.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;
String _label(WidgetTester t, String key) =>
    t.widget<TextField>(find.byKey(ValueKey(key))).decoration!.labelText ??
    '';
String _words(WidgetTester t, int n) =>
    t.widget<Text>(find.byKey(ValueKey('steps-row-words-$n'))).data ?? '';
HotelRateMode? _basisOf(WidgetTester t, int n) => t
    .widget<DropdownButton<HotelRateMode>>(
        find.byKey(ValueKey('steps-hotel-mode-$n')))
    .value;

Future<void> _type(WidgetTester t, String key, String v) async {
  await t.enterText(find.byKey(ValueKey(key)), v);
  await t.pumpAndSettle();
}

Future<void> _press(WidgetTester t, String key) async {
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f);
  await _settle(t);
}

/// Chooses [name] in row [n]'s vendor popup.
Future<void> _vendor(WidgetTester t, int n, String name) async {
  await t.tap(find.byWidgetPredicate((w) =>
      w is SearchPickerField && '${w.key}'.contains('steps-vendor-$n-')));
  await _settle(t);
  await t.tap(find.text(name).last);
  await _settle(t);
}

Future<void> _pickBasis(WidgetTester t, int n, String label) async {
  await t.tap(find.byKey(ValueKey('steps-hotel-mode-$n')));
  await t.pumpAndSettle();
  await t.tap(find.text(label).last);
  await t.pumpAndSettle();
}

void main() {
  // Two stays in one hotel: at a laptop's width the title ended in dots before
  // its dates, and a cost could go to the wrong stay (review, 22 December).
  for (final size in const [
    Size(1366, 650), Size(1280, 650), Size(390, 844), Size(360, 640), //
  ]) {
    testWidgets('two stays in one hotel are told apart at '
        '${size.width.toInt()}', (t) async {
      await t.runAsync(loadConsoleFonts);
      InvoiceItem stay(DateTime from, DateTime to) => hotelLine(
          hotel: 'ZZ Test Hotel',
          city: 'Makkah',
          roomType: 'Quad',
          checkIn: from,
          checkOut: to,
          rooms: 15,
          guests: 60,
          ratePerNightPkr: 12000,
          mode: HotelRateMode.perRoomNight);
      final stays = [
        stay(DateTime(2027, 1, 10), DateTime(2027, 1, 20)),
        stay(DateTime(2027, 1, 20), DateTime(2027, 1, 25)),
      ];
      await _pump(t, _invoice([...stays, _visa]), size: size);
      expect(t.takeException(), isNull);
      for (final s in stays) {
        final title = find.text(s.title);
        expect(t.renderObject<RenderParagraph>(title).didExceedMaxLines,
            isFalse, reason: s.title);
      }
      expect(stays.first.title, contains('10 Jan 2027'));
      expect(stays.first.title, isNot(stays.last.title));
      // Its boxes stand under the words, in one line where there is room.
      Rect at(String k) => t.getRect(find.byKey(ValueKey(k)));
      expect(at('steps-amount-0').top,
          greaterThanOrEqualTo(at('steps-row-words-0').bottom));
      final label = find.descendant(
          of: find.byKey(const ValueKey('steps-amount-0')),
          matching: find.text('Per room / night (PKR)'));
      expect(t.renderObject<RenderParagraph>(label).didExceedMaxLines, isFalse,
          reason: 'the currency ends the name of the box');
      if (size.width > 1000) {
        expect(at('steps-amount-0').bottom - at('steps-row-0').top,
            lessThan(150), reason: 'a row stays a low one');
      }
    });
  }

  testWidgets(
      'the hotel row shows the stay, opens per room per night and posts the '
      'room rate × rooms × nights', (t) async {
    final w = await _pump(t, _invoice([_hotel, _visa]));
    expect(_words(t, 0), contains('Rooms 15 · Nights 10 · Persons 60'));
    expect(_basisOf(t, 0), HotelRateMode.perRoomNight);
    // The dropdown is labelled like the boxes beside it.
    expect(find.text('Rate basis'), findsOneWidget);
    expect(_label(t, 'steps-amount-0'), 'Per room / night (PKR)');
    // The visa row is per person, as it always was.
    expect(find.byKey(const ValueKey('steps-hotel-mode-1')), findsNothing);
    expect(_label(t, 'steps-amount-1'), 'Cost per person (PKR)');
    await _type(t, 'steps-amount-0', '9000');
    expect(_words(t, 0),
        contains('PKR 9,000 × 15 rooms × 10 nights = PKR 1,350,000'));
    await _type(t, 'steps-amount-1', '30000');
    await _vendor(t, 0, _desk.name);
    await _vendor(t, 1, _visaDesk.name);
    await _press(t, 'steps-next');
    expect(find.byKey(const ValueKey('steps-error')), findsNothing);
    expect(
        t.widget<Text>(find.byKey(const ValueKey('steps-total'))).data,
        contains('1,440,000'));
    await _press(t, 'steps-post');
    expect(w.posted, hasLength(2));
    final hotel = w.posted.firstWhere((b) => b.partyId == _desk.id);
    expect(hotel.amountPkr, 1350000);
    expect(hotel.description,
        contains('PKR 9,000 × 15 rooms × 10 nights = PKR 1,350,000'));
    expect(w.posted.firstWhere((b) => b.partyId == _visaDesk.id).amountPkr,
        90000);
    expect(t.takeException(), isNull);
  });

  testWidgets('a description typed anew on the invoice: the hotel row is the '
      'line it was, in every basis', (t) async {
    // The invoice editor drops the facts of a line whose wording changed.
    // Its quantity (persons × nights) was then read as persons, and the
    // vendor's bill came out ten times too high.
    for (final (mode, bill) in const [
      (HotelRateMode.perPerson, 'PKR 800 per person × 60 persons × 10 nights = PKR 480,000 (15 rooms)'),
      (HotelRateMode.perPersonStay, 'PKR 800 per person for the stay × 60 persons = PKR 48,000 (15 rooms, 10 nights)'),
      (HotelRateMode.perRoomNight, 'PKR 800 × 15 rooms × 10 nights = PKR 120,000'),
      (HotelRateMode.total, 'Total for the stay: PKR 800 (10 nights × 15 rooms, 60 persons)'),
    ]) {
      final line = hotelLine(
          hotel: 'ZZ Test Hotel',
          city: 'Makkah',
          roomType: 'Quad',
          checkIn: DateTime(2027, 1, 10),
          checkOut: DateTime(2027, 1, 20),
          rooms: 15,
          guests: 60,
          ratePerNightPkr: 12000,
          mode: mode);
      for (final item in [
        line,
        InvoiceItem(
            title: '${line.title} · Haram view',
            qty: line.qty,
            unitPkr: line.unitPkr),
      ]) {
        final why = '${mode.label}${item.details.isEmpty ? ', typed anew' : ''}';
        await _pump(t, _invoice([item]));
        expect(_words(t, 0), contains('Rooms 15 · Nights 10 · Persons 60'), reason: why);
        expect(_basisOf(t, 0), mode, reason: why);
        await _type(t, 'steps-amount-0', '800');
        expect(_words(t, 0), contains(bill), reason: why);
        await t.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('a rate of exchange with four decimals: the working on the '
      'vendor\'s bill multiplies out', (t) async {
    for (final (rate, end) in const [
      ('76.3549', 'at 76.3549 = PKR 575,525.06'),
      ('75.5', 'at 75.50 = PKR 569,081.25'),
      ('75', 'at 75 = PKR 565,312.50'),
    ]) {
      final w = await _pump(t, _invoice([_hotel]));
      await t.tap(find.byKey(const ValueKey('steps-currency')));
      await t.pumpAndSettle();
      await t.tap(find.text('SAR').last);
      await _settle(t);
      await _type(t, 'steps-rate', rate);
      await _type(t, 'steps-amount-0', '50.25');
      final words =
          'SAR 50.25 × 15 rooms × 10 nights = SAR 7,537.50 $end';
      expect(_words(t, 0), contains(words));
      await _vendor(t, 0, _desk.name);
      await _press(t, 'steps-next');
      await _press(t, 'steps-post');
      expect(w.posted.single.description, contains(words));
      expect(w.posted.single.fxRate, double.parse(rate));
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the vendor\'s own basis: per person for the stay', (t) async {
    await _pump(t, _invoice([_hotel, _visa]));
    await _pickBasis(t, 0, 'Per person / stay');
    expect(_basisOf(t, 0), HotelRateMode.perPersonStay);
    expect(_label(t, 'steps-amount-0'), 'Per person / stay (PKR)');
    await _type(t, 'steps-amount-0', '60000');
    expect(
        _words(t, 0),
        contains('PKR 60,000 per person for the stay × 60 persons = '
            'PKR 3,600,000 (15 rooms, 10 nights)'));
    await _pickBasis(t, 0, 'Per person / night');
    await _type(t, 'steps-amount-0', '2500');
    expect(
        _words(t, 0),
        contains('PKR 2,500 per person × 60 persons × 10 nights = '
            'PKR 1,500,000 (15 rooms)'));
  });

  testWidgets('one bill shared out: the hotel row takes its share as a '
      'Total, the visa row per person', (t) async {
    await _pump(t, _invoice([_hotel, _visa]));
    await _type(t, 'steps-bill-total', '1500000');
    await _press(t, 'steps-split');
    // Shares by sale price: 1,800,000 : 135,000 of 1,500,000.
    expect(_basisOf(t, 0), HotelRateMode.total);
    expect(_label(t, 'steps-amount-0'), 'Total for the stay (PKR)');
    expect(_box(t, 'steps-amount-0'), '1395348.84');
    expect(_box(t, 'steps-amount-1'), '34883.72');
    expect(_words(t, 0), contains('Total for the stay: PKR 1,395,348.84'));
    expect(_words(t, 1), contains('PKR 34,883.72 per person × 3 persons'));
    await _vendor(t, 0, _desk.name);
    await _vendor(t, 1, _visaDesk.name);
    await _press(t, 'steps-next');
    expect(
        t.widget<Text>(find.byKey(const ValueKey('steps-total'))).data,
        contains('1,500,000'));
  });

  testWidgets('the booking\'s hotel figure is the Total it is, not a '
      'per-person share', (t) async {
    final b = ConfirmedBooking(
        number: _bookingNumber,
        customerName: 'ZZ Test Agency',
        dept: 'hotels',
        invoiceNumber: _number,
        components: [
          BookingComponent(
              id: 'c1',
              kind: 'hotel',
              supplierId: _desk.id,
              supplierName: _desk.name,
              startAt: DateTime.utc(2027, 1, 10),
              endAt: DateTime.utc(2027, 1, 20),
              pax: 60,
              sellPkr: 1800000,
              fields: const {
                'hotelName': 'ZZ Test Hotel',
                'city': 'Makkah',
                'rooms': '15',
                'adults': '60',
              }),
        ]);
    await _pump(t, _invoice([_hotel], booking: b.number),
        bookings: [b],
        costs: {b.number: const BookingCosts(components: {'c1': 240000})});
    expect(find.byKey(const ValueKey('steps-from-booking')), findsOneWidget);
    expect(_basisOf(t, 0), HotelRateMode.total);
    expect(_box(t, 'steps-amount-0'), '240000');
    expect(_words(t, 0),
        contains('Total for the stay: PKR 240,000 (10 nights × 15 rooms, 60 persons)'));
  });

  testWidgets('on a laptop the hotel row says its whole title, dates and '
      'rooms included, with its boxes under the words; the visa row keeps '
      'its boxes beside', (t) async {
    await _pump(t, _invoice([_hotel, _visa]));
    final title = find.byKey(const ValueKey('steps-row-title-0'));
    // Three boxes beside the words left them about 200 px, and the
    // title was cut at "10 Jan 2…": now nothing of it is cut.
    expect(t.renderObject<RenderParagraph>(title).didExceedMaxLines, isFalse);
    expect(t.getRect(title).width, greaterThan(600));
    Rect rect(String key) => t.getRect(find.byKey(ValueKey(key)));
    expect(rect('steps-vendor-0-').top,
        greaterThanOrEqualTo(rect('steps-row-words-0').bottom - 1));
    expect(rect('steps-vendor-1-').top,
        lessThan(rect('steps-row-words-1').bottom));
    expect(t.takeException(), isNull);
  });

  testWidgets('on a phone the rows wrap and nothing overflows', (t) async {
    await _pump(t, _invoice([_hotel, _visa]), size: const Size(390, 844));
    expect(t.takeException(), isNull);
    expect(find.byKey(const ValueKey('steps-hotel-mode-0')), findsOneWidget);
    await _type(t, 'steps-amount-0', '9000');
    expect(t.takeException(), isNull);
  });

  // Last: the fonts stay loaded for whatever follows.
  group('in the console\'s own letters', () {
    setUpAll(loadConsoleFonts);
    for (final (size, letters) in const [
      (Size(1366, 900), 1.3),
      (Size(390, 844), 1.3),
      (Size(360, 640), 1.3),
      (Size(360, 640), 1.0),
    ]) {
      testWidgets(
          'the rate basis is read whole and easily pressed at '
          '${size.width.toInt()}, letters $letters', (t) async {
        t.platformDispatcher.textScaleFactorTestValue = letters;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await _pump(t, _invoice([_hotel]), size: size);
        final box = find.byKey(const ValueKey('steps-hotel-mode-0'));
        await t.ensureVisible(box);
        for (final (mode, words) in const [
          (HotelRateMode.perPerson, 'Per person / night'),
          (HotelRateMode.perPersonStay, 'Per person / stay'),
        ]) {
          await _pickBasis(t, 0, words);
          expect(_basisOf(t, 0), mode);
          final word = find.descendant(of: box, matching: find.text(words));
          final p = t.renderObject<RenderParagraph>(
              find.descendant(of: word, matching: find.byType(RichText)));
          expect(p.getMaxIntrinsicWidth(double.infinity),
              lessThanOrEqualTo(p.size.width + 0.5),
              reason: '"$words" is not on one line');
        }
        if (size.width < 600) {
          expect(t.getSize(box).height, greaterThanOrEqualTo(44));
        }
        expect(t.takeException(), isNull);
      });
    }
  });
}
