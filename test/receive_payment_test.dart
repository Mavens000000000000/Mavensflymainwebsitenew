import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/receive_payment_dialog.dart';

const _invoice = InvoiceDoc(
  id: 'i1',
  number: 'MF-INV-20261212-0041',
  customerName: 'Ali Raza',
  phone: '',
  dept: 'hotels',
  items: [InvoiceItem(title: 'Hotel', unitPkr: 50000)],
);

/// One dollar at PKR 278.55 every day.
class _Dollar extends FxApi {
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      FxStamp(currency: currency, rate: '278.55', source: 'daily');
}

Future<InvoicePayment?> Function() _pump(WidgetTester t, Size size) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  InvoicePayment? got;
  return () => Future.value(got);
}

Future<void> _open(WidgetTester t, Size size,
    void Function(InvoicePayment?) done) async {
  _pump(t, size);
  await t.pumpWidget(ProviderScope(
    overrides: [
      fxApiProvider.overrideWithValue(_Dollar()),
      finAccountsProvider.overrideWith((ref) => Stream.value(const [
            FinAccount(
                id: 'cash',
                name: 'Cash in Hand',
                type: AccountType.asset,
                isCash: true),
            FinAccount(
                id: 'bank',
                name: 'Bank Account',
                type: AccountType.asset,
                isCash: true),
            FinAccount(
                id: 'meezan',
                name: 'Meezan Bank',
                type: AccountType.asset,
                isCash: true),
          ])),
    ],
    child: MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                    onPressed: () async =>
                        done(await askInvoicePayment(context, _invoice)),
                    child: const Text('open'))))),
  ));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

void main() {
  for (final size in const [Size(1400, 900), Size(390, 800)]) {
    testWidgets('the payment form lays out at ${size.width.toInt()} wide',
        (t) async {
      await _open(t, size, (_) {});
      for (final k in ['receive-amount', 'receive-date', 'receive-method',
          'receive-reference', 'receive-save']) {
        expect(find.byKey(ValueKey(k)), findsOneWidget, reason: k);
      }
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a bank payment needs its reference number and says which '
      'account it went into', (t) async {
    InvoicePayment? got;
    await _open(t, const Size(1400, 900), (p) => got = p);
    await t.tap(find.byKey(const ValueKey('receive-full')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('receive-save')));
    await t.pump();
    expect(find.textContaining('Write the reference number'), findsOneWidget);
    await t.enterText(
        find.byKey(const ValueKey('receive-reference')), 'FT-778899');
    await t.tap(find.byKey(const ValueKey('receive-save')));
    await t.pumpAndSettle();
    expect(got!.amountPkr, 50000);
    expect(got!.reference, 'FT-778899');
    expect(got!.method, 'Bank Transfer');
    expect(got!.accountId, 'bank');
    expect(got!.accountName, 'Bank Account');
  });

  // Audit 29, invoices-E10: rupees typed beside a foreign amount were
  // worked out again from the rounded dollars, so 40,001 was posted as
  // 39,999.78 and 'Full' left a rest owing.
  testWidgets('rupees typed for a dollar payment are posted as typed',
      (t) async {
    InvoicePayment? got;
    await _open(t, const Size(1400, 900), (p) => got = p);
    await t.tap(find.byKey(const ValueKey('receive-currency')));
    await t.pumpAndSettle();
    await t.tap(find.text('USD').last);
    await t.pumpAndSettle();
    await t.enterText(
        find.byKey(const ValueKey('receive-amount-pkr')), '40001');
    await t.pump();
    expect(find.text('143.60'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('receive-reference')), 'X1');
    await t.tap(find.byKey(const ValueKey('receive-save')));
    await t.pumpAndSettle();
    expect(got!.amountPkr, 40001);
    expect(got!.currency, 'USD');
    // The books take the two only when they agree within a rupee.
    expect((got!.amountFx * got!.fxRate - 40001).abs(), lessThan(1));
  });

  testWidgets('Full in dollars takes exactly the rupees that are owed',
      (t) async {
    InvoicePayment? got;
    await _open(t, const Size(1400, 900), (p) => got = p);
    await t.tap(find.byKey(const ValueKey('receive-currency')));
    await t.pumpAndSettle();
    await t.tap(find.text('USD').last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('receive-full')));
    await t.pump();
    await t.enterText(find.byKey(const ValueKey('receive-reference')), 'X1');
    await t.tap(find.byKey(const ValueKey('receive-save')));
    await t.pumpAndSettle();
    expect(got!.amountPkr, 50000);
    expect((got!.amountFx * got!.fxRate - 50000).abs(), lessThan(1));
  });

  testWidgets('more than is owed is refused', (t) async {
    InvoicePayment? got;
    await _open(t, const Size(1400, 900), (p) => got = p);
    await t.enterText(find.byKey(const ValueKey('receive-amount')), '60000');
    await t.enterText(find.byKey(const ValueKey('receive-reference')), 'X1');
    await t.tap(find.byKey(const ValueKey('receive-save')));
    await t.pump();
    expect(got, isNull);
    expect(find.byKey(const ValueKey('entry-shell-error')), findsOneWidget);
  });
}
