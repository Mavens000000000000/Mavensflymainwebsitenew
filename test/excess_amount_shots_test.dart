// The pictures of Release 2, on a laptop and on a phone: the Excess Amount
// window with money applied and a credit note, the side panel with the
// applied line, a void that is refused, and the question before Take off.
//
// It is a test like the others: every window opens the way staff open it,
// nothing runs over its edge, and the words are really on the screen. The
// pictures are kept only when a folder is named (test/support/shots.dart).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/excess_allocation_dialog.dart';

import 'support/excess_books.dart';
import 'support/shots.dart';
import 'support/signed_in.dart';

Future<void> _press(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

/// Rs 300,000 invoiced, Rs 100,000 received on it, Rs 150,000 applied to it
/// with Excess Amount, and a credit note of Rs 20,000 not applied yet.
ExcessBooks _books() =>
    ExcessBooks(txns: [sale, receipt, onAccount(), creditNote()]);

void main() {
  setUpAll(() async {
    await installSignedIn();
    await loadConsoleFonts();
  });
  tearDownAll(deleteOwnShots);

  for (final (width, size) in [(1280, laptop), (390, phone)]) {
    Future<void> opensThePanel(WidgetTester t, ExcessBooks b,
        {double? high}) async {
      await pumpForShots(t, b.console(const AdminInvoicesSection()),
          Size(size.width, high ?? size.height));
      await _press(t, find.text('Gill Travel').first);
      expect(key('invoice-peek-applied-onacc1'), findsOneWidget);
    }

    testShots('$width wide: the side panel with the applied line', (t) async {
      final b = _books();
      // High enough for the whole panel.
      await opensThePanel(t, b, high: 1100);
      final file = await shoot(t, 'side-panel-applied-$width');
      expect(file.lengthSync(), greaterThan(20000));
    });

    testShots('$width wide: the window, the question before Take off, and '
        'what it says afterwards', (t) async {
      final b = _books();
      await opensThePanel(t, b);
      await _press(t, key('invoice-peek-excess'));
      expect(find.byType(ExcessAllocationDialog), findsOneWidget);
      expect(find.textContaining(kCreditNote), findsWidgets);
      await shoot(t, 'excess-window-$width');

      await _press(t, key('excess-takeoff-onacc1'));
      expect(find.textContaining('Take Rs 150,000 off'), findsOneWidget);
      await shoot(t, 'take-off-confirm-$width');

      await _press(t, find.widgetWithText(FilledButton, 'Take off'));
      expect(key('excess-done'), findsOneWidget);
      await shoot(t, 'taken-off-$width');
    });

    testShots('$width wide: a void that is refused', (t) async {
      final b = _books();
      await pumpForShots(t, b.console(const VouchersScreen()), size);
      final info = key('voucher-info-onacc1');
      if (size == phone) {
        // The button of the voucher's own row.
        await _press(
            t,
            find.descendant(
                of: find.ancestor(
                    of: info,
                    matching: find.byWidgetPredicate(
                        (w) => '${w.runtimeType}' == '_VoucherTile')),
                matching: find.byTooltip('Void voucher (kept for audit)')));
      } else {
        await _press(t, info);
        await _press(t, key('voucher-detail-void'));
      }
      expect(key('applied-refusal'), findsOneWidget);
      await shoot(t, 'void-refused-$width');
    });
  }
}
