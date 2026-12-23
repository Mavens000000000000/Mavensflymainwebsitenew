// Booking costing: an existing vendor bill is linked, not typed again,
// and a cost that looks like one already there asks first.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/booking_cost_link.dart';
import 'package:mavensfly/features/admin/widgets/vendor_field.dart';
import 'package:mavensfly/features/admin/vendor_bill_trail.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';

class _Api implements BookingCostsApi {
  final calls = <String>[];
  @override
  Future<Map<String, BookingCosts>> all() async => costs;
  Map<String, BookingCosts> costs = const {};
  @override
  Future<List<VendorBill>> vendorBills(String vendorId) async => const [
        VendorBill({
          'id': 'T1', 'refNo': 'MKH-77', 'date': '2026-12-10',
          'amountPkr': 100000, 'allocatedPkr': 60000, 'remainingPkr': 40000,
          'status': 'Partially allocated', 'posted': true,
          'allocations': [{'booking': 'BK-9', 'amountPkr': 60000}],
        }),
        VendorBill({
          'id': 'T2', 'refNo': 'MKH-78', 'amountPkr': 5000,
          'remainingPkr': 0, 'allocatedPkr': 5000, 'status': 'Fully allocated',
        }),
      ];
  @override
  Future<void> linkBill(String n, String c, String t, num a,
          {String reason = ''}) async =>
      calls.add('link $n $c $t $a${reason.isEmpty ? '' : ' $reason'}');
  @override
  Future<void> unlinkBill(String n, String c, String reason) async =>
      calls.add('unlink $n $c $reason');
  @override
  Future<List<VendorBill>> billTrail(
          {String vendorId = '', bool open = false}) async =>
      [
        for (final v in await vendorBills(vendorId))
          if (!open || v.remainingPkr > 0) v,
      ];
  @override
  Future<void> setComponentCost(String n, String c, num pkr,
          {({String currency, String amount, String rate})? fx,
          String vendorId = '',
          String vendorName = ''}) async =>
      calls.add('new $n $c $pkr $vendorId');
  @override
  Future<void> addOther(String n, CostLine l) async {}
  @override
  Future<void> removeOther(String n, CostLine l) async {}
}

void main() {
  test('what counts as a possible duplicate', () {
    const bills = [
      VendorBill({'id': 'a', 'amountPkr': 1000, 'remainingPkr': 1000}),
      VendorBill({'id': 'b', 'amountPkr': 1000, 'status': 'Cancelled'}),
      VendorBill({'id': 'c', 'amountPkr': 7, 'allocations': [{'booking': 'BK-1'}]}),
      VendorBill({'id': 'd', 'amountPkr': 9}),
    ];
    expect([for (final v in possibleDuplicates(bills, 1000, 'BK-1')) v.id],
        ['a', 'c']);
  });

  testWidgets('lists the vendor\'s bills, links one, and asks before a '
      'look-alike new cost', (t) async {
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = _Api();
    const c = BookingComponent(
        id: 'c1', kind: 'hotel', supplierId: 'V9', supplierName: 'Makkah Hotels');
    const b = ConfirmedBooking(number: 'BK-1', customerName: 'Ali', components: [c]);
    Future<void> open() async {
      await t.pumpWidget(ProviderScope(
          key: UniqueKey(),
          overrides: [
            bookingCostsApiProvider.overrideWithValue(api),
            vendorNamesProvider.overrideWith((ref) async => const <VendorName>[]),
            vendorCanAddProvider.overrideWith((ref) async => false),
          ],
          child: const MaterialApp(
              home: Scaffold(body: BookingCostLinkDialog(b: b, c: c)))));
      await t.pumpAndSettle();
    }

    await open();
    expect(find.textContaining('Partially allocated · posted'), findsOneWidget);
    expect(find.textContaining('on BK-9'), findsOneWidget);
    // A fully allocated bill cannot be chosen.
    expect(
        t.widget<RadioListTile<String>>(
            find.byKey(const ValueKey('cost-link-bill-T2'))).onChanged,
        isNull);
    await t.tap(find.byKey(const ValueKey('cost-link-bill-T1')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('cost-link-save')));
    await t.pumpAndSettle();
    expect(api.calls, ['link BK-1 c1 T1 40000']);

    // A new cost of the same amount as an open bill asks first.
    api.calls.clear();
    await open();
    await t.enterText(find.byKey(const ValueKey('cost-link-new-pkr')), '40000');
    await t.tap(find.byKey(const ValueKey('cost-link-new-save')));
    await t.pumpAndSettle();
    expect(find.text('This may already be entered'), findsOneWidget);
    expect(api.calls, isEmpty);
    await t.tap(find.byKey(const ValueKey('dup-separate')));
    await t.pumpAndSettle();
    expect(api.calls, ['new BK-1 c1 40000 V9']);
  });

  testWidgets('the count of persons starts at everybody, also when they are '
      'counted by age', (t) async {
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final (pax, fields, want) in const [
      (0, {'adults': '4', 'children': '1', 'infants': ''}, '5'),
      (60, <String, dynamic>{}, '60'),
      (0, <String, dynamic>{}, '1'),
    ]) {
      final c = BookingComponent(
          id: 'c1', kind: 'hotel', pax: pax, fields: fields);
      await t.pumpWidget(ProviderScope(
          key: UniqueKey(),
          overrides: [
            bookingCostsApiProvider.overrideWithValue(_Api()),
            vendorNamesProvider.overrideWith((ref) async => const <VendorName>[]),
            vendorCanAddProvider.overrideWith((ref) async => false),
          ],
          child: MaterialApp(
              home: Scaffold(
                  body: BookingCostLinkDialog(
                      b: ConfirmedBooking(
                          number: 'BK-1', customerName: 'Ali', components: [c]),
                      c: c)))));
      await t.pumpAndSettle();
      expect(
          t
              .widget<TextField>(find.byKey(const ValueKey('cost-link-units')))
              .controller!
              .text,
          want,
          reason: '$pax $fields');
    }
  });

  testWidgets('a linked bill is changed or removed only with a reason',
      (t) async {
    t.view.physicalSize = const Size(1400, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = _Api()
      ..costs = {
        'BK-9': BookingCosts.fromMap(const {
          'components': {'c1': 60000},
          'links': {
            'c1': {'txnId': 'T1', 'refNo': 'MKH-77', 'vendorId': 'V9',
              'vendorName': 'Makkah Hotels', 'amountPkr': 60000},
          },
        }),
      };
    const c = BookingComponent(
        id: 'c1', kind: 'hotel', supplierId: 'V9',
        supplierName: 'Makkah Hotels', costPkr: 60000);
    const b = ConfirmedBooking(number: 'BK-9', customerName: 'Ali', components: [c]);
    await t.pumpWidget(ProviderScope(
        overrides: [
          bookingCostsApiProvider.overrideWithValue(api),
          bookingCostsVisibleProvider.overrideWithValue(true),
          vendorNamesProvider.overrideWith((ref) async => const <VendorName>[]),
          vendorCanAddProvider.overrideWith((ref) async => false),
        ],
        child: const MaterialApp(
            home: Scaffold(body: BookingCostLinkDialog(b: b, c: c)))));
    await t.pumpAndSettle();
    expect(find.textContaining('Linked now: bill MKH-77'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('cost-link-remove')));
    await t.pumpAndSettle();
    expect(api.calls, isEmpty);
    expect(find.textContaining('Write the reason'), findsOneWidget);
    // Adjusting: the same bill, with room for what it already holds.
    await t.enterText(find.byKey(const ValueKey('cost-link-reason')), 'credit note');
    await t.tap(find.byKey(const ValueKey('cost-link-bill-T1')));
    await t.pump();
    expect(find.textContaining('Up to PKR 100,000'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('cost-link-amount')), '55000');
    await t.tap(find.byKey(const ValueKey('cost-link-save')));
    await t.pumpAndSettle();
    expect(api.calls, ['link BK-9 c1 T1 55000 credit note']);
  });

  testWidgets('the bill trail lists each bill with its bookings', (t) async {
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
        overrides: [bookingCostsApiProvider.overrideWithValue(_Api())],
        child: const MaterialApp(
            home: Scaffold(body: VendorBillTrailDialog(onlyOpen: true)))));
    await t.pumpAndSettle();
    expect(find.textContaining('1 not fully allocated'), findsOneWidget);
    expect(find.textContaining('BK-9 · PKR 60,000'), findsOneWidget);
    expect(find.byKey(const ValueKey('bill-trail-T2')), findsNothing);
    await t.tap(find.text('All bills'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('bill-trail-T2')), findsOneWidget);
  });
}
