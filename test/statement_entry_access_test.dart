// Owner, 20 Dec: Travel Agents is the account book only (create /
// edit / delete, no statement, no money); Statements carries every
// customer and B2B statement, every ledger entry opens, the CEO and
// the Accounts & Finance Manager may edit from there, and every
// other reader only views and downloads.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/export/file_ready_sheet.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart'
    show StatementLine;
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';

import 'support/entry_fakes.dart';
import 'support/test_output.dart';

const _agent = Party(
    id: 'a1',
    name: 'Gill Travel',
    type: 'agent',
    code: 'AG-0001',
    phone: '0300 1234567',
    openingPkr: 50000);
const _agent2 = Party(
    id: 'a2', name: 'Al Noor Travels', type: 'agent', code: 'AG-0002');
const _customer = Party(
    id: 'c1', name: 'Test Traveller One', type: 'customer', code: 'CU-0001');

final _invoice = InvoiceDoc(
  id: 'inv1',
  number: 'MF-INV-261220-001',
  partyType: 'b2b',
  customerName: 'Gill Travel',
  phone: '0300 1234567',
  dept: 'visas',
  items: const [
    InvoiceItem(
        title: 'Umrah Visa · Saudia · 15 Days · Test Traveller One',
        qty: 3,
        unitPkr: 37730,
        details: [
          ItemDetail('Passenger name', 'Test Traveller One'),
          ItemDetail('Passport number', 'AB1234567'),
          ItemDetail('Gender', 'Female'),
          ItemDetail('Visa type', 'Umrah Visa'),
          ItemDetail('Country', 'Saudia'),
          ItemDetail('Duration', '15 Days'),
          ItemDetail('Travellers', '3'),
          ItemDetail('Vendor', 'kashif MTTL'),
          ItemDetail('Calculation',
              'Rs 37,730 per person × 3 persons = Rs 113,190'),
        ]),
  ],
  paidPkr: 50000,
  status: 'partial',
  email: 'gill@example.com',
  bookingNumber: 'MF-BKG-261220-001',
  quotationNumber: 'MF-QT-261220-001',
  notes: 'Visa files received',
  createdBy: 'accounts@mavensflytravel.com',
  createdAt: DateTime(2026, 12, 19),
);

final _txns = <FinTxn>[
  FinTxn(
      id: 't1',
      voucher: VoucherType.sale,
      date: DateTime(2026, 12, 19),
      debitAccountId: kAccountsReceivableId,
      creditAccountId: 'sales_visas',
      amountPkr: 113190,
      partyId: 'a1',
      dept: 'visas',
      invoiceId: 'inv1',
      refNo: 'MF-INV-261220-001',
      description: 'Umrah visas x3',
      createdBy: 'accounts@mavensflytravel.com'),
  FinTxn(
      id: 't2',
      voucher: VoucherType.receipt,
      date: DateTime(2026, 12, 20),
      debitAccountId: kCashId,
      creditAccountId: kAccountsReceivableId,
      amountPkr: 50000,
      partyId: 'a1',
      refNo: 'MF-RCP-261220-001',
      description: 'Cash received · Ref: UBL-7781'),
  FinTxn(
      id: 't3',
      voucher: VoucherType.journal,
      date: DateTime(2026, 12, 20),
      debitAccountId: kAccountsReceivableId,
      creditAccountId: 'sales_visas',
      amountPkr: 5000,
      partyId: 'a1',
      refNo: 'MF-JV-261220-001',
      description: 'Rate adjustment',
      serviceLabel: 'Umrah Visa',
      details: const [
        (l: 'Travellers', v: '3'),
        (l: 'Vendor', v: 'kashif MTTL'),
        (l: 'Calculation', v: 'SAR 470 per person × 3 = SAR 1,410 at 77'),
      ],
      createdBy: 'accounts@mavensflytravel.com'),
  // The journal's other leg, on another account: the popup must show
  // the whole voucher, not only Gill Travel's leg.
  FinTxn(
      id: 't4',
      voucher: VoucherType.journal,
      date: DateTime(2026, 12, 20),
      debitAccountId: 'sales_visas',
      creditAccountId: kCashId,
      amountPkr: 5000,
      refNo: 'MF-JV-261220-001',
      description: 'Rate adjustment — cash side'),
];

const _accounts = <FinAccount>[
  FinAccount(
      id: kAccountsReceivableId,
      name: 'Accounts Receivable',
      type: AccountType.asset),
  FinAccount(id: 'sales_visas', name: 'Visa Sales', type: AccountType.income),
  FinAccount(id: kCashId, name: 'Cash in Hand', type: AccountType.asset),
];

const _ceo = StaffMember(
    email: 'ceo@x.com', name: 'CEO', department: Department.superAdmin);
const _accountant = StaffMember(
    email: 'acc@x.com',
    name: 'Accountant',
    department: Department.accounts,
    role: 'staff');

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
    testOutputFile('statements-agents-2026-12-20/screenshots/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Widget _app(Widget child,
        {required StaffMember me,
        required FinanceUser fin,
        List extra = const []}) =>
    ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(me)),
        finPermsProvider.overrideWithValue(fin),
        finTxnsProvider.overrideWith((ref) => Stream.value(_txns)),
        partiesProvider
            .overrideWith((ref) => Stream.value(const [_agent, _agent2, _customer])),
        invoicesProvider.overrideWith((ref) => Stream.value([_invoice])),
        finAccountsProvider.overrideWith((ref) => Stream.value(_accounts)),
        docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
        ...extra,
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          // The console's own theme, exactly as the router wraps it in
          // production. ThemeData.light() here painted every button and
          // the page ground Material's default purple in the owner's
          // screenshots (20 Dec) — the console has never been purple.
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: Scaffold(body: child),
        ),
      ),
    );

Future<void> _pump(WidgetTester t, Widget child,
    {required StaffMember me,
    required FinanceUser fin,
    Size size = const Size(1500, 1000),
    List extra = const []}) async {
  await t.runAsync(_loadFonts);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(_app(child, me: me, fin: fin, extra: extra));
  await t.pumpAndSettle();
}

/// The statement of Gill Travel, open, as [me] sees it.
Future<void> _openStatement(WidgetTester t,
    {required StaffMember me,
    required FinanceUser fin,
    Size size = const Size(1500, 1000),
    List extra = const []}) async {
  await _pump(t, const PartyStatementsScreen(),
      me: me, fin: fin, size: size, extra: extra);
  await t.tap(find.text('B2B Agents'));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('statement-party-a1')));
  await t.pumpAndSettle();
}

/// Catches what a download hands over, as the browser would.
class _Papers extends FileHandOver {
  final files = <String, Uint8List>{};
  @override
  bool get needsFreshTap => false;
  @override
  Future<void> download(Uint8List bytes, String name, String mime) async =>
      files[name.split('.').last] = bytes;
}

/// The words of a PDF on one line; '' when nothing was handed over, null
/// where pdftotext is missing.
String? _pdfText(Uint8List? bytes, String name) {
  if (bytes == null) return '';
  final f = File('${Directory.systemTemp.path}/$name.pdf')
    ..writeAsBytesSync(bytes);
  try {
    final r = Process.runSync('pdftotext', ['-raw', f.path, '-']);
    return r.exitCode == 0
        ? '${r.stdout}'.replaceAll(RegExp(r'\s+'), ' ')
        : null;
  } catch (_) {
    return null;
  } finally {
    f.deleteSync();
  }
}

const _finManager =
    FinanceUser(email: 'manager@x.com', admin: true, role: 'financeManager');
const _finAccountant = FinanceUser(
    email: 'acc@x.com',
    role: 'accountant',
    perms: {'view': true, 'post': true, 'export': true, 'edit': true});

void main() {
  group('role matrix: who may change a statement entry', () {
    bool check(
            {bool ceo = false,
            bool accounts = true,
            String role = 'staff',
            FinanceUser fin = _finAccountant}) =>
        canEditStatementEntries(
            isCeo: ceo,
            worksAccounts: accounts,
            staffRole: role,
            finance: fin);

    test('CEO edits', () => expect(check(ceo: true, accounts: false), isTrue));
    test('Accounts & Finance Manager edits (dept admin)',
        () => expect(check(role: 'deptAdmin'), isTrue));
    test('Finance Manager finance record edits',
        () => expect(check(fin: _finManager), isTrue));
    test('accountant with edit perm still view-only here',
        () => expect(check(), isFalse));
    test('fail-open admin bridge is not the manager',
        () => expect(
            check(
                fin: const FinanceUser(
                    email: 'new@x.com', admin: true, role: 'custom')),
            isFalse));
    test('outside Accounts never edits',
        () => expect(check(accounts: false, role: 'deptAdmin'), isFalse));
  });

  test('console colours: navy palette, never Material purple', () {
    // Owner, 20 Dec: buttons and screen were purple in the screenshots.
    // The harness must wear the production console theme — navy
    // #102748 / blue #004577 — not ThemeData.light()'s purple seed.
    final theme = consoleTheme(ConsolePalette.light, AppTheme.console);
    expect(theme.colorScheme.primary, AppColors.ink800);
    expect(theme.scaffoldBackgroundColor, AppColors.paper);
    final filled = theme.filledButtonTheme.style!.backgroundColor!
        .resolve(<WidgetState>{});
    expect(filled, AppColors.ink800);
    final outlined = theme.outlinedButtonTheme.style!.foregroundColor!
        .resolve(<WidgetState>{});
    expect(outlined, AppColors.ink800);
  });

  testWidgets('Travel Agents: accounts only, no statement, no money',
      (t) async {
    await _pump(t, const FinPartiesScreen(type: 'agent'),
        me: _ceo, fin: _finManager);
    expect(find.text('Gill Travel'), findsOneWidget);
    expect(find.text('New Agent'), findsOneWidget);
    // No balance, no owes-us, no statement door, no export of money.
    expect(find.textContaining('113,190'), findsNothing);
    expect(find.textContaining('owes us'), findsNothing);
    expect(find.byTooltip('Open statement'), findsNothing);
    expect(find.byTooltip('Export to Excel (.xlsx)'), findsNothing);
    expect(find.textContaining('tap for ledger'), findsNothing);
    // Edit / disable / delete stay.
    expect(find.byKey(const ValueKey('party-edit-a1')), findsOneWidget);
    expect(find.byKey(const ValueKey('party-delete-a1')), findsOneWidget);
    await _shot(t, '01-travel-agents-accounts-only.png');
  });

  testWidgets('Statements list, then the statement on screen', (t) async {
    await _pump(t, const PartyStatementsScreen(),
        me: _accountant, fin: _finAccountant);
    // Customers first; switch to B2B agents.
    await t.tap(find.text('B2B Agents'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('statement-party-list')),
        findsOneWidget);
    expect(find.text('Gill Travel'), findsWidgets);
    await _shot(t, '02-statements-list.png');
    await t.tap(find.byKey(const ValueKey('statement-party-a1')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('statement-party-banner')),
        findsOneWidget);
    expect(find.text('MF-INV-261220-001'), findsWidgets);
    expect(find.textContaining('UBL-7781'), findsWidgets);
    expect(find.textContaining('Tap an entry to open or download it'),
        findsOneWidget);
    await _shot(t, '03-statement-detail.png');
  });

  testWidgets('view-only reader opens the invoice and downloads, '
      'never edits', (t) async {
    await _pump(t, const PartyStatementsScreen(),
        me: _accountant, fin: _finAccountant);
    await t.tap(find.text('B2B Agents'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('statement-party-a1')));
    await t.pumpAndSettle();
    await t.tap(
        find.byKey(const ValueKey('statement-open-MF-INV-261220-001')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('statement-entry-dialog')),
        findsOneWidget);
    expect(find.text('Invoice · MF-INV-261220-001'), findsOneWidget);
    expect(find.byKey(const ValueKey('statement-entry-download')),
        findsOneWidget);
    expect(find.text('Download invoice'), findsOneWidget);
    expect(find.byKey(const ValueKey('statement-entry-edit')),
        findsNothing);
    expect(find.byKey(const ValueKey('statement-entry-void')),
        findsNothing);
    await _shot(t, '04-invoice-open-view-only.png');
  });

  testWidgets('CEO opens the invoice with edit; manager opens the '
      'voucher with edit and void', (t) async {
    await _pump(t, const PartyStatementsScreen(),
        me: _ceo, fin: _finManager);
    await t.tap(find.text('B2B Agents'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('statement-party-a1')));
    await t.pumpAndSettle();
    expect(find.textContaining('Tap an entry to open or edit it'),
        findsOneWidget);
    await t.tap(
        find.byKey(const ValueKey('statement-open-MF-INV-261220-001')));
    await t.pumpAndSettle();
    expect(find.text('Edit invoice'), findsOneWidget);
    expect(find.text('Void entry'), findsOneWidget);
    // Full detail in the popup (owner, 20 Dec): travellers, passport,
    // vendor, calculation, document meta — A-to-Z entered detail.
    expect(find.textContaining('Passport number: AB1234567'),
        findsWidgets);
    expect(find.textContaining('Vendor: kashif MTTL'), findsWidgets);
    expect(
        find.textContaining(
            'Calculation: Rs 37,730 per person × 3 persons = Rs 113,190'),
        findsWidgets);
    expect(find.text('MF-BKG-261220-001'), findsWidgets);
    expect(find.text('Grand total'), findsOneWidget);
    expect(find.text('Narration'), findsOneWidget);
    await _shot(t, '05-invoice-open-ceo-edit.png');
    await t.tap(find.text('Close'));
    await t.pumpAndSettle();
    // The journal voucher opens too, with its own edit door.
    await t.tap(
        find.byKey(const ValueKey('statement-open-MF-JV-261220-001')));
    await t.pumpAndSettle();
    expect(find.text('Download voucher'), findsOneWidget);
    expect(find.text('Edit entry'), findsOneWidget);
    // JV popup full detail: narration, service facts, both legs (every
    // line of the entry, Release 3: the successor of JOURNAL LEGS).
    expect(find.text('Rate adjustment'), findsWidgets);
    expect(find.byKey(const ValueKey('entry-lines-section')), findsOneWidget);
    expect(find.text('This line'), findsOneWidget);
    expect(find.text('Line'), findsOneWidget);
    expect(find.textContaining('cash side'), findsWidgets);
    expect(find.textContaining('Total of all lines — entry balances · Rs 5,000'),
        findsOneWidget);
    expect(find.text('SAR 470 per person × 3 = SAR 1,410 at 77'),
        findsWidgets);
    await _shot(t, '06-voucher-open-manager-edit.png');
    // Edit on a journal of two lines: the narration of this leg under the
    // "Edit the whole voucher" box; no amount, no date (Release 3, R-6).
    await t.tap(find.byKey(const ValueKey('statement-entry-edit')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('voucher-edit-whole')), findsOneWidget);
    expect(find.text('Edit the whole voucher'), findsOneWidget);
    expect(find.textContaining('MF-JV-261220-001 is one entry of 2 lines'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-edit-narration')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-edit-amount')), findsNothing);
    expect(find.byKey(const ValueKey('voucher-edit-date')), findsNothing);
    await t.tap(find.text('Cancel').last);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('voucher-edit-whole')), findsNothing);
    expect(find.byKey(const ValueKey('statement-entry-dialog')),
        findsOneWidget);
    // The editor lets go of its fields after its exit animation.
    await t.pump(const Duration(milliseconds: 600));
  });

  // Release 3 (P8 on the screen, P11): Void goes through the entry writer.
  // The receipt names no invoice id; the invoice it paid is found by its
  // number (RCP › INV), and the confirm says the invoice's Paid before and
  // after. The write carries the receipt change, and the activity says
  // where it was done from.
  testWidgets('Void on the receipt shows the invoice\'s Paid before and '
      'after, the writer gets the receipt change, and the activity names '
      'the statement', (t) async {
    final writer = FakeEntryWriter();
    await _openStatement(t,
        me: _ceo,
        fin: _finManager,
        extra: entryActionFakes(
            writer: writer, reader: FakeEntryReader(() => [_invoice])));
    await t.tap(
        find.byKey(const ValueKey('statement-open-MF-RCP-261220-001')));
    await t.pumpAndSettle();
    expect(find.text('Customer Receipt · MF-RCP-261220-001'),
        findsOneWidget);
    // No receipt document is loaded; the door is still the receipt's
    // (SCR-9): the press reads the document, and a receipt from before
    // the documents falls back to the invoice it paid.
    expect(find.text('Edit receipt'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('statement-entry-void')));
    await t.pumpAndSettle();
    expect(find.text('Void MF-RCP-261220-001?'), findsOneWidget);
    expect(
        find.textContaining(
            'MF-INV-261220-001 goes back from Rs 50,000 to Rs 0 paid, with '
            'Rs 113,190 to pay'),
        findsOneWidget);
    expect(find.textContaining('50,000 will be excluded'), findsNothing);
    await t.tap(find.text('Void receipt'));
    await t.pumpAndSettle();
    expect(writer.calls, ['setVoided t2']);
    expect(writer.voided, isTrue);
    expect(writer.voidedLines!.map((l) => l.id), ['t2']);
    final change = writer.receipts!.single;
    expect(change.invoiceId, 'inv1');
    expect(change.invoiceNumber, 'MF-INV-261220-001');
    expect(change.paidBefore, 50000);
    expect(change.paidAfter, 0);
    expect(change.statusAfter, 'unpaid');
    expect(
        writer.logAs,
        'Voucher MF-RCP-261220-001 voided (1 line, Rs 50,000) from the '
        'statement of Gill Travel');
    expect(find.byKey(const ValueKey('statement-entry-dialog')), findsNothing,
        reason: 'the window closes once the void landed');
  });

  testWidgets('on a phone the entry window fits: the reference on its own '
      'line, the actions in one row that wraps, every button reachable',
      (t) async {
    await _openStatement(t,
        me: _ceo, fin: _finManager, size: const Size(390, 844));
    final row = find.text('MF-INV-261220-001').first;
    await t.ensureVisible(row);
    await t.pumpAndSettle();
    await t.tap(row);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.byKey(const ValueKey('statement-entry-dialog')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('statement-entry-ref')), findsOneWidget);
    expect(find.text('Invoice'), findsOneWidget);
    expect(find.byKey(const ValueKey('statement-entry-actions')),
        findsOneWidget);
    for (final k in [
      'statement-entry-preview',
      'statement-entry-download',
      'statement-entry-costs',
      'statement-entry-edit',
      'statement-entry-void',
    ]) {
      final button = find.byKey(ValueKey(k));
      await t.ensureVisible(button);
      await t.pumpAndSettle();
      expect(button.hitTestable(), findsOneWidget, reason: k);
    }
    expect(t.takeException(), isNull);
  });

  // Release 3 (P13; screens review SCR-1): a journal is one entry of several
  // lines, and its download prints every line, not the pressed row's half.
  testWidgets('Download voucher on a journal of two lines prints both lines, '
      'debit and credit', (t) async {
    final papers = _Papers();
    fileHandOver = papers;
    addTearDown(() => fileHandOver = const FileHandOver());
    await _openStatement(t, me: _ceo, fin: _finManager);
    await t.tap(
        find.byKey(const ValueKey('statement-open-MF-JV-261220-001')));
    await t.pumpAndSettle();
    expect(find.text('Download voucher'), findsOneWidget);
    await t.runAsync(() async {
      await t.tap(find.byKey(const ValueKey('statement-entry-download')));
      await Future<void>.delayed(const Duration(seconds: 2));
    });
    await t.pumpAndSettle(const Duration(seconds: 1));
    final text = _pdfText(papers.files['pdf'], 'statement-entry-voucher');
    if (text == null) return markTestSkipped('pdftotext is not installed');
    // The debit side and the credit side of the whole journal; the account
    // both lines share is the journal's clearing and is not a side.
    expect(text, contains('Accounts Receivable'));
    expect(text, contains('Cash in Hand'));
    expect(text, isNot(contains('Visa Sales')));
  });

  // Release 3 (P12; screens review SCR-2): "Debit on statement", "Credit on
  // statement" and "Balance after" are the party's rows; a line that moves
  // nothing of the party (a journal's bank side, opened whole from the
  // General Ledger) has none to show.
  testWidgets('the statement rows show only for a line that moves the '
      'party\'s account', (t) async {
    Widget opener(FinTxn txn) => Builder(
          builder: (context) => TextButton(
            onPressed: () => showStatementEntry(
              context,
              party: _agent,
              txn: txn,
              line: StatementLine(
                date: txn.date,
                voucherLabel: 'Journal',
                ref: txn.refNo,
                details: txn.description,
                debit: 0,
                credit: 0,
                balance: 113190,
              ),
              canEdit: false,
            ),
            child: const Text('open'),
          ),
        );
    // t4: Dr Visa Sales / Cr Cash in Hand, the journal's other line.
    await _pump(t, opener(_txns[3]), me: _ceo, fin: _finManager);
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('statement-entry-dialog')),
        findsOneWidget);
    expect(find.text('Debit on statement'), findsNothing);
    expect(find.text('Credit on statement'), findsNothing);
    expect(find.text('Balance after'), findsNothing);
    await t.tap(find.text('Close').last);
    await t.pumpAndSettle();
    // t2, the receipt: the party's own row, with its three figures.
    await _pump(t, opener(_txns[1]), me: _ceo, fin: _finManager);
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text('Debit on statement'), findsOneWidget);
    expect(find.text('Credit on statement'), findsOneWidget);
    expect(find.text('Balance after'), findsOneWidget);
  });
}
