// Owner, 22 Dec: General Voucher posted popup — Add another keeps
// the chain going, Back/Forward walk this sitting's vouchers, any
// opens for edit. Posting Center shows the recent 10 entries of
// any kind (vendor bill, expense, JV), click opens the entry.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/posted_card.dart';
import 'package:mavensfly/features/admin/widgets/recent_entries.dart';

import 'support/test_output.dart';

Future<void> _fonts() async {
  Future<void> load(String family, String file) async {
    final l = FontLoader(family)
      ..addFont(File('assets/google_fonts/$file')
          .readAsBytes()
          .then((b) => ByteData.view(b.buffer)));
    await l.load();
  }

  await load('Inter', 'Inter-Regular.ttf');
  await load('Roboto', 'Inter-Regular.ttf');
  await load('Inter_w400', 'Inter-Regular.ttf');
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
  await loadMaterialIconsFont();
}

Future<void> _shot(WidgetTester t, String name) async {
  await t.pump();
  final boundary = t.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    testOutputFile('voucher_chain_recent/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

FinTxn _txn(String id, VoucherType v, String ref, num amt, DateTime when,
        {String party = '', String desc = '', bool voided = false,
        String dr = 'a', String cr = 'b'}) =>
    FinTxn(
      id: id,
      voucher: v,
      date: when,
      createdAt: when,
      debitAccountId: dr,
      creditAccountId: cr,
      amountPkr: amt,
      partyId: party.isEmpty ? null : party,
      description: desc,
      refNo: ref,
      voided: voided,
    );

void main() {
  test('recent 10: any kind, journal legs one entry, newest first', () {
    final base = DateTime(2026, 12, 22, 3);
    final txns = <FinTxn>[
      for (var i = 1; i <= 12; i++)
        _txn('t$i', VoucherType.expense, 'EXP-$i', i * 1000,
            base.add(Duration(minutes: i)),
            desc: 'Expense $i'),
      // Compound JV: two legs against clearing, total is one side.
      _txn('j1', VoucherType.journal, 'JV-9', 45000,
          base.add(const Duration(minutes: 20)),
          dr: 'test_agent', cr: 'clearing', desc: 'Adjustment'),
      _txn('j2', VoucherType.journal, 'JV-9', 45000,
          base.add(const Duration(minutes: 20)),
          dr: 'clearing', cr: 'loss', desc: 'Adjustment'),
      _txn('b1', VoucherType.bill, 'BILL-7', 108570,
          base.add(const Duration(minutes: 21)),
          party: 'zz_vendor', desc: 'Visa cost'),
      _txn('v1', VoucherType.expense, 'EXP-VOID', 999,
          base.add(const Duration(minutes: 22)),
          voided: true),
    ];
    final recent = recentEntries(txns,
        accountNames: const {'clearing': 'Journal Clearing'},
        partyNames: const {'zz_vendor': 'ZZ Test Vendor'});
    expect(recent.length, 10);
    expect(recent.first.label, 'Vendor Bill');
    expect(recent.first.totalPkr, 108570);
    expect(recent[1].label, 'Journal');
    expect(recent[1].legs, 2);
    expect(recent[1].totalPkr, 45000); // not doubled
    expect(recent.any((e) => e.ref == 'EXP-VOID'), isFalse);
    expect(recent.last.ref, 'EXP-5'); // 12 expenses + JV + bill, cut at 10
  });

  testWidgets('posted card chain: back, forward, edit, add another',
      (t) async {
    await t.runAsync(_fonts);
    t.view.physicalSize = const Size(1100, 760);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const chain = [
      PostedView(
        title: 'Journal JV-1 posted',
        sentence: '2 lines · PKR 45,000 balanced',
        facts: [('Narration', 'Test Agent Ltd adjustment')],
        lines: ['Dr Test Agent Ltd — PKR 45,000', 'Cr Loss — PKR 45,000'],
      ),
      PostedView(
        title: 'Journal JV-2 posted',
        sentence: '2 lines · PKR 50,000 balanced',
        facts: [('Narration', 'Vendor payment set-off')],
        lines: ['Dr ZZ Test Vendor — PKR 50,000', 'Cr UBL Bank — PKR 50,000'],
      ),
      PostedView(
        title: 'Journal JV-3 posted',
        sentence: '2 lines · PKR 10,000 balanced',
        facts: [('Narration', 'Refund booked')],
        lines: ['Dr Sales — PKR 10,000', 'Cr Test Agent Ltd — PKR 10,000'],
      ),
    ];
    var index = 2;
    var opened = '';
    var added = 0;
    await t.pumpWidget(RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, set) => Center(
              child: PostedCard(
                view: chain[index],
                place: 'voucher ${index + 1} of ${chain.length} this sitting',
                onBack: index == 0 ? null : () => set(() => index--),
                onForward: index == chain.length - 1
                    ? null
                    : () => set(() => index++),
                onAnother: () => added++,
                viewLabel: 'Open this voucher',
                onView: () => opened = chain[index].title,
              ),
            ),
          ),
        ),
      ),
    ));
    expect(find.text('Journal JV-3 posted'), findsOneWidget);
    expect(find.textContaining('voucher 3 of 3'), findsOneWidget);
    await _shot(t, '01-posted-card-chain.png');
    await t.tap(find.byKey(const ValueKey('posted-back')));
    await t.pump();
    expect(find.text('Journal JV-2 posted'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('posted-back')));
    await t.pump();
    expect(find.text('Journal JV-1 posted'), findsOneWidget);
    // It opens the voucher being shown, not the latest.
    await t.tap(find.byKey(const ValueKey('posted-view')));
    expect(opened, 'Journal JV-1 posted');
    await t.tap(find.byKey(const ValueKey('posted-forward')));
    await t.pump();
    expect(find.text('Journal JV-2 posted'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('posted-another')));
    expect(added, 1);
  });

  testWidgets('recent 10 card in Posting Center shape', (t) async {
    await t.runAsync(_fonts);
    t.view.physicalSize = const Size(1250, 700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final base = DateTime(2026, 12, 22, 3, 30);
    final txns = <FinTxn>[
      _txn('b1', VoucherType.bill, 'MF-INV-1-COST-1', 108570, base,
          party: 'zz_vendor', desc: 'Umrah visa cost — 3 travellers'),
      _txn('j1', VoucherType.journal, 'JV-261222-1', 45000,
          base.subtract(const Duration(minutes: 4)),
          party: 'test_agent', desc: 'Test Agent Ltd adjustment'),
      _txn('e1', VoucherType.expense, 'EXP-12', 8500,
          base.subtract(const Duration(minutes: 9)),
          desc: 'Office rent share'),
      _txn('r1', VoucherType.receipt, 'RCPT-44', 250000,
          base.subtract(const Duration(minutes: 15)),
          party: 'test_agent', desc: 'Payment received'),
    ];
    await t.pumpWidget(RepaintBoundary(
      key: const ValueKey('shot'),
      child: ProviderScope(
        overrides: [
          finTxnsProvider.overrideWith((ref) => Stream.value(txns)),
          finAccountsProvider.overrideWith((ref) => Stream.value(
              const <FinAccount>[])),
          partiesProvider.overrideWith((ref) => Stream.value(const [
                Party(id: 'zz_vendor', name: 'ZZ Test Vendor', type: 'vendor'),
                Party(id: 'test_agent', name: 'Test Agent Ltd', type: 'agent'),
              ])),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: const Scaffold(
            body: Padding(
                padding: EdgeInsets.all(24), child: RecentEntriesCard()),
          ),
        ),
      ),
    ));
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    expect(find.text('Recent 10 entries'), findsOneWidget);
    // On a laptop the card stands open (owner, 23 Dec: "does everybody
    // of Accounts see the recent entries?"); the heading closes it.
    expect(find.text('Vendor Bill'), findsOneWidget);
    expect(find.text('Journal'), findsOneWidget);
    expect(find.text('Expense'), findsOneWidget);
    await _shot(t, '02-recent-10-entries.png');
    await t.tap(find.byKey(const ValueKey('posting-recent-toggle')));
    await t.pump();
    expect(find.text('Expense'), findsNothing);
  });
}
