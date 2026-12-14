import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/quotation_link.dart';
import 'package:mavensfly/features/admin/quotation/quotation_detail.dart';

class _Api implements QuotationLinkApi {
  @override
  Future<List<QuotationVendor>> vendors() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('the quotation cost form offers New vendor under the vendor box',
      (t) async {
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
    expect(find.byKey(const ValueKey('cost-vendor')), findsOneWidget);
    final button = find.byKey(const ValueKey('cost-new-vendor'));
    expect(button, findsOneWidget);
    expect(find.descendant(of: button, matching: find.text('New vendor')),
        findsOneWidget);
    expect(t.widget<TextButton>(button).onPressed, isNotNull);
  });
}
