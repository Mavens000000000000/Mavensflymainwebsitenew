// The opened invoice on a small phone, and its figures with large letters.
//
// The totals and the buttons of the window stand under its scroll. On a
// phone of 360x640 they took all of the height: the number, the customer,
// the lines and "Attach file" could not be reached. There the whole window
// is one scroll now. And a sum is drawn smaller where large letters make it
// too long for its place: "PKR 20,041,9" was a wrong figure.
// Made-up names only.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/repositories.dart' show paymentSettingsProvider;
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/widgets/posting_ui.dart';

import 'support/console_look.dart';
import 'support/shots.dart' show loadConsoleFonts;

final _invoice = InvoiceDoc(
  id: 'i1',
  number: 'MF-INV-B2B-0001',
  partyType: 'b2b',
  customerName: 'Sample Agency',
  phone: '0300 0000001',
  email: 'agency@example.test',
  dept: 'hotels',
  agentId: 'a1',
  status: 'partial',
  paidPkr: 500000,
  items: const [
    InvoiceItem(
        title: 'Hotel · Sample Towers Makkah, Makkah · Quad · 3 rooms',
        qty: 1,
        unitPkr: 20000000),
  ],
  marginPkr: 41900,
  quotationNumber: 'MFLY-HTL-2026-0001',
  createdAt: DateTime(2026, 12, 20),
);

Future<void> _pump(WidgetTester t, Size size, double letters, Widget home) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.textScaleFactorTestValue = letters;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(const StaffMember(
          email: 'ceo@example.test',
          name: 'Sample CEO',
          department: Department.superAdmin))),
      finPermsProvider.overrideWithValue(
          const FinanceUser(email: 'ceo@example.test', admin: true)),
      finTxnsProvider.overrideWith((ref) => Stream.value(const [])),
      finAccountsProvider.overrideWith((ref) => Stream.value(const [])),
      partiesProvider.overrideWith((ref) => Stream.value(const [])),
      invoicesProvider.overrideWith((ref) => Stream.value([_invoice])),
      paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
      docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
    ],
    child: MaterialApp(
      theme: AppTheme.console,
      builder: consoleLookBuilder,
      home: Scaffold(body: home),
    ),
  ));
  await t.pumpAndSettle();
}

Future<Finder> _openInvoice(WidgetTester t, Size size, double letters) async {
  await _pump(t, size, letters, const AdminInvoicesSection());
  final open = find.byTooltip('Open').evaluate().isNotEmpty
      ? find.byTooltip('Open').first
      : find.text('Open').first;
  await t.ensureVisible(open);
  await t.pumpAndSettle();
  await t.tap(open);
  await t.pumpAndSettle();
  return find.byType(AlertDialog);
}

/// Every letter of [text] is drawn: nothing is cut off, no dots.
bool _whole(WidgetTester t, Finder text) {
  final p = t.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)));
  return !p.didExceedMaxLines &&
      p.getMaxIntrinsicWidth(double.infinity) <= p.size.width + 0.5;
}

void main() {
  setUpAll(loadConsoleFonts);

  for (final (size, letters) in const [
    (Size(360, 640), 1.0),
    (Size(360, 640), 1.3),
    (Size(390, 660), 1.0),
    (Size(844, 390), 1.0),
  ]) {
    testWidgets(
        'everything in the invoice window can be reached at '
        '${size.width.toInt()}x${size.height.toInt()}, letters $letters',
        (t) async {
      final window = await _openInvoice(t, size, letters);
      expect(t.takeException(), isNull);
      for (final words in [
        'MF-INV-B2B-0001',
        'Hotel · Sample Towers Makkah, Makkah · Quad · 3 rooms',
        'Attach file',
        'Payments and status',
        'Close',
      ]) {
        final one =
            find.descendant(of: window, matching: find.text(words)).first;
        await t.ensureVisible(one);
        await t.pumpAndSettle();
        expect(one.hitTestable(), findsOneWidget, reason: words);
      }
      expect(t.takeException(), isNull);
      await t.tap(find.descendant(of: window, matching: find.text('Close')));
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });
  }

  for (final size in const [Size(390, 844), Size(1366, 768)]) {
    testWidgets(
        'on a window with room the totals and buttons stay in sight, '
        '${size.width.toInt()}x${size.height.toInt()}', (t) async {
      final window = await _openInvoice(t, size, 1);
      expect(t.widget<AlertDialog>(window).scrollable, isFalse);
      for (final words in ['Balance:  ', 'Close']) {
        expect(
            find
                .descendant(of: window, matching: find.text(words))
                .hitTestable(),
            findsOneWidget,
            reason: words);
      }
    });
  }

  testWidgets('large letters: the totals of the window are whole', (t) async {
    final window = await _openInvoice(t, const Size(390, 844), 1.3);
    for (final sum in ['PKR 20,041,900', 'PKR 500,000', 'PKR 19,541,900']) {
      final all = find.descendant(of: window, matching: find.text(sum));
      expect(all, findsWidgets, reason: sum);
      for (var i = 0; i < all.evaluate().length; i++) {
        expect(_whole(t, all.at(i)), isTrue, reason: sum);
      }
    }
  });

  testWidgets('large letters: the sums of the list are whole', (t) async {
    await _pump(t, const Size(1366, 900), 1.3, const AdminInvoicesSection());
    for (final sum in ['Rs 20,041,900', 'Rs 500,000', 'Rs 19,541,900']) {
      final all = find.text(sum);
      expect(all, findsWidgets, reason: sum);
      for (var i = 0; i < all.evaluate().length; i++) {
        expect(_whole(t, all.at(i)), isTrue, reason: sum);
      }
    }
  });

  testWidgets('large letters: a headline figure is whole', (t) async {
    await _pump(
        t,
        const Size(360, 640),
        1.3,
        const Padding(
          padding: EdgeInsets.all(16),
          child: KpiStrip(tiles: [
            KpiTile('Amount posted', 'Rs 1,234,567,890', 'Posted entries only',
                Icons.payments_outlined),
          ]),
        ));
    expect(_whole(t, find.text('Rs 1,234,567,890')), isTrue);
    expect(t.getRect(find.text('Rs 1,234,567,890')).right, lessThan(360));
  });
}
