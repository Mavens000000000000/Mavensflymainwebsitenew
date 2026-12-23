import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/quotation_link.dart';
import 'package:mavensfly/features/admin/quotation/quotation_detail.dart';

import 'support/signed_in.dart';

class _Api implements QuotationLinkApi {
  @override
  Future<List<QuotationVendor>> vendors() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _open(WidgetTester t) async {
  t.view.physicalSize = const Size(1400, 1400);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
      child: MaterialApp(
          home: Scaffold(
              body: CostEntryDialog(
                  quotation: 'MFLY-UMR-2026-0001',
                  lines: const [],
                  api: _Api())))));
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(installSignedIn);

  testWidgets('the quotation cost form offers New vendor under the vendor box',
      (t) async {
    await FakeServer().run(() => _open(t));
    expect(find.byKey(const ValueKey('cost-vendor')), findsOneWidget);
    final button = find.byKey(const ValueKey('cost-new-vendor'));
    expect(button, findsOneWidget);
    expect(find.descendant(of: button, matching: find.text('New vendor')),
        findsOneWidget);
    expect(t.widget<TextButton>(button).onPressed, isNotNull);
  });

  // Only a login that may add a daily rate is sent to the window of them.
  for (final (who, mayAdd, words) in [
    ('a desk', false, 'No daily SAR rate. Type the rate agreed with the '
        'vendor.'),
    ('one who may add it', true, 'No daily SAR rate. Add it in Daily ROE '
        'Management, or type the rate agreed with the vendor.'),
  ]) {
    testWidgets('no daily rate for the cost: $who', (t) async {
      await FakeServer({
        '/admin/fx/rate': {
          'ok': true,
          'missing': true,
          'can': {'manage': mayAdd},
        },
      }).run(() async {
        await _open(t);
        await t.tap(find.byKey(const ValueKey('cost-currency')));
        await t.pumpAndSettle();
        await t.tap(find.text('SAR').last);
        await t.pumpAndSettle();
        expect(find.text(words), findsOneWidget);
      });
    });
  }
}
