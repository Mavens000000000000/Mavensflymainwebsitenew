// The CEO's "Customers owe us" and "We owe vendors" (release 23 review,
// minor 6): each tile shows its own side of the books. The two figures
// are different and both above zero here, so a swap of the tiles or of
// the sums behind them turns the test red. Made-up accounts only.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/dashboard/ceo_overview.dart';
import 'package:mavensfly/features/admin/uncosted_report.dart';

/// A customer who owes us 12,345,678 and a vendor we owe 876,543.
const _parties = <Party>[
  Party(
    id: 'zz-c',
    name: 'ZZ Customer One',
    type: 'customer',
    openingPkr: 12345678,
  ),
  Party(id: 'zz-v', name: 'ZZ Vendor One', type: 'vendor', openingPkr: 876543),
  // A switched-off account counts for nothing.
  Party(
    id: 'zz-x',
    name: 'ZZ Gone Customer',
    type: 'customer',
    openingPkr: 5000000,
    enabled: false,
  ),
];

void main() {
  test('the figures: customers on one side, vendors on the other', () {
    final f = CeoFigures(
      invoices: const [],
      txns: const [],
      accounts: const [],
      now: DateTime(2026, 12, 22),
      parties: _parties,
    );
    expect(f.receivablePkr, 12345678);
    expect(f.payablePkr, 876543);
  });

  testWidgets('the tiles: "Customers owe us" shows what customers owe, '
      '"We owe vendors" what we owe vendors', (t) async {
    t.view.physicalSize = const Size(1280, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          invoicesProvider.overrideWith((ref) => Stream.value(<InvoiceDoc>[])),
          finTxnsProvider.overrideWith((ref) => Stream.value(<FinTxn>[])),
          finAccountsProvider.overrideWith(
            (ref) => Stream.value(<FinAccount>[]),
          ),
          partiesProvider.overrideWith((ref) => Stream.value(_parties)),
          linkedInvoiceLinesProvider.overrideWithValue(const {}),
        ],
        child: const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: CeoOverview())),
        ),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    String figureOf(String label) {
      final tile = find.byKey(ValueKey('ceo-$label'));
      expect(tile, findsOneWidget);
      final texts = t
          .widgetList<Text>(
            find.descendant(of: tile, matching: find.byType(Text)),
          )
          .map((x) => x.data ?? '')
          .toList();
      return texts.firstWhere(
        (s) => s.startsWith('PKR '),
        orElse: () => 'no figure in $texts',
      );
    }

    expect(figureOf('Customers owe us'), 'PKR 12,345,678');
    expect(figureOf('We owe vendors'), 'PKR 876,543');
    expect(t.takeException(), isNull);
  });
}
