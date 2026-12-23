// One payment is one line where Accounts looks at the bank (owner, 23 Dec
// 2026): Bank & Cash, an account's own ledger window, the Cash Book and the
// Bank Book, and the reconciliation, where the bank's paper has ONE deposit of
// Rs 200,000 to tick.
//
// The console's real screens and its real repository on the in-memory
// database (support/one_payment.dart has the story).
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/file_ready_sheet.dart';
import 'package:mavensfly/core/utils/export/xlsx_read.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/widgets/payment_tags.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/one_payment.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';
import 'support/statement_bench.dart' show loadPaper;

/// The invoices of the payment, as they read inside it.
const _tags = ['$kNoorA · 15,250', '$kNoorB · 110,880', '$kNoorC · 73,870'];

final _now = DateTime.now();
final _today = DateTime(_now.year, _now.month, _now.day);

/// A browser that keeps every downloaded file.
class _Files extends FileHandOver {
  final got = <String, Uint8List>{};
  @override
  bool get needsFreshTap => false;
  @override
  bool get isHomeScreenApp => false;
  @override
  Future<void> download(Uint8List bytes, String name, String mime) async =>
      got[name] = bytes;
}

late _Files _files;

/// Presses [button] and answers the one file it hands over.
Future<Uint8List> _fileOf(WidgetTester t, Finder button) async {
  _files.got.clear();
  await t.tap(button);
  for (var i = 0; i < 400 && _files.got.isEmpty; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await t.pump(const Duration(milliseconds: 20));
  }
  await settle(t);
  return _files.got.values.single;
}

/// What the tags in [of] say, in order.
List<String> _tagsIn(WidgetTester t, Finder of) => [
  for (final e
      in find
          .descendant(
            of: find.descendant(of: of, matching: find.byType(PaymentTags)),
            matching: find.byType(Text),
          )
          .evaluate())
    (e.widget as Text).data ?? '',
];

/// The rows of the plain table of a report or a ledger window.
List<List<String>> _table(WidgetTester t) => [
  for (final row in t.widget<Table>(key('report-table')).children.skip(1))
    [
      for (final cell in row.children)
        ((cell as Padding).child as ConstrainedBox).child is Text
            ? ((cell.child as ConstrainedBox).child as Text).data ?? ''
            : '',
    ],
];

String _four(int n) => '$n'.padLeft(4, '0');

/// An amount of a sheet, whether it is a number there or words.
num _amount(String cell) => num.parse(cell.replaceAll(',', ''));

/// Entries of money of [party], put into the ledger as the windows post them.
void _paid(
  Party party,
  List<num> parts, {
  required VoucherType voucher,
  required String number,
  required String Function(int) words,
}) {
  for (final (i, pkr) in parts.indexed) {
    final received = voucher == VoucherType.receipt;
    put(
      '$number-${i + 1}',
      FinTxn(
        voucher: voucher,
        date: _today,
        debitAccountId: received ? 'bank' : 'ap',
        creditAccountId: received ? 'ar' : 'bank',
        amountPkr: pkr,
        partyId: party.id,
        refNo: received ? 'MF-RCP-261220-${_four(i + 1)}' : number,
        payGroup: received ? '' : number,
        description: words(i + 1),
        createdBy: 'accounts@example.test',
        createdAt: _today.add(Duration(milliseconds: i)),
      ),
    );
  }
}

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
    await loadPaper();
  });
  setUp(() async {
    fileHandOver = _files = _Files();
    await seedExample();
    await payExample(paidAt: _today);
  });
  tearDown(() => fileHandOver = const FileHandOver());

  Future<void> onScreen(
    WidgetTester t,
    Widget screen,
    Size size,
    Future<void> Function() body,
  ) async {
    windowSize(t, size);
    await FakeServer().run(() async {
      await t.pumpWidget(consoleWindows(screen, me: ceo));
      await settle(t);
      await body();
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 30));
      await t.pumpWidget(const SizedBox());
    });
  }

  // ── Bank & Cash ─────────────────────────────────────────────────────────

  for (final (where, size) in [
    ('laptop', laptop),
    ('laptop beside its menu', const Size(1118, 900)),
    ('phone', phone),
  ]) {
    testWidgets('$where: Recent movements has the one deposit of Rs 200,000 '
        'with its three invoices', (t) async {
      await onScreen(t, const BankCashScreen(), size, () async {
        await t.scrollUntilVisible(
          key('bank-move-0'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await settle(t, 2);
        final said = wordsOf(t, key('bank-move-0'));
        expect(said, contains('200,000'));
        expect(said, contains('Payment received — Al Noor Travels'));
        expect(_tagsIn(t, key('bank-move-0')), _tags);
        expect(key('bank-move-1'), findsNothing);
        // The figures over it are what they were.
        expect(bank(), 200000);

        await press(t, key('payment-tag-$kNoorB'));
        expect(
          wordsOf(t, find.byType(AlertDialog)),
          startsWith('Invoice $kNoorB'),
        );
        await press(t, find.text('Close').last);
        await t.tapAt(t.getTopLeft(key('bank-move-0')) + const Offset(24, 14));
        await settle(t);
        final window = wordsOf(t, key('payment-entry-dialog'));
        expect(window, startsWith('Payment'));
        expect(window, contains(kNoorPaid));
        expect(window, contains('Rs 200,000'));
      });
    });
  }

  testWidgets('a payment is one of the fifteen: fourteen others stand under '
      'it', (t) async {
    for (var i = 1; i <= 16; i++) {
      put(
        'other$i',
        FinTxn(
          voucher: VoucherType.expense,
          date: _today.subtract(Duration(days: i)),
          debitAccountId: 'rent',
          creditAccountId: 'cash',
          amountPkr: 1000 + i,
          refNo: 'MF-VCH-$i',
          description: 'Tea $i',
        ),
      );
    }
    await onScreen(t, const BankCashScreen(), const Size(1366, 3000), () async {
      expect(wordsOf(t, key('bank-move-0')), contains('200,000'));
      expect(wordsOf(t, key('bank-move-14')), contains('Tea 14'));
      expect(key('bank-move-15'), findsNothing);
      // A plain entry opens too.
      await press(t, key('bank-move-1'));
      expect(wordsOf(t, find.byType(AlertDialog)), contains('MF-VCH-1'));
    });
  });

  testWidgets('the window of the account: one deposit, its invoices in words, '
      'and Excel the same', (t) async {
    await onScreen(t, const BankCashScreen(), laptop, () async {
      await press(t, key('bank-account-bank'));
      final [row] = _table(t);
      expect(row[2], '200,000');
      expect(row[4], '200,000');
      expect(row[1].split('\n'), [
        kNoorPaid,
        'Customer Receipt — Payment received — Al Noor Travels via Bank '
            'Transfer · Ref: 554821 · Paid by Kamran',
        ..._tags,
      ]);
      final rows = readXlsxRows(
        await _fileOf(
          t,
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Excel'),
          ),
        ),
      );
      final line = rows.singleWhere((r) => r.join().contains(kNoorPaid));
      expect(_amount(line[2]), 200000);
      expect(line[1], contains(_tags.join('  ·  ')));
    });
  });

  testWidgets('the Bank Book: the deposit once, and the total is what it was', (
    t,
  ) async {
    await onScreen(t, const FinanceReportsScreen(), laptop, () async {
      await press(t, find.text('Bank Book'));
      await press(t, find.text('Save'));
      final [row, total] = _table(t);
      expect(row[1], 'Bank Account');
      expect(row[2].split('\n'), [
        kNoorPaid,
        'Customer Receipt — Payment received — Al Noor Travels via Bank '
            'Transfer · Ref: 554821 · Paid by Kamran',
        ..._tags,
      ]);
      expect(row[3], '200,000');
      expect(total, ['TOTAL', '', '', '200,000', '0']);
      expect(find.text('Net movement: Rs 200,000'), findsOneWidget);
    });
  });

  testWidgets('a payment over thirty invoices: all of them named, a dozen to '
      'a row, its money once', (t) async {
    const lena = Party(id: 'CU7', name: 'Lena Farooq', type: 'customer');
    store.docs['parties/CU7'] = {...lena.toMap()};
    _paid(
      lena,
      [for (var i = 0; i < 30; i++) 1000],
      voucher: VoucherType.receipt,
      number: 'MF-CRV-261223-090909',
      words: (n) =>
          'Payment received against MF-INV-261220-${_four(n)} — Lena '
          'Farooq via Cash · Receipt MF-CRV-261223-090909',
    );
    await onScreen(t, const BankCashScreen(), laptop, () async {
      await press(t, key('bank-account-bank'));
      final rows = _table(t);
      expect([for (final r in rows) r[2]], ['200,000', '30,000', '', '']);
      expect(rows.last[4], '');
      expect(rows[1][4], '230,000');
      final said = rows.skip(1).map((r) => r[1]).join('\n');
      for (var n = 1; n <= 30; n++) {
        expect(said, contains('MF-INV-261220-${_four(n)} · 1,000'));
      }
      // The paper takes it.
      final paper = await _fileOf(
        t,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('PDF'),
        ),
      );
      expect(String.fromCharCodes(paper.take(5)), '%PDF-');
    });
  });

  // ── a customer's and a vendor's ledger window ───────────────────────────

  testWidgets('a customer\'s ledger window: his payment once, the balance '
      'after it, and Excel the same', (t) async {
    const lena = Party(id: 'CU7', name: 'Lena Farooq', type: 'customer');
    store.docs['parties/CU7'] = {...lena.toMap()};
    _paid(
      lena,
      [15250, 73870],
      voucher: VoucherType.receipt,
      number: 'MF-CRV-261223-101010',
      words: (n) =>
          'Payment received against MF-INV-261220-000$n — Lena Farooq '
          'via Cash · Receipt MF-CRV-261223-101010',
    );
    await onScreen(
      t,
      const FinPartiesScreen(type: 'customer'),
      laptop,
      () async {
        await press(t, find.text('Lena Farooq').first);
        final [row] = _table(t);
        expect(row[1].split('\n'), [
          'MF-CRV-261223-101010',
          'Customer Receipt — Payment received — Lena Farooq via Cash',
          'MF-INV-261220-0001 · 15,250',
          'MF-INV-261220-0002 · 73,870',
        ]);
        expect(row.skip(2), ['-89,120', '-89,120']);
        final rows = readXlsxRows(
          await _fileOf(
            t,
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.text('Excel'),
            ),
          ),
        );
        expect(
          _amount(rows.singleWhere((r) => r.join().contains('MF-CRV'))[2]),
          -89120,
        );
        expect(partyBalance(lena, txns()), -89120);
      },
    );
  });

  testWidgets('what we paid a vendor for two bills is one line of his ledger '
      'window, on the screen and on his paper', (t) async {
    const rooms = Party(id: 'V1', name: 'Makkah Rooms', type: 'vendor');
    store.docs['parties/V1'] = {...rooms.toMap()};
    _paid(
      rooms,
      [40000, 35000],
      voucher: VoucherType.payment,
      number: 'MF-VPV-261223-1',
      words: (n) =>
          'Payment to Makkah Rooms against MF-BILL-$n · settled · via '
          'Cheque',
    );
    await onScreen(t, const FinPartiesScreen(type: 'vendor'), laptop, () async {
      await press(t, find.text('Makkah Rooms').first);
      final [row] = _table(t);
      const said = [
        'MF-VPV-261223-1',
        'Vendor Payment — Payment to Makkah Rooms · via Cheque',
        'MF-BILL-1 · 40,000',
        'MF-BILL-2 · 35,000',
      ];
      expect(row[1].split('\n'), said);
      expect(row.skip(2), ['-75,000', '-75,000']);
      final rows = readXlsxRows(
        await _fileOf(
          t,
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Excel'),
          ),
        ),
      );
      final line = rows.singleWhere((r) => r.join().contains('MF-VPV'));
      expect(line[1].split('  ·  '), said);
      expect(_amount(line[2]), -75000);
    });
  });
}
