// "Paid amount (advance)" in the invoice form, when the account holds money
// already (owner, 23 Dec 2026: money on account). Typed there once more, the
// agent's Rs 150,000 is posted a second time, as new money: the form says that
// it is on the account and which button puts it on the invoice.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart'
    show MoneyField;

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

const _bilal = Party(
  id: 'C1',
  name: 'Bilal Ahmed',
  type: 'customer',
  phone: '0300-1234567',
);

const _sales = StaffMember(
  email: 'sales@example.test',
  name: 'Sales',
  department: Department.sales,
  enabled: true,
);

const _says =
    'Rs 150,000 is on this account. Use Excess Amount. An amount typed here '
    'is posted as new money.';

/// An unpaid invoice of Gill Travel.
InvoiceDoc _of(num totalPkr, {String currency = 'PKR'}) => InvoiceDoc(
  number: kInv,
  partyType: 'b2b',
  agentId: 'AG1',
  customerName: 'Gill Travel',
  phone: '0300-7777777',
  dept: 'umrah',
  items: [
    InvoiceItem(
      title: 'Umrah package',
      unitPkr: totalPkr,
      unitFx: currency == 'PKR' ? 0 : totalPkr / 75,
    ),
  ],
  currency: currency,
  fxRate: currency == 'PKR' ? '' : '75',
  totalFx: currency == 'PKR' ? 0 : totalPkr / 75,
  createdAt: DateTime.utc(2026, 12, 19, 5),
);

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  final hint = key('invoice-on-account');

  /// The invoice form over books with Rs 150,000 on the account of [holder].
  Future<void> onForm(
    WidgetTester t,
    Size size,
    Future<void> Function() body, {
    Party holder = gill,
    StaffMember me = manager,
    String partyType = 'b2b',
    String agentId = 'AG1',
    String name = 'Gill Travel',
    String phone = '',
    InvoiceDoc Function()? existing,
  }) async {
    windowSize(t, size);
    await FakeServer().run(() async {
      seed();
      store.docs['parties/AG2'] = {...noorTours.toMap()};
      store.docs['parties/C1'] = {..._bilal.toMap()};
      store.docs['finTxns/onacc1'] = {
        ...onAccount().toMap(),
        'partyId': holder.id,
      };
      InvoiceDoc? opened;
      if (existing != null) {
        store.docs['invoices/inv1'] = existing().toMap();
        opened = inv('inv1');
      }
      await t.pumpWidget(
        consoleWindows(
          // The console has read who is signed in before any form opens.
          Consumer(
            builder: (context, ref, _) => FilledButton(
              onPressed: ref.watch(staffSelfProvider).value == null
                  ? null
                  : () => showInvoiceEditor(
                      context,
                      ProviderScope.containerOf(context),
                      existing: opened,
                      partyType: partyType,
                      prefillAgentId: agentId,
                      prefillName: name,
                      prefillPhone: phone,
                    ),
              child: const Text('Open it'),
            ),
          ),
          me: me,
        ),
      );
      await settle(t);
      await press(t, find.text('Open it'));
      await body();
      await t.pump(const Duration(seconds: 11));
      await settle(t);
      await t.pumpWidget(const SizedBox());
    });
  }

  for (final (where, size) in [('phone', phone), ('laptop', laptop)]) {
    testWidgets('$where: an agent with money on his account: the form says so '
        'under the advance', (t) async {
      await onForm(t, size, () async {
        expect(t.widget<Text>(hint).data, _says);
        await t.ensureVisible(hint);
        final box = find.widgetWithText(MoneyField, 'Paid amount (advance)');
        expect(t.getRect(hint).left, closeTo(t.getRect(box).left, 1));
        expect(
          t.getRect(hint).top - t.getRect(box).bottom,
          inInclusiveRange(0, 40),
        );
        expect(t.takeException(), isNull);
      });
    });
  }

  testWidgets('nothing is said of an account without money, of a riyal '
      'invoice, or to a desk that does not see the books', (t) async {
    await onForm(t, laptop, () async {
      expect(hint, findsNothing);
    }, holder: noorTours);
    await onForm(t, laptop, () async {
      expect(find.text('Received so far (PKR)'), findsOneWidget);
      expect(hint, findsNothing);
    }, existing: () => _of(300000, currency: 'SAR'));
    await onForm(t, laptop, () async {
      expect(find.text('Paid amount (advance)'), findsOneWidget);
      expect(hint, findsNothing);
    }, me: _sales);
  });

  testWidgets('a customer is known by the phone, then by the name, as it is '
      'typed', (t) async {
    await onForm(
      t,
      laptop,
      () async {
        expect(hint, findsNothing);
        await t.enterText(
          find.widgetWithText(TextField, 'Phone / WhatsApp'),
          '+92 300 1234567',
        );
        await settle(t);
        expect(t.widget<Text>(hint).data, _says);
        await t.enterText(
          find.widgetWithText(TextField, 'Phone / WhatsApp'),
          '',
        );
        await settle(t);
        expect(hint, findsNothing);
        await t.enterText(
          find.widgetWithText(TextField, 'Customer name *'),
          'bilal  ahmed',
        );
        await settle(t);
        expect(t.widget<Text>(hint).data, _says);
      },
      holder: _bilal,
      partyType: 'b2c',
      agentId: '',
      name: 'Bilal',
    );
  });

  testWidgets('money that was applied to an invoice is not on the account any '
      'more', (t) async {
    await onForm(t, laptop, () async {
      expect(t.widget<Text>(hint).data, _says);
      await t.runAsync(
        () => repo.allocateExcessAmount(
          txn: txn('onacc1'),
          invoice: inv('inv1'),
          amountPkr: 100000,
        ),
      );
      await settle(t);
      expect(t.widget<Text>(hint).data, startsWith('Rs 50,000 is on this'));
    }, existing: () => _of(300000));
  });
}
