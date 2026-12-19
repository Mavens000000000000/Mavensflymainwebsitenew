// "Enter all costs at once" (calculation audit, costing stream): what
// the services sold for is the invoice's sale without tax, after its
// discount and service charges, shared to the paisa (COST-11), and the
// rate starts at the Daily ROE of the cost date (COST-09). Made-up
// customers, vendors and amounts.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/cost_entry_steps.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

const _vendor = Party(id: 'VE1', name: 'Nur Visa Co (test)', type: 'vendor');

class _Writer implements InvoiceCostWriter {
  final posted = <FinTxn>[];
  @override
  Future<void> post(FinTxn txn, {required String logAs}) async =>
      posted.add(txn);
}

class _Daily extends FxApi {
  _Daily();
  final asked = <String>[];
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async {
    asked.add('$currency $date');
    return FxStamp(currency: currency, rate: '77', source: 'daily');
  }
}

const _ceo = StaffMember(
    email: 'ceo.desk@example.test',
    name: 'Made-up CEO',
    department: Department.superAdmin,
    enabled: true,
    permsConfigured: true);

Future<_Daily> _open(WidgetTester t, InvoiceDoc inv) async {
  t.view.physicalSize = const Size(1400, 1600);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  final fx = _Daily();
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      finTxnsProvider.overrideWith((ref) => Stream.value(const <FinTxn>[])),
      partiesProvider.overrideWith((ref) => Stream.value(const [_vendor])),
      invoiceCostWriterProvider.overrideWithValue(_Writer()),
      fxApiProvider.overrideWithValue(fx),
    ],
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(body: CostEntrySteps(invoice: inv)),
    ),
  ));
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
  return fx;
}

String _text(WidgetTester t, String key) =>
    (t.widget(find.byKey(ValueKey(key))) as Text).data!;

void main() {
  testWidgets('COST-11: "Sold for" and "Profit on these" are the invoice\'s '
      'sale without tax, after its discount', (t) async {
    const inv = InvoiceDoc(
      id: 'i11',
      number: 'MF-INV-T11',
      customerName: 'Bilal Ahmed (test)',
      phone: '',
      dept: 'visas',
      items: [InvoiceItem(title: 'Umrah visa', unitPkr: 45000, qty: 4)],
      discountPkr: 15000,
      taxPkr: 6000,
    );
    expect(inv.revenuePkr, 165000);
    await _open(t, inv);
    expect(find.textContaining('sold for PKR 165,000 without tax'),
        findsOneWidget);
    await t.tap(find.byWidgetPredicate(
        (x) => x is SearchPickerField && '${x.key}'.startsWith("[<'steps-vendor-0")));
    await t.pumpAndSettle();
    await t.tap(find.text('Nur Visa Co (test)').last);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('steps-amount-0')), '140,000');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('steps-next')));
    await t.pumpAndSettle();
    expect(_text(t, 'steps-sale'), 'PKR 165,000');
    expect(_text(t, 'steps-total'), 'PKR 140,000');
    // The same profit the invoice's Costs and vendors shows: 25,000.
    expect(_text(t, 'steps-profit'), 'PKR 25,000');
  });

  testWidgets('COST-11: a package line\'s sale is shared over its services '
      'with no rupee lost', (t) async {
    const inv = InvoiceDoc(
      id: 'i12',
      number: 'MF-INV-T12',
      customerName: 'Bilal Ahmed (test)',
      phone: '',
      dept: 'umrah',
      items: [InvoiceItem(title: 'Umrah package', unitPkr: 250003)],
    );
    await _open(t, inv);
    // Five parts of 50,000.60: 250,003 in all, not 250,000.
    expect(find.textContaining('sold for PKR 50,000.60 without tax'),
        findsNWidgets(5));
  });

  testWidgets('COST-09: the rate starts at the Daily ROE of the cost date',
      (t) async {
    const inv = InvoiceDoc(
      id: 'i13',
      number: 'MF-INV-T13',
      customerName: 'Bilal Ahmed (test)',
      phone: '',
      dept: 'visas',
      items: [InvoiceItem(title: 'Umrah visa', unitPkr: 45000)],
    );
    final fx = await _open(t, inv);
    await t.tap(find.byKey(const ValueKey('steps-currency')));
    await t.pumpAndSettle();
    await t.tap(find.text('SAR').last);
    await t.pumpAndSettle();
    final today = DateTime.now().toIso8601String().substring(0, 10);
    expect(fx.asked, ['SAR $today']);
    expect(
        t
            .widget<TextField>(find.byKey(const ValueKey('steps-rate')))
            .controller!
            .text,
        '77');
  });
}
