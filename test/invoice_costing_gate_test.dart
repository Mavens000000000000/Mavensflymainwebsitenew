// Costing belongs to Accounts & Finance and the CEO: the invoice editor
// offers "Margin / charges" only to a login with `accounts.costing`.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/repositories.dart' show paymentSettingsProvider;
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart';

const _sales = StaffMember(
  email: 'sales.invoicer@example.test',
  name: 'Sana Khalid',
  department: Department.sales,
  enabled: true,
  perms: {
    'invoices.view': true,
    'invoices.create': true,
    'invoices.edit': true,
  },
  permsConfigured: true,
);

const _accounts = StaffMember(
  email: 'accounts.desk@example.test',
  name: 'Nida Akram',
  department: Department.accounts,
  enabled: true,
  perms: {
    'invoices.view': true,
    'invoices.edit': true,
    'accounts.view': true,
    'accounts.costing': true,
  },
  permsConfigured: true,
);

const _doc = InvoiceDoc(
  id: 'inv1',
  number: 'MF-INV-20261209-0001',
  customerName: 'Tariq Mahmood',
  phone: '+92 300 0000000',
  dept: 'sales',
  items: [InvoiceItem(title: 'Hotel, 3 nights', unitPkr: 165000)],
  marginPkr: 5000,
);

Future<void> _open(WidgetTester t, StaffMember me) async {
  t.view.physicalSize = const Size(1280, 2400);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  final container = ProviderContainer(overrides: [
    staffSelfProvider.overrideWith((ref) => Stream.value(me)),
    partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
    docSettingsProvider.overrideWith((ref) => Stream.value(null)),
    paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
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
                showInvoiceEditor(context, container, existing: _doc),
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

void main() {
  testWidgets('a sales login edits an invoice without the margin field',
      (t) async {
    await _open(t, _sales);
    expect(find.widgetWithText(MoneyField, 'Discount PKR'), findsOneWidget);
    expect(find.widgetWithText(MoneyField, 'Margin / charges'), findsNothing);
  });

  testWidgets('Accounts & Finance with costing has the margin field',
      (t) async {
    await _open(t, _accounts);
    expect(find.widgetWithText(MoneyField, 'Margin / charges'), findsOneWidget);
  });
}
