// Costs and vendors on an invoice, the figures it shows before posting
// (calculation audit, costing stream): the profit preview while a cost
// is corrected and for "Post same cost on all" (COST-04), a bill in
// halalas (COST-05) and the rate the form starts from (COST-09).
// Made-up customers, vendors and amounts.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/rate_table.dart';
import 'package:mavensfly/data/rate_table_repo.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

final _now = DateTime.utc(2026, 12, 9, 10);
const _vendor = Party(id: 'VE1', name: 'Al Safwa Hotels (test)', type: 'vendor');

class _Writer implements InvoiceCostWriter {
  final posted = <FinTxn>[];
  @override
  Future<void> post(FinTxn txn, {required String logAs}) async =>
      posted.add(txn);
}

/// The Daily ROE: 77 for SAR on any day, and every day asked for.
class _Daily extends FxApi {
  _Daily();
  final asked = <String>[];
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async {
    asked.add('$currency $date');
    return FxStamp(currency: currency, rate: '77', source: 'daily');
  }
}

FinTxn _bill(String inv, int n, num pkr, String line) => FinTxn(
      id: '$inv-COST-$n',
      voucher: VoucherType.bill,
      date: _now,
      debitAccountId: 'cos_hotels',
      creditAccountId: kAccountsPayableId,
      amountPkr: pkr,
      partyId: 'VE1',
      description: 'Cost of invoice $inv — Hotel — Al Safwa — $line',
      refNo: '$inv-COST-$n',
      approved: true,
    );

const _ceo = StaffMember(
    email: 'ceo.desk@example.test',
    name: 'Made-up CEO',
    department: Department.superAdmin,
    enabled: true,
    permsConfigured: true);

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump();
}

Future<({_Writer writer, _Daily fx})> _open(
    WidgetTester t, InvoiceDoc invoice, List<FinTxn> ledger) async {
  t.view.physicalSize = const Size(1280, 1800);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  final writer = _Writer();
  final fx = _Daily();
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      finTxnsProvider.overrideWith((ref) => Stream.value(ledger)),
      partiesProvider.overrideWith((ref) => Stream.value(const [_vendor])),
      rateTableProvider
          .overrideWith((ref) => Stream.value(RateTable.fromMap(null))),
      invoiceCostWriterProvider.overrideWithValue(writer),
      fxApiProvider.overrideWithValue(fx),
    ],
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(body: InvoiceCostsDialog(invoice: invoice)),
    ),
  ));
  await _settle(t);
  return (writer: writer, fx: fx);
}

String _preview(WidgetTester t, String key) =>
    (t.widget(find.byKey(ValueKey(key))) as Text).data!;

void main() {
  testWidgets('COST-04: correcting a cost, the profit preview takes the old '
      'cost out first', (t) async {
    const inv = InvoiceDoc(
      id: 'i4',
      number: 'MF-INV-T4',
      customerName: 'Bilal Ahmed (test)',
      phone: '',
      dept: 'hotels',
      items: [
        InvoiceItem(title: 'Makkah hotel', unitPkr: 120000),
        InvoiceItem(title: 'Madinah hotel', unitPkr: 90000),
      ],
    );
    await _open(t, inv, [
      _bill('MF-INV-T4', 1, 90000, 'Line 1: Makkah hotel'),
      _bill('MF-INV-T4', 2, 40000, 'Line 2: Madinah hotel'),
    ]);
    await t.tap(find.byKey(const ValueKey('cost-line-edit-0')));
    await _settle(t);
    await t.enterText(find.byKey(const ValueKey('cost-amount')), '95000');
    await _settle(t);
    // Sale 210,000, cost 130,000; 90,000 is replaced by 95,000.
    expect(_preview(t, 'cost-preview'),
        'Posts PKR 95,000 to the vendor. Profit on this invoice becomes '
        'PKR 75,000.');
  });

  testWidgets('COST-04: "Post same cost on all" says what it posts and the '
      'profit after it', (t) async {
    const inv = InvoiceDoc(
      id: 'i5',
      number: 'MF-INV-T5',
      customerName: 'Bilal Ahmed (test)',
      phone: '',
      dept: 'visas',
      items: [
        InvoiceItem(title: 'Umrah visa', unitPkr: 50000),
        InvoiceItem(title: 'Umrah visa', unitPkr: 50000),
        InvoiceItem(title: 'Umrah visa', unitPkr: 50000),
      ],
    );
    await _open(t, inv, const []);
    await t.tap(find.byKey(const ValueKey('cost-line-0')));
    await _settle(t);
    await t.enterText(find.byKey(const ValueKey('cost-amount')), '40,000');
    await _settle(t);
    expect(find.text('Post same cost on all 3 uncosted'), findsOneWidget);
    expect(_preview(t, 'cost-preview'),
        'Posts PKR 40,000 to the vendor. Profit on this invoice becomes '
        'PKR 110,000.');
    expect(_preview(t, 'cost-preview-all'),
        '"Post same cost on all 3 uncosted" posts PKR 120,000 in all. '
        'Profit on this invoice then becomes PKR 30,000.');
  });

  testWidgets('COST-05: a bill of SAR 1,234.50 keeps its halalas and posts '
      'PKR 92,488.74', (t) async {
    const inv = InvoiceDoc(
      id: 'i6',
      number: 'MF-INV-T6',
      customerName: 'Bilal Ahmed (test)',
      phone: '',
      dept: 'hotels',
      items: [InvoiceItem(title: 'Makkah hotel', unitPkr: 150000)],
    );
    final r = await _open(t, inv, const []);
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
    await t.enterText(find.byKey(const ValueKey('cost-rate')), '74.92');
    await _settle(t);
    await t.enterText(find.byKey(const ValueKey('cost-amount')), '1,234.50');
    await _settle(t);
    final box = t.widget<TextField>(find.byKey(const ValueKey('cost-amount')));
    expect(box.controller!.text, '1,234.50');
    expect(_preview(t, 'cost-preview'),
        startsWith('Posts PKR 92,488.74 to the vendor.'));
    await t.tap(find.byKey(const ValueKey('cost-post')));
    await _settle(t);
    await t.tap(find.text('Post cost').last);
    await _settle(t);
    final b = r.writer.posted.single;
    expect([b.amountPkr, b.amountFx, b.fxRate, b.currency],
        [92488.74, 1234.5, 74.92, 'SAR']);
    // A third decimal place is refused with its reason, never guessed.
    await t.tap(find.byKey(const ValueKey('cost-line-0')));
    await _settle(t);
    await t.enterText(find.byKey(const ValueKey('cost-amount')), '1,234.505');
    await _settle(t);
    expect(find.textContaining('up to two decimal places'), findsWidgets);
  });

  testWidgets('COST-09: the rate starts at the Daily ROE of the cost date',
      (t) async {
    const inv = InvoiceDoc(
      id: 'i7',
      number: 'MF-INV-T7',
      customerName: 'Bilal Ahmed (test)',
      phone: '',
      dept: 'hotels',
      items: [InvoiceItem(title: 'Makkah hotel', unitPkr: 150000)],
    );
    final r = await _open(t, inv, const []);
    await t.tap(find.byKey(const ValueKey('cost-line-0')));
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('cost-currency')));
    await _settle(t);
    await t.tap(find.text('SAR').last);
    await _settle(t);
    final today = DateTime.now().toIso8601String().substring(0, 10);
    expect(r.fx.asked, ['SAR $today']);
    final rate = t.widget<TextField>(find.byKey(const ValueKey('cost-rate')));
    expect(rate.controller!.text, '77');
    // Another cost date: the Daily ROE of that day.
    await t.tap(find.byKey(const ValueKey('cost-date')));
    await _settle(t);
    final day = DateTime.now().day == 10 ? '11' : '10';
    await t.tap(find.text(day).last);
    await t.tap(find.text('OK'));
    await _settle(t);
    expect(r.fx.asked.last, endsWith('-$day'));
  });
}
