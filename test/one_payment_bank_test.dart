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
import 'package:mavensfly/data/models/cms_models.dart' show InvoiceDoc;
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_reconcile.dart';
import 'package:mavensfly/features/admin/widgets/payment_tags.dart';
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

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

/// Entries of money of [party], put into the ledger as the windows post them;
/// [named]: each with the id of its invoice, which the rules look up. [day]:
/// the day of the invoices, as their numbers have it.
void _paid(
  Party party,
  List<num> parts, {
  required VoucherType voucher,
  required String number,
  required String Function(int) words,
  bool named = false,
  String day = '261220',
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
        invoiceId: named ? 'invoice-${i + 1}' : null,
        refNo: received ? 'MF-RCP-$day-${_four(i + 1)}' : number,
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
          // On a phone the number stands on a line of its own.
          startsWith(size == phone ? 'Invoice | $kNoorB' : 'Invoice · $kNoorB'),
        );
        await press(t, find.text('Close').last);
        await t.tapAt(t.getTopLeft(key('bank-move-0')) + const Offset(24, 14));
        await settle(t);
        final window = wordsOf(t, key('payment-entry-dialog'));
        expect(window, startsWith('Payment | $kNoorPaid'));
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

  // ── a line that is not all of its payment ───────────────────────────────

  const part = 'Part of a payment of Rs 200,000';

  testWidgets('an invoice that went to another agent with its money: in the '
      'accounts of our customers the lines say of how much they are a part; '
      'the bank has the one deposit', (t) async {
    await FakeServer().run(
      () async => t.runAsync(() => moveNoorInvoice(kNoorC, gill)),
    );
    for (final (id, pkr) in [('ar', '126,130'), ('ar_agents', '73,870')]) {
      await onScreen(t, const ChartOfAccountsScreen(), laptop, () async {
        await press(t, key('account-row-$id'));
        final paid = [
          for (final r in _table(t))
            if (r[1].contains('Customer Receipt')) r,
        ].single;
        expect(paid[3], pkr);
        expect(paid[1], contains('Customer Receipt — $part · '));
      });
    }
    await onScreen(t, const BankCashScreen(), laptop, () async {
      await press(t, key('bank-account-bank'));
      expect(_table(t).single[2], '200,000');
      expect(find.textContaining('Part of a payment'), findsNothing);
    });
  });

  for (final (where, size) in [('laptop', laptop), ('phone', phone)]) {
    testWidgets('$where: a part that was corrected to another day: Bank & '
        'Cash, the account\'s window and the Bank Book say of how much the '
        'two lines are a part', (t) async {
      final last = noorReceipts().firstWhere((r) => r.amountPkr == 73870);
      store.docs['finTxns/${last.id}']!['date'] = _today
          .subtract(const Duration(days: 1))
          .toUtc()
          .toIso8601String();
      await onScreen(t, const BankCashScreen(), size, () async {
        await press(t, key('bank-account-bank'));
        final rows = _table(t);
        expect([for (final r in rows) r[2]], ['73,870', '126,130']);
        for (final row in rows) {
          expect(row[1], contains(part));
        }
        await press(t, find.text('Close').last);
        for (final (i, pkr) in [(0, '126,130'), (1, '73,870')]) {
          await t.scrollUntilVisible(
            key('bank-move-$i'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await settle(t, 2);
          expect(
            wordsOf(t, key('bank-move-$i')),
            allOf(contains(part), contains(pkr)),
          );
        }
      });
      await onScreen(t, const FinanceReportsScreen(), size, () async {
        await press(t, find.text('Bank Book'));
        await press(t, find.text('Save'));
        final rows = _table(t);
        expect(rows, hasLength(3));
        for (final row in rows.take(2)) {
          expect(row[2], contains(part));
        }
        expect(rows.last, ['TOTAL', '', '', '200,000', '0']);
      });
    });
  }

  testWidgets('a customer whose payment is of two days: each line of his '
      'ledger window says of how much it is a part, on his paper too', (
    t,
  ) async {
    const lena = Party(id: 'CU7', name: 'Lena Farooq', type: 'customer');
    store.docs['parties/CU7'] = {...lena.toMap()};
    const number = 'MF-CRV-261223-101010';
    _paid(
      lena,
      [15250, 73870],
      voucher: VoucherType.receipt,
      number: number,
      words: (n) =>
          'Payment received against MF-INV-261219-000$n — Lena Farooq '
          'via Cash · Receipt $number',
      day: '261219',
    );
    store.docs['finTxns/$number-1']!['date'] = _today
        .subtract(const Duration(days: 1))
        .toUtc()
        .toIso8601String();
    await onScreen(
      t,
      const FinPartiesScreen(type: 'customer'),
      laptop,
      () async {
        await press(t, find.text('Lena Farooq').first);
        final rows = _table(t);
        expect([for (final r in rows) r[2]], ['-15,250', '-73,870']);
        for (final row in rows) {
          expect(
            row[1],
            contains('Customer Receipt — Part of a payment of Rs 89,120 · '),
          );
        }
        final sheet = readXlsxRows(
          await _fileOf(
            t,
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.text('Excel'),
            ),
          ),
        );
        expect(
          [
            for (final r in sheet)
              if (r.join().contains('Part of a payment of Rs 89,120')) r,
          ],
          hasLength(2),
        );
      },
    );
  });

  // ── the reconciliation ──────────────────────────────────────────────────

  Finder box(int i) => key('reconcile-$i');
  bool? ticked(WidgetTester t, int i) => t
      .widget<Checkbox>(
        find.descendant(of: box(i), matching: find.byType(Checkbox)),
      )
      .value;
  Set<bool> inBooks() => {for (final r in noorReceipts()) r.reconciled};
  List<String> logs() => [
    for (final e in store.col('activity'))
      if ('${e.value['summary']}'.startsWith('Reconcile'))
        '${e.value['summary']}',
  ];

  Future<void> reconcile(
    WidgetTester t,
    Size size,
    Future<void> Function() body,
  ) => onScreen(t, const BankReconcileScreen(), size, () async {
    await press(t, find.byType(SearchPickerField));
    await press(t, find.text('Bank Account').last);
    store.writes.clear();
    await body();
  });

  for (final (where, size) in [('laptop', laptop), ('phone', phone)]) {
    testWidgets('$where: the bank\'s one deposit is one tick; it ticks all '
        'three entries together, and the account is reconciled', (t) async {
      await reconcile(t, size, () async {
        expect(find.byType(CheckboxListTile), findsOneWidget);
        final said = wordsOf(t, box(0));
        expect(said, contains(kNoorPaid));
        expect(said, contains('+PKR 200,000'));
        expect(said, contains('Payment received — Al Noor Travels'));
        expect(_tagsIn(t, box(0)), _tags);
        expect(ticked(t, 0), isFalse);
        expect(wordsOf(t), contains('BOOK BALANCE | PKR 200,000'));
        expect(wordsOf(t), contains('CLEARED BALANCE | PKR 0'));

        await t.enterText(find.byType(TextField).last, '200,000');
        await settle(t);
        expect(wordsOf(t), contains('DIFFERENCE | PKR 200,000'));
        expect(find.text('RECONCILED'), findsNothing);

        await press(
          t,
          find.descendant(of: box(0), matching: find.byType(Checkbox)),
        );
        expect(inBooks(), {true});
        expect(ticked(t, 0), isTrue);
        expect(wordsOf(t), contains('CLEARED BALANCE | PKR 200,000'));
        expect(wordsOf(t), contains('DIFFERENCE | PKR 0'));
        expect(find.text('RECONCILED'), findsOneWidget);
        expect(logs(), ['Reconcile $kNoorPaid (3 entries)']);

        await press(
          t,
          find.descendant(of: box(0), matching: find.byType(Checkbox)),
        );
        expect(inBooks(), {false});
        expect(ticked(t, 0), isFalse);
      });
    });
  }

  testWidgets('a payment of which one part was ticked before: half ticked, its '
      'figures as they were, and a press ticks the rest', (t) async {
    final before = noorReceipts().firstWhere((r) => r.amountPkr == 15250);
    store.docs['finTxns/${before.id}']!['reconciled'] = true;
    await reconcile(t, laptop, () async {
      expect(ticked(t, 0), isNull);
      expect(wordsOf(t), contains('CLEARED BALANCE | PKR 15,250'));
      expect(
        wordsOf(t, box(0)),
        contains(
          'Ticked so far: PKR 15,250 of PKR 200,000. Press to tick the rest.',
        ),
      );
      await press(
        t,
        find.descendant(of: box(0), matching: find.byType(Checkbox)),
      );
      expect(inBooks(), {true});
      expect(ticked(t, 0), isTrue);
      expect(store.writes, isNot(contains('finTxns/${before.id}')));
      expect(logs(), ['Reconcile $kNoorPaid (2 entries)']);
      expect(find.textContaining('Ticked so far'), findsNothing);
    });
  });

  testWidgets('all of it or none: when one part cannot be written, no part is '
      'ticked, and it is said', (t) async {
    final last = noorReceipts().last;
    await reconcile(t, laptop, () async {
      store.writeFails = (path) => path == 'finTxns/${last.id}';
      await press(
        t,
        find.descendant(of: box(0), matching: find.byType(Checkbox)),
      );
      expect(inBooks(), {false});
      expect(ticked(t, 0), isFalse);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(logs(), isEmpty);
    });
  });

  testWidgets('the tick stands when only its note in the activity log fails', (
    t,
  ) async {
    await reconcile(t, laptop, () async {
      store.writeFails = (path) => path.startsWith('activity/');
      await press(
        t,
        find.descendant(of: box(0), matching: find.byType(Checkbox)),
      );
      expect(inBooks(), {true});
      expect(find.byType(SnackBar), findsNothing);
    });
  });

  testWidgets('a payment over forty invoices: in one write; where the database '
      'refuses so many at once, in steps; refused on the way, none of it is '
      'ticked; and when the connection goes in between it stands half ticked, '
      'says so, and the next press ticks the rest', (t) async {
    const lena = Party(id: 'CU7', name: 'Lena Farooq', type: 'customer');
    store.docs['parties/CU7'] = {...lena.toMap()};
    const number = 'MF-CRV-261223-090909';
    _paid(
      lena,
      [for (var i = 0; i < 40; i++) 1000],
      voucher: VoucherType.receipt,
      number: number,
      words: (n) =>
          'Payment received against MF-INV-261220-${_four(n)} — Lena '
          'Farooq via Cash · Receipt $number',
      named: true,
    );
    int done() => [
      for (final e in txns())
        if (e.id.startsWith(number) && e.reconciled) e,
    ].length;
    final steps = <int>[];
    // The database looks up no more than so many invoices in one write.
    void takesFifteen({String? never}) {
      var reading = false;
      var inOne = 0;
      store.onRead = (_) {
        reading = true;
        inOne = 0;
      };
      store.denied = (path) {
        if (reading) {
          reading = false;
          return false;
        }
        if (!path.startsWith('finTxns/')) return false;
        if (path != 'finTxns/$never' && ++inOne <= 15) return false;
        inOne = 0;
        return true;
      };
    }

    await reconcile(t, laptop, () async {
      final at = [0, 1].firstWhere((i) => wordsOf(t, box(i)).contains(number));
      Future<void> tick() async {
        steps.clear();
        await press(
          t,
          find.descendant(of: box(at), matching: find.byType(Checkbox)),
        );
        await settle(t, 40);
      }

      store.answerLost = (paths, _) {
        steps.add(paths.where((p) => p.startsWith('finTxns/')).length);
        return false;
      };
      await tick();
      expect(done(), 40);
      expect(steps.first, 40, reason: 'all of it or none');
      await tick();
      expect(done(), 0);

      takesFifteen();
      await tick();
      expect(done(), 40);
      expect(steps, everyElement(lessThanOrEqualTo(15)));
      expect(ticked(t, at), isTrue);
      expect(find.byType(SnackBar), findsNothing);
      await tick();
      expect(done(), 0);

      // One part the database will not have: the steps before it are taken
      // back, and none of the payment is ticked.
      takesFifteen(never: '$number-31');
      await tick();
      expect(done(), 0, reason: 'all of it or none, in steps too');
      expect(ticked(t, at), isFalse);
      expect(find.byType(SnackBar), findsOneWidget);
      await t.pump(const Duration(seconds: 10));
      await settle(t);

      takesFifteen();
      store.writeFails = (path) => path == 'finTxns/$number-31';
      await tick();
      final half = done();
      expect(half, inExclusiveRange(0, 40));
      expect(ticked(t, at), isNull);
      expect(
        wordsOf(t, find.byType(SnackBar)),
        contains('$half of the 40 lines of $number are done'),
      );
      store.writeFails = null;
      await tick();
      expect(done(), 40);
      expect(ticked(t, at), isTrue);
    });
  });

  // An invoice's department is corrected after it was paid. Its receipt stood on
  // the old one, the database refuses any change of such an entry, and that one
  // part refused the tick of the whole deposit, to everybody, the CEO too.
  group('an invoice whose department was corrected', () {
    Map<num, String?> depts() => {
      for (final r in noorReceipts()) r.amountPkr: r.dept,
    };

    test('takes its receipts along when it is saved', () async {
      await FakeServer().run(() async {
        store.rules = ledgerRules;
        final before = {for (final t in txns()) t.id: t.toMap()};
        final saved = await resave(noorIds[kNoorB]!, {'dept': 'visas'});
        expect(saved.ledgerPosted, isTrue, reason: saved.reason);
        expect(depts(), {15250: 'umrah', 110880: 'visas', 73870: 'umrah'});
        // The department and nothing else, on that receipt and nothing else.
        for (final t in txns()) {
          if (t.voucher != VoucherType.receipt) continue;
          expect(
            {...t.toMap(), 'dept': ''},
            {...before[t.id]!, 'dept': ''},
            reason: t.refNo,
          );
        }
        expect(bank(), 200000);
        expect(partyBalance(alNoor, txns()), 16130);
      });
    });

    test('but for one of a closed month, which stays as it is', () async {
      await FakeServer().run(() async {
        final old = noorReceipts().firstWhere((r) => r.amountPkr == 110880);
        store.docs['finTxns/${old.id}']!['date'] = '2026-11-20T05:00:00.000Z';
        store.docs['settings/books'] = {
          'closedUntilIso': '2026-12-01T00:00:00.000Z',
        };
        store.rules = ledgerRules;
        // A vendor's bill for the rooms of that invoice, of this month.
        oweRooms(kNoorB, 90000, 1);
        await resave(noorIds[kNoorB]!, {'dept': 'visas'});
        expect(depts()[110880], 'umrah');
        expect(live(roomsBill(kNoorB)).single.dept, 'visas');
      });
    });

    testWidgets('and one that stayed behind before that: the one press on the '
        'deposit ticks all of it, and the receipt follows its invoice', (
      t,
    ) async {
      store.docs['invoices/${noorIds[kNoorB]}']!['dept'] = 'visas';
      store.rules = ledgerRules;
      await reconcile(t, laptop, () async {
        await press(
          t,
          find.descendant(of: box(0), matching: find.byType(Checkbox)),
        );
        expect(find.byType(SnackBar), findsNothing);
        expect(inBooks(), {true});
        expect(depts(), {15250: 'umrah', 110880: 'visas', 73870: 'umrah'});
        expect(wordsOf(t), contains('CLEARED BALANCE | PKR 200,000'));
        await press(
          t,
          find.descendant(of: box(0), matching: find.byType(Checkbox)),
        );
        expect(inBooks(), {false});
      });
    });

    testWidgets('by a login that works as Accounts and may not see that '
        'invoice: its sale says the department', (t) async {
      final id = noorIds[kNoorB]!;
      store.docs['invoices/$id']!['dept'] = 'visas';
      for (final e in store.col('finTxns')) {
        if (e.value['invoiceId'] == id && e.value['voucher'] == 'sale') {
          e.value['dept'] = 'visas';
        }
      }
      store.rules = ledgerRules;
      await reconcile(t, laptop, () async {
        store.denied = (path) => path == 'invoices/$id';
        await press(
          t,
          find.descendant(of: box(0), matching: find.byType(Checkbox)),
        );
        expect(find.byType(SnackBar), findsNothing);
        expect(inBooks(), {true});
        expect(depts(), {15250: 'umrah', 110880: 'visas', 73870: 'umrah'});
      });
    });

    testWidgets('also where the screens do not hold that invoice, and for a '
        'receipt that stands alone', (t) async {
      store.docs['invoices/${noorIds[kNoorB]}']!['dept'] = 'visas';
      store.rules = ledgerRules;
      windowSize(t, laptop);
      await FakeServer().run(() async {
        await t.runAsync(() async {
          final all = noorReceipts();
          // The other two are voided: one receipt is left of the payment.
          for (final r in all.where((r) => r.amountPkr != 110880)) {
            store.docs['finTxns/${r.id}']!['voided'] = true;
          }
        });
        await t.pumpWidget(
          consoleWindows(
            const BankReconcileScreen(),
            me: ceo,
            recent: (d) => d.number != kNoorB,
          ),
        );
        await settle(t);
        await press(t, find.byType(SearchPickerField));
        await press(t, find.text('Bank Account').last);
        await press(
          t,
          find.descendant(of: box(0), matching: find.byType(Checkbox)),
        );
        expect(find.byType(SnackBar), findsNothing);
        expect(depts(), {110880: 'visas'});
        expect(inBooks(), {true});
        await t.pump(const Duration(seconds: 30));
        await t.pumpWidget(const SizedBox());
      });
    });
  });

  /// A payment of Lena Farooq over nine invoices, Rs 112,500 in all.
  void lenaPays() {
    const lena = Party(id: 'CU7', name: 'Lena Farooq', type: 'customer');
    store.docs['parties/CU7'] = {...lena.toMap()};
    _paid(
      lena,
      [for (var i = 0; i < 9; i++) 12500],
      voucher: VoucherType.receipt,
      number: 'MF-CRV-261223-101010',
      words: (n) =>
          'Payment received against MF-INV-261219-${_four(n)} — Lena '
          'Farooq via Cash · Receipt MF-CRV-261223-101010',
      day: '261219',
    );
  }

  for (final (where, size) in [('laptop', laptop), ('phone', phone)]) {
    testWidgets('$where: "+ 6 more" opens the payment with all of its '
        'invoices, and ticks nothing', (t) async {
      lenaPays();
      await reconcile(t, size, () async {
        final more = find.text('+ 6 more');
        for (var i = 0; i < 12 && more.evaluate().isEmpty; i++) {
          await t.drag(find.byType(ListView).last, const Offset(0, -200));
          await settle(t, 2);
        }
        await press(t, more);
        final window = wordsOf(t, key('payment-entry-dialog'));
        expect(window, contains('Rs 112,500'));
        for (var n = 1; n <= 9; n++) {
          expect(window, contains('MF-INV-261219-${_four(n)}'));
        }
        expect(txns().where((x) => x.reconciled), isEmpty);
        await press(t, find.text('Close').last);
        expect(txns().where((x) => x.reconciled), isEmpty);
      });
    });
  }

  for (final (gain, rate, bank, why) in [
    (true, 76, '30,400', 'PKR 30,000, and PKR 400 exchange gain.'),
    (false, 74, '29,600', 'PKR 30,000, less PKR 400 exchange loss.'),
  ]) {
    testWidgets('riyals on an invoice at 75, received at $rate: the bank has '
        'one deposit of PKR $bank, and so has the list; one press ticks both '
        'entries', (t) async {
      store.docs['invoices/inv1'] = const InvoiceDoc(
        number: kInv,
        partyType: 'b2b',
        agentId: 'AG1',
        customerName: 'Gill Travel',
        phone: '0300-7777777',
        dept: 'umrah',
        items: [],
      ).toMap();
      receivedInRiyals(1, 400);
      final difference = store.docs['finTxns/fxd_inv1_1']!;
      if (!gain) {
        difference['debitAccountId'] = 'fx_loss';
        difference['creditAccountId'] = 'bank';
      }
      Map<String, dynamic> receipt() => store.docs['finTxns/rcp_inv1_1']!;
      Set<Object?> both() => {
        receipt()['reconciled'],
        store.docs['finTxns/fxd_inv1_1']!['reconciled'],
      };
      await reconcile(t, laptop, () async {
        expect(find.byType(CheckboxListTile), findsNWidgets(2));
        final said = wordsOf(t, box(1));
        expect(said, contains('$kRcp-F1'));
        expect(said, contains('+PKR $bank'));
        expect(said, contains(why));
        final tick = find.descendant(
          of: box(1),
          matching: find.byType(Checkbox),
        );
        await press(t, tick);
        expect(both(), {true});
        expect(wordsOf(t), contains('CLEARED BALANCE | PKR $bank'));
        expect(logs(), ['Reconcile $kRcp-F1 (2 entries)']);
        await press(t, tick);
        expect(both(), {false});

        // The receipt alone was ticked before the two were one line.
        await t.runAsync(
          () => repo.saveDoc('finTxns', 'rcp_inv1_1', {'reconciled': true}),
        );
        await settle(t);
        expect(ticked(t, 1), isNull);
        expect(
          wordsOf(t, box(1)),
          contains(
            '${gain ? 'Ticked so far: PKR 30,000 of PKR 30,400.' : 'Ticked in part.'} '
            'Press to tick the rest.',
          ),
        );
        await press(t, tick);
        expect(both(), {true});
      });
    });
  }

  testWidgets('a payment of which one part is approved: the line says of how '
      'much it is a part, and what waits', (t) async {
    for (final r in noorReceipts().skip(1)) {
      store.docs['finTxns/${r.id}']!['approved'] = false;
    }
    await reconcile(t, laptop, () async {
      final said = wordsOf(t, box(0));
      expect(said, contains('+PKR 15,250'));
      expect(
        said,
        contains(
          'Part of a payment of PKR 200,000: PKR 184,750 waits for approval.',
        ),
      );
      // Approved, it is the one deposit again.
      for (final r in noorReceipts()) {
        store.docs['finTxns/${r.id}']!['approved'] = true;
      }
      await t.runAsync(
        () => repo.saveDoc('finTxns', noorReceipts().first.id, {
          'approved': true,
        }),
      );
      await settle(t);
      expect(wordsOf(t, box(0)), contains('+PKR 200,000'));
      expect(find.textContaining('Part of a payment'), findsNothing);
    });
  });

  testWidgets('a payment of which one part was corrected to another day: both '
      'lines say of how much they are a part', (t) async {
    final part = noorReceipts().firstWhere((r) => r.amountPkr == 73870);
    store.docs['finTxns/${part.id}']!['date'] = _today
        .subtract(const Duration(days: 1))
        .toUtc()
        .toIso8601String();
    await reconcile(t, laptop, () async {
      for (final (i, pkr) in [(0, '126,130'), (1, '73,870')]) {
        final said = wordsOf(t, box(i));
        expect(said, contains('+PKR $pkr'));
        expect(said, contains('Part of a payment of PKR 200,000.'));
      }
    });
  });

  testWidgets('phone: in the window of the account an invoice and its amount '
      'stand under each other, no point left hanging', (t) async {
    await onScreen(t, const BankCashScreen(), phone, () async {
      await press(t, key('bank-account-bank'));
      final cell = _table(t).single[1].split('\n');
      expect(cell.first, kNoorPaid);
      expect(cell.skip(2), [
        kNoorA, '    15,250', //
        kNoorB, '    110,880',
        kNoorC, '    73,870',
      ]);
    });
  });

  testWidgets('an entry of a closed month is not ticked, and it is said why, '
      'to the CEO too', (t) async {
    store.docs['settings/books'] = {
      'closedUntilIso': _today
          .add(const Duration(days: 1))
          .toUtc()
          .toIso8601String(),
    };
    store.rules = ledgerRules;
    await reconcile(t, laptop, () async {
      await press(
        t,
        find.descendant(of: box(0), matching: find.byType(Checkbox)),
      );
      expect(inBooks(), {false});
      final said = wordsOf(t, find.byType(SnackBar));
      expect(said, contains('is closed'));
      expect(said, isNot(contains('permission')));
      expect(logs(), isEmpty);
    });
  });

  testWidgets('a plain entry is ticked as it always was, and a transfer out of '
      'the account goes out', (t) async {
    put(
      'plain',
      FinTxn(
        voucher: VoucherType.transfer,
        date: _today.subtract(const Duration(days: 1)),
        debitAccountId: 'cash',
        creditAccountId: 'bank',
        amountPkr: 5000,
        refNo: 'MF-VCH-9',
        description: 'Cash for the counter',
      ),
    );
    await reconcile(t, laptop, () async {
      final said = wordsOf(t, box(1));
      expect(said, contains('MF-VCH-9'));
      expect(said, contains('Cash for the counter'));
      expect(said, contains('−PKR 5,000'));
      expect(_tagsIn(t, box(1)), isEmpty);
      expect(wordsOf(t), contains('BOOK BALANCE | PKR 195,000'));
      await press(
        t,
        find.descendant(of: box(1), matching: find.byType(Checkbox)),
      );
      expect(voucher('plain')['reconciled'], isTrue);
      expect(inBooks(), {false});
      expect(wordsOf(t), contains('CLEARED BALANCE | PKR -5,000'));
      expect(logs(), ['Reconcile MF-VCH-9']);
    });
  });
}
