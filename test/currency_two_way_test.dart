// Owner rule (25 Dec): currency conversion works BOTH ways on every
// entry screen. Foreign currency chosen, PKR typed + ROE = foreign
// amount automatic; foreign typed + ROE = PKR automatic. Hand math:
// PKR 250,000 at ROE 77 = SAR 3,246.75 (250000 / 77 = 3246.753…),
// and SAR 3,246.75 x 77 = PKR 249,999.75.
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
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_cost_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/cost_entry_steps.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/invoice_service_form.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_builder.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/vendor_payment_dialog.dart';
import 'package:mavensfly/features/admin/widgets/fx_convert.dart';

class _Rate77 extends FxApi {
  const _Rate77();
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      FxStamp(currency: currency, rate: '77', source: 'daily');
}

class _NoRate extends FxApi {
  const _NoRate();
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      throw const FxFailure('no rate');
}

String _box(WidgetTester t, String key) {
  final f = find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byType(TextField),
  );
  final field = f.evaluate().isNotEmpty
      ? t.widget<TextField>(f.first)
      : t.widget<TextField>(find.byKey(ValueKey(key)));
  return field.controller!.text;
}

void main() {
  test('hand math: 250,000 at 77 is 3,246.75, and back', () {
    expect(fxFromPkr(250000, 77), 3246.75);
    expect(fxToPkr(3246.75, 77), 249999.75);
    expect(fxFromPkr(250000, 0), isNull);
    expect(fxToPkr(100, 0), isNull);
  });

  testWidgets('FxConvert (booking, costing, posting, receipt, service entry): '
      'PKR typed fills SAR, SAR typed fills PKR, ROE moves the other side', (
    t,
  ) async {
    final pkr = TextEditingController();
    FxPrice? price;
    final problems = <String>[];
    await t.pumpWidget(
      ProviderScope(
        overrides: [fxApiProvider.overrideWithValue(const _Rate77())],
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                TextField(key: const ValueKey('pkr-box'), controller: pkr),
                FxConvert(
                  what: 'Cost',
                  pkr: pkr,
                  onProblem: problems.add,
                  onChanged: (p) => price = p,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.tap(find.byType(DropdownButtonFormField<String>));
    await t.pumpAndSettle();
    await t.tap(find.text('SAR').last);
    await t.pumpAndSettle();
    expect(_box(t, 'fx-convert-Cost-roe'), '77');

    // PKR first: 250,000 at 77 = SAR 3,246.75 automatic.
    await t.enterText(find.byKey(const ValueKey('pkr-box')), '250000');
    await t.pump();
    expect(_box(t, 'fx-convert-Cost-amount'), '3246.75');
    expect(pkr.text, '250000');
    expect(price, (currency: 'SAR', amount: '3246.75', rate: '77'));
    expect(problems.last, isEmpty);

    // ROE change while PKR leads: SAR moves, PKR stays as typed.
    await t.enterText(find.byKey(const ValueKey('fx-convert-Cost-roe')), '50');
    await t.pump();
    expect(_box(t, 'fx-convert-Cost-amount'), '5000');
    expect(pkr.text, '250000');
    await t.enterText(find.byKey(const ValueKey('fx-convert-Cost-roe')), '77');
    await t.pump();
    expect(_box(t, 'fx-convert-Cost-amount'), '3246.75');

    // Foreign first: SAR 1,000 at 77 = PKR 77,000 automatic.
    await t.enterText(
      find.byKey(const ValueKey('fx-convert-Cost-amount')),
      '1000',
    );
    await t.pump();
    expect(pkr.text.replaceAll(',', ''), '77000');
    expect(price, (currency: 'SAR', amount: '1000', rate: '77'));

    // ROE change while SAR leads: PKR moves, SAR stays.
    await t.enterText(find.byKey(const ValueKey('fx-convert-Cost-roe')), '80');
    await t.pump();
    expect(pkr.text.replaceAll(',', ''), '80000');
    expect(_box(t, 'fx-convert-Cost-amount'), '1000');
    expect(t.takeException(), isNull);
  });

  testWidgets('FxConvert: PKR typed with no ROE is reported, then cleared', (
    t,
  ) async {
    final pkr = TextEditingController();
    final problems = <String>[];
    await t.pumpWidget(
      ProviderScope(
        overrides: [fxApiProvider.overrideWithValue(const _NoRate())],
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                TextField(key: const ValueKey('pkr-box'), controller: pkr),
                FxConvert(
                  what: 'Cost',
                  pkr: pkr,
                  onProblem: problems.add,
                  onChanged: (_) {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.tap(find.byType(DropdownButtonFormField<String>));
    await t.pumpAndSettle();
    await t.tap(find.text('SAR').last);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('pkr-box')), '250000');
    await t.pump();
    expect(problems.last, contains('has no ROE'));
    await t.enterText(find.byKey(const ValueKey('fx-convert-Cost-roe')), '77');
    await t.pump();
    expect(problems.last, isEmpty);
    expect(_box(t, 'fx-convert-Cost-amount'), '3246.75');
  });

  testWidgets('vendor payment: PKR box fills SAR, SAR fills PKR, '
      'ROE moves the other side', (t) async {
    t.view.physicalSize = const Size(1300, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final bill = FinTxn(
      id: 'A',
      voucher: VoucherType.bill,
      date: DateTime(2026, 12, 1),
      debitAccountId: 'cos_hotels',
      creditAccountId: kAccountsPayableId,
      amountPkr: 3246.75 * 77,
      partyId: 'V1',
      dept: 'hotels',
      refNo: 'INV-A-COST-1',
      currency: 'SAR',
      fxRate: 77,
      amountFx: 5000,
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          partiesProvider.overrideWith(
            (ref) => Stream.value(const [
              Party(id: 'V1', name: 'ZZ Hotel Co', type: 'vendor'),
            ]),
          ),
          finTxnsProvider.overrideWith((ref) => Stream.value([bill])),
          finAccountsProvider.overrideWith(
            (ref) => Stream.value(const <FinAccount>[]),
          ),
          finPermsProvider.overrideWith(
            (ref) => const FinanceUser(email: 'acc@example.test', admin: true),
          ),
        ],
        child: MaterialApp(
          theme: consoleTheme(cc, AppTheme.console),
          home: const Scaffold(body: VendorPaymentDialog(vendorId: 'V1')),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('vpay-tick-A')));
    await t.pumpAndSettle();
    // Ticked in full: SAR 5,000 at ROE 77 fills PKR 385,000.
    expect(_box(t, 'vpay-amount'), '5000');
    expect(_box(t, 'vpay-pkr'), '385000');

    // PKR first: 250,000 at 77 = SAR 3,246.75, shared onto the bill.
    await t.enterText(find.byKey(const ValueKey('vpay-pkr')), '250000');
    await t.pumpAndSettle();
    expect(_box(t, 'vpay-amount'), '3246.75');
    expect(_box(t, 'vpay-share-A'), '3246.75');
    expect(_box(t, 'vpay-pkr'), '250000');

    // ROE change while PKR leads: SAR moves, PKR stays.
    await t.enterText(find.byKey(const ValueKey('vpay-rate')), '50');
    await t.pumpAndSettle();
    expect(_box(t, 'vpay-amount'), '5000');
    expect(_box(t, 'vpay-pkr'), '250000');

    // Foreign first again: SAR 1,000 at 50 = PKR 50,000.
    await t.enterText(find.byKey(const ValueKey('vpay-amount')), '1000');
    await t.pumpAndSettle();
    expect(_box(t, 'vpay-pkr'), '50000');
    expect(t.takeException(), isNull);
  });

  // ---- Invoice costs + cost entry steps share one harness. ----
  const ceo = StaffMember(
    email: 'ceo@example.test',
    name: 'CEO',
    department: Department.superAdmin,
    enabled: true,
    perms: {},
    permsConfigured: true,
  );
  const desk = Party(
    id: 'VE-ZZ',
    name: 'ZZ Test Desk',
    type: 'vendor',
    services: ['visas'],
  );
  final invoice = InvoiceDoc(
    id: 'id-1',
    number: 'MF-INV-261225-0001',
    customerName: 'ZZ Test Agency',
    phone: '',
    dept: 'visas',
    partyType: 'b2b',
    createdBy: 'staff@example.test',
    items: [
      visaLine(
        visaType: 'Umrah',
        country: 'Saudi Arabia',
        travellers: 1,
        feePkr: 45000,
      ),
    ],
  );

  Future<void> pumpCosts(WidgetTester t, Widget child) async {
    t.view.physicalSize = const Size(1400, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          staffSelfProvider.overrideWith((ref) => Stream.value(ceo)),
          finPermsProvider.overrideWith(
            (ref) => const FinanceUser(email: 'ceo@example.test', admin: true),
          ),
          finTxnsProvider.overrideWith((ref) => Stream.value(const <FinTxn>[])),
          invoicesProvider.overrideWith((ref) => Stream.value([invoice])),
          partiesProvider.overrideWith((ref) => Stream.value(const [desk])),
          fxApiProvider.overrideWithValue(const _Rate77()),
          bookingCostsProvider.overrideWith((ref) async => const {}),
          confirmedBookingsProvider.overrideWith(
            (ref) => Stream.value(const []),
          ),
        ],
        child: MaterialApp(
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: Consumer(
            builder: (context, ref, child) {
              ref.watch(bookingCostsProvider);
              ref.watch(confirmedBookingsProvider);
              return child!;
            },
            child: Scaffold(body: child),
          ),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> pickSar(WidgetTester t, String key) async {
    await t.ensureVisible(find.byKey(ValueKey(key)));
    await t.pumpAndSettle();
    await t.tap(find.byKey(ValueKey(key)));
    await t.pumpAndSettle();
    await t.tap(find.text('SAR').last);
    await t.pumpAndSettle();
  }

  testWidgets('invoice costs: PKR per person fills SAR cost and back', (
    t,
  ) async {
    await pumpCosts(t, InvoiceCostsDialog(invoice: invoice));
    // Open the cost form on the visa line.
    final line = find.byKey(const ValueKey('cost-line-0'));
    if (line.evaluate().isNotEmpty) {
      await t.ensureVisible(line);
      await t.tap(line);
      await t.pumpAndSettle();
    }
    await pickSar(t, 'cost-currency');
    await t.enterText(find.byKey(const ValueKey('cost-rate')), '77');
    await t.pumpAndSettle();
    // PKR first.
    await t.enterText(find.byKey(const ValueKey('cost-amount-pkr')), '250000');
    await t.pumpAndSettle();
    expect(_box(t, 'cost-amount'), '3246.75');
    expect(_box(t, 'cost-amount-pkr'), '250000');
    // ROE change while PKR leads.
    await t.enterText(find.byKey(const ValueKey('cost-rate')), '50');
    await t.pumpAndSettle();
    expect(_box(t, 'cost-amount'), '5000');
    // Foreign first.
    await t.enterText(find.byKey(const ValueKey('cost-amount')), '1000');
    await t.pumpAndSettle();
    expect(_box(t, 'cost-amount-pkr'), '50000');
    expect(t.takeException(), isNull);
  });

  testWidgets('cost entry steps: row, same-for-all and bill total '
      'all convert both ways', (t) async {
    await pumpCosts(t, CostEntrySteps(invoice: invoice));
    await pickSar(t, 'steps-currency');
    await t.enterText(find.byKey(const ValueKey('steps-rate')), '77');
    await t.pumpAndSettle();
    // Row PKR first.
    await t.ensureVisible(find.byKey(const ValueKey('steps-pkr-0')));
    await t.enterText(find.byKey(const ValueKey('steps-pkr-0')), '250000');
    await t.pumpAndSettle();
    expect(_box(t, 'steps-amount-0'), '3246.75');
    // Row foreign first.
    await t.enterText(find.byKey(const ValueKey('steps-amount-0')), '1000');
    await t.pumpAndSettle();
    expect(_box(t, 'steps-pkr-0'), '77000');
    // Same-for-all PKR first, then foreign.
    await t.enterText(find.byKey(const ValueKey('steps-all-pkr')), '250000');
    await t.pumpAndSettle();
    expect(_box(t, 'steps-all-amount'), '3246.75');
    await t.enterText(find.byKey(const ValueKey('steps-all-amount')), '1000');
    await t.pumpAndSettle();
    expect(_box(t, 'steps-all-pkr'), '77000');
    // One bill total PKR first, then foreign.
    await t.enterText(find.byKey(const ValueKey('steps-bill-pkr')), '250000');
    await t.pumpAndSettle();
    expect(_box(t, 'steps-bill-total'), '3246.75');
    await t.enterText(find.byKey(const ValueKey('steps-bill-total')), '1000');
    await t.pumpAndSettle();
    expect(_box(t, 'steps-bill-pkr'), '77000');
    // ROE change moves the side not typed last (bill total was typed
    // in SAR, so its PKR moves; the row was typed in SAR too).
    await t.enterText(find.byKey(const ValueKey('steps-rate')), '50');
    await t.pumpAndSettle();
    expect(_box(t, 'steps-bill-pkr'), '50000');
    expect(_box(t, 'steps-pkr-0'), '50000');
    expect(t.takeException(), isNull);
  });

  testWidgets('invoice service form: manual PKR fills the SAR price '
      'and the SAR price fills PKR', (t) async {
    t.view.physicalSize = const Size(1200, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: consoleTheme(cc, AppTheme.console),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showInvoiceServiceForm(
                context,
                InvoiceService.visa,
                currency: 'SAR',
                rate: 77,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    // PKR first: 250,000 at 77 = SAR 3,246.75 in the price box.
    await t.ensureVisible(find.byKey(const ValueKey('svc-fee-pkr')));
    await t.enterText(find.byKey(const ValueKey('svc-fee-pkr')), '250000');
    await t.pumpAndSettle();
    expect(_box(t, 'svc-fee'), '3246.75');
    expect(_box(t, 'svc-fee-pkr'), '250000');
    // Foreign first: SAR 1,000 = PKR 77,000.
    await t.enterText(find.byKey(const ValueKey('svc-fee')), '1000');
    await t.pumpAndSettle();
    expect(_box(t, 'svc-fee-pkr'), '77000');
    expect(t.takeException(), isNull);
  });

  testWidgets('quotation: NET PKR typed fills NET SAR automatic, '
      'and the PKR box follows the lines back', (t) async {
    t.view.physicalSize = const Size(1400, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminQuotationBuilder(
            viewer: const StaffMember(
              email: 'test@example.test',
              name: 'Test User',
              department: Department.superAdmin,
            ),
            header: QuotationHeader(
              customer: 'ZZ Test Customer',
              contact: '0300-0000000',
              adults: 2,
              takeOff: DateTime(2027, 1, 1),
              returnDate: DateTime(2027, 1, 15),
              preparedBy: 'Test User',
            ),
            adapter: const UnconnectedQuotationAdapter(),
            dailyRate: (c) async =>
                FxStamp(currency: c, rate: '77', source: 'daily'),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    // One priced visa line: SAR 5,000 x 1 traveller.
    await t.ensureVisible(find.text('Visas'));
    await t.tap(find.text('Visas'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Add Adult line'));
    await t.tap(find.text('Add Adult line'));
    await t.pumpAndSettle();
    bool keyed(Widget w, RegExp shape) =>
        w is TextFormField &&
        w.key is ValueKey<String> &&
        shape.hasMatch((w.key as ValueKey<String>).value);
    await t.enterText(
      find.widgetWithText(TextFormField, 'Type to search…'),
      'Umrah Visa',
    );
    await t.enterText(
      find.byWidgetPredicate((w) => keyed(w, RegExp(r'^visa-\d+-pax$'))),
      '1',
    );
    await t.enterText(
      find.byWidgetPredicate((w) => keyed(w, RegExp(r'^visa-\d+-rate@\d+$'))),
      '5000',
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Save line'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Price summary'));
    await t.tap(find.text('Price summary'));
    await t.pumpAndSettle();
    // SAR 5,000 at ROE 77 = PKR 385,000 in the editable PKR box.
    final net = find.byKey(const ValueKey('quotation-net-pkr'));
    await t.scrollUntilVisible(
      net,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    expect(_box(t, 'quotation-net-pkr'), '385000');
    // PKR first: type 250,000 — NET SAR fills in automatic
    // (250,000 / 77 = 3,246.75) and the discount reaches it.
    await t.enterText(net, '250000');
    await t.pumpAndSettle();
    // The navy band that said "NET (SAR)" is gone with the Summary of a
    // quotation, where every figure stands in a bar of its own; the line
    // under the box still names the riyals to the paisa, and the bar
    // above says them whole.
    expect(find.textContaining('NET SAR 3,246.75'), findsWidgets);
    expect(t.takeException(), isNull);
  });
}
