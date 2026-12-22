// The totals of the Costing report and the Vendor bills sheet, on the
// real screens and in the files their own buttons make. The rows are in
// the shape the server answers with (functions/booking-costs.js
// allBills): a package line costed from three vendors has three bills,
// and each carries the whole sale of that line.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/core/utils/export/file_ready_sheet.dart';
import 'package:mavensfly/core/utils/export/xlsx_read.dart';
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_cost_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/vendor_bill_trail.dart';

/// One bill as the server sends it to a login that may see profit.
/// [line] is the invoice line it was entered for; 0 for the whole
/// invoice. [now] is where that line stands since another was taken off.
Map<String, dynamic> _bill(
  String invoice,
  int n, {
  required int line,
  required String vendor,
  required num cost,
  num sold = 0,
  num invoiceTotal = 0,
  String status = 'Fully allocated',
  num left = 0,
  int? now,
}) =>
    {
      'id': '$invoice-COST-$n',
      'refNo': invoice.isEmpty ? 'BILL-$n' : '$invoice-COST-$n',
      'vendorId': vendor,
      'vendorName': vendor,
      'date': '2026-12-2$n',
      'description': invoice.isEmpty
          ? 'A bill entered by hand'
          : 'Cost of invoice $invoice — Visa — $vendor — '
              '${line > 0 ? 'Line $line: Umrah package · Economy — ' : ''}'
              'Total cost: PKR $cost',
      'service': 'umrah',
      'serviceTitle': line > 0 ? 'Umrah package · Economy' : '',
      'passengers': line > 0 ? 'Test Traveller One, Test Traveller Two' : '',
      'amountPkr': cost,
      'currency': 'PKR',
      'amountFx': 0,
      'fxRate': 1,
      'invoiceNumber': invoice,
      'accountName': invoice.isEmpty ? '' : 'Sample Agency',
      'accountType': 'b2b',
      'sellingPkr': sold,
      'invoiceTotalPkr': invoiceTotal,
      'line': now ?? line,
      'posted': status != 'Cancelled',
      'status': status,
      'allocatedPkr': cost - left,
      'remainingPkr': left,
      'allocations': const <Map<String, dynamic>>[],
    };

/// Sold: 500,000 + 350,000 + 90,000 = 940,000. Standing cost: 720,000.
final _standing = [
  // One package line sold at 500,000, bought from three vendors.
  _bill('INV-P', 1, line: 1, vendor: 'Vendor A', cost: 230000,
      sold: 500000, invoiceTotal: 500000),
  _bill('INV-P', 2, line: 1, vendor: 'Vendor B', cost: 70000,
      sold: 500000, invoiceTotal: 500000),
  _bill('INV-P', 3, line: 1, vendor: 'Vendor C', cost: 50000,
      sold: 500000, invoiceTotal: 500000),
  // Two lines, 100,000 and 250,000; the second has two bills.
  _bill('INV-M', 4, line: 1, vendor: 'Vendor B', cost: 80000,
      sold: 100000, invoiceTotal: 350000),
  _bill('INV-M', 5, line: 2, vendor: 'Vendor A', cost: 120000,
      sold: 250000, invoiceTotal: 350000),
  _bill('INV-M', 6, line: 2, vendor: 'Vendor C', cost: 90000,
      sold: 250000, invoiceTotal: 350000),
  // One bill for the whole invoice of 90,000 and one for its first line.
  _bill('INV-W', 7, line: 0, vendor: 'Vendor A', cost: 50000,
      sold: 90000, invoiceTotal: 90000),
  _bill('INV-W', 8, line: 1, vendor: 'Vendor B', cost: 20000,
      sold: 60000, invoiceTotal: 90000),
  // No invoice: nothing sold, 4,000 of it not given to a booking yet.
  _bill('', 9, line: 0, vendor: 'Vendor C', cost: 10000,
      status: 'Partially allocated', left: 4000),
];

/// Two bills that no longer stand: corrected, and voided. The server
/// answers "left" for a voided bill entered by hand.
final _gone = [
  _bill('INV-P', 0, line: 1, vendor: 'Vendor A', cost: 60000,
      sold: 500000, invoiceTotal: 500000, status: 'Reversed'),
  {
    ..._bill('', 8, line: 0, vendor: 'Vendor B', cost: 40000,
        status: 'Cancelled', left: 40000),
    'id': 'void-1',
  },
];

/// What the server leaves out for a login without `accounts.profit`.
Map<String, dynamic> _withoutSale(Map<String, dynamic> m) => {
      for (final e in m.entries)
        if (!const {'sellingPkr', 'invoiceTotalPkr', 'accountName'}
            .contains(e.key))
          e.key: e.value,
    };

class _Api implements BookingCostsApi {
  _Api(this.rows);
  final List<Map<String, dynamic>> rows;
  @override
  Future<List<VendorBill>> billTrail(
          {String vendorId = '', bool open = false}) async =>
      [
        for (final r in rows)
          if (vendorId.isEmpty || r['vendorId'] == vendorId) VendorBill(r),
      ];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Stands in for the browser and keeps the last file.
class _Files extends FileHandOver {
  Uint8List? last;
  @override
  bool get needsFreshTap => false;
  @override
  Future<void> download(Uint8List bytes, String name, String mime) async =>
      last = bytes;
}

StaffMember _staff(Department d, Map<String, bool> perms) => StaffMember(
      email: 'desk@example.test',
      name: 'ZZ Test Desk',
      department: d,
      enabled: true,
      perms: perms,
      permsConfigured: true,
    );

final _ceo = _staff(Department.superAdmin, const {});
final _clerk = _staff(Department.accounts,
    const {'accounts.view': true, 'accounts.costing': true});

void main() {
  late _Files files;
  setUp(() => fileHandOver = files = _Files());
  tearDown(() => fileHandOver = const FileHandOver());

  Future<void> show(WidgetTester t, Widget home, StaffMember me,
      List<Map<String, dynamic>> rows) async {
    t.view.physicalSize = const Size(1400, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    // A fresh tree each time: a ProviderScope does not swap a stream
    // override in place.
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(me)),
        bookingCostsApiProvider.overrideWithValue(_Api(rows)),
        invoicesProvider
            .overrideWith((ref) => Stream.value(const <InvoiceDoc>[])),
        finTxnsProvider.overrideWith((ref) => Stream.value(const <FinTxn>[])),
        confirmedBookingsProvider
            .overrideWith((ref) => Stream.value(const <ConfirmedBooking>[])),
        bookingCostsProvider
            .overrideWith((ref) async => const <String, BookingCosts>{}),
        bookingCostsVisibleProvider.overrideWithValue(true),
        postingSummaryProvider.overrideWith((ref) async => const PostingSummary(
            all: PostingCount(total: 0, noCost: 0), services: {}, labels: {})),
      ],
      child: MaterialApp(
        scaffoldMessengerKey: rootMessengerKey,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(body: home),
      ),
    ));
    await t.pumpAndSettle();
  }

  Future<void> report(WidgetTester t, StaffMember me,
      List<Map<String, dynamic>> rows) async {
    await show(t, const ServiceCostingScreen(), me, rows);
    await t.tap(find.text('Costing report'));
    await t.pumpAndSettle();
  }

  String summary(WidgetTester t) =>
      t
          .widget<Text>(find.byKey(const ValueKey('costing-report-summary')))
          .data ??
      '';

  /// Presses [button] and reads the file back: every row under its
  /// headings, amounts as numbers; the last one is the Total.
  Future<({List<Map<String, Object>> rows, Map<String, Object> total})> excel(
      WidgetTester t, String button) async {
    files.last = null;
    await t.tap(find.byKey(ValueKey(button)));
    await t.pumpAndSettle();
    final all = readXlsxRows(files.last!);
    final rows = [
      for (final r in all.skip(1))
        <String, Object>{
          for (final (i, h) in all.first.indexed)
            h: i < r.length ? num.tryParse(r[i]) ?? r[i] : '',
        },
    ];
    return (rows: rows.sublist(0, rows.length - 1), total: rows.last);
  }

  test('what was sold behind a list of bills', () {
    num sold(List<Map<String, dynamic>> rows) =>
        sellingOnce([for (final r in rows) VendorBill(r)]);
    expect(sold(_standing), 940000);
    expect(sold(const []), 0);
    // The line was taken off the invoice after its cost was entered: the
    // server gives such a bill the whole invoice, which holds the rest.
    expect(
        sold([
          _bill('INV-X', 1, line: 1, vendor: 'Vendor A', cost: 1,
              sold: 100000, invoiceTotal: 300000),
          _bill('INV-X', 2, line: 9, vendor: 'Vendor B', cost: 1,
              sold: 300000, invoiceTotal: 300000, now: 0),
        ]),
        300000);
    // The first of three lines was taken off and a new one added: the old
    // bills still say "Line 2" and "Line 3", the new one says "Line 3" too.
    // Each of the three is a sale of its own.
    final moved = [
      _bill('INV-Y', 2, line: 2, now: 1, vendor: 'Vendor A', cost: 1,
          sold: 42000, invoiceTotal: 129000),
      _bill('INV-Y', 3, line: 3, now: 2, vendor: 'Vendor A', cost: 1,
          sold: 43000, invoiceTotal: 129000),
      _bill('INV-Y', 4, line: 3, now: 3, vendor: 'Vendor A', cost: 1,
          sold: 44000, invoiceTotal: 129000),
    ];
    expect(sold(moved), 129000);
    // Two bills the server finds on one line are one sale.
    expect(
        sold([
          moved.first,
          _bill('INV-Y', 5, line: 4, now: 1, vendor: 'Vendor B', cost: 1,
              sold: 42000, invoiceTotal: 129000),
        ]),
        42000);
    // A server from before this one names no line: the bill's text does.
    expect(sold([for (final r in _standing) {...r}..remove('line')]), 940000);
  });

  testWidgets('a sale counts once in the report, however many bills it has',
      (t) async {
    await report(t, _ceo, [..._standing, ..._gone]);
    expect(summary(t), contains('9 bills'));
    expect(summary(t), contains('selling PKR 940,000 before discount'));
    expect(summary(t), contains('costing PKR 720,000'));
    // One vendor's part never matches the whole sale: no selling figure
    // on his line, his own cost stays.
    final lineOfA = find.descendant(
        of: find.byKey(const ValueKey('costing-vendor-Vendor A')),
        matching: find.textContaining('costing PKR 400,000'));
    expect(lineOfA, findsOneWidget);
    expect(t.widget<Text>(lineOfA).data, isNot(contains('selling')));
  });

  testWidgets('one vendor chosen: his bills\' sales, still once each',
      (t) async {
    await report(t, _ceo, _standing);
    await t.tap(find.byKey(const ValueKey('costing-report-vendor')));
    await t.pumpAndSettle();
    await t.tap(find.text('Vendor C').last);
    await t.pumpAndSettle();
    // INV-P whole, the second line of INV-M, and a bill with no invoice.
    expect(summary(t), contains('selling PKR 750,000 before discount'));
  });

  testWidgets('the report\'s Excel: every row its own figure, the Total once',
      (t) async {
    await report(t, _ceo, [..._standing, ..._gone]);
    final x = await excel(t, 'costing-report-excel');
    expect([for (final r in x.rows) r['Selling (PKR)']],
        [500000, 500000, 500000, 100000, 250000, 250000, 90000, 60000, 0]);
    expect(x.total['Selling (PKR)'], 940000);
    expect(x.total['Cost (PKR)'], 720000);
    expect(x.total['Service'], 'Selling: each sale once, before discount');
  });

  testWidgets('the bills sheet\'s Excel counts a sale once as well', (t) async {
    await show(t, const VendorBillTrailDialog(), _ceo, _standing);
    final x = await excel(t, 'bill-trail-excel');
    expect(x.rows, hasLength(9));
    expect(x.total['Selling (PKR)'], 940000);
    expect(x.total['Service'], 'Selling: each sale once, before discount');
  });

  // Every correction of a cost leaves the old bill in the ledger as
  // Reversed: added up, the vendor is owed the same money twice.
  for (final (who, me, rows) in [
    ('the CEO', _ceo, [..._standing, ..._gone]),
    ('a costing clerk', _clerk,
        [for (final r in [..._standing, ..._gone]) _withoutSale(r)]),
  ]) {
    testWidgets('$who: the bills sheet lists reversed and cancelled bills, '
        'its Total leaves them out', (t) async {
      await show(t, const VendorBillTrailDialog(), me, rows);
      final x = await excel(t, 'bill-trail-excel');
      expect([for (final r in x.rows) r['Status']],
          containsAll(['Reversed', 'Cancelled']));
      expect(x.rows, hasLength(11));
      expect(x.total['Cost (PKR)'], 720000);
      expect(x.total['Allocated (PKR)'], 716000);
      expect(x.total['Left (PKR)'], 4000);
      expect(x.total['Selling (PKR)'], me == _ceo ? 940000 : null);
      expect(x.total['Service'],
          '${me == _ceo ? 'Selling: each sale once, before discount. ' : ''}'
          'Reversed and cancelled bills left out');
    });
  }

  testWidgets('the bill\'s own text stays out of the bills sheet\'s Excel',
      (t) async {
    final rows = [
      for (final r in _standing)
        {..._withoutSale(r), 'description': '${r['description']} — Customer Sample Agency'},
    ];
    await show(t, const VendorBillTrailDialog(), _clerk, rows);
    final x = await excel(t, 'bill-trail-excel');
    expect(x.rows.first.keys, isNot(contains('Description')));
    expect(x.rows.toString(), isNot(contains('Sample Agency')));
    // On the screen the text is still found by the search.
    await t.enterText(
        find.byKey(const ValueKey('bill-trail-search')), 'cost: pkr 230000');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('bill-trail-INV-P-COST-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('bill-trail-INV-P-COST-2')), findsNothing);
  });

  // The console and the server decide apart who sees profit. When the
  // server sent no selling figure there is none to show: "selling PKR 0"
  // is a wrong figure, not a hidden one.
  testWidgets('no selling figure sent: no Selling on the screen or in the file',
      (t) async {
    final rows = [for (final r in _standing) _withoutSale(r)];
    await report(t, _ceo, rows);
    expect(summary(t), contains('costing PKR 720,000'));
    expect(summary(t), isNot(contains('selling')));
    var x = await excel(t, 'costing-report-excel');
    expect(x.total.keys, isNot(contains('Selling (PKR)')));
    expect(x.total['Cost (PKR)'], 720000);
    expect(x.total['Service'], '');
    await show(t, const VendorBillTrailDialog(), _ceo, rows);
    x = await excel(t, 'bill-trail-excel');
    expect(x.total.keys, isNot(contains('Selling (PKR)')));
    expect(x.total['Service'], '');
  });

  testWidgets('a bill with no passengers leaves no gap in its line', (t) async {
    await report(t, _ceo, [
      {..._standing.first, 'passengers': ''},
      _standing[8],
    ]);
    for (final v in ['Vendor A', 'Vendor C']) {
      await t.tap(find.byKey(ValueKey('costing-vendor-$v')));
      await t.pumpAndSettle();
    }
    expect(find.textContaining('Umrah package · Economy · PKR'), findsOneWidget);
    expect(find.textContaining('·  ·'), findsNothing);
  });
}
