// Pictures of the two-way currency entry (owner rule, 25 Dec) for
// the owner to look at: PKR 250,000 typed at ROE 77 fills SAR
// 3,246.75 automatic on every door. Kept with MF_SHOTS_DIR set.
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
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/invoice_service_form.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_builder.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/vendor_payment_dialog.dart';
import 'package:mavensfly/features/admin/widgets/fx_convert.dart';

import 'support/shots.dart';

class _Rate77 extends FxApi {
  const _Rate77();
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      FxStamp(currency: currency, rate: '77', source: 'daily');
}

void main() {
  setUpAll(loadConsoleFonts);
  tearDownAll(deleteOwnShots);

  testShots('shared currency box: PKR typed fills SAR automatic', (t) async {
    final pkr = TextEditingController();
    await pumpForShots(
      t,
      ProviderScope(
        overrides: [fxApiProvider.overrideWithValue(const _Rate77())],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(cc, AppTheme.console),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Booking / costing / posting — cost entry',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 16),
                  FxConvert(what: 'Cost', pkr: pkr, onChanged: (_) {}),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('pkr-box'),
                    controller: pkr,
                    decoration: const InputDecoration(labelText: 'Cost (PKR)'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      const Size(900, 520),
    );
    await t.tap(find.byType(DropdownButtonFormField<String>));
    await t.pumpAndSettle();
    await t.tap(find.text('SAR').last);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('pkr-box')), '250000');
    await t.pumpAndSettle();
    await shoot(t, '02-fx-convert-pkr-typed-sar-auto');
  });

  testShots('vendor payment: PKR box beside the SAR amount', (t) async {
    final bill = FinTxn(
      id: 'A',
      voucher: VoucherType.bill,
      date: DateTime(2026, 12, 1),
      debitAccountId: 'cos_hotels',
      creditAccountId: kAccountsPayableId,
      amountPkr: 385000,
      partyId: 'V1',
      dept: 'hotels',
      refNo: 'INV-A-COST-1',
      currency: 'SAR',
      fxRate: 77,
      amountFx: 5000,
    );
    await pumpForShots(
      t,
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
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(cc, AppTheme.console),
          home: const Scaffold(body: VendorPaymentDialog(vendorId: 'V1')),
        ),
      ),
      const Size(1300, 1100),
    );
    await t.tap(find.byKey(const ValueKey('vpay-tick-A')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('vpay-pkr')), '250000');
    await t.pumpAndSettle();
    await shoot(t, '03-vendor-payment-pkr-typed');
  });

  testShots('invoice costs: PKR per person beside the SAR cost', (t) async {
    const ceo = StaffMember(
      email: 'ceo@example.test',
      name: 'CEO',
      department: Department.superAdmin,
      enabled: true,
      perms: {},
      permsConfigured: true,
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
    await pumpForShots(
      t,
      ProviderScope(
        overrides: [
          staffSelfProvider.overrideWith((ref) => Stream.value(ceo)),
          finPermsProvider.overrideWith(
            (ref) => const FinanceUser(email: 'ceo@example.test', admin: true),
          ),
          finTxnsProvider.overrideWith((ref) => Stream.value(const <FinTxn>[])),
          invoicesProvider.overrideWith((ref) => Stream.value([invoice])),
          partiesProvider.overrideWith(
            (ref) => Stream.value(const [
              Party(
                id: 'VE-ZZ',
                name: 'ZZ Test Desk',
                type: 'vendor',
                services: ['visas'],
              ),
            ]),
          ),
          fxApiProvider.overrideWithValue(const _Rate77()),
          bookingCostsProvider.overrideWith((ref) async => const {}),
          confirmedBookingsProvider.overrideWith(
            (ref) => Stream.value(const []),
          ),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: Consumer(
            builder: (context, ref, child) {
              ref.watch(bookingCostsProvider);
              ref.watch(confirmedBookingsProvider);
              return child!;
            },
            child: Scaffold(body: InvoiceCostsDialog(invoice: invoice)),
          ),
        ),
      ),
      const Size(1400, 1300),
    );
    for (var i = 0; i < 4; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump(const Duration(milliseconds: 300));
    }
    final line = find.byKey(const ValueKey('cost-line-0'));
    if (line.evaluate().isNotEmpty) {
      await t.ensureVisible(line);
      await t.tap(line);
      await t.pumpAndSettle();
    }
    await t.ensureVisible(find.byKey(const ValueKey('cost-currency')));
    await t.tap(find.byKey(const ValueKey('cost-currency')));
    await t.pumpAndSettle();
    await t.tap(find.text('SAR').last);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('cost-rate')), '77');
    await t.enterText(find.byKey(const ValueKey('cost-amount-pkr')), '250000');
    await t.pumpAndSettle();
    await shoot(t, '04-invoice-costs-pkr-typed');
  });

  testShots('invoice service form: manual PKR beside the SAR fee', (t) async {
    await pumpForShots(
      t,
      MaterialApp(
        debugShowCheckedModeBanner: false,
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
      const Size(1200, 1400),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('svc-fee-pkr')));
    await t.enterText(find.byKey(const ValueKey('svc-fee-pkr')), '250000');
    await t.pumpAndSettle();
    await shoot(t, '05-invoice-service-form-pkr-typed');
  });

  testShots('quotation: NET PKR typed, NET SAR automatic', (t) async {
    await pumpForShots(
      t,
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(cc, AppTheme.console),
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
      const Size(1400, 1500),
    );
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
    final net = find.byKey(const ValueKey('quotation-net-pkr'));
    await t.scrollUntilVisible(
      net,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await t.enterText(net, '250000');
    await t.pumpAndSettle();
    await shoot(t, '06-quotation-net-pkr-typed');
  });
}
