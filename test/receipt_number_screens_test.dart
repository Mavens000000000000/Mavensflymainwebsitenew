// Receipt numbers never repeat (rule R11), on the screens: the window for
// one payment over several invoices, what a refused payment says, and the
// figures the Invoices list makes from the receipts' numbers.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/data/invoice_payment.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/combined_receipt_dialog.dart';

import 'support/excess_books.dart';

const _second = 'MF-INV-261220-0002';

Future<void> _press(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

/// A button that runs [open], as a screen of the console would.
class _Opens extends ConsumerWidget {
  const _Opens(this.open);
  final void Function(BuildContext context, WidgetRef ref) open;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Center(
      child: FilledButton(
          onPressed: () => open(context, ref), child: const Text('Open')));
}

void main() {
  group('one payment over several invoices', () {
    ExcessBooks books() => ExcessBooks(invoices: [
          gillInvoice(), // owes 50,000
          gillInvoice(id: 'inv2', number: _second, paidPkr: 0, status: 'unpaid'),
        ]);

    Future<void> open(WidgetTester t, ExcessBooks b) async {
      await pumpConsole(
          t,
          b,
          _Opens((context, ref) =>
              showCombinedReceipt(context, startWith: b.invoice('inv1'))));
      await _press(t, find.text('Open'));
      await _press(t, key('combined-tick-inv2'));
      await t.enterText(key('combined-amount'), '110000');
      await t.pumpAndSettle();
      await t.enterText(key('combined-reference'), 'HBL-22');
      await t.pumpAndSettle();
    }

    Future<void> post(WidgetTester t) async {
      await _press(t, key('combined-post'));
      await _press(t, key('combined-confirm'));
    }

    testWidgets('Post pressed again after a failure goes on with the same '
        'receipt', (t) async {
      final b = books();
      await open(t, b);
      b.repo.refuses = StateError('1 of 2 invoices were posted');
      await post(t);
      expect(find.textContaining('1 of 2 invoices were posted'), findsOneWidget);
      // The number is made from the clock, to the second.
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 1100)));
      await post(t);
      expect(b.repo.calls, [
        'share 50000 on $kInv 60000 on $_second',
        'share 50000 on $kInv 60000 on $_second',
      ]);
      expect(b.repo.groups.first, matches(RegExp(r'^MF-CRV-\d{6}-\d{6}$')));
      expect(b.repo.groups.toSet(), hasLength(1));
      expect(find.textContaining('Receipt ${b.repo.groups.first}.'),
          findsOneWidget);
    });

    testWidgets('a window opened again starts a receipt of its own', (t) async {
      final b = books();
      await open(t, b);
      await post(t);
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 1100)));
      await open(t, b);
      await post(t);
      expect(b.repo.groups.toSet(), hasLength(2));
    });
  });

  testWidgets('a refused payment stays on the screen long enough to be read',
      (t) async {
    final b = ExcessBooks();
    final says = paidMovedText(kInv, 250000, 100000);
    await pumpConsole(
        t,
        b,
        _Opens((context, ref) =>
            receivePaymentOn(context, ref, b.invoice('inv1'))));
    await _press(t, find.text('Open'));
    await t.enterText(key('receive-amount'), '50000');
    await t.pumpAndSettle();
    await t.enterText(key('receive-reference'), 'HBL-9');
    await t.pumpAndSettle();
    b.repo.refuses = StateError(says);
    await t.ensureVisible(key('receive-save'));
    await t.pumpAndSettle();
    await t.tap(key('receive-save'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 750));
    expect(b.repo.calls, ['receive 50000 on $kInv']);
    final bar = t.widget<SnackBar>(find.byType(SnackBar));
    expect((bar.content as Text).data, '$kInv: payment not recorded — $says');
    expect(bar.duration, const Duration(seconds: 10));
    expect(bar.backgroundColor, cc.error);
    await t.pumpAndSettle(const Duration(seconds: 11));
  });

  testWidgets('a receipt numbered -2 is counted once in Collected and stands '
      'under its invoice, with no link to it but its number', (t) async {
    // An invoice of Rs 300,000 with Rs 100,000 received, on a receipt that
    // does not name it.
    InvoiceDoc unlinked(String number, num pkr) => InvoiceDoc.fromMap(number, {
          ...receiptDoc.toMap(),
          'number': number,
          'paidPkr': pkr,
          'items': [
            InvoiceItem(title: 'Payment', unitPkr: pkr).toMap(),
          ],
        }..remove('relatedNumber'));
    final b = ExcessBooks(invoices: [
      gillInvoice(paidPkr: 100000),
      unlinked('MF-RCP-261219-0001-P60000', 60000),
      unlinked('MF-RCP-261219-0001-P60000-2', 40000),
    ], txns: [
      sale
    ]);
    await pumpConsole(t, b, const AdminInvoicesSection());
    // Not 140,000, the Rs 40,000 once as a receipt and once as money of an
    // invoice that has none.
    expect(wordsIn(t, find.byType(AdminInvoicesSection)),
        contains('COLLECTED | PKR 100,000'));
    // Under its invoice, on the side panel.
    t.view.physicalSize = const Size(1920, 1100);
    await t.pumpAndSettle();
    await t.tap(find.text('Gill Travel').first);
    await t.pumpAndSettle();
    expect(find.textContaining('MF-RCP-261219-0001-P60000-2'), findsWidgets);
  });
}
