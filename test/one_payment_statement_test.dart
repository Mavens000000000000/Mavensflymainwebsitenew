// One payment is one line of the statement (owner, 23 December 2026: "Rs
// 200,000 came in and was shared over three invoices; why does the statement
// show the amounts apart and not one entry of 200,000? How is anybody to
// reconcile that?").
//
// The owner's own example, with the real statement on the console's real
// repository over the in-memory database, at the two sizes the staff work at.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';
import 'package:mavensfly/features/admin/widgets/payment_tags.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/one_payment.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';
import 'support/statement_bench.dart' show footer;

/// The lines the statement shows, as its own table has them.
List<StatementLine> linesOf(WidgetTester t) => t
    .widget<AppTable<StatementLine>>(find.byType(AppTable<StatementLine>))
    .rows;

/// What the tags of the page say, in order.
List<String> tagsOf(WidgetTester t) => [
  for (final e
      in find
          .descendant(of: find.byType(PaymentTags), matching: find.byType(Text))
          .evaluate())
    (e.widget as Text).data ?? '',
];

Future<void> openStatement(
  WidgetTester t,
  Size size, {
  Party party = alNoor,
}) async {
  windowSize(t, size);
  await t.pumpWidget(consoleWindows(StatementBody(fixedParty: party)));
  await settle(t);
}

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  for (final (where, size) in [('laptop', laptop), ('phone', phone)]) {
    testWidgets('$where: three invoices and one payment of Rs 200,000 are '
        'four lines, and Rs 16,130 is left', (t) async {
      await FakeServer().run(() async {
        await t.runAsync(() async {
          await seedExample();
          await payExample();
        });
        await openStatement(t, size);

        expect(
          [for (final l in linesOf(t)) (l.ref, l.debit, l.credit, l.balance)],
          [
            (kNoorA, 15250, 0, 15250),
            (kNoorB, 110880, 0, 126130),
            (kNoorC, 90000, 0, 216130),
            (kNoorPaid, 0, 200000, 16130),
          ],
        );
        // As it stands on the page: the money that came, once, and never cut
        // into the invoices it went on.
        expect(find.text('200,000'), findsOneWidget);
        expect(find.text('73,870'), findsNothing);
        expect(tagsOf(t), [
          '$kNoorA · 15,250',
          '$kNoorB · 110,880',
          '$kNoorC · 73,870',
        ]);
        expect(find.text('3 invoices'), findsOneWidget);
        expect(footer(t, 'RECEIVED'), 'Rs 200,000');
        expect(footer(t, 'CLOSING'), 'Rs 16,130');
        expect(partyBalance(alNoor, txns()), 16130);
        expect(t.takeException(), isNull);
      });
    });
  }
}
