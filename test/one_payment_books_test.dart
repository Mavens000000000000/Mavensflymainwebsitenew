// One payment is one line in our own books (owner, 23 Dec 2026).
//
// An agent sends ONE bank transfer of Rs 200,000 and Accounts shares it over
// three invoices. The bank's paper has one deposit of Rs 200,000. The General
// Ledger of the bank must show that one deposit, with the invoices it went on
// inside it, and come to the same balances as before.
//
// The console's real screen and its real repository on the in-memory database
// (support/one_payment.dart has the story).
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/file_ready_sheet.dart';
import 'package:mavensfly/core/utils/export/ledger_pdf.dart';
import 'package:mavensfly/core/utils/export/xlsx_read.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/general_ledger.dart';
import 'package:mavensfly/features/admin/widgets/payment_tags.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/one_payment.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';
import 'support/statement_bench.dart' show loadPaper, pdfWords;

const _accounts = {
  'bank': FinAccount(
    id: 'bank',
    name: 'Bank Account',
    type: AccountType.asset,
    isCash: true,
  ),
  'ar': FinAccount(
    id: 'ar',
    name: 'Accounts Receivable',
    type: AccountType.asset,
  ),
};

/// The three tags of the payment, as they read.
const _tags = ['$kNoorA · 15,250', '$kNoorB · 110,880', '$kNoorC · 73,870'];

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

Finder _line(int i) => key('gl-row-$i');

/// What a figure over the table says.
String _figure(WidgetTester t, String id) =>
    wordsOf(t, find.byKey(ValueKey<String?>('gl-kpi-$id')));

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
    await loadPaper();
  });
  setUp(() async {
    fileHandOver = _files = _Files();
    await seedExample();
    await payExample();
  });
  tearDown(() => fileHandOver = const FileHandOver());

  // ── the figures ─────────────────────────────────────────────────────────

  test('the bank has ONE deposit of Rs 200,000, as on its own paper', () {
    final r = buildLedger(txns: txns(), accounts: _accounts, accountId: 'bank');
    expect(noorReceipts(), hasLength(3), reason: 'the books keep the parts');
    expect([for (final l in r.lines) l.debit], [200000]);
    expect(r.lines.single.row.number, kNoorPaid);
    expect((r.debit, r.credit, r.closing), (200000, 0, 200000));
  });

  test('the owner\'s own figures: 15,252 and 110,880 and 73,868 are the one '
      'deposit of Rs 200,000', () async {
    await seedExample(first: 15252);
    await payExample(on: {kNoorA: 15252, kNoorB: 110880, kNoorC: 73868});
    for (final (account, side) in [('bank', 200000), ('ar', -200000)]) {
      final last = buildLedger(
        txns: txns(),
        accounts: _accounts,
        accountId: account,
      ).lines.last;
      expect(last.debit - last.credit, side);
      expect(
        [for (final t in last.row.txns) t.amountPkr],
        [15252, 110880, 73868],
      );
    }
    expect(bank(), 200000);
  });

  test('the agent\'s ledger: three invoices, one payment, Rs 16,130 left', () {
    final r = buildPartyLedger(txns: txns(), party: alNoor);
    expect(
      [for (final l in r.lines) (l.row.number, l.debit, l.credit, l.balance)],
      [
        (kNoorA, 15250, 0, 15250),
        (kNoorB, 110880, 0, 126130),
        (kNoorC, 90000, 0, 216130),
        (kNoorPaid, 0, 200000, 16130),
      ],
    );
    expect((r.debit, r.credit, r.closing), (216130, 200000, 16130));
    expect(r.closing, partyBalance(alNoor, txns()));
    // Receivable, the same money on our side.
    final ar = buildLedger(txns: txns(), accounts: _accounts, accountId: 'ar');
    expect(ar.lines.last.credit, 200000);
    expect(ar.closing, 16130);
  });

  test('all accounts: the payment is one entry, and once on each side', () {
    final r = buildLedger(txns: txns(), accounts: _accounts);
    final entries = ledgerEntries(r.lines);
    expect(
      [for (final e in entries) (e.number, e.amountPkr)],
      [(kNoorA, 15250), (kNoorB, 110880), (kNoorC, 90000), (kNoorPaid, 200000)],
    );
    expect(r.lines, hasLength(8));
    expect((r.debit, r.credit), (416130, 416130));
    // Under its invoice each part stands by itself.
    final parts = buildLedger(txns: txns(), accounts: _accounts, parts: true);
    expect(ledgerEntries(parts.lines), hasLength(6));
    expect((parts.debit, parts.credit), (416130, 416130));
  });

  test('whatever of the payment is searched for, the whole of it is found', () {
    for (final q in [
      '200000',
      '200,000',
      'Rs 200,000',
      '15,250',
      '73870',
      kNoorPaid,
      '554821',
      kNoorB,
      kNoorB.replaceFirst('INV', 'RCP'),
      'al noor',
      'kamran',
    ]) {
      final bank = buildLedger(
        txns: txns(),
        accounts: _accounts,
        accountId: 'bank',
        query: q,
        partyNames: const {'AG9': 'Al Noor Travels'},
      );
      expect([for (final l in bank.lines) l.debit], [200000], reason: q);
      expect(bank.closing, 200000);
      final agent = buildPartyLedger(txns: txns(), party: alNoor, query: q);
      expect(agent.lines.last.credit, 200000, reason: q);
      expect(agent.closing, 16130);
    }
    final none = buildLedger(
      txns: txns(),
      accounts: _accounts,
      accountId: 'bank',
      query: '999',
    );
    expect(none.lines, isEmpty);
  });

  test('a deposit between its parts has its own line, and every running '
      'balance is true', () async {
    // The till's receipt of the same day was posted between two parts.
    final [a, b, c] = noorReceipts();
    final other = FinTxn(
      id: 'between',
      voucher: VoucherType.receipt,
      date: a.date,
      debitAccountId: 'bank',
      creditAccountId: 'ar',
      amountPkr: 5000,
      refNo: 'MF-VCH-1',
      description: 'Deposit of another',
    );
    final r = buildLedger(
      txns: [a, other, b, c],
      accounts: _accounts,
      accountId: 'bank',
    );
    expect(
      [for (final l in r.lines) (l.debit, l.balance)],
      [(200000, 200000), (5000, 205000)],
    );
  });

  test('a part that was voided is out of the line, and stands by itself under '
      'Voided and All', () {
    final hit = noorReceipts().firstWhere((t) => t.amountPkr == 73870);
    store.docs['finTxns/${hit.id}']!['voided'] = true;
    List<num> debits(String status) => [
      for (final l in buildLedger(
        txns: txns(),
        accounts: _accounts,
        accountId: 'bank',
        status: status,
      ).lines)
        l.debit,
    ];
    expect(debits('Posted'), [126130]);
    expect(debits('Voided'), [73870]);
    expect(debits('All'), unorderedEquals([126130, 73870]));
  });

  test('a part on another agent\'s account: the bank has the one deposit, each '
      'agent his own part', () {
    final hit = noorReceipts().firstWhere((t) => t.amountPkr == 73870);
    store.docs['finTxns/${hit.id}']!['partyId'] = gill.id;
    final bank = buildLedger(
      txns: txns(),
      accounts: _accounts,
      accountId: 'bank',
    );
    expect([for (final l in bank.lines) l.debit], [200000]);
    final books = ledgerEntries(
      buildLedger(
        txns: txns(),
        accounts: _accounts,
        voucher: VoucherType.receipt,
      ).lines,
    );
    expect(
      [for (final e in books) (e.first.partyId, e.amountPkr)],
      [(alNoor.id, 126130), (gill.id, 73870)],
    );
    expect(
      buildPartyLedger(txns: txns(), party: gill).lines.single.credit,
      73870,
    );
  });

  test('a part that is filed under a sub-head since: every row names the '
      'account its money is on', () {
    final hit = noorReceipts().firstWhere((t) => t.amountPkr == 73870);
    store.docs['finTxns/${hit.id}']!['creditAccountId'] = 'ar_agents';
    final books = buildLedger(
      txns: txns(),
      accounts: _accounts,
      voucher: VoucherType.receipt,
    );
    expect(
      [for (final l in books.lines) (l.accountId, l.debit, l.credit)],
      [
        ('bank', 126130, 0),
        ('ar', 0, 126130),
        ('bank', 73870, 0),
        ('ar_agents', 0, 73870),
      ],
    );
    final bank = buildLedger(
      txns: txns(),
      accounts: _accounts,
      accountId: 'bank',
    );
    expect([for (final l in bank.lines) l.debit], [200000]);
  });

  test('money paid to a vendor for several bills is one withdrawal', () {
    FinTxn bill(int n, num pkr) => FinTxn(
      id: 'MF-VPV-261223-1-$n',
      voucher: VoucherType.payment,
      date: noorPaidOn,
      debitAccountId: 'ap',
      creditAccountId: 'bank',
      amountPkr: pkr,
      partyId: 'V1',
      refNo: 'MF-VPV-261223-1',
      payGroup: 'MF-VPV-261223-1',
      billId: 'b$n',
      description:
          'Payment to Makkah Rooms against MF-BILL-$n · settled · via Cheque',
    );
    final r = buildLedger(
      txns: [...txns(), bill(1, 40000), bill(2, 35000)],
      accounts: _accounts,
      accountId: 'bank',
    );
    expect(
      [for (final l in r.lines) (l.debit, l.credit)],
      [(200000, 0), (0, 75000)],
    );
    expect(r.closing, 125000);
  });

  test('any books: gathered or by their parts, the opening, the totals and the '
      'closing are the same to the rupee', () {
    final random = Random(23);
    T pick<T>(List<T> of) => of[random.nextInt(of.length)];
    for (var round = 0; round < 120; round++) {
      final all = <FinTxn>[
        for (var i = 0; i < 60; i++)
          FinTxn(
            id: 't$i',
            voucher: pick([
              VoucherType.receipt,
              VoucherType.receipt,
              VoucherType.payment,
              VoucherType.sale,
              VoucherType.journal,
            ]),
            date: DateTime(2026, 12, 1 + random.nextInt(6), random.nextInt(24)),
            debitAccountId: pick(['bank', 'bank', 'ar', 'cash']),
            creditAccountId: pick(['ar', 'ar_agents', 'bank', 'sales_umrah']),
            amountPkr: pick([15250, 73870.5, 500, 110880, 99.99]),
            partyId: pick([alNoor.id, alNoor.id, gill.id, null]),
            refNo: 'R$i',
            payGroup: pick(['', 'MF-VPV-1', 'MF-VPV-2']),
            description: pick([
              'Payment received against X — Y via Cash · Receipt MF-CRV-1',
              'Payment received against X — Y via Cash · Receipt MF-CRV-2',
              'A deposit',
            ]),
            createdBy: pick(['a', 'a', 'b']),
            voided: random.nextInt(9) == 0,
            approved: random.nextInt(9) != 0,
          ),
      ];
      num sum(Iterable<num> of) => (of.fold<num>(0, (a, b) => a + b) * 100);
      for (final account in ['', 'bank', 'ar']) {
        for (final status in ['Posted', 'All']) {
          for (final from in [null, DateTime(2026, 12, 3)]) {
            final [one, parts] = [
              for (final parts in [false, true])
                buildLedger(
                  txns: all,
                  accounts: _accounts,
                  accountId: account,
                  status: status,
                  from: from,
                  to: DateTime(2026, 12, 5),
                  parts: parts,
                ),
            ];
            final why = 'round $round, "$account", $status, $from';
            Matcher same(num? v) => v == null ? isNull : closeTo(v, .001);
            expect(one.opening, same(parts.opening), reason: why);
            expect(one.debit, same(parts.debit), reason: why);
            expect(one.credit, same(parts.credit), reason: why);
            expect(one.closing, same(parts.closing), reason: why);
            expect(
              sum(one.lines.map((l) => l.debit - l.credit)),
              closeTo(sum(parts.lines.map((l) => l.debit - l.credit)), .1),
              reason: why,
            );
            expect(
              {
                for (final l in one.lines)
                  for (final t in l.row.txns) '${t.id} ${l.accountId}',
              }.length,
              {
                for (final l in parts.lines) '${l.txn.id} ${l.accountId}',
              }.length,
              reason: 'no entry is left out: $why',
            );
          }
        }
      }
      final [party, own] = [
        buildPartyLedger(txns: all, party: alNoor),
        buildPartyLedger(txns: all, party: alNoor, from: DateTime(2026, 12, 4)),
      ];
      expect(party.closing, closeTo(partyBalance(alNoor, all), .001));
      expect(own.closing, closeTo(partyBalance(alNoor, all), .001));
    }
  });

  test('an account that is settled to the paisa closes at 0, not at a hair '
      'below it', () {
    FinTxn on(int day, num pkr, {bool out = false}) => FinTxn(
      id: 'paisa$day',
      voucher: out ? VoucherType.sale : VoucherType.receipt,
      date: DateTime(2026, 12, day),
      debitAccountId: out ? 'ar' : 'bank',
      creditAccountId: out ? 'bank' : 'ar',
      amountPkr: pkr,
      partyId: alNoor.id,
      createdBy: 'a',
    );
    final paisa = [
      on(1, 15250.3),
      on(2, 10880.4),
      on(3, 26130.7, out: true),
    ];
    final bank = buildLedger(
      txns: paisa,
      accounts: _accounts,
      accountId: 'bank',
    );
    expect(bank.closing, 0);
    expect(bank.lines.last.balance, 0);
    expect(bank.debit, 26130.7);
    final own = buildPartyLedger(
      txns: paisa,
      party: const Party(id: 'CU2', name: 'Al Noor Travels', type: 'agent'),
    );
    expect(own.lines, isEmpty);
    final hers = buildPartyLedger(txns: paisa, party: alNoor);
    expect(hers.closing, alNoor.openingPkr);
    expect(hers.lines.last.balance, alNoor.openingPkr);
  });

  // ── the screen ──────────────────────────────────────────────────────────

  Future<void> onScreen(
    WidgetTester t,
    Size size,
    Future<void> Function() body,
  ) async {
    windowSize(t, size);
    await FakeServer().run(() async {
      await t.pumpWidget(consoleWindows(const GeneralLedgerScreen(), me: ceo));
      await settle(t);
      await body();
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 30));
      await t.pumpWidget(const SizedBox());
    });
  }

  Future<void> choose(WidgetTester t, String box, String name) async {
    await press(t, key(box));
    await press(t, find.text(name).last);
  }

  /// Brings [line] on the screen: the table stands in the page's own list,
  /// which on a phone has not built it yet, and has a list of its own.
  Future<void> show(WidgetTester t, Finder line) async {
    Finder listOf(Finder of) =>
        find.descendant(of: of, matching: find.byType(Scrollable));
    if (key('gl-table').evaluate().isEmpty) {
      await t.scrollUntilVisible(
        key('gl-table'),
        200,
        scrollable: listOf(find.byType(GeneralLedgerScreen)).first,
      );
      await settle(t, 2);
    }
    if (line.evaluate().isEmpty) {
      await t.scrollUntilVisible(
        line,
        120,
        scrollable: listOf(key('gl-table')).last,
      );
    }
    await t.ensureVisible(line);
    await settle(t, 2);
  }

  /// Back to the filters. Not by a drag: one that begins on the table moves
  /// the table's own list.
  Future<void> toTop(WidgetTester t) async {
    t
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(GeneralLedgerScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position
        .jumpTo(0);
    await settle(t, 2);
  }

  for (final (where, size) in [
    ('laptop', laptop),
    ('laptop beside its menu', const Size(1118, 900)),
    ('phone', phone),
  ]) {
    testWidgets('$where: the bank\'s ledger has one line of Rs 200,000 with '
        'the three invoices in it', (t) async {
      await onScreen(t, size, () async {
        await choose(t, 'gl-account', 'Bank Account');
        await show(t, _line(0));
        expect(_line(1), findsNothing);
        final said = wordsOf(t, _line(0));
        expect(said, contains(kNoorPaid));
        expect(said, contains('200,000'));
        expect(
          said,
          contains(
            'Payment received — Al Noor Travels via Bank Transfer · '
            'Ref: 554821 · Paid by Kamran',
          ),
        );
        expect(_tagsIn(t, _line(0)), _tags);
        expect(wordsOf(t, key('gl-totals')), contains('1 line'));
        await toTop(t);
        expect(_figure(t, 'debit'), contains('PKR 200,000 | 1 debit line'));
        expect(_figure(t, 'closing'), contains('PKR 200,000'));
      });
    });

    testWidgets('$where: a press on a tag opens the invoice, a press on the '
        'line opens the payment', (t) async {
      await onScreen(t, size, () async {
        await choose(t, 'gl-account', 'Bank Account');
        await show(t, _line(0));
        await press(t, key('payment-tag-$kNoorB'));
        expect(
          wordsOf(t, find.byType(AlertDialog)),
          // On a phone the number stands on a line of its own.
          startsWith(
            size == phone ? 'Invoice | $kNoorB' : 'Invoice · $kNoorB',
          ),
        );
        await press(t, find.text('Close').last);
        await t.tapAt(t.getTopLeft(_line(0)) + const Offset(30, 12));
        await settle(t);
        final window = wordsOf(t, key('payment-entry-dialog'));
        expect(window, startsWith('Payment | $kNoorPaid'));
        expect(window, contains('Rs 200,000'));
        await press(t, find.text('Close').last);
      });
    });
  }

  testWidgets('every view: one row per entry, debit and credit apart, and by '
      'invoice each with its own part', (t) async {
    await onScreen(t, laptop, () async {
      expect(_figure(t, 'entries'), contains('| 4 |'));
      expect(wordsOf(t, key('gl-totals')), startsWith('4 entries'));
      expect(wordsOf(t, _line(3)), contains('200,000'));
      expect(_tagsIn(t, _line(3)), _tags);
      // An invoice's own line has no tags: it is no payment.
      expect(_tagsIn(t, _line(0)), isEmpty);

      await press(t, key('gl-view-lines'));
      expect(wordsOf(t, key('gl-totals')), startsWith('8 lines'));
      expect(_figure(t, 'difference'), contains('PKR 0 |'));
      for (final (i, account) in [
        (6, 'Bank Account'),
        (7, 'Accounts Receivable'),
      ]) {
        await show(t, _line(i));
        expect(
          wordsOf(t, _line(i)),
          allOf(contains(account), contains('200,000')),
        );
        expect(_tagsIn(t, _line(i)), _tags);
      }

      await press(t, key('gl-view-grouped'));
      expect(
        wordsOf(t, key('gl-group-$kNoorC')),
        allOf(contains('RECEIVED | 73,870'), contains('BALANCE | 16,130')),
      );
      await press(t, key('gl-group-$kNoorC'));
      final part = wordsOf(t, _line(4));
      expect(part, contains('73,870'));
      expect(part, contains('Part of a payment of Rs 200,000'));
    });
  });

  testWidgets(
    'the agent\'s ledger on the screen: one payment, Rs 16,130 left',
    (t) async {
      await onScreen(t, laptop, () async {
        await choose(t, 'gl-party', 'Al Noor Travels');
        expect(wordsOf(t, _line(3)), contains('200,000'));
        expect(wordsOf(t, _line(3)), contains('16,130'));
        expect(_line(4), findsNothing);
        expect(_figure(t, 'closing'), contains('PKR 16,130'));
      });
    },
  );

  testWidgets('a search for one of its invoices finds the deposit', (t) async {
    await onScreen(t, laptop, () async {
      await choose(t, 'gl-account', 'Bank Account');
      await t.enterText(key('gl-search'), kNoorC.replaceFirst('INV', 'RCP'));
      await settle(t);
      expect(wordsOf(t, _line(0)), contains('200,000'));
      await t.enterText(key('gl-search'), 'MF-RCP-000');
      await settle(t);
      expect(key('gl-empty'), findsOneWidget);
    });
  });

  // ── a part says of how much it is a part ───────────────────────────────

  testWidgets('an invoice that went to another agent with its money: the bank '
      'has the one deposit; everywhere else each line says of how much it is '
      'a part, and is found by the whole amount', (t) async {
    const part = 'Part of a payment of Rs 200,000';
    await FakeServer().run(
      () async => t.runAsync(() => moveNoorInvoice(kNoorC, gill)),
    );
    await onScreen(t, laptop, () async {
      expect(find.textContaining(part), findsNWidgets(2));
      await t.enterText(key('gl-search'), '200,000');
      await settle(t);
      expect(wordsOf(t, key('gl-totals')), startsWith('2 entries'));
      expect(wordsOf(t, _line(0)), contains('126,130'));
      expect(wordsOf(t, _line(1)), contains('73,870'));
      final rows = readXlsxRows(await _fileOf(t, find.text('Excel')));
      expect(
        rows.where((r) => r.join('|').contains(part)),
        hasLength(4),
        reason: 'the debit and the credit of each',
      );
      await press(t, key('gl-view-lines'));
      for (var i = 0; i < 4; i++) {
        await show(t, _line(i));
        expect(wordsOf(t, _line(i)), contains(part));
      }

      for (final (name, pkr) in [
        ('Al Noor Travels', '126,130'),
        ('Gill Travel', '73,870'),
      ]) {
        await choose(t, 'gl-party', name);
        expect(_line(1), findsNothing, reason: 'found by the whole amount');
        expect(wordsOf(t, _line(0)), allOf(contains(part), contains(pkr)));
      }

      await choose(t, 'gl-account', 'Bank Account');
      expect(wordsOf(t, _line(0)), contains('200,000'));
      expect(_line(1), findsNothing);
      expect(find.textContaining('Part of a payment'), findsNothing);
    });
  });

  for (final (size, where) in [(laptop, 'laptop'), (phone, 'phone')]) {
    for (final (status, change) in [
      ('Voided', {'voided': true}),
      ('Awaiting approval', {'approved': false}),
    ]) {
      testWidgets('$where, $status, grouped by invoice: a part that does not '
          'count says of how much it is a part too', (t) async {
        for (final r in noorReceipts()) {
          store.docs['finTxns/${r.id}']!.addAll(change);
        }
        await onScreen(t, size, () async {
          await press(t, key('gl-status-$status'));
          await press(t, key('gl-view-grouped'));
          await show(t, key('gl-group-$kNoorA'));
          await press(t, key('gl-group-$kNoorA'));
          await show(t, _line(1));
          expect(
            wordsOf(t, _line(1)),
            allOf(
              contains('15,250'),
              contains('Part of a payment of Rs 200,000'),
            ),
          );
        });
      });
    }
  }

  // ── on a phone ──────────────────────────────────────────────────────────

  testWidgets('phone: the number of an entry is read whole, on one line', (
    t,
  ) async {
    /// Whether [number] stands on one line in [of], to its last letter.
    void whole(Finder of, String number) {
      final p = t.renderObject<RenderParagraph>(
        find
            .descendant(
              of: find.descendant(
                of: of,
                matching: find.textContaining(number),
              ),
              matching: find.byType(RichText),
            )
            .first,
      );
      final at = p.text.toPlainText().indexOf(number);
      double? topOf(int i) => p
          .getBoxesForSelection(
            TextSelection(baseOffset: at + i, extentOffset: at + i + 1),
          )
          .firstOrNull
          ?.top;
      expect(topOf(0), isNotNull, reason: number);
      expect(topOf(number.length - 1), topOf(0), reason: number);
    }

    await onScreen(t, phone, () async {
      await show(t, _line(3));
      whole(_line(3), kNoorPaid);
      whole(_line(2), kNoorC);
      await toTop(t);
      await choose(t, 'gl-account', 'Bank Account');
      await show(t, _line(0));
      whole(_line(0), kNoorPaid);
      expect(
        wordsOf(t, _line(0)),
        contains('Payment received — Al Noor Travels'),
      );
    });
  });

  // ── the paper and Excel ─────────────────────────────────────────────────

  testWidgets('the paper and Excel: the deposit once, and its invoices in '
      'words', (t) async {
    await onScreen(t, laptop, () async {
      await choose(t, 'gl-account', 'Bank Account');
      final rows = readXlsxRows(await _fileOf(t, find.text('Excel')));
      final line = rows.singleWhere((r) => r.contains(kNoorPaid));
      expect(line[6], '200000');
      // A line of its own in a cell comes out as two spaces and a point.
      expect(line[5].split('  ·  '), [
        'Payment received — Al Noor Travels via Bank Transfer · Ref: 554821 '
            '· Paid by Kamran',
        ..._tags,
      ]);
      expect(rows.where((r) => r.join().contains('MF-RCP')), isEmpty);

      await press(t, key('gl-pdf'));
      final words = pdfWords(await _fileOf(t, find.text('Download PDF')));
      if (words == null) return; // no pdftotext on this machine
      expect(words, contains(kNoorPaid));
      for (final tag in _tags) {
        expect(words, contains(tag));
      }
      expect(words, contains('200,000'));
      expect(words, isNot(contains('MF-RCP')));
    });
  });

  test('a payment over a hundred and twenty invoices prints, every one of '
      'them', () async {
    final tags = [for (var i = 101; i <= 220; i++) 'MF-INV-261220-$i · 1,000'];
    final bytes = await buildLedgerPdfBytes(
      accountName: 'Bank Account',
      accountType: 'Asset',
      opening: 0,
      totalDebit: 120000,
      totalCredit: 0,
      closing: 120000,
      lines: [
        LedgerPdfLine(
          date: noorPaidOn,
          type: 'Customer Receipt',
          ref: kNoorPaid,
          account: 'Bank Account',
          party: 'Al Noor Travels',
          description: 'Payment received — Al Noor Travels via Bank Transfer',
          debit: 120000,
          credit: 0,
          balance: 120000,
          status: 'Posted',
          tags: tags,
        ),
      ],
      docSettings: const {},
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    final words = pdfWords(bytes);
    if (words == null) return;
    for (final tag in tags) {
      expect(words, contains(tag));
    }
  });
}
