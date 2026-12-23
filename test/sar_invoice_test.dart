// An invoice in SAR (owner, 19 Dec): every entry is priced in SAR, the
// rate of exchange is typed once for the whole invoice, and the Daily
// ROE set by the accounts manager or the CEO is used when none is typed.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/repositories.dart' show paymentSettingsProvider;
import 'package:mavensfly/data/safeguards_api.dart' show Books;
import 'package:mavensfly/data/sale_agent.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/invoice_service_form.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart';

/// The Daily ROE is 77; [canOverride] is what the server says about the
/// login.
class _Fx extends FxApi {
  const _Fx({this.canOverride = true, this.missing = false});
  final bool canOverride;
  final bool missing;

  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      currency == 'PKR'
          ? const FxStamp()
          : FxStamp(
              currency: currency,
              rate: missing ? '' : '77',
              source: missing ? '' : 'daily',
              missing: missing,
              canOverride: canOverride);
}

const _accounts = StaffMember(
  email: 'accounts.desk@example.test',
  name: 'Nida Akram',
  department: Department.accounts,
  enabled: true,
  perms: {
    'invoices.view': true,
    'invoices.create': true,
    'invoices.edit': true,
    'accounts.view': true,
  },
  permsConfigured: true,
);

Future<void> _openNew(WidgetTester t,
    {FxApi fx = const _Fx(), InvoiceDoc? existing}) async {
  t.view.physicalSize = const Size(1280, 2600);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  final container = ProviderContainer(overrides: [
    staffSelfProvider.overrideWith((ref) => Stream.value(_accounts)),
    partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
    docSettingsProvider.overrideWith((ref) => Stream.value(null)),
    paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
    fxApiProvider.overrideWithValue(fx),
    // An open month, no approval needed: a Save that passed every check
    // on the form reaches the read-back.
    invoiceBooksProvider.overrideWithValue(() async => const Books()),
  ]);
  addTearDown(container.dispose);
  container.listen(staffSelfProvider, (_, _) {});
  await t.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                showInvoiceEditor(context, container, existing: existing),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await t.pump();
  await t.tap(find.text('open'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> _chooseSar(WidgetTester t) async {
  await t.ensureVisible(find.byKey(const ValueKey('invoice-currency')));
  await t.tap(find.byKey(const ValueKey('invoice-currency')));
  await t.pumpAndSettle();
  await t.tap(find.text('SAR').last);
  await t.pumpAndSettle();
}

/// Invoices now name the sale agent (owner, 19 Dec): a login that may
/// choose must answer before Save. These tests are about money, so they
/// answer "No sale agent (office sale)" when nothing is chosen yet.
Future<void> _officeSaleIfAsked(WidgetTester t) async {
  final box = find.byKey(const ValueKey('invoice-sale-agent'));
  if (box.evaluate().isEmpty) return;
  final field = find.descendant(
      of: box, matching: find.byType(DropdownButtonFormField<String>));
  if (field.evaluate().isEmpty) return;
  if (t.state<FormFieldState<String>>(field).value != null) return;
  await t.ensureVisible(box);
  await t.tap(box, warnIfMissed: false);
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  await t.tap(find.text(kOfficeSaleLabel).last);
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

String _note(WidgetTester t) =>
    t.widget<Text>(find.byKey(const ValueKey('invoice-fx-note'))).data ?? '';

void main() {
  group('the price worked out of the cost, in the invoice currency', () {
    test('a SAR cost on a SAR invoice needs no rate', () {
      final p = priceInCurrency(
          cost: 400, costCurrency: 'SAR', currency: 'SAR', charges: 10, margin: 40)!;
      expect([p.cost, p.totalCost, p.selling], [400, 410, 450]);
    });
    test('a PKR cost on a SAR invoice turns at the invoice rate', () {
      final p = priceInCurrency(
          cost: 30800, costCurrency: 'PKR', currency: 'SAR', rate: 77, margin: 50)!;
      expect(p.selling, 450);
      expect(priceInCurrency(cost: 30800, costCurrency: 'PKR', currency: 'SAR'),
          isNull);
    });
    test('a PKR invoice gives what it gave before', () {
      final old = priceFromCost(cost: 800, rate: 77, chargesPkr: 1400, marginPkr: 3000);
      final now = priceInCurrency(
          cost: 800, costCurrency: 'SAR', costRate: 77, currency: 'PKR',
          charges: 1400, margin: 3000)!;
      expect([now.cost, now.totalCost, now.selling],
          [old.costPkr, old.totalCostPkr, old.sellingPkr]);
    });
    test('the hotel line says the invoice currency in its sum', () {
      final h = hotelLine(
          hotel: 'Hilton', checkIn: DateTime(2027, 1, 10),
          checkOut: DateTime(2027, 1, 13), rooms: 2,
          ratePerNightPkr: 500, currency: 'SAR');
      expect(h.details.firstWhere((d) => d.label == 'Calculation').value,
          'SAR 500 × 2 rooms × 3 nights = SAR 3,000');
      expect(h.qty * h.unitPkr, 3000);
    });
  });

  testWidgets('a form opened from a SAR invoice asks and returns SAR',
      (t) async {
    t.view.physicalSize = const Size(1200, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    List<InvoiceItem>? lines;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => FilledButton(
            onPressed: () async => lines = await showInvoiceServiceForm(
                ctx, InvoiceService.visa,
                costing: true, currency: 'SAR', rate: 77),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text('Fee per traveller SAR'), findsOneWidget);
    expect(find.textContaining('PKR'), findsNothing);
    await t.enterText(find.byKey(const ValueKey('svc-visaType')), 'Umrah');
    await t.enterText(find.byKey(const ValueKey('svc-travellers')), '2');
    // Cost in SAR: no rate is asked.
    await t.enterText(find.byKey(const ValueKey('svc-pCost')), '400');
    await t.enterText(find.byKey(const ValueKey('svc-pMargin')), '50');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('svc-pRate')), findsNothing);
    expect(find.textContaining('Selling SAR 450'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('svc-pricing-apply')));
    await t.pumpAndSettle();
    expect(find.text('Total SAR 900'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('svc-add')));
    await t.pumpAndSettle();
    expect(lines!.single.unitPkr, 450, reason: 'SAR, not divided by the rate');
    expect(lines!.single.qty, 2);
  });

  testWidgets(
      'SAR invoice: the rate box is there for Accounts, the Daily ROE is '
      'used when it is empty, and a hotel added is priced in SAR',
      (t) async {
    await _openNew(t);
    await _chooseSar(t);
    expect(find.byKey(const ValueKey('invoice-fx-rate')), findsOneWidget);
    expect(find.text('77 (Daily ROE)'), findsOneWidget);
    expect(_note(t), contains("1 SAR = PKR 77 (today's Daily ROE)"));
    expect(find.byKey(const ValueKey('invoice-fx-reason')), findsNothing);
    expect(find.widgetWithText(MoneyField, 'Discount SAR'), findsOneWidget);

    await t.ensureVisible(find.byKey(const ValueKey('invoice-add-visa')));
    await t.tap(find.byKey(const ValueKey('invoice-add-visa')));
    await t.pumpAndSettle();
    expect(find.text('Fee per traveller SAR'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('svc-visaType')), 'Umrah');
    await t.enterText(find.byKey(const ValueKey('svc-fee')), '450');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('svc-add')));
    await t.pumpAndSettle();
    // The line keeps the SAR price as typed (before: 450 / 77 = 5.84).
    final price = t.widget<MoneyField>(find.widgetWithText(MoneyField, 'Price SAR').first);
    expect(price.controller!.text.replaceAll(',', ''), anyOf('450', '450.0', '450.00'));
    expect(find.byKey(const ValueKey('invoice-fx-pkr')), findsOneWidget);
    expect(t.widget<Text>(find.byKey(const ValueKey('invoice-fx-pkr'))).data,
        startsWith('PKR 34,650'));
    // Prices are now in SAR: the currency is locked.
    expect(
        t
            .widget<DropdownButtonFormField<String>>(
                find.byKey(const ValueKey('invoice-currency')))
            .onChanged,
        isNull);

    // One rate typed for the whole invoice.
    await t.enterText(find.byKey(const ValueKey('invoice-fx-rate')), '75');
    await t.pumpAndSettle();
    expect(_note(t), contains('1 SAR = PKR 75, the rate typed above'));
    expect(t.widget<Text>(find.byKey(const ValueKey('invoice-fx-pkr'))).data,
        startsWith('PKR 33,750'));
    expect(find.byKey(const ValueKey('invoice-fx-reason')), findsOneWidget,
        reason: 'a rate other than the Daily ROE is kept on record with why');
  });

  testWidgets('no Daily ROE yet: Accounts types the rate for the invoice',
      (t) async {
    await _openNew(t, fx: const _Fx(missing: true));
    await _chooseSar(t);
    expect(_note(t), contains('Type the rate above for this invoice'));
    await t.enterText(find.byKey(const ValueKey('invoice-fx-rate')), '76.5');
    await t.pumpAndSettle();
    expect(_note(t), contains('1 SAR = PKR 76.5'));
  });

  testWidgets('a login the server does not allow to change the rate sees it '
      'but cannot type over it', (t) async {
    await _openNew(t, fx: const _Fx(canOverride: false));
    await _chooseSar(t);
    final box = t.widget<TextField>(find.byKey(const ValueKey('invoice-fx-rate')));
    expect(box.enabled, isFalse);
    expect(_note(t), contains("1 SAR = PKR 77 (today's Daily ROE)"));
    expect(_note(t), isNot(contains('Type a rate')));
  });

  testWidgets('editing a part-paid SAR invoice keeps the money received: '
      'the box is locked and nobody is told to clear it', (t) async {
    const doc = InvoiceDoc(
      id: 'inv2',
      number: 'MF-INV-20261218-0002',
      customerName: 'Bilal Ahmed',
      phone: '+92 300 0000000',
      dept: 'hotels',
      currency: 'SAR',
      fxRate: '75',
      rateSource: 'daily',
      totalFx: 1000,
      items: [InvoiceItem(title: 'Hotel', unitPkr: 75000, unitFx: 1000)],
      paidPkr: 52500,
      status: 'partial',
    );
    await _openNew(t, existing: doc);
    final paid = find.widgetWithText(MoneyField, 'Received so far (PKR)');
    expect(paid, findsOneWidget);
    expect(t.widget<MoneyField>(paid).enabled, isFalse);
    expect(find.byKey(const ValueKey('invoice-fx-received')), findsOneWidget);
    expect(
        t.widget<Text>(find.byKey(const ValueKey('invoice-fx-received'))).data,
        'Received so far PKR 52,500  ·  balance about PKR 22,500');
    await _officeSaleIfAsked(t);
    await t.tap(find.text('Save invoice'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    await t.pump(const Duration(milliseconds: 300));
    // Save got past every check, the sale agent's included, to the
    // read-back: the absent refusals below were checked, not skipped.
    expect(find.textContaining('Choose the sale agent'), findsNothing);
    expect(find.text('Save this invoice?'), findsOneWidget);
    expect(find.textContaining('Clear those boxes'), findsNothing);
    expect(find.textContaining('is more than the invoice total'), findsNothing);
  });
}
