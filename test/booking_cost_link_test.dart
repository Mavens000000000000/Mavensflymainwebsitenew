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

class _Api implements BookingCostsApi {
  final calls = <String>[];
  @override
  Future<Map<String, BookingCosts>> all() async => const {};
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
  Future<void> linkBill(String n, String c, String t, num a) async =>
      calls.add('link $n $c $t $a');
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
}
