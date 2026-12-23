// Owner, 22 Dec (naraz, and rightly): no vendor statement or ledger
// could be taken out — Statements offered only Customers and B2B
// Agents, the Vendors row hid the door behind an unlabelled icon, and
// the General Ledger account picker offered only chart sub-heads, so
// no client/vendor/agent ledger existed there either. Both roads now
// work: Statements has a Vendors tab, every vendor row carries a
// labelled Statement button, and the General Ledger searches any
// client, vendor or agent beside any chart account.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/general_ledger.dart';
import 'package:mavensfly/features/admin/ledger_entry_actions.dart';

import 'support/entry_fakes.dart';
import 'support/test_output.dart';

const _vendor = Party(
    id: 'v1',
    name: 'kashif MTTL',
    type: 'vendor',
    code: 'VN-0001',
    phone: '0300 7654321');
const _vendor2 = Party(
    id: 'v2', name: 'Makkah Towers', type: 'vendor', code: 'VN-0002');
const _customer = Party(
    id: 'c1', name: 'Test Customer One', type: 'customer', code: 'CU-0001');
const _agent = Party(
    id: 'a1', name: 'Gill Travel', type: 'agent', code: 'AG-0001');

// Vendor book by hand: bill SAR 470 x 3 = 1,410 at 77 = Rs 108,570,
// then a payment of Rs 50,000. We owe 108,570 - 50,000 = 58,570.
final _txns = <FinTxn>[
  FinTxn(
      id: 'b1',
      voucher: VoucherType.bill,
      date: DateTime(2026, 12, 19),
      debitAccountId: 'cost_visas',
      creditAccountId: kAccountsPayableId,
      amountPkr: 108570,
      partyId: 'v1',
      dept: 'visas',
      refNo: 'MF-INV-261219-112439-COST-8',
      description: 'Umrah visa · SAR 470 per person × 3 persons',
      currency: 'SAR',
      fxRate: 77,
      amountFx: 1410,
      createdBy: 'accounts@mavensflytravel.com'),
  FinTxn(
      id: 'p1',
      voucher: VoucherType.payment,
      date: DateTime(2026, 12, 20),
      debitAccountId: kAccountsPayableId,
      creditAccountId: kCashId,
      amountPkr: 50000,
      partyId: 'v1',
      refNo: 'MF-PAY-261220-001',
      description: 'Cash paid · Ref: UBL-9911',
      createdBy: 'accounts@mavensflytravel.com'),
  FinTxn(
      id: 's1',
      voucher: VoucherType.sale,
      date: DateTime(2026, 12, 19),
      debitAccountId: kAccountsReceivableId,
      creditAccountId: 'sales_visas',
      amountPkr: 113190,
      partyId: 'a1',
      dept: 'visas',
      refNo: 'MF-INV-261219-001',
      description: 'Umrah visas x3'),
];

// Release 3 (P12): the agent's book with every kind of entry the General
// Ledger opens — a voided sale, a voided bill, a waiting receipt, rent (no
// party), an exchange-difference line, a journal with a bank line, and two
// posted receipts of one second. Listed in the order they were posted.
final _r3 = <FinTxn>[
  ..._txns,
  FinTxn(
      id: 's2',
      voucher: VoucherType.sale,
      date: DateTime(2026, 12, 19),
      debitAccountId: kAccountsReceivableId,
      creditAccountId: 'sales_visas',
      amountPkr: 9000,
      partyId: 'a1',
      dept: 'visas',
      refNo: 'MF-INV-261219-002',
      description: 'Voided sale',
      voided: true,
      voidedBy: 'accounts@example.test',
      voidedAt: DateTime(2026, 12, 20)),
  FinTxn(
      id: 'b2',
      voucher: VoucherType.bill,
      date: DateTime(2026, 12, 19),
      debitAccountId: 'cost_visas',
      creditAccountId: kAccountsPayableId,
      amountPkr: 5000,
      partyId: 'v1',
      refNo: 'MF-INV-261219-112439-COST-9',
      description: 'Voided bill',
      voided: true),
  FinTxn(
      id: 'r1',
      voucher: VoucherType.receipt,
      date: DateTime(2026, 12, 20),
      debitAccountId: 'bank_ubl',
      creditAccountId: kAccountsReceivableId,
      amountPkr: 20000,
      partyId: 'a1',
      refNo: 'MF-RCP-261220-0001',
      description: 'Waiting receipt',
      approved: false,
      createdAt: DateTime(2026, 12, 20, 9)),
  FinTxn(
      id: 'rent',
      voucher: VoucherType.expense,
      date: DateTime(2026, 12, 20),
      debitAccountId: 'rent',
      creditAccountId: 'bank_ubl',
      amountPkr: 60000,
      refNo: 'MF-VCH-261220-000001',
      description: 'Office rent December',
      createdAt: DateTime(2026, 12, 20, 9, 30)),
  FinTxn(
      id: 'r2',
      voucher: VoucherType.receipt,
      date: DateTime(2026, 12, 20),
      debitAccountId: 'bank_ubl',
      creditAccountId: kAccountsReceivableId,
      amountPkr: 30000,
      partyId: 'a1',
      refNo: 'MF-RCP-261220-0002',
      description: 'Bank transfer',
      createdAt: DateTime(2026, 12, 20, 10, 0, 5)),
  FinTxn(
      id: 'r3',
      voucher: VoucherType.receipt,
      date: DateTime(2026, 12, 20),
      debitAccountId: 'bank_ubl',
      creditAccountId: kAccountsReceivableId,
      amountPkr: 3000,
      partyId: 'a1',
      refNo: 'MF-RCP-261220-0003',
      description: 'Cash',
      createdAt: DateTime(2026, 12, 20, 10, 0, 5)),
  FinTxn(
      id: 'fxd',
      voucher: VoucherType.journal,
      date: DateTime(2026, 12, 20),
      debitAccountId: 'bank_ubl',
      creditAccountId: 'fx_gain',
      amountPkr: 1000,
      refNo: 'FXD-MF-RCP-261220-0002',
      description: 'Exchange difference on MF-RCP-261220-0002',
      createdAt: DateTime(2026, 12, 20, 10, 0, 5)),
  FinTxn(
      id: 'jv-a',
      voucher: VoucherType.journal,
      date: DateTime(2026, 12, 20),
      debitAccountId: 'rent',
      creditAccountId: 'clearing',
      amountPkr: 10000,
      refNo: 'JV-0001',
      description: 'Rent adjustment',
      createdAt: DateTime(2026, 12, 20, 11)),
  FinTxn(
      id: 'jv-b',
      voucher: VoucherType.journal,
      date: DateTime(2026, 12, 20),
      debitAccountId: 'clearing',
      creditAccountId: 'bank_ubl',
      amountPkr: 10000,
      refNo: 'JV-0001',
      description: 'Rent adjustment',
      createdAt: DateTime(2026, 12, 20, 11)),
];

const _accounts = <FinAccount>[
  FinAccount(
      id: kAccountsReceivableId,
      name: 'Accounts Receivable',
      type: AccountType.asset),
  FinAccount(id: 'rent', name: 'Office Rent', type: AccountType.expense),
  FinAccount(id: 'fx_gain', name: 'Exchange Gain', type: AccountType.income),
  FinAccount(
      id: 'clearing', name: 'Journal Clearing', type: AccountType.asset),
  FinAccount(
      id: kAccountsPayableId,
      name: 'Accounts Payable',
      type: AccountType.liability),
  FinAccount(id: 'sales_visas', name: 'Visa Sales', type: AccountType.income),
  FinAccount(id: 'cost_visas', name: 'Visa Cost', type: AccountType.expense),
  FinAccount(id: kCashId, name: 'Cash in Hand', type: AccountType.asset),
  FinAccount(
      id: 'bank_ubl', name: 'UBL Bank', type: AccountType.asset),
];

const _ceo = StaffMember(
    email: 'ceo@x.com', name: 'CEO', department: Department.superAdmin);
const _fin = FinanceUser(
    email: 'ceo@x.com',
    admin: true,
    role: 'financeManager',
    perms: {'view': true, 'post': true, 'export': true, 'edit': true, 'parties': true});

Future<void> _loadFonts() async {
  Future<void> load(String family, String file) async {
    final loader = FontLoader(family)
      ..addFont(File('assets/google_fonts/$file')
          .readAsBytes()
          .then((b) => ByteData.view(b.buffer)));
    await loader.load();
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
  final boundary =
      t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    testOutputFile('vendor-ledger/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _pump(WidgetTester t, Widget child,
    {List<FinTxn>? txns,
    Size size = const Size(1500, 1000),
    FakeEntryWriter? writer,
    List<InvoiceDoc> entryDocs = const []}) async {
  final ledger = txns ?? _txns;
  await t.runAsync(_loadFonts);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      finPermsProvider.overrideWithValue(_fin),
      finTxnsProvider.overrideWith((ref) => Stream.value(ledger)),
      // Release 3: the voucher window's actions write through fakes.
      ledgerEntryWriterProvider
          .overrideWithValue(writer ?? FakeEntryWriter()),
      entryInvoiceReaderProvider
          .overrideWithValue(FakeEntryReader(() => entryDocs)),
      entryActionReadsProvider.overrideWithValue(
          FakeEntryReads(ledger: () => ledger, docs: () => entryDocs)),
      partiesProvider.overrideWith(
          (ref) => Stream.value(const [_vendor, _vendor2, _customer, _agent])),
      invoicesProvider.overrideWith((ref) => Stream.value([
            InvoiceDoc(
              id: 'inv1',
              number: 'MF-INV-261219-001',
              partyType: 'b2b',
              customerName: 'Gill Travel', phone: '0300 1234567',
              dept: 'visas',
              items: const [
                InvoiceItem(
                    title: 'Umrah Visa · Saudia · 15 Days',
                    qty: 3,
                    unitPkr: 37730),
              ],
            ),
          ])),
      finAccountsProvider.overrideWith((ref) => Stream.value(_accounts)),
      docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
    ],
    child: RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(body: child),
      ),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  test('party ledger math: vendor bill credit, payment debit, we owe', () {
    final r = buildPartyLedger(txns: _txns, party: _vendor);
    expect(r.lines.length, 2);
    expect(r.lines[0].credit, 108570);
    expect(r.lines[0].debit, 0);
    expect(r.lines[0].balance, 108570);
    expect(r.lines[1].debit, 50000);
    expect(r.closing, 58570); // 108,570 - 50,000 by hand
    expect(r.debit, 50000);
    expect(r.credit, 108570);
  });

  testWidgets('Statements: Vendors tab, balance, statement opens',
      (t) async {
    await _pump(t, const PartyStatementsScreen());
    expect(find.text('Vendors'), findsOneWidget);
    await t.tap(find.text('Vendors'));
    await t.pumpAndSettle();
    expect(find.text('kashif MTTL'), findsWidgets);
    expect(find.textContaining('58,570'), findsWidgets);
    expect(find.text('we owe'), findsWidgets);
    await _shot(t, '01-statements-vendors-tab.png');
    await t.tap(find.byKey(const ValueKey('statement-party-v1')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('statement-party-banner')),
        findsOneWidget);
    expect(find.text('Download statement'), findsOneWidget);
    await _shot(t, '02-vendor-statement.png');
  });

  testWidgets('Vendors screen: labelled Statement button on the row',
      (t) async {
    await _pump(t, const FinPartiesScreen(type: 'vendor'));
    expect(find.byKey(const ValueKey('vendor-statement-v1')),
        findsOneWidget);
    expect(find.text('Statement'), findsWidgets);
    await _shot(t, '03-vendors-statement-button.png');
    await t.tap(find.byKey(const ValueKey('vendor-statement-v1')));
    await t.pumpAndSettle();
    expect(find.textContaining('Statement — kashif MTTL'), findsOneWidget);
    expect(find.text('Download statement'), findsOneWidget);
  });

  testWidgets('General Ledger: search any vendor, ledger + statement',
      (t) async {
    await _pump(t, const GeneralLedgerScreen());
    await t.tap(find.byKey(const ValueKey('gl-party')));
    await t.pumpAndSettle();
    expect(find.text('kashif MTTL'), findsWidgets);
    await _shot(t, '04-gl-party-search.png');
    await t.tap(find.text('kashif MTTL').last);
    await t.pumpAndSettle();
    expect(find.textContaining('General Ledger · kashif MTTL'),
        findsOneWidget);
    expect(find.textContaining('58,570'), findsWidgets);
    expect(find.byKey(const ValueKey('gl-party-statement')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('gl-pdf')), findsOneWidget);
    await _shot(t, '05-gl-vendor-ledger.png');
  });

  // Owner, 22 Dec: clicking an entry in the General Ledger (or a
  // statement) opens that whole invoice/voucher/receipt/journal.
  testWidgets('General Ledger: invoice entry click opens the invoice',
      (t) async {
    await _pump(t, const GeneralLedgerScreen());
    await t.tap(find.text('MF-INV-261219-001').first);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('statement-entry-dialog')),
        findsOneWidget);
    expect(find.text('Invoice · MF-INV-261219-001'), findsOneWidget);
    expect(find.textContaining('Umrah Visa'), findsWidgets);
    expect(find.textContaining('113,190'), findsWidgets);
    await _shot(t, '06-gl-invoice-open.png');
  });

  // Release 3 (P12): the plain box is gone. A voided or waiting entry, and
  // an entry with no party, open the voucher window with every line of the
  // entry; a posted entry of a party still opens the statement entry.
  group('General Ledger doors (Release 3)', () {
    final window = find.byKey(const ValueKey('voucher-detail-dialog'));
    final statement = find.byKey(const ValueKey('statement-entry-dialog'));

    // On a laptop the reference is a cell of its own; on a phone it is
    // part of the row's one line under the account name.
    Future<void> open(WidgetTester t, String ref, {bool last = false}) async {
      final rows = find.textContaining(ref);
      final row = last ? rows.last : rows.first;
      await t.ensureVisible(row);
      await t.pumpAndSettle();
      await t.tap(row);
      await t.pumpAndSettle();
    }

    Future<void> close(WidgetTester t) async {
      await t.tap(find.text('Close').last);
      await t.pumpAndSettle();
      expect(window, findsNothing);
      expect(statement, findsNothing);
    }

    testWidgets('rent, an exchange-difference line and a journal\'s bank '
        'line (no party) open the voucher window', (t) async {
      await _pump(t, const GeneralLedgerScreen(), txns: _r3);
      await open(t, 'MF-VCH-261220-000001');
      expect(window, findsOneWidget);
      expect(find.text('Office rent December'), findsWidgets);
      await close(t);
      await open(t, 'FXD-MF-RCP-261220-0002');
      expect(window, findsOneWidget);
      expect(statement, findsNothing);
      // The receipt and its exchange line are one entry of two lines.
      expect(find.text('ALL LINES OF THIS ENTRY'), findsOneWidget);
      await close(t);
      await open(t, 'JV-0001', last: true);
      expect(window, findsOneWidget);
      expect(find.text('ALL LINES OF THIS ENTRY'), findsOneWidget);
      expect(find.textContaining('Journal Clearing'), findsWidgets);
      await close(t);
    });

    testWidgets('a voided sale, a voided bill and a waiting receipt open the '
        'voucher window, never the statement entry', (t) async {
      await _pump(t, const GeneralLedgerScreen(), txns: _r3);
      await t.tap(find.byKey(const ValueKey('gl-status-Voided')));
      await t.pumpAndSettle();
      await open(t, 'MF-INV-261219-002');
      expect(window, findsOneWidget);
      expect(statement, findsNothing);
      expect(find.textContaining('Voided by'), findsOneWidget);
      await close(t);
      await open(t, 'MF-INV-261219-112439-COST-9');
      expect(window, findsOneWidget);
      expect(statement, findsNothing);
      await close(t);
      await t.tap(find.byKey(const ValueKey('gl-status-Awaiting approval')));
      await t.pumpAndSettle();
      await open(t, 'MF-RCP-261220-0001');
      expect(window, findsOneWidget);
      expect(statement, findsNothing);
      await close(t);
    });

    testWidgets('a posted receipt opens the statement entry, and "Balance '
        'after" equals the ledger row\'s balance after a waiting entry and '
        'for two entries of one second', (t) async {
      await _pump(t, const GeneralLedgerScreen(), txns: _r3);
      await t.tap(find.byKey(const ValueKey('gl-party')));
      await t.pumpAndSettle();
      await t.tap(find.text('Gill Travel').last);
      await t.pumpAndSettle();
      // The agent's posted ledger: sale 113,190; then, on one second,
      // the 30,000 receipt (lower id first) and the 3,000 one; the
      // waiting receipt moves nothing.
      final rows = buildPartyLedger(txns: _r3, party: _agent);
      expect(rows.lines.map((l) => l.txn.id), ['s1', 'r2', 'r3']);
      expect(rows.lines.map((l) => l.balance), [113190, 83190, 80190]);
      expect(find.textContaining('83,190'), findsWidgets);
      expect(find.textContaining('80,190'), findsWidgets);
      await open(t, 'MF-RCP-261220-0002');
      expect(statement, findsOneWidget);
      expect(window, findsNothing);
      expect(find.descendant(of: statement, matching: find.textContaining('83,190')),
          findsOneWidget);
      await close(t);
      await open(t, 'MF-RCP-261220-0003');
      expect(statement, findsOneWidget);
      expect(find.descendant(of: statement, matching: find.textContaining('80,190')),
          findsOneWidget);
      await close(t);
    });

    // G5 (screens review SCR-4): a void done through this door is logged
    // as the General Ledger's, not as "from the statement of <party>".
    testWidgets('Void from a receipt opened here is logged from the General '
        'Ledger', (t) async {
      final writer = FakeEntryWriter();
      await _pump(t, const GeneralLedgerScreen(),
          txns: _r3,
          writer: writer,
          entryDocs: [
            InvoiceDoc(
              id: 'inv-r2',
              number: 'MF-INV-261220-0002',
              partyType: 'b2b',
              customerName: 'Gill Travel',
              phone: '0300 1234567',
              dept: 'visas',
              status: 'partial',
              paidPkr: 30000,
              items: const [
                InvoiceItem(title: 'Umrah Visa', qty: 1, unitPkr: 113190),
              ],
            ),
          ]);
      await t.tap(find.byKey(const ValueKey('gl-party')));
      await t.pumpAndSettle();
      await t.tap(find.text('Gill Travel').last);
      await t.pumpAndSettle();
      await open(t, 'MF-RCP-261220-0002');
      expect(statement, findsOneWidget);
      await t.tap(find.byKey(const ValueKey('statement-entry-void')));
      await t.pumpAndSettle();
      expect(find.text('Void MF-RCP-261220-0002?'), findsOneWidget);
      await t.tap(find.text('Void receipt'));
      await t.pumpAndSettle();
      // The receipt and its exchange line are one entry (P2).
      expect(writer.calls, ['setVoided r2,fxd']);
      expect(writer.logAs, endsWith('from the General Ledger'));
      expect(writer.logAs, isNot(contains('statement of')));
    });

    testWidgets('on a phone (390x844) the rent entry opens the voucher window '
        'without overflow', (t) async {
      await _pump(t, const GeneralLedgerScreen(),
          txns: [_r3.firstWhere((x) => x.id == 'rent')],
          size: const Size(390, 844));
      // On a phone the filters are a screenful: the table sits below them
      // and its rows are built once it is scrolled into view.
      await t.scrollUntilVisible(find.byKey(const ValueKey('gl-table')), 300,
          scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      await open(t, 'MF-VCH-261220-000001');
      expect(window, findsOneWidget);
      // The phone rows are ListTiles under the test's bare Scaffold, which
      // raises Flutter's "ink may be invisible" hint; what matters here is
      // that nothing overflowed.
      final raised = t.takeException();
      expect('$raised', isNot(contains('overflowed')));
      await close(t);
    });
  });
}
