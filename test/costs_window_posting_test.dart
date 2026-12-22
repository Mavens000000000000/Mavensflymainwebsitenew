// "Costs and vendors": what reaches the ledger when something is in the
// way. A correction is two entries (the old bill taken back, the new one
// posted); when the second one was lost, the vendor was owed nothing,
// the window said "Nothing was posted" and every further press was
// refused.
//
// The REAL window and the REAL cost writer run over an in-memory
// Firestore (support/mem_firestore_costs.dart), as in
// hotel_cost_carried_test.dart; every case reads back finTxns.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/safeguards_api.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/widgets/fx_convert.dart'
    show EntryDateButton;
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

import 'support/mem_firestore_costs.dart';

const _desk = Party(
    id: 'VE-A',
    name: 'ZZ Test Desk',
    type: 'vendor',
    services: ['hotels', 'visas', 'transport', 'ticketing', 'umrah']);
const _ceo = StaffMember(
    email: 'ceo@example.test',
    name: 'CEO',
    department: Department.superAdmin,
    enabled: true,
    perms: {},
    permsConfigured: true);

String _number(int n) => 'MF-INV-261222-${'$n'.padLeft(4, '0')}';

InvoiceDoc _invoice(int n, List<InvoiceItem> items, {String dept = 'hotels'}) =>
    InvoiceDoc(
        id: 'id-$n',
        number: _number(n),
        customerName: 'Sample Agency',
        phone: '',
        dept: dept,
        partyType: 'b2b',
        createdBy: 'staff@example.test',
        items: items);

InvoiceItem _hotel(String city, {int nights = 10, int rooms = 2}) => hotelLine(
    hotel: 'ZZ Test $city Hotel',
    city: city,
    checkIn: DateTime(2027, 1, 10),
    checkOut: DateTime(2027, 1, 10 + nights),
    rooms: rooms,
    guests: 4,
    ratePerNightPkr: 20000);

InvoiceItem _visa(int travellers) => visaLine(
    visaType: 'Umrah', country: 'Saudia', travellers: travellers, feePkr: 1);

/// The real writer, behind a line that drops: the posts in [lost] never
/// reach the ledger; those in [unanswered] do, but the answer is lost.
class _Line implements InvoiceCostWriter {
  _Line({this.lost = const {}, this.unanswered = const {}});
  final Set<int> lost, unanswered;
  final _real = FirestoreInvoiceCostWriter(FirebaseFirestore.instance, _ceo);
  int n = 0;

  @override
  Future<void> post(FinTxn txn, {required String logAs}) async {
    final at = ++n;
    if (lost.contains(at)) throw Exception('offline');
    await _real.post(txn, logAs: logAs);
    if (unanswered.contains(at)) throw Exception('no answer');
  }
}

List<FinTxn> _txns(MemStore store) => [
      for (final e in store.col('finTxns'))
        FinTxn.fromMap(e.key.split('/').last, e.value),
    ];

/// The ledger behind the window: again after every commit, or, when
/// [frozen], as it was when the window opened.
Stream<List<FinTxn>> _ledger(MemStore store, bool frozen) async* {
  yield _txns(store);
  if (frozen) return;
  await for (final _ in store.changes.stream) {
    yield _txns(store);
  }
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _open(WidgetTester t, MemStore store, InvoiceDoc invoice,
    {InvoiceCostWriter? writer,
    bool frozen = false,
    Future<Books> Function()? books}) async {
  t.view.physicalSize = const Size(1280, 1800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      finPermsProvider.overrideWith(
          (ref) => const FinanceUser(email: 'ceo@example.test', admin: true)),
      finTxnsProvider.overrideWith((ref) => _ledger(store, frozen)),
      partiesProvider.overrideWith((ref) => Stream.value(const [_desk])),
      invoiceCostWriterProvider.overrideWithValue(writer ?? _Line()),
      costBooksProvider.overrideWithValue(books ?? () async => const Books()),
    ],
    child: MaterialApp(
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(body: InvoiceCostsDialog(invoice: invoice))),
  ));
  await _settle(t);
}

Future<void> _press(WidgetTester t, String key) async {
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f);
  await _settle(t);
}

Future<void> _vendor(WidgetTester t) async {
  await t.tap(find.byWidgetPredicate(
      (w) => w is SearchPickerField && '${w.key}'.contains('cost-vendor')));
  await _settle(t);
  await t.tap(find.text(_desk.name).last);
  await _settle(t);
}

Future<void> _type(WidgetTester t, String amount) async {
  await t.enterText(find.byKey(const ValueKey('cost-amount')), amount);
  await _settle(t);
}

/// Presses [key], reads the question asked, and answers yes.
Future<String> _say(WidgetTester t, {String key = 'cost-post'}) async {
  await _press(t, key);
  final question = find.byType(AlertDialog).last;
  final words = [
    for (final w in t.widgetList<Text>(
        find.descendant(of: question, matching: find.byType(Text))))
      w.data ?? '',
  ].join(' / ');
  await t.tap(
      find.descendant(of: question, matching: find.byType(FilledButton)));
  await _settle(t);
  return words;
}

/// Enters [amount] as the total of the stay on hotel line [line].
Future<void> _enterTotal(WidgetTester t, String amount, {int line = 0}) async {
  await _press(t, 'cost-line-$line');
  await _vendor(t);
  await t.tap(find.text('Total'));
  await _settle(t);
  await _type(t, amount);
}

/// Bills in [currency] at [rate].
Future<void> _currency(WidgetTester t, String currency, String rate) async {
  await _press(t, 'cost-currency');
  await t.tap(find.text(currency).last);
  await _settle(t);
  await t.enterText(find.byKey(const ValueKey('cost-rate')), rate);
  await _settle(t);
}

bool _has(String key) => find.byKey(ValueKey(key)).evaluate().isNotEmpty;
String _text(WidgetTester t, String key) =>
    _has(key) ? t.widget<Text>(find.byKey(ValueKey(key))).data ?? '' : '';
String _box(WidgetTester t) => t
    .widget<TextField>(find.byKey(const ValueKey('cost-amount')))
    .controller!
    .text;

/// `COST-1 240000` for each bill still standing, as every reader of the
/// ledger sees it.
List<String> _standing(MemStore store) => [
      for (final l in standingCostBills(_txns(store)).values)
        for (final b in l)
          '${b.refNo.substring(b.refNo.indexOf('COST'))} ${b.amountPkr}',
    ]..sort();

/// The references of every entry written, in order.
List<String> _refs(MemStore store) => [
      for (final x in _txns(store)) x.refNo.substring(x.refNo.indexOf('COST')),
    ]..sort();

void main() {
  late MemStore store;
  setUpAll(() async => store = await installMemFirestore());
  setUp(() => store.clear());

  group('a correction whose second entry is lost', () {
    /// A posted cost of 240,000, opened again to be made 250,000 over
    /// [writer].
    Future<void> correct(WidgetTester t, InvoiceDoc d, InvoiceCostWriter writer,
        {bool frozen = false}) async {
      await _open(t, store, d);
      await _enterTotal(t, '240000');
      await _say(t);
      expect(_standing(store), ['COST-1 240000']);
      await _open(t, store, d, writer: writer, frozen: frozen);
      await _press(t, 'cost-line-edit-0');
      await _type(t, '250000');
    }

    for (final frozen in [false, true]) {
      testWidgets(
          'says the old cost was taken back, and the next press posts the new '
          'one${frozen ? ', before the list has caught up' : ''}', (t) async {
        final d = _invoice(1, [_hotel('Makkah')]);
        await correct(t, d, _Line(lost: {2, 3}), frozen: frozen);
        await _say(t);
        expect(_refs(store), ['COST-1', 'COST-1-REV']);
        final said = _text(t, 'cost-error');
        expect(said, contains('${_number(1)}-COST-1 was taken back'));
        expect(said, contains('the new cost was not posted'));
        expect(said, contains('Press "Post cost"'));
        expect(said, isNot(contains('Nothing was posted')));
        expect(find.widgetWithText(FilledButton, 'Post cost'), findsOneWidget);
        expect(_box(t), '250000');

        // Still no connection: the old cost is still out, and it says so.
        expect(await _say(t), startsWith('Post this cost?'));
        expect(_refs(store), ['COST-1', 'COST-1-REV']);
        expect(_text(t, 'cost-error'), said);

        await _say(t);
        expect(_refs(store), ['COST-1', 'COST-1-REV', 'COST-2']);
        expect(_standing(store), ['COST-2 250000']);
        expect(_text(t, 'cost-error'), '');
      });
    }

    testWidgets('the new cost can go on all lines alike instead, before the '
        'list has caught up', (t) async {
      final d = _invoice(10, [_hotel('Makkah'), _hotel('Madinah')]);
      await correct(t, d, _Line(lost: {2}), frozen: true);
      await _say(t);
      expect(_text(t, 'cost-error'), contains('COST-1 was taken back'));
      expect(find.text('Post same cost on all 2 uncosted'), findsOneWidget);
      await _say(t, key: 'cost-post-all');
      expect(_standing(store), ['COST-2 250000', 'COST-3 250000']);
      expect(_text(t, 'cost-error'), '');
    });

    testWidgets('the reversal arrived and only its answer was lost: the next '
        'press posts the new cost', (t) async {
      final d = _invoice(2, [_hotel('Makkah')]);
      await correct(t, d, _Line(unanswered: {1}));
      await _say(t);
      expect(_refs(store), ['COST-1', 'COST-1-REV']);
      expect(await _say(t), startsWith('Post this cost?'));
      expect(_standing(store), ['COST-2 250000']);
      expect(_text(t, 'cost-error'), '');
    });

    testWidgets('the new cost arrived and only its answer was lost: it is '
        'never posted twice', (t) async {
      final d = _invoice(3, [_hotel('Makkah')]);
      await correct(t, d, _Line(unanswered: {2}));
      await _say(t);
      expect(_standing(store), ['COST-2 250000']);
      await _press(t, 'cost-post');
      expect(_text(t, 'cost-error'),
          contains('Costing already added for this service'));
      expect(_standing(store), ['COST-2 250000']);
    });

    testWidgets('taken back by somebody else meanwhile: nothing is posted on '
        'top', (t) async {
      final d = _invoice(8, [_hotel('Makkah')]);
      await correct(t, d, _Line());
      await _Line().post(
          buildCostReversal(_txns(store).single,
              by: 'other@example.test', approved: true, now: DateTime.now()),
          logAs: 'removed on another screen');
      await _settle(t);
      for (var press = 0; press < 2; press++) {
        await _say(t);
        expect(_text(t, 'cost-error'), contains('COST-1-REV is already in'));
        expect(_refs(store), ['COST-1', 'COST-1-REV']);
      }
    });
  });

  // The ledger takes nothing dated in a closed month, but the reversal
  // is dated today and passes: a correction dated in a closed month took
  // the old cost out and could never put the new one in.
  group('a cost date in a closed month', () {
    final now = DateTime.now();
    final lastMonth = DateTime(now.year, now.month, 0);

    Future<void> dated(WidgetTester t, DateTime day) async {
      t
          .widget<EntryDateButton>(find.byKey(const ValueKey('cost-date')))
          .onPicked(day);
      await _settle(t);
    }

    testWidgets('a correction is refused before anything is written',
        (t) async {
      final d = _invoice(5, [_hotel('Makkah')]);
      await _open(t, store, d);
      await _enterTotal(t, '240000');
      await _say(t);
      await _open(t, store, d,
          books: () async => Books(closedThrough: monthKey(lastMonth)));
      await _press(t, 'cost-line-edit-0');
      await _type(t, '250000');
      await dated(t, lastMonth);
      await _press(t, 'cost-post');
      expect(find.text('Change this cost?'), findsNothing);
      expect(
          _text(t, 'cost-error'),
          startsWith('${monthName(monthKey(lastMonth))} is closed, so no cost '
              'can be dated in it. Nothing was changed.'));
      expect(_refs(store), ['COST-1']);

      // A day of the month that is running goes through.
      await dated(t, now);
      await _say(t);
      expect(_standing(store), ['COST-2 250000']);
    });

    testWidgets('the same cost on all is refused too', (t) async {
      final d = _invoice(6, [_visa(1), _visa(1)], dept: 'visas');
      await _open(t, store, d,
          books: () async => Books(closedThrough: monthKey(lastMonth)));
      await _press(t, 'cost-line-0');
      await _vendor(t);
      await _type(t, '30000');
      await dated(t, lastMonth);
      await _press(t, 'cost-post-all');
      expect(_text(t, 'cost-error'), contains('is closed'));
      expect(_refs(store), isEmpty);
    });

    testWidgets('an earlier month that is open, or a server that does not '
        'answer, stops nothing; for today the server is not asked', (t) async {
      var asked = 0;
      final d = _invoice(7, [_hotel('Makkah'), _hotel('Madinah')]);
      await _open(t, store, d, books: () async {
        if (++asked == 1) return const Books();
        throw const SafeguardRefused('The server could not be reached.');
      });
      await _enterTotal(t, '240000');
      await _say(t);
      expect(asked, 0);
      await _enterTotal(t, '90000', line: 1);
      await dated(t, lastMonth);
      await _say(t);
      expect(asked, 1);
      await _press(t, 'cost-line-edit-1');
      await _type(t, '95000');
      await _say(t);
      expect(asked, 2);
      expect(_standing(store), ['COST-1 240000', 'COST-3 95000']);
    });
  });

  // The box took digits and commas only: the point was dropped, so SAR
  // 5,844.16 became 584,416 (PKR 45,000,032 at 77), and no amount with
  // halalas could be entered here at all.
  testWidgets('SAR 5,844.16 is typed and posted as SAR 5,844.16', (t) async {
    final d = _invoice(11, [_hotel('Makkah')]);
    await _open(t, store, d);
    await _enterTotal(t, '5844.16');
    await _currency(t, 'SAR', '77');
    expect(_box(t), '5844.16');
    expect(
        t
            .widget<TextField>(find.byKey(const ValueKey('cost-amount')))
            .keyboardType,
        const TextInputType.numberWithOptions(decimal: true));
    expect(_text(t, 'cost-preview'),
        contains('Posts PKR 450,000.32 to the vendor.'));
    await _say(t);
    final bill = _txns(store).single;
    expect(bill.amountFx, 5844.16);
    expect(bill.amountPkr, 450000.32);

    // One key more on a figure that is already there keeps the point.
    await _press(t, 'cost-line-edit-0');
    await _type(t, '${_box(t)}0');
    expect(_box(t), '5844.160');
    expect(_text(t, 'cost-preview'),
        contains('Posts PKR 450,000.32 to the vendor.'));
  });

  // "Post the rest again; nothing is entered twice", says the window when
  // the connection is lost half-way. The open line was posted again.
  testWidgets('the same cost on all, lost at the second line and pressed '
      'again: one bill for each line', (t) async {
    final d = _invoice(9, [_visa(1), _visa(1), _visa(1)], dept: 'visas');
    await _open(t, store, d, writer: _Line(lost: {2}));
    await _press(t, 'cost-line-0');
    await _vendor(t);
    await _type(t, '30000');
    await _say(t, key: 'cost-post-all');
    expect(_standing(store), ['COST-1 30000']);
    expect(_text(t, 'cost-error'), startsWith('1 of 3 were posted, then:'));

    expect(find.text('Post same cost on all 2 uncosted'), findsOneWidget);
    expect(await _say(t, key: 'cost-post-all'),
        startsWith('Post this cost on 2 services?'));
    expect([
      for (final b in _txns(store)..sort((a, b) => a.refNo.compareTo(b.refNo)))
        '${b.refNo.split('-').last} line ${costLineIndexOf(b.description)! + 1}',
    ], ['1 line 1', '2 line 2', '3 line 3']);
  });

  // One figure on several lines fits only lines worked out the same way.
  // A package's hotel part is per person, a hotel line by the night:
  // "PKR 50,000 per person" posted 200,000 on the one and 2,000,000 on
  // the other.
  group('"Post same cost on all" keeps to lines worked out the same way', () {
    const package = InvoiceItem(
        title: 'Umrah package · ZZ Economy · 10 nights',
        qty: 4,
        unitPkr: 200000,
        details: [
          ItemDetail('Package', 'ZZ Economy'),
          ItemDetail('Travellers', '4'),
        ]);
    final transfer = transportLine(
        route: 'Jeddah - Makkah', vehicle: 'HiAce', vehicles: 2, ratePkr: 1);

    String button() =>
        find
            .descendant(
                of: find.byKey(const ValueKey('cost-post-all')),
                matching: find.byType(Text))
            .evaluate()
            .map((e) => (e.widget as Text).data)
            .firstOrNull ??
        'no button';

    testWidgets('a hotel line and the hotel part of a package', (t) async {
      final d = _invoice(21, [package, _hotel('Makkah'), _hotel('Madinah')],
          dept: 'umrah');
      await _open(t, store, d);
      await _press(t, 'cost-line-0-hotels');
      expect(button(), 'no button');
      await _press(t, 'cost-line-1');
      expect(button(), 'Post same cost on all 2 uncosted');
      await _vendor(t);
      await _type(t, '1000');
      expect(await _say(t, key: 'cost-post-all'),
          contains('PKR 1,000 per person per night, PKR 80,000 in all'));
      expect(_standing(store), ['COST-1 40000', 'COST-2 40000']);
    });

    testWidgets('a transfer and the transport part of a package', (t) async {
      final d = _invoice(22, [package, transfer], dept: 'umrah');
      await _open(t, store, d);
      await _press(t, 'cost-line-0-transport');
      expect(button(), 'no button');
      await _press(t, 'cost-line-1');
      expect(button(), 'no button');
    });

    testWidgets('visas on their own lines and the visa part of a package are '
        'both per person', (t) async {
      final d = _invoice(23, [package, _visa(3)], dept: 'umrah');
      await _open(t, store, d);
      await _press(t, 'cost-line-1');
      expect(button(), 'Post same cost on all 2 uncosted');
    });

    // Audit 29, costing-E5: the visa vendor was owed for a guide too.
    testWidgets('a guide or a service charge gets no visa cost', (t) async {
      final d = _invoice(24, [
        _visa(5),
        const InvoiceItem(title: 'Service: Guide - Makkah', unitPkr: 23000),
        const InvoiceItem(title: 'Service charges', unitPkr: 5000),
      ], dept: 'umrah');
      await _open(t, store, d);
      await _press(t, 'cost-line-0');
      expect(button(), 'no button');
    });

    testWidgets('two visa lines still share one cost', (t) async {
      final d = _invoice(25, [
        _visa(5),
        const InvoiceItem(title: 'Service charges', unitPkr: 5000),
        _visa(2),
      ], dept: 'umrah');
      await _open(t, store, d);
      await _press(t, 'cost-line-0');
      expect(button(), 'Post same cost on all 2 uncosted');
    });
  });

  // SAR 32,000 at 76.3549 is PKR 2,443,356.80; the bill, the statement
  // and the PDF said "at 76.35 = PKR 2,443,356.80", which is not.
  group('the rate of exchange in the words of a bill', () {
    testWidgets('a hotel and a visa posted at 76.3549 say 76.3549',
        (t) async {
      final d = _invoice(12, [_hotel('Makkah'), _visa(4)], dept: 'umrah');
      await _open(t, store, d);
      await _enterTotal(t, '32000');
      await _currency(t, 'SAR', '76.3549');
      const hotel = 'Total for the stay: SAR 32,000 (10 nights × 2 rooms, '
          '4 persons) at 76.3549 = PKR 2,443,356.80';
      expect(_text(t, 'cost-preview'), startsWith(hotel));
      await _say(t);

      await _press(t, 'cost-line-1');
      await _type(t, '470');
      const visa = 'SAR 470 per person × 4 persons = SAR 1,880 at 76.3549 '
          '= PKR 143,547.21';
      expect(_text(t, 'cost-preview'), startsWith(visa));
      await _say(t);

      final bills = _txns(store)..sort((a, b) => a.refNo.compareTo(b.refNo));
      expect(costWorkingWords(bills.first), hotel);
      expect(bills.first.amountPkr, 2443356.8);
      expect(costWorkingWords(bills.last), visa);
      expect(costStatementDetails(bills.first, [d]).last, 'Cost: $hotel');
    });

    test('per vehicle, and an old bill that has no words of its own', () {
      expect(
          perVehicleCostWords(
              currency: 'SAR',
              perVehicleFx: 300,
              vehicles: 2,
              fxAmount: 600,
              fxRate: 76.355,
              amountPkr: 45813),
          'SAR 300 per vehicle × 2 vehicles = SAR 600 at 76.355 '
          '= PKR 45,813');
      final d = _invoice(13, [_visa(2)], dept: 'visas');
      final old = FinTxn(
          voucher: VoucherType.bill,
          date: DateTime(2026, 12, 1),
          debitAccountId: 'cos_visas',
          creditAccountId: kAccountsPayableId,
          amountPkr: 71773.61,
          partyId: _desk.id,
          refNo: '${d.number}-COST-1',
          description: 'Cost of invoice ${d.number} — Visa — ${_desk.name} — '
              'Line 1: ${d.items.single.title}',
          currency: 'SAR',
          amountFx: 940,
          fxRate: 76.3549);
      expect(
          costStatementDetails(old, [d]).last,
          'Cost: SAR 470 per person × 2 persons = SAR 940 at 76.3549 '
          '= PKR 71,773.61');
    });

    test('up to two decimals it reads as on every bill so far', () {
      String words(double rate) => perPersonCostWords(
          currency: 'SAR',
          perPersonFx: 1,
          persons: 1,
          fxAmount: 1,
          fxRate: rate,
          amountPkr: 1);
      for (final (rate, says) in [
        (77.0, '77'),
        (77.5, '77.50'),
        (76.35, '76.35'),
        (76.3549, '76.3549'),
        (0.012995, '0.012995'),
      ]) {
        expect(words(rate), contains('= SAR 1 at $says = PKR 1'));
      }
    });
  });
}
