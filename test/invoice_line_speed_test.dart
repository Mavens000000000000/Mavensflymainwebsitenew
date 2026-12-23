// Line-list speed (plan P2.5), the invoice reader's PROBE 2 as a guard:
// typing in one line of a 120-line invoice repaints that line and the
// totals, not every line, so a keystroke costs about what it costs on a
// one-line invoice (it was about 6.5 times as much). The currency still
// locks once a line has a price, and unlocks when the last is cleared.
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

const _sales = StaffMember(
  email: 'sales.invoicer@example.test',
  name: 'Sana Khalid',
  department: Department.sales,
  enabled: true,
  perms: {'invoices.view': true, 'invoices.create': true, 'invoices.edit': true},
  permsConfigured: true,
);

Future<void> _open(WidgetTester t, {List<InvoiceItem>? prefillItems}) async {
  t.view.physicalSize = const Size(1280, 2600);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  final container = ProviderContainer(overrides: [
    staffSelfProvider.overrideWith((ref) => Stream.value(_sales)),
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
            onPressed: () => showInvoiceEditor(context, container,
                prefillDept: 'visas',
                prefillName: 'Al Noor Travels',
                prefillItems: prefillItems),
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

List<InvoiceItem> _lines(int n) => [
      for (var i = 0; i < n; i++)
        InvoiceItem(
            title: 'Visa · Traveller $i · Passport AB${100000 + i}',
            unitPkr: 45000,
            details: [
              ItemDetail('Traveller', 'Traveller $i'),
              ItemDetail('Passport', 'AB${100000 + i}'),
            ]),
    ];

final _price = find.byWidgetPredicate(
    (w) => w is TextField && (w.decoration?.hintText ?? '') == 'e.g. 250,000');

Finder _desc(int i) => find.byWidgetPredicate((w) =>
    w is TextField && w.decoration?.labelText == 'Item ${i + 1} description');

/// The median time of [n] keystrokes in line 1's price, in microseconds.
Future<int> _keystroke(WidgetTester t, {int n = 7}) async {
  final took = <int>[];
  for (var k = 0; k < n; k++) {
    await t.enterText(_price.first, '4500${k + 1}');
    final sw = Stopwatch()..start();
    await t.pump();
    sw.stop();
    took.add(sw.elapsedMicroseconds);
  }
  took.sort();
  return took[n ~/ 2];
}

void main() {
  testWidgets('a keystroke in one of 120 lines repaints that line and the '
      'totals, not the other lines', (t) async {
    await _open(t, prefillItems: _lines(120));
    expect(_desc(119), findsOneWidget);
    final line60 = t.widget<TextField>(_desc(59));
    final line1 = t.widget<TextField>(_desc(0));
    await t.enterText(_price.first, '50000');
    await t.pump();
    // Line 60 was not built again; line 1 was.
    expect(identical(t.widget<TextField>(_desc(59)), line60), isTrue);
    expect(identical(t.widget<TextField>(_desc(0)), line1), isFalse);
    // The totals followed: 119 × 45,000 + 50,000.
    expect(find.text('PKR 5,405,000'), findsWidgets);
    // A description typed in counts at once, an emptied one stops counting.
    await t.enterText(_desc(1), '');
    await t.pump();
    expect(find.text('PKR 5,360,000'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('120 lines: a keystroke costs no more than twice one on a '
      'one-line invoice', (t) async {
    await _open(t, prefillItems: _lines(1));
    await _keystroke(t, n: 3); // warm up
    final one = await _keystroke(t);
    await t.pumpWidget(const SizedBox());
    await _open(t, prefillItems: _lines(120));
    await _keystroke(t, n: 3);
    final many = await _keystroke(t);
    // ignore: avoid_print
    print('P2.5 keystroke median: 1 line ${(one / 1000).toStringAsFixed(1)} ms, '
        '120 lines ${(many / 1000).toStringAsFixed(1)} ms '
        '(${(many / one).toStringAsFixed(2)}x)');
    expect(many, lessThanOrEqualTo(one * 2));
  });

  testWidgets('the currency locks with the first price and unlocks when the '
      'last is cleared; Add line still asks nothing', (t) async {
    await _open(t);
    bool locked() => t
            .widget<DropdownButtonFormField<String>>(
                find.byKey(const ValueKey('invoice-currency')))
            .onChanged ==
        null;
    expect(locked(), isFalse);
    await t.enterText(_desc(0), 'Visa · Umrah');
    await t.pump();
    expect(locked(), isFalse);
    await t.enterText(_price.first, '45000');
    await t.pump();
    expect(locked(), isTrue);
    await t.enterText(_price.first, '');
    await t.pump();
    expect(locked(), isFalse);
    await t.ensureVisible(find.text('Add line'));
    await t.tap(find.text('Add line'));
    await t.pump();
    expect(_desc(1), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
