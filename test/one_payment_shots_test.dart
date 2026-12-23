// Pictures of one payment as one line, for the owner to look at: his own
// example with a made-up agent, on the console's real repository over the
// in-memory database, with the console's real fonts.
//
//     MF_SHOTS_DIR=/some/folder flutter test test/one_payment_shots_test.dart
//
// Without the folder the test only proves that nothing runs over its edge.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';
import 'package:mavensfly/features/admin/widgets/payment_tags.dart';

import 'console_windows.dart';
import 'support/desk_statement.dart';
import 'support/gill_ledger.dart';
import 'support/one_payment.dart';
import 'support/shots.dart';
import 'support/signed_in.dart';
import 'support/statement_bench.dart'
    show giveTheBrowserBack, handedOver, loadPaper, standInForTheBrowser;

/// How the payment of the pictures was shared: Rs 200,000 to the rupee.
const _figures = [15252, 110880, 73868];

/// The page beside the console's own menu, as wide as it is on a laptop.
Widget besideTheMenu(Size size, Widget page) => size.width < 900
    ? Padding(padding: const EdgeInsets.all(12), child: page)
    : Row(
        children: [
          const SizedBox(width: 236),
          Expanded(
            child: Padding(padding: const EdgeInsets.all(16), child: page),
          ),
        ],
      );

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
    await loadPaper();
  });
  setUp(standInForTheBrowser);
  tearDown(giveTheBrowserBack);
  tearDownAll(deleteOwnShots);

  for (final (where, size) in [('1366', laptop), ('390', phone)]) {
    for (final dark in [false, true]) {
      final name = '$where${dark ? '-night' : ''}';
      testShots('statement and window, $name', (t) async {
        await FakeServer().run(() async {
          night(dark);
          await t.runAsync(() async {
            await seedExample(first: _figures.first);
            await payExample(
              on: Map.fromIterables([kNoorA, kNoorB, kNoorC], _figures),
            );
          });
          await pumpForShots(
            t,
            consoleWindows(
              besideTheMenu(size, const StatementBody(fixedParty: alNoor)),
            ),
            size,
          );
          await settle(t);
          await shoot(t, 'statement-$name');
          if (size == phone) {
            await t.ensureVisible(key('payment-tag-$kNoorB'));
            await settle(t);
            await shoot(t, 'statement-$name-payment');
          }
          final papers = !dark && size == laptop;
          if (papers) {
            final paper = await handedOver(t, 'Download statement');
            File('${shotsFolder().path}/paper.pdf').writeAsBytesSync(paper);
          }
          final table = t.widget<AppTable<StatementLine>>(
            find.byType(AppTable<StatementLine>),
          );
          table.onOpen!(table.rows.last);
          await settle(t);
          await shoot(t, 'window-$name');
          if (papers) {
            final receipt = await handedOver(t, 'Download receipt');
            File('${shotsFolder().path}/receipt.pdf').writeAsBytesSync(receipt);
          }
          await t.pumpWidget(const SizedBox());
        });
      });
    }
  }

  for (final (where, size) in [('1366', laptop), ('390', phone)]) {
    testShots('what a vendor was paid, $where', (t) async {
      await FakeServer().run(() async {
        await t.runAsync(() async {
          await seedExample();
          await oweAndPayRooms();
        });
        await pumpForShots(
          t,
          consoleWindows(
            besideTheMenu(size, const StatementBody(fixedParty: haramRooms)),
          ),
          size,
        );
        await settle(t);
        if (size == phone) {
          await t.ensureVisible(key('payment-tag-${roomsBill(kNoorB)}'));
          await settle(t);
        }
        await shoot(t, 'vendor-$where');
        final table = t.widget<AppTable<StatementLine>>(
          find.byType(AppTable<StatementLine>),
        );
        table.onOpen!(table.rows.last);
        await settle(t);
        await shoot(t, 'vendor-window-$where');
        if (size == laptop) {
          await press(t, find.text('Close').last);
          final paper = await handedOver(t, 'Download statement');
          File(
            '${shotsFolder().path}/vendor-paper.pdf',
          ).writeAsBytesSync(paper);
        }
        await t.pumpWidget(const SizedBox());
      });
    });

    testShots("the selling desk's statement, $where", (t) async {
      await pumpForShots(t, deskStatement(DeskServer()), size);
      await chooseNoor(t);
      if (size == phone) {
        await t.ensureVisible(find.byType(PaymentTags));
        await settle(t);
      }
      await shoot(t, 'desk-$where');
      if (size == laptop) {
        final paper = await handedOver(t, 'PDF');
        File('${shotsFolder().path}/desk-paper.pdf').writeAsBytesSync(paper);
      }
    });
  }
}
