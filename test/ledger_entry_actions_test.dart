// Release 3's actions file, lib/features/admin/ledger_entry_actions.dart:
// the one door every screen's Void, Approve, Un-void and Edit go through.
// (1) With a fake writer: each action's plan › confirm › the writer's call,
// each refusal in the box (key 'refusal') with its exact sentence, a hidden
// Un-void that shows nothing. (2) With the real AdminRepo and the real
// FirestoreLedgerEntryWriter on the in-memory Firestore, through the
// dialogs: the audit's LINK-04 sequence, the riyal receipt with its
// exchange line (P2), a combined receipt over three invoices, a cancelled
// invoice with and without a standing refund (decision 2), the un-void
// refused when paid again, OVERLAP C3's limit case as L-1 settles it, a
// receipt voided before the books tracked Paid (decision 3), the D8
// correction. (3) The edit dialogs. (4) A 10-line void confirm on a phone.
// (5) The lines section for every kind of entry. Made-up books only:
// Sample Agency, Test Traveller One.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_allocation.dart'
    show allocationsUnreadText;
import 'package:mavensfly/data/invoice_payment.dart' show refundedReceiptText;
import 'package:mavensfly/data/ledger_entry.dart';
import 'package:mavensfly/data/ledger_entry_writer.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/ledger_entry_actions.dart';

import 'support/console_look.dart';
import 'support/mem_firestore.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

// ── The books ────────────────────────────────────────────────────────────

const me = 'accounts@example.test';
const kJv = 'JV-261215-000001';
const kInv = 'MF-INV-261201-0002';
const kRcp = 'MF-RCP-261201-0002-P40000';
const kVch = 'MF-VCH-261210-000031';
const ledgerSuffix = ' from the General Ledger';

/// Accounts, with the Excess Amount right the rule reads (`invoices.edit`).
const manager = StaffMember(
  email: me,
  name: 'Accounts Manager',
  department: Department.accounts,
  role: 'deptAdmin',
  perms: {'invoices.view': true, 'invoices.edit': true},
);

/// A login that may void but may not change invoices (L-1).
const voider = StaffMember(
  email: 'voider@example.test',
  name: 'Voider',
  department: Department.accounts,
  perms: {'invoices.view': true},
);

const managerPerms = FinanceUser(email: me, admin: true);
const voiderPerms = FinanceUser(
  email: 'voider@example.test',
  perms: {'view': true, 'void': true, 'edit': true},
);

const chart = <Map<String, dynamic>>[
  {'id': 'cash', 'name': 'Cash in Hand', 'type': 'asset', 'isCash': true},
  {'id': 'bank', 'name': 'Bank Account', 'type': 'asset', 'isCash': true},
  {'id': 'ar', 'name': 'Accounts Receivable', 'type': 'asset'},
  {
    'id': 'ar_agents',
    'name': 'Receivable - Travel Agents',
    'type': 'asset',
    'parentId': 'ar',
  },
  {'id': 'jclear', 'name': 'Journal Clearing', 'type': 'asset'},
  {'id': 'rent', 'name': 'Office Rent', 'type': 'expense'},
  {'id': 'cos_hotels', 'name': 'Cost of Hotels', 'type': 'expense'},
  {'id': 'ap', 'name': 'Accounts Payable', 'type': 'liability'},
  {'id': 'taxes_payable', 'name': 'Taxes Payable', 'type': 'liability'},
  {'id': 'sales_umrah', 'name': 'Sales - Umrah', 'type': 'income'},
  {'id': 'fx_gain', 'name': 'Exchange Gain', 'type': 'income'},
];

final accounts = [
  for (final a in chart) FinAccount.fromMap(a['id'] as String, a),
];

const agency = Party(
  id: 'AG9',
  name: 'Sample Agency',
  type: 'agent',
  code: 'AG-0009',
  phone: '0300-0000000',
);
const traveller = Party(id: 'c1', name: 'Test Traveller One');
const parties = [agency, traveller];

FinTxn row(
  String id,
  VoucherType voucher,
  String refNo, {
  String dr = 'rent',
  String cr = 'jclear',
  num amountPkr = 50000,
  String? party,
  String? invoiceId,
  String payGroup = '',
  bool voided = false,
  String voidReason = '',
  bool approved = true,
  DateTime? date,
  DateTime? createdAt,
  String currency = 'PKR',
  double fxRate = 1,
  num amountFx = 0,
  bool reconciled = false,
  String description = '',
  List<({String invoiceNumber, num amountPkr})> allocations = const [],
  num? paidLoweredPkr,
  String? attachmentData,
  String attachmentName = '',
  String voidedBy = '',
  DateTime? voidedAt,
}) => FinTxn(
  id: id,
  voucher: voucher,
  date: date ?? DateTime.utc(2026, 12, 15, 5),
  createdAt: createdAt ?? DateTime.utc(2026, 12, 15, 5),
  debitAccountId: dr,
  creditAccountId: cr,
  amountPkr: amountPkr,
  refNo: refNo,
  partyId: party,
  invoiceId: invoiceId,
  payGroup: payGroup,
  voided: voided,
  voidReason: voidReason,
  voidedBy: voidedBy,
  voidedAt: voidedAt,
  approved: approved,
  currency: currency,
  fxRate: fxRate,
  amountFx: amountFx,
  reconciled: reconciled,
  description: description,
  invoiceAllocations: allocations,
  paidLoweredPkr: paidLoweredPkr,
  attachmentData: attachmentData,
  attachmentName: attachmentName,
  createdBy: me,
);

InvoiceDoc invoice(
  String number, {
  String id = 'inv-2',
  String status = 'partial',
  num paidPkr = 40000,
  num totalPkr = 100000,
  String kind = 'invoice',
  String? relatedNumber,
  String receiptGroup = '',
}) => InvoiceDoc(
  id: id,
  number: number,
  kind: kind,
  status: status,
  paidPkr: paidPkr,
  relatedNumber: relatedNumber,
  receiptGroup: receiptGroup,
  customerName: 'Test Traveller One',
  phone: '',
  dept: 'umrah',
  items: [InvoiceItem(title: 'Umrah package', unitPkr: totalPkr)],
);

/// A receipt document, keyed by its number.
InvoiceDoc receiptDoc(
  String number,
  String of, {
  String status = 'paid',
  num pkr = 40000,
}) => invoice(
  number,
  id: number,
  kind: 'receipt',
  status: status,
  relatedNumber: of,
  paidPkr: pkr,
  totalPkr: pkr,
);

/// The two rows of a journal from New Voucher.
List<FinTxn> jv({bool approved = true, bool voided = false}) => [
  row('a', VoucherType.journal, kJv, approved: approved, voided: voided),
  row(
    'b',
    VoucherType.journal,
    kJv,
    dr: 'jclear',
    cr: 'bank',
    approved: approved,
    voided: voided,
  ),
];

FinTxn receipt({
  String id = 'r',
  String refNo = kRcp,
  String? invoiceId = 'inv-2',
  bool voided = false,
  num? mark,
  num amountPkr = 40000,
}) => row(
  id,
  VoucherType.receipt,
  refNo,
  dr: 'bank',
  cr: 'ar',
  amountPkr: amountPkr,
  party: 'c1',
  invoiceId: invoiceId,
  voided: voided,
  paidLoweredPkr: mark,
);

// ── The fakes ────────────────────────────────────────────────────────────

class FakeWriter implements LedgerEntryWriter {
  final calls = <String>[];
  List<FinTxn>? voidedLines;
  bool? voided;
  List<ReceiptPaidChange>? receipts;
  List<FinTxn>? approvedLines;
  FinTxn? detailsLine;
  DateTime? detailsDate;
  String? description;
  FinTxn? correctedOld;
  String? newRef;
  Map<String, dynamic>? copy;
  Map<String, dynamic>? blob;
  String? logAs;

  /// Thrown by every call, when set: the writer refused.
  Object? fail;

  void _call(String name, String log) {
    calls.add(name);
    logAs = log;
    if (fail != null) throw fail!;
  }

  @override
  Future<void> setVoided(
    List<FinTxn> lines, {
    required bool voided,
    List<ReceiptPaidChange> receipts = const [],
    required String logAs,
  }) async {
    voidedLines = lines;
    this.voided = voided;
    this.receipts = receipts;
    _call('setVoided', logAs);
  }

  @override
  Future<void> approve(List<FinTxn> lines, {required String logAs}) async {
    approvedLines = lines;
    _call('approve', logAs);
  }

  @override
  Future<void> setDetails({
    required FinTxn line,
    DateTime? date,
    required String description,
    required String logAs,
  }) async {
    detailsLine = line;
    detailsDate = date;
    this.description = description;
    _call('setDetails', logAs);
  }

  @override
  Future<void> correct({
    required FinTxn old,
    required String newRef,
    required Map<String, dynamic> copy,
    Map<String, dynamic>? blob,
    required String logAs,
  }) async {
    correctedOld = old;
    this.newRef = newRef;
    this.copy = copy;
    this.blob = blob;
    _call('correct', logAs);
  }
}

class FakeReader implements EntryInvoiceReader {
  FakeReader(this.docs, {this.fail = false});

  final List<InvoiceDoc> docs;
  final bool fail;
  final reads = <String>[];

  @override
  Future<InvoiceDoc?> byId(String id) async {
    reads.add('id:$id');
    if (fail) throw StateError('unavailable');
    return docs.where((d) => d.id == id).firstOrNull;
  }

  @override
  Future<List<InvoiceDoc>> byNumber(String number) async {
    reads.add('number:$number');
    if (fail) throw StateError('unavailable');
    return docs.where((d) => d.number == number).take(2).toList();
  }
}

class FakeReads implements EntryActionReads {
  FakeReads({
    this.booksMap,
    this.applied = const {},
    this.appliedFails = false,
    this.named = const [],
    this.namedFails = false,
  });

  Map<String, dynamic>? booksMap;
  Map<String, num> applied;
  bool appliedFails;
  List<InvoiceDoc> named;
  bool namedFails;

  @override
  Future<Map<String, dynamic>?> books() async => booksMap;

  @override
  Future<num?> appliedPkr(InvoiceDoc invoice) async =>
      appliedFails ? null : applied[invoice.number] ?? 0;

  @override
  Future<List<InvoiceDoc>?> invoicesNamedBy(Iterable<FinTxn> lines) async =>
      namedFails ? null : named;
}

// ── The host ─────────────────────────────────────────────────────────────

typedef Go = Future<bool> Function(BuildContext context, WidgetRef ref);

/// A page with a Go button, and a window (a dialog) with its own Go
/// button: the actions say their refusals differently on each.
class _Launcher extends ConsumerWidget {
  const _Launcher({required this.go, required this.onResult});

  final Go go;
  final void Function(bool) onResult;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The screens that call the actions watch these lists already; the
    // actions read them at the press.
    ref.watch(staffSelfProvider);
    ref.watch(finPermsProvider);
    ref.watch(finTxnsProvider);
    ref.watch(invoicesProvider);
    ref.watch(finAccountsProvider);
    ref.watch(partiesProvider);
    return Column(
      children: [
        TextButton(
          key: const ValueKey('go-page'),
          onPressed: () async => onResult(await go(context, ref)),
          child: const Text('Go on the page'),
        ),
        TextButton(
          key: const ValueKey('open'),
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => AlertDialog(
              key: const ValueKey('the-window'),
              title: const Text('A window'),
              content: Consumer(
                builder: (context, ref, _) => TextButton(
                  key: const ValueKey('go-window'),
                  onPressed: () async => onResult(await go(context, ref)),
                  child: const Text('Go in the window'),
                ),
              ),
            ),
          ),
          child: const Text('Open the window'),
        ),
      ],
    );
  }
}

bool? lastResult;

Widget host(
  Go go, {
  StaffMember who = manager,
  FinanceUser perms = managerPerms,
  List<FinTxn> ledger = const [],
  List<InvoiceDoc> docs = const [],
  Stream<List<FinTxn>> Function()? ledgerStream,
  Stream<List<InvoiceDoc>> Function()? docsStream,
  LedgerEntryWriter? writer,
  EntryInvoiceReader? reader,
  EntryActionReads? reads,
  List overrides = const [],
}) {
  lastResult = null;
  return ProviderScope(
    // A fresh scope each time: a later host may override other providers.
    key: UniqueKey(),
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(who)),
      finPermsProvider.overrideWithValue(perms),
      finTxnsProvider.overrideWith(
        (ref) => ledgerStream?.call() ?? Stream.value(ledger),
      ),
      invoicesProvider.overrideWith(
        (ref) => docsStream?.call() ?? Stream.value(docs),
      ),
      finAccountsProvider.overrideWith((ref) => Stream.value(accounts)),
      partiesProvider.overrideWith((ref) => Stream.value(parties)),
      if (writer != null) ledgerEntryWriterProvider.overrideWithValue(writer),
      if (reader != null) entryInvoiceReaderProvider.overrideWithValue(reader),
      if (reads != null) entryActionReadsProvider.overrideWithValue(reads),
      ...overrides,
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.console,
      builder: consoleLookBuilder,
      home: Scaffold(
        body: _Launcher(go: go, onResult: (r) => lastResult = r),
      ),
    ),
  );
}

void windowSize(WidgetTester t, Size size) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

/// Lets the fakes, the store and the screen answer each other.
Future<void> settle(WidgetTester t, [int turns = 12]) async {
  for (var i = 0; i < turns; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await t.pump(const Duration(milliseconds: 60));
  }
}

Finder key(String k) => find.byKey(ValueKey(k));
final refusalBox = key('refusal');

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 100));
  await t.tap(f);
  await settle(t);
}

/// Opens the window and presses Go in it.
Future<void> goInWindow(WidgetTester t) async {
  await tap(t, key('open'));
  await tap(t, key('go-window'));
}

/// Every word on the screen, or in [of], in order (a DetailRow's value is a
/// SelectableText).
String wordsOf(WidgetTester t, [Finder? of]) {
  final texts = find.byWidgetPredicate((w) => w is Text || w is SelectableText);
  return [
    for (final e
        in (of == null ? texts : find.descendant(of: of, matching: texts))
            .evaluate())
      switch (e.widget) {
        Text(:final data, :final textSpan) =>
          data ?? textSpan?.toPlainText() ?? '',
        SelectableText(:final data) => data ?? '',
        _ => '',
      },
  ].join(' | ');
}

/// The words of the topmost dialog.
String dialogWords(WidgetTester t) => wordsOf(t, find.byType(AlertDialog).last);

String bar(WidgetTester t) => find.byType(SnackBar).evaluate().isEmpty
    ? '(no bar)'
    : wordsOf(t, find.byType(SnackBar).last);

/// The button that says [text], whatever its kind.
Finder button(String text) => find.ancestor(
  of: find.text(text),
  matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
);

Rect screen(WidgetTester t) => Offset.zero & t.view.physicalSize;

bool hitTestable(WidgetTester t, Finder f) {
  final r = t.getRect(f);
  final hit = t.hitTestOnBinding(r.center);
  return hit.path.any((h) => h.target == t.renderObject(f));
}

void main() {
  late MemStore store;

  setUpAll(() async {
    store = await installMemFirestore();
    await installSignedIn();
    await loadConsoleFonts();
  });
  setUp(() => store.clear());

  // ── (1) The actions with a fake writer ─────────────────────────────

  group('voidEntry with a fake writer', () {
    testWidgets('a 2-line journal from the window: the confirm lists both '
        'lines by name; one setVoided with both ids, the activity with the '
        'opener; the posted card', (t) async {
      final writer = FakeWriter();
      final lines = jv();
      await t.pumpWidget(
        host(
          (c, ref) => voidEntry(
            c,
            ref,
            lines[1],
            ledger: lines,
            invoices: const [],
            from: ledgerSuffix,
          ),
          ledger: lines,
          writer: writer,
          reads: FakeReads(),
        ),
      );
      await goInWindow(t);
      expect(find.text('Void $kJv?'), findsOneWidget);
      expect(
        dialogWords(t),
        contains(
          'This voids the whole entry: all 2 lines.\n'
          '• Dr Office Rent Rs 50,000\n'
          '• Cr Bank Account Rs 50,000\n'
          'They leave every balance',
        ),
      );
      await tap(t, button('Void all 2 lines'));
      expect(writer.calls, ['setVoided']);
      expect(writer.voidedLines!.map((x) => x.id), ['a', 'b']);
      expect(writer.voided, isTrue);
      expect(writer.receipts, isEmpty);
      expect(
        writer.logAs,
        'Voucher $kJv voided (2 lines, Rs 50,000)$ledgerSuffix',
      );
      expect(lastResult, isTrue);
      expect(bar(t), contains('Voucher $kJv voided (2 lines, Rs 50,000).'));
      expect(refusalBox, findsNothing);
    });

    testWidgets('Cancel at the confirm writes nothing', (t) async {
      final writer = FakeWriter();
      final lines = jv();
      await t.pumpWidget(
        host(
          (c, ref) =>
              voidEntry(c, ref, lines[0], ledger: lines, invoices: const []),
          ledger: lines,
          writer: writer,
          reads: FakeReads(),
        ),
      );
      await goInWindow(t);
      await tap(t, button('Cancel'));
      expect(writer.calls, isEmpty);
      expect(lastResult, isFalse);
    });

    testWidgets('a receipt on an invoice: L-1\'s figures in the confirm, the '
        'receipt change in the write, L-1\'s success words', (t) async {
      final writer = FakeWriter();
      final r = receipt();
      final docs = [invoice(kInv), receiptDoc(kRcp, kInv)];
      await t.pumpWidget(
        host(
          (c, ref) => voidEntry(c, ref, r, ledger: [r], invoices: docs),
          ledger: [r],
          docs: docs,
          writer: writer,
          reads: FakeReads(),
        ),
      );
      await goInWindow(t);
      expect(find.text('Void $kRcp?'), findsOneWidget);
      expect(
        dialogWords(t),
        contains(
          '$kInv goes back from Rs 40,000 to Rs 0 paid, with Rs 100,000 to '
          'pay.',
        ),
      );
      await tap(t, button('Void receipt'));
      final c = writer.receipts!.single;
      expect(c.lineId, 'r');
      expect(c.receiptNumber, kRcp);
      expect(c.invoiceId, 'inv-2');
      expect(c.paidBefore, 40000);
      expect(c.paidAfter, 0);
      expect(c.statusAfter, 'unpaid');
      expect(c.documentStatus, 'cancelled');
      expect(c.markPkr, 40000);
      expect(bar(t), contains('$kRcp voided. $kInv now shows Rs 0 paid.'));
    });

    testWidgets('the writer refusing in words (changed while open): the '
        'sentence in the box, false', (t) async {
      final writer = FakeWriter()
        ..fail = StateError(EntryWords.changedWhileOpen(kJv));
      final lines = jv();
      await t.pumpWidget(
        host(
          (c, ref) =>
              voidEntry(c, ref, lines[0], ledger: lines, invoices: const []),
          ledger: lines,
          writer: writer,
          reads: FakeReads(),
        ),
      );
      await goInWindow(t);
      await tap(t, button('Void all 2 lines'));
      expect(refusalBox, findsOneWidget);
      expect(
        wordsOf(t, refusalBox),
        contains(EntryWords.changedWhileOpen(kJv)),
      );
      await tap(t, button('OK'));
      expect(lastResult, isFalse);
    });
  });

  group('the refusals, each in the box with its exact sentence', () {
    /// The box with its title and sentence; OK closes it, and only then
    /// does the action answer false.
    Future<void> expectBox(
      WidgetTester t, {
      required String title,
      required String message,
    }) async {
      expect(refusalBox, findsOneWidget);
      final words = wordsOf(t, refusalBox);
      expect(words, contains(title));
      expect(words, contains(message));
      expect(lastResult, isNull, reason: 'the box is still open');
      await tap(t, button('OK'));
      expect(refusalBox, findsNothing);
      expect(lastResult, isFalse);
    }

    testWidgets('closed month', (t) async {
      final writer = FakeWriter();
      final lines = jv();
      await t.pumpWidget(
        host(
          (c, ref) =>
              voidEntry(c, ref, lines[0], ledger: lines, invoices: const []),
          ledger: lines,
          writer: writer,
          reads: FakeReads(
            booksMap: {'closedUntilIso': '2026-12-31T19:00:00.000Z'},
          ),
        ),
      );
      await goInWindow(t);
      await expectBox(
        t,
        title: 'December 2026 is closed',
        message:
            'December 2026 is closed, so $kJv cannot be voided. Ask the CEO '
            'to reopen the month. Nothing was changed.',
      );
      expect(writer.calls, isEmpty);
    });

    testWidgets('the advance, with and without Excess Amount money applied '
        '(OVERLAP C2)', (t) async {
      final adv = receipt(refNo: '$kInv-ADV', id: 'adv');
      final docs = [invoice(kInv)];
      for (final applied in [0, 150000]) {
        final writer = FakeWriter();
        await t.pumpWidget(
          host(
            (c, ref) => voidEntry(c, ref, adv, ledger: [adv], invoices: docs),
            ledger: [adv],
            docs: docs,
            writer: writer,
            reads: FakeReads(applied: {kInv: applied}),
          ),
        );
        await goInWindow(t);
        expect(
          wordsOf(t, refusalBox),
          applied > 0
              ? contains('Take off, save $kInv, then apply the money again.')
              : isNot(contains('Take off')),
        );
        await expectBox(
          t,
          title: '$kInv-ADV cannot be voided here',
          message:
              'This is the advance taken on invoice $kInv. Change it in Edit '
              'invoice on $kInv. Nothing was changed.',
        );
        expect(writer.calls, isEmpty);
      }
    });

    testWidgets(
      'a login that may void but not change invoices (L-1, the lead\'s '
      'last paragraph)',
      (t) async {
        final writer = FakeWriter();
        final r = receipt();
        final docs = [invoice(kInv), receiptDoc(kRcp, kInv)];
        await t.pumpWidget(
          host(
            (c, ref) => voidEntry(c, ref, r, ledger: [r], invoices: docs),
            who: voider,
            perms: voiderPerms,
            ledger: [r],
            docs: docs,
            writer: writer,
            reads: FakeReads(),
          ),
        );
        await goInWindow(t);
        await expectBox(
          t,
          title: '$kRcp cannot be voided here',
          message:
              'Voiding this receipt also lowers Paid on $kInv, and your '
              'account may not change invoices. Ask the CEO or the Accounts '
              'Manager. Nothing was changed.',
        );
        expect(writer.calls, isEmpty);
      },
    );

    testWidgets('the invoice could not be read (R-2): nothing is decided', (
      t,
    ) async {
      final writer = FakeWriter();
      final r = receipt();
      await t.pumpWidget(
        host(
          (c, ref) => voidEntry(c, ref, r, ledger: [r], invoices: const []),
          ledger: [r],
          writer: writer,
          reader: FakeReader(const [], fail: true),
          reads: FakeReads(),
        ),
      );
      await goInWindow(t);
      await expectBox(
        t,
        title: '$kRcp cannot be voided here',
        message:
            'Could not check invoice $kInv. Nothing was changed. Try again.',
      );
      expect(writer.calls, isEmpty);
    });

    testWidgets('the Excess Amount money could not be read: the same words', (
      t,
    ) async {
      final writer = FakeWriter();
      final r = receipt();
      final docs = [invoice(kInv), receiptDoc(kRcp, kInv)];
      await t.pumpWidget(
        host(
          (c, ref) => voidEntry(c, ref, r, ledger: [r], invoices: docs),
          ledger: [r],
          docs: docs,
          writer: writer,
          reads: FakeReads(appliedFails: true),
        ),
      );
      await goInWindow(t);
      await expectBox(
        t,
        title: '$kRcp cannot be voided here',
        message: EntryWords.invoiceUnreadable(kInv),
      );
      expect(writer.calls, isEmpty);
    });

    testWidgets('an invoice outside the loaded list is read and the void '
        'goes ahead with its figures', (t) async {
      final writer = FakeWriter();
      final r = receipt();
      final reader = FakeReader([invoice(kInv), receiptDoc(kRcp, kInv)]);
      await t.pumpWidget(
        host(
          (c, ref) => voidEntry(c, ref, r, ledger: [r], invoices: const []),
          ledger: [r],
          writer: writer,
          reader: reader,
          reads: FakeReads(),
        ),
      );
      await goInWindow(t);
      expect(reader.reads, ['id:inv-2', 'id:$kRcp']);
      expect(dialogWords(t), contains('goes back from Rs 40,000 to Rs 0'));
      await tap(t, button('Void receipt'));
      expect(writer.receipts!.single.receiptNumber, kRcp);
    });

    testWidgets('D6: money applied to an invoice shows Release 2\'s dialog, '
        'nothing is written', (t) async {
      final writer = FakeWriter();
      final a = row('a', VoucherType.journal, kJv);
      final b = row(
        'b',
        VoucherType.journal,
        kJv,
        dr: 'jclear',
        cr: 'ar_agents',
        party: 'AG9',
        allocations: const [(invoiceNumber: kInv, amountPkr: 50000)],
      );
      final live = invoice(kInv);
      await t.pumpWidget(
        host(
          (c, ref) => voidEntry(c, ref, a, ledger: [a, b], invoices: [live]),
          ledger: [a, b],
          docs: [live],
          writer: writer,
          reads: FakeReads(named: [live]),
        ),
      );
      await goInWindow(t);
      expect(key('applied-refusal'), findsOneWidget);
      expect(refusalBox, findsNothing);
      await tap(t, button('Close'));
      expect(writer.calls, isEmpty);
      expect(lastResult, isFalse);
    });

    testWidgets('the allocations\' invoices could not be read: Release 2\'s '
        'words', (t) async {
      final writer = FakeWriter();
      final a = row('a', VoucherType.journal, kJv);
      final b = row(
        'b',
        VoucherType.journal,
        kJv,
        dr: 'jclear',
        cr: 'ar_agents',
        party: 'AG9',
        allocations: const [(invoiceNumber: kInv, amountPkr: 50000)],
      );
      await t.pumpWidget(
        host(
          (c, ref) => voidEntry(c, ref, a, ledger: [a, b], invoices: const []),
          ledger: [a, b],
          writer: writer,
          reads: FakeReads(namedFails: true),
        ),
      );
      await goInWindow(t);
      await expectBox(
        t,
        title: '$kJv cannot be voided here',
        message: allocationsUnreadText(b),
      );
      expect(writer.calls, isEmpty);
    });

    testWidgets('every line already void: a stale screen', (t) async {
      final writer = FakeWriter();
      final v = row(
        'v',
        VoucherType.expense,
        kVch,
        dr: 'rent',
        cr: 'cash',
        voided: true,
      );
      await t.pumpWidget(
        host(
          (c, ref) => voidEntry(c, ref, v, ledger: [v], invoices: const []),
          ledger: [v],
          writer: writer,
          reads: FakeReads(),
        ),
      );
      await goInWindow(t);
      await expectBox(
        t,
        title: '$kVch cannot be voided here',
        message: '$kVch is already void. Nothing was changed.',
      );
    });

    testWidgets('approve on a half-voided entry (R-4)', (t) async {
      final writer = FakeWriter();
      final lines = [
        row('a', VoucherType.journal, kJv, approved: false),
        row(
          'b',
          VoucherType.journal,
          kJv,
          dr: 'jclear',
          cr: 'bank',
          approved: false,
          voided: true,
        ),
      ];
      await t.pumpWidget(
        host(
          (c, ref) =>
              approveEntry(c, ref, lines[0], ledger: lines, invoices: const []),
          ledger: lines,
          writer: writer,
          reads: FakeReads(),
        ),
      );
      await goInWindow(t);
      await expectBox(
        t,
        title: 'Approve $kJv?',
        message:
            '1 of 2 lines of $kJv are void. Approving the rest would post '
            'half an entry. Void the whole entry instead, or ask the CEO or '
            'Finance Manager to un-void it.',
      );
      expect(writer.calls, isEmpty);
    });

    testWidgets('un-void of a receipt whose invoice was paid again (L-1)', (
      t,
    ) async {
      final writer = FakeWriter();
      final r = receipt(voided: true, mark: 40000);
      final docs = [
        invoice(kInv, paidPkr: 100000, status: 'paid'),
        receiptDoc(kRcp, kInv, status: 'cancelled'),
      ];
      await t.pumpWidget(
        host(
          (c, ref) => unvoidEntry(c, ref, r, ledger: [r], invoices: docs),
          ledger: [r],
          docs: docs,
          writer: writer,
          reads: FakeReads(),
        ),
      );
      await goInWindow(t);
      await expectBox(
        t,
        title: '$kRcp cannot be un-voided here',
        message:
            '$kInv shows Rs 100,000 of Rs 100,000 paid. Un-voiding $kRcp '
            'would make it Rs 140,000, more than the invoice. If this money '
            'did arrive, post it as a receipt on the account and use Excess '
            'Amount.',
      );
      expect(writer.calls, isEmpty);
    });

    testWidgets('on a page the refusal is the red bar, not the box', (t) async {
      final lines = jv();
      await t.pumpWidget(
        host(
          (c, ref) =>
              voidEntry(c, ref, lines[0], ledger: lines, invoices: const []),
          ledger: lines,
          writer: FakeWriter(),
          reads: FakeReads(
            booksMap: {'closedUntilIso': '2026-12-31T19:00:00.000Z'},
          ),
        ),
      );
      await tap(t, key('go-page'));
      expect(refusalBox, findsNothing);
      expect(
        bar(t),
        contains('December 2026 is closed, so $kJv cannot be voided.'),
      );
      expect(lastResult, isFalse);
    });
  });

  group('approveEntry and unvoidEntry with a fake writer', () {
    testWidgets('approve: both pending lines, "Approve all 2 lines", one '
        'approve call', (t) async {
      final writer = FakeWriter();
      final lines = jv(approved: false);
      await t.pumpWidget(
        host(
          (c, ref) => approveEntry(
            c,
            ref,
            lines[1],
            ledger: lines,
            invoices: const [],
            from: EntryWords.fromStatementOf('Sample Agency'),
          ),
          ledger: lines,
          writer: writer,
          reads: FakeReads(),
        ),
      );
      await goInWindow(t);
      expect(find.text('Approve $kJv?'), findsOneWidget);
      expect(
        dialogWords(t),
        contains(
          'All 2 lines of this journal (Rs 50,000) will count in balances '
          'and reports.',
        ),
      );
      await tap(t, button('Approve all 2 lines'));
      expect(writer.calls, ['approve']);
      expect(writer.approvedLines!.map((x) => x.id), ['a', 'b']);
      expect(
        writer.logAs,
        'Voucher $kJv approved (2 lines) from the statement of Sample Agency',
      );
      expect(lastResult, isTrue);
    });

    testWidgets('un-void: both lines a person voided come back in one write', (
      t,
    ) async {
      final writer = FakeWriter();
      final lines = jv(voided: true);
      await t.pumpWidget(
        host(
          (c, ref) =>
              unvoidEntry(c, ref, lines[0], ledger: lines, invoices: const []),
          ledger: lines,
          writer: writer,
          reads: FakeReads(),
        ),
      );
      await goInWindow(t);
      expect(find.text('Un-void $kJv?'), findsOneWidget);
      expect(
        dialogWords(t),
        contains(
          'All 2 lines will count again in every balance, statement and '
          'report, exactly as originally posted.',
        ),
      );
      await tap(t, button('Un-void all 2 lines'));
      expect(writer.calls, ['setVoided']);
      expect(writer.voided, isFalse);
      expect(writer.voidedLines!.map((x) => x.id), ['a', 'b']);
      expect(writer.receipts, isEmpty);
      expect(writer.logAs, 'Voucher $kJv un-voided (2 lines)');
      expect(bar(t), contains('Voucher $kJv un-voided (2 lines).'));
    });

    testWidgets('un-void hidden (the system took the line off): false, '
        'nothing shown, nothing written', (t) async {
      final writer = FakeWriter();
      final taken = row(
        'x',
        VoucherType.journal,
        '$kInv-TAX',
        dr: 'ar',
        cr: 'taxes_payable',
        amountPkr: 5000,
        voided: true,
        voidReason: 'tax on $kInv reduced to zero',
      );
      await t.pumpWidget(
        host(
          (c, ref) =>
              unvoidEntry(c, ref, taken, ledger: [taken], invoices: const []),
          ledger: [taken],
          writer: writer,
          reads: FakeReads(),
        ),
      );
      await goInWindow(t);
      expect(lastResult, isFalse);
      expect(find.byType(AlertDialog), findsOneWidget, reason: 'the host');
      expect(refusalBox, findsNothing);
      expect(writer.calls, isEmpty);
      expect(
        unvoidHiddenReason(ledgerEntryOf(taken, [taken], const [])),
        EntryWords.hiddenAutomatic('tax on $kInv reduced to zero'),
      );
    });

    testWidgets('un-void of a receipt: Paid goes back up by the mark; a '
        'receipt without the mark says decision 3\'s sentence in the confirm '
        'and on the posted card', (t) async {
      for (final marked in [true, false]) {
        final writer = FakeWriter();
        final r = receipt(voided: true, mark: marked ? 40000 : null);
        final docs = [
          invoice(kInv, paidPkr: 0, status: 'unpaid'),
          receiptDoc(kRcp, kInv, status: 'cancelled'),
        ];
        await t.pumpWidget(
          host(
            (c, ref) => unvoidEntry(c, ref, r, ledger: [r], invoices: docs),
            ledger: [r],
            docs: docs,
            writer: writer,
            reads: FakeReads(),
          ),
        );
        await goInWindow(t);
        final words = dialogWords(t);
        if (marked) {
          expect(words, contains('$kInv goes from Rs 0 to Rs 40,000 paid'));
        } else {
          expect(words, contains(EntryWords.unvoidBeforeTracking(kInv)));
        }
        await tap(t, button('Un-void entry'));
        final c = writer.receipts!.single;
        expect(c.paidAfter, marked ? 40000 : 0);
        expect(c.documentStatus, 'paid');
        expect(
          bar(t),
          marked
              ? isNot(contains('before the books tracked it'))
              : contains(EntryWords.unvoidBeforeTracking(kInv)),
        );
        await settle(t, 40);
      }
    });
  });

  // ── (3) The edit dialogs with a fake writer ────────────────────────

  group('editEntry and showEntryEditor with a fake writer', () {
    final sar = row(
      'x',
      VoucherType.bill,
      kVch,
      dr: 'cos_hotels',
      cr: 'ap',
      amountPkr: 7315,
      party: 'AG9',
      currency: 'SAR',
      fxRate: 77,
      amountFx: 95,
      description: 'Hotel deposit',
      attachmentData: 'data:application/pdf;base64,AAAA',
      attachmentName: 'deposit.pdf',
      allocations: const [(invoiceNumber: 'MF-INV-X', amountPkr: 7315)],
    );

    Future<void> openEditor(
      WidgetTester t,
      FinTxn pressed,
      List<FinTxn> ledger,
      FakeWriter writer, {
      FinanceUser perms = managerPerms,
      List<InvoiceDoc> docs = const [],
      EntryInvoiceReader? reader,
      void Function(InvoiceDoc)? onInvoice,
      void Function(InvoiceDoc)? onReceipt,
      CostDeskOpener? onCostDesk,
    }) async {
      await t.pumpWidget(
        host(
          (c, ref) => editEntry(
            c,
            ref,
            pressed,
            ledger: ledger,
            invoices: docs,
            onEditInvoice: onInvoice ?? (_) {},
            onEditReceipt: onReceipt ?? (_) {},
            onCostDesk: onCostDesk,
            from: ledgerSuffix,
          ),
          perms: perms,
          ledger: ledger,
          docs: docs,
          writer: writer,
          reader: reader,
          reads: FakeReads(),
        ),
      );
      await goInWindow(t);
    }

    testWidgets('one line, the narration changed: setDetails in place with '
        '"Save", the amount untouched', (t) async {
      final writer = FakeWriter();
      final v = row(
        'v',
        VoucherType.expense,
        kVch,
        dr: 'rent',
        cr: 'cash',
        amountPkr: 6000.5,
        description: 'Rent',
      );
      await openEditor(t, v, [v], writer);
      expect(find.text('Edit $kVch'), findsOneWidget);
      expect(dialogWords(t), contains(EntryWords.editIntro(kVch, '$kVch-C1')));
      expect(find.text('Amount (PKR)'), findsOneWidget);
      expect(
        t.widget<TextField>(key('voucher-edit-amount')).controller!.text,
        '6000.5',
        reason: 'the exact figure, not round()',
      );
      expect(button('Save'), findsOneWidget);
      await t.enterText(key('voucher-edit-narration'), 'December rent');
      await tap(t, key('voucher-edit-save'));
      expect(writer.calls, ['setDetails']);
      expect(writer.detailsLine!.id, 'v');
      expect(writer.detailsDate, isNull, reason: 'the date did not change');
      expect(writer.description, 'December rent');
      expect(writer.logAs, 'Voucher $kVch edited: narration$ledgerSuffix');
      expect(lastResult, isTrue);
      expect(bar(t), contains('$kVch saved.'));
    });

    testWidgets('a riyal line: typed in SAR at the kept rate, the rupees '
        'shown; SAR 95 › 100 at 77 is the correction -C1 with the copy at '
        'Rs 7,700, the allocations carried, the inline paper as the blob', (
      t,
    ) async {
      final writer = FakeWriter();
      await openEditor(t, sar, [sar], writer);
      expect(find.text('Amount (SAR)'), findsOneWidget);
      expect(
        t.widget<TextField>(key('voucher-edit-amount')).controller!.text,
        '95',
      );
      expect(find.text('Rate 77 kept: SAR 95 = Rs 7,315'), findsOneWidget);
      expect(button('Save'), findsOneWidget);
      await t.enterText(key('voucher-edit-amount'), '100');
      await t.pump();
      expect(find.text('Rate 77 kept: SAR 100 = Rs 7,700'), findsOneWidget);
      expect(button('Void and post correction'), findsOneWidget);
      expect(button('Save'), findsNothing);
      await tap(t, key('voucher-edit-save'));
      expect(writer.calls, ['correct']);
      expect(writer.correctedOld!.id, 'x');
      expect(writer.newRef, '$kVch-C1');
      final copy = writer.copy!;
      expect(copy['refNo'], '$kVch-C1');
      expect(copy['amountPkr'], 7700);
      expect(copy['amountFx'], 100);
      expect(copy['fxRate'], 77);
      expect(copy['currency'], 'SAR');
      expect(copy['approved'], isTrue, reason: 'an approver, an approved line');
      expect(copy['voided'], isFalse);
      expect(copy['reconciled'], isFalse);
      expect(copy['attachmentData'], isNull);
      expect(
        (copy['invoiceAllocations'] as List).single['invoiceNumber'],
        'MF-INV-X',
        reason: 'C4: the copy carries the allocations',
      );
      expect(copy['description'], 'Correction of $kVch: Hotel deposit');
      expect(writer.blob, {
        'data': 'data:application/pdf;base64,AAAA',
        'name': 'deposit.pdf',
      });
      expect(
        writer.logAs,
        'Voucher $kVch corrected as $kVch-C1: Rs 7,315 to Rs 7,700'
        '$ledgerSuffix',
      );
      expect(bar(t), contains('$kVch voided and corrected as $kVch-C1.'));
    });

    testWidgets('the copy of a correction by somebody who may not approve '
        'waits for approval', (t) async {
      final writer = FakeWriter();
      await openEditor(t, sar, [sar], writer, perms: voiderPerms);
      await t.enterText(key('voucher-edit-amount'), '100');
      await tap(t, key('voucher-edit-save'));
      expect(writer.copy!['approved'], isFalse);
    });

    testWidgets('correcting the copy again gives -C2', (t) async {
      final writer = FakeWriter();
      final old = FinTxn.fromMap('x', {
        ...sar.toMap(),
        'voided': true,
        'voidReason': 'Corrected by $kVch-C1',
      });
      final copy = FinTxn.fromMap('corr_x', {
        ...sar.toMap(),
        'refNo': '$kVch-C1',
        'amountPkr': 7700,
        'amountFx': 100,
      });
      await openEditor(t, copy, [old, copy], writer);
      expect(
        dialogWords(t),
        contains(EntryWords.editIntro('$kVch-C1', '$kVch-C2')),
      );
      await t.enterText(key('voucher-edit-amount'), '110');
      await tap(t, key('voucher-edit-save'));
      expect(writer.newRef, '$kVch-C2');
      expect(writer.copy!['amountPkr'], 8470);
    });

    testWidgets('the bank line of a journal typed 45,000 moves no money '
        '(LINK-03 F): the whole-voucher box, the narration only', (t) async {
      final writer = FakeWriter();
      final lines = jv();
      await openEditor(t, lines[1], lines, writer);
      expect(find.text('Edit $kJv'), findsOneWidget);
      expect(key('voucher-edit-whole'), findsOneWidget);
      expect(find.text('Edit the whole voucher'), findsOneWidget);
      expect(
        dialogWords(t),
        contains(
          '$kJv is one entry of 2 lines. Changing the amount or date of one '
          'line would leave it out of balance. To change them: void the whole '
          'entry (all 2 lines go together), then post the corrected one from '
          'Journal Voucher.',
        ),
      );
      expect(key('voucher-edit-amount'), findsNothing);
      expect(key('voucher-edit-date'), findsNothing);
      expect(find.text('Narration (this line)'), findsOneWidget);
      // Which line it is stands under the box.
      expect(
        dialogWords(t),
        contains('Dr Journal Clearing · Cr Bank Account · Rs 50,000'),
      );
      // The probe's step: there is no amount box to type 45,000 into. The
      // narration saves alone.
      await t.enterText(key('voucher-edit-narration'), 'Bank side, 45,000?');
      await tap(t, key('voucher-edit-save'));
      expect(writer.calls, ['setDetails']);
      expect(writer.detailsLine!.id, 'b');
      expect(writer.detailsDate, isNull);
      expect(writer.description, 'Bank side, 45,000?');
      expect(writer.logAs, 'Voucher $kJv edited: narration$ledgerSuffix');
      expect(writer.correctedOld, isNull);
      expect(writer.voidedLines, isNull);
      expect(bar(t), contains('Narration of $kJv saved.'));
    });

    testWidgets('a receipt whose document is outside the loaded list: the '
        'receipt editor opens on the document read at the press; a receipt '
        'from before the documents opens the invoice it paid (SCR-9)',
        (t) async {
      final r = receipt();
      final inv = invoice(kInv);
      InvoiceDoc? receiptOpened;
      InvoiceDoc? invoiceOpened;
      await openEditor(
        t,
        r,
        [r],
        FakeWriter(),
        docs: [inv],
        reader: FakeReader([inv, receiptDoc(kRcp, kInv)]),
        onReceipt: (d) => receiptOpened = d,
        onInvoice: (d) => invoiceOpened = d,
      );
      expect(receiptOpened?.id, kRcp);
      expect(invoiceOpened, isNull);
      expect(lastResult, isTrue);
      receiptOpened = null;
      await openEditor(
        t,
        r,
        [r],
        FakeWriter(),
        docs: [inv],
        reader: FakeReader([inv]),
        onReceipt: (d) => receiptOpened = d,
        onInvoice: (d) => invoiceOpened = d,
      );
      expect(receiptOpened, isNull);
      expect(invoiceOpened?.id, 'inv-2');
      expect(lastResult, isTrue);
    });

    testWidgets('the routes: the invoice editor, the receipt editor, the cost '
        'desk, the doubled number, a void line', (t) async {
      InvoiceDoc? opened;
      final sale = row(
        's',
        VoucherType.sale,
        kInv,
        dr: 'ar',
        cr: 'sales_umrah',
        amountPkr: 100000,
        party: 'c1',
        invoiceId: 'inv-2',
      );
      final inv = invoice(kInv);
      await openEditor(
        t,
        sale,
        [sale],
        FakeWriter(),
        docs: [inv],
        onInvoice: (d) => opened = d,
      );
      expect(opened?.id, 'inv-2');
      expect(lastResult, isTrue);

      // An invoice outside the list: read first, then the same editor.
      opened = null;
      await openEditor(
        t,
        sale,
        [sale],
        FakeWriter(),
        reader: FakeReader([inv]),
        onInvoice: (d) => opened = d,
      );
      expect(opened?.id, 'inv-2');

      InvoiceDoc? receiptOpened;
      final r = receipt();
      await openEditor(
        t,
        r,
        [r],
        FakeWriter(),
        docs: [inv, receiptDoc(kRcp, kInv)],
        onReceipt: (d) => receiptOpened = d,
      );
      expect(receiptOpened?.id, kRcp);

      // A cost reversal points to the cost desk.
      final rev = row(
        'rev',
        VoucherType.journal,
        '$kInv-COST-1-REV',
        dr: 'ap',
        cr: 'cos_hotels',
        amountPkr: 7315,
        party: 'AG9',
      );
      EditRoute? desk;
      await openEditor(
        t,
        rev,
        [rev],
        FakeWriter(),
        docs: [inv],
        onCostDesk: (e, route) => desk = route,
      );
      expect(desk?.kind, EditRouteKind.costDesk);
      expect(desk?.title, EntryWords.costTitle);
      // Without the desk's callback, the pointer words.
      await openEditor(t, rev, [rev], FakeWriter(), docs: [inv]);
      expect(refusalBox, findsOneWidget);
      expect(wordsOf(t, refusalBox), contains(EntryWords.costTitle));
      expect(
        wordsOf(t, refusalBox),
        contains(EntryWords.costPointer('$kInv-COST-1-REV', kInv)),
      );
      await tap(t, button('OK'));

      // Two invoices carry the number: refused with the Edit words.
      final twin = invoice(kInv, id: 'inv-2b');
      final bare = row(
        's2',
        VoucherType.sale,
        kInv,
        dr: 'ar',
        cr: 'sales_umrah',
        amountPkr: 100000,
        party: 'c1',
      );
      await openEditor(t, bare, [bare], FakeWriter(), docs: [inv, twin]);
      expect(refusalBox, findsOneWidget);
      expect(
        wordsOf(t, refusalBox),
        contains(EntryWords.twoInvoicesEdit(kInv)),
      );
      await tap(t, button('OK'));

      // A void line: nothing opens.
      final gone = row('g', VoucherType.expense, kVch, voided: true);
      await openEditor(t, gone, [gone], FakeWriter());
      expect(lastResult, isFalse);
      expect(find.byType(AlertDialog), findsOneWidget, reason: 'the host');
    });
  });

  // ── (4) Phone ──────────────────────────────────────────────────────

  group('on a phone', () {
    // Five debits (1, 3, 5, 7, 9 thousand) and five credits of the same
    // amounts: a journal balances through its clearing account, as the
    // window writes it, and R-1 reads it as one entry only when it does.
    List<FinTxn> tenLines() => [
      for (var i = 1; i <= 10; i++)
        row(
          'l$i',
          VoucherType.journal,
          kJv,
          dr: i.isOdd ? 'rent' : 'jclear',
          cr: i.isOdd ? 'jclear' : 'bank',
          amountPkr: 1000 * (i.isOdd ? i : i - 1),
          party: i.isOdd ? 'AG9' : null,
        ),
    ];

    for (final size in const [Size(390, 844), Size(360, 640)]) {
      testWidgets('a 10-line void confirm at ${size.width.round()}x'
          '${size.height.round()}: every line listed, both buttons on the '
          'screen and hit-testable', (t) async {
        windowSize(t, size);
        final writer = FakeWriter();
        final lines = tenLines();
        await t.pumpWidget(
          host(
            (c, ref) =>
                voidEntry(c, ref, lines[3], ledger: lines, invoices: const []),
            ledger: lines,
            writer: writer,
            reads: FakeReads(),
          ),
        );
        await goInWindow(t);
        expect(t.takeException(), isNull);
        final words = dialogWords(t);
        for (var i = 1; i <= 10; i++) {
          expect(
            words,
            contains(
              i.isOdd
                  ? '• Dr Office Rent Rs ${i == 1 ? '1,000' : '$i,000'} '
                        '(Sample Agency)'
                  : '• Cr Bank Account Rs ${i - 1},000',
            ),
            reason: 'line $i',
          );
        }
        final cancel = button('Cancel');
        final confirm = button('Void all 10 lines');
        for (final f in [cancel, confirm]) {
          expect(screen(t).contains(t.getRect(f).center), isTrue);
          expect(hitTestable(t, f), isTrue);
        }
        await tap(t, confirm);
        expect(writer.voidedLines, hasLength(10));
      });
    }

    testWidgets('the editor and a refusal fit 360x640', (t) async {
      windowSize(t, const Size(360, 640));
      final writer = FakeWriter();
      final v = row('v', VoucherType.expense, kVch, dr: 'rent', cr: 'cash');
      await t.pumpWidget(
        host(
          (c, ref) => editEntry(
            c,
            ref,
            v,
            ledger: [v],
            invoices: const [],
            onEditInvoice: (_) {},
            onEditReceipt: (_) {},
          ),
          ledger: [v],
          writer: writer,
          reads: FakeReads(),
        ),
      );
      await goInWindow(t);
      expect(t.takeException(), isNull);
      final save = key('voucher-edit-save');
      expect(screen(t).contains(t.getRect(save).center), isTrue);
      expect(hitTestable(t, save), isTrue);
      await tap(t, button('Cancel'));
      await t.pumpWidget(
        host(
          (c, ref) => voidEntry(c, ref, v, ledger: [v], invoices: const []),
          ledger: [v],
          writer: writer,
          reads: FakeReads(
            booksMap: {'closedUntilIso': '2026-12-31T19:00:00.000Z'},
          ),
        ),
      );
      await goInWindow(t);
      expect(t.takeException(), isNull);
      expect(hitTestable(t, button('OK')), isTrue);
    });
  });

  // ── (5) The window's pieces ────────────────────────────────────────

  group('EntryLinesSection and the window helpers', () {
    Future<void> pumpSection(WidgetTester t, LedgerEntry e) async {
      await t.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            finAccountsProvider.overrideWith((ref) => Stream.value(accounts)),
            partiesProvider.overrideWith((ref) => Stream.value(parties)),
          ],
          child: MaterialApp(
            theme: AppTheme.console,
            home: Scaffold(
              body: SingleChildScrollView(child: EntryLinesSection(e)),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    testWidgets('a journal: This line and Line by name, the total balances', (
      t,
    ) async {
      final lines = jv();
      await pumpSection(t, ledgerEntryOf(lines[1], lines, const []));
      expect(key('entry-lines-section'), findsOneWidget);
      expect(find.text('ALL LINES OF THIS ENTRY'), findsOneWidget);
      expect(find.text('This line'), findsOneWidget);
      expect(find.text('Line'), findsOneWidget);
      final words = wordsOf(t);
      expect(
        words,
        contains('Dr Office Rent · Cr Journal Clearing · Rs 50,000'),
      );
      expect(
        words,
        contains('Dr Journal Clearing · Cr Bank Account · Rs 50,000'),
      );
      expect(find.text('Total of all lines — entry balances · Rs 50,000'), findsOneWidget);
    });

    testWidgets('a sale with its tax voided by a person: the line says VOID '
        'and the total says why, in the error colour', (t) async {
      final sale = row(
        's',
        VoucherType.sale,
        kInv,
        dr: 'ar',
        cr: 'sales_umrah',
        amountPkr: 100000,
        party: 'c1',
        invoiceId: 'inv-2',
      );
      final tax = row(
        'tx',
        VoucherType.journal,
        '$kInv-TAX',
        dr: 'ar',
        cr: 'taxes_payable',
        amountPkr: 5000,
        party: 'c1',
        invoiceId: 'inv-2',
        voided: true,
      );
      final e = ledgerEntryOf(sale, [sale, tax], const []);
      expect(e.kind, EntryKind.saleWithTax);
      await pumpSection(t, e);
      expect(
        wordsOf(t),
        contains(
          'Dr Accounts Receivable · Cr Taxes Payable · Rs 5,000 · '
          'Test Traveller One · VOID',
        ),
      );
      final total = t.widget<Text>(key('entry-lines-total'));
      expect(total.data, 'Out of balance: 1 of 2 lines is void');
      expect(total.style?.color, isNot(isNull));
      expect(
        total.style!.color,
        isNot(t.widget<Text>(find.text('This line').first).style?.color),
      );
    });

    testWidgets('a vendor payment waiting for approval says PENDING; a riyal '
        'receipt with its exchange line; the shares of a combined receipt; '
        'the shared-number sentence', (t) async {
      final share = row(
        'p1',
        VoucherType.payment,
        'MF-VPV-261215-0001-1',
        dr: 'ap',
        cr: 'bank',
        amountPkr: 152000,
        party: 'AG9',
        payGroup: 'MF-VPV-261215-0001',
        approved: false,
      );
      final fx = row(
        'p1fx',
        VoucherType.journal,
        'MF-VPV-261215-0001-1-FX',
        dr: 'cos_hotels',
        cr: 'ap',
        amountPkr: 5000,
        party: 'AG9',
        payGroup: 'MF-VPV-261215-0001',
        approved: false,
      );
      await pumpSection(t, ledgerEntryOf(share, [share, fx], const []));
      expect(
        wordsOf(t),
        contains(
          'Dr Accounts Payable · Cr Bank Account · Rs 152,000 · '
          'Sample Agency · PENDING',
        ),
      );

      const rcp = 'MF-RCP-261218-1002-F1';
      final riyal = row(
        'r',
        VoucherType.receipt,
        rcp,
        dr: 'bank',
        cr: 'ar',
        amountPkr: 75000,
        party: 'c1',
        currency: 'SAR',
        fxRate: 75,
        amountFx: 1000,
      );
      final fxd = row(
        'fxd',
        VoucherType.journal,
        'FXD-$rcp',
        dr: 'bank',
        cr: 'fx_gain',
        amountPkr: 1000,
        party: 'c1',
      );
      final re = ledgerEntryOf(fxd, [riyal, fxd], const []);
      expect(re.kind, EntryKind.receiptWithExchange);
      await pumpSection(t, re);
      expect(find.text('This line'), findsOneWidget);
      expect(
        wordsOf(t),
        contains('Dr Bank Account · Cr Exchange Gain · Rs 1,000'),
      );
      expect(find.text('Total of all lines — entry balances · Rs 76,000'), findsOneWidget);

      const mark = '${kCombinedReceiptMark}261201-0001';
      FinTxn s(String id, String ref, num pkr) => row(
        id,
        VoucherType.receipt,
        ref,
        dr: 'bank',
        cr: 'ar',
        amountPkr: pkr,
        party: 'c1',
        description: 'Three invoices paid together $mark',
      );
      final shares = [
        s('s1', kRcp, 40000),
        s('s2', 'MF-RCP-261201-0003-P30000', 30000),
        s('s3', 'MF-RCP-261201-0004-P20000', 20000),
      ];
      final ce = ledgerEntryOf(shares[1], shares, const []);
      expect(ce.kind, EntryKind.combinedReceipt);
      await pumpSection(t, ce);
      expect(find.text('Line'), findsNWidgets(2));
      expect(find.text('Total of all lines — entry balances · Rs 90,000'), findsOneWidget);

      final twinA = row(
        't1',
        VoucherType.sale,
        kInv,
        dr: 'ar',
        cr: 'sales_umrah',
        amountPkr: 100000,
        party: 'c1',
      );
      final twinB = row(
        't2',
        VoucherType.sale,
        kInv,
        dr: 'ar',
        cr: 'sales_umrah',
        amountPkr: 90000,
        party: 'c1',
      );
      final tax = row(
        't3',
        VoucherType.journal,
        '$kInv-TAX',
        dr: 'ar',
        cr: 'taxes_payable',
        amountPkr: 5000,
        party: 'c1',
      );
      final shared = ledgerEntryOf(tax, [twinA, twinB, tax], const []);
      expect(shared.sharedNumber, isTrue);
      await pumpSection(t, shared);
      expect(find.text(EntryWords.sharedNumber), findsOneWidget);
    });

    test('voidedByLines, staffNameOf, correctionRows words, '
        'unvoidHiddenReason', () {
      final v = row(
        'v',
        VoucherType.expense,
        kVch,
        voided: true,
        voidedBy: 'nida.akram@example.test',
        voidedAt: DateTime.utc(2026, 12, 16, 8),
      );
      expect(voidedByLines(v), ['Voided by nida.akram on 16 Dec 2026']);
      expect(
        voidedByLines(
          v,
          nameOf: staffNameOf(const [
            StaffMember(
              email: 'nida.akram@example.test',
              name: 'Nida Akram',
              department: Department.accounts,
            ),
          ]),
        ),
        ['Voided by Nida Akram on 16 Dec 2026'],
      );
      // toMap never writes the void fields: the store's document carries
      // them, as the writer wrote them.
      final taken = FinTxn.fromMap('t', {
        ...v.toMap(),
        'voidedBy': 'nida.akram@example.test',
        'voidedAt': '2026-12-16T08:00:00.000Z',
        'voidReason': 'Corrected by $kVch-C1',
      });
      expect(voidedByLines(taken), [
        'Voided by nida.akram on 16 Dec 2026',
        'Reason: Corrected by $kVch-C1',
      ]);
      expect(voidedByLines(row('live', VoucherType.expense, kVch)), isEmpty);
      expect(
        unvoidHiddenReason(ledgerEntryOf(taken, [taken], const [])),
        EntryWords.hiddenCorrected('$kVch-C1'),
      );
      expect(
        unvoidHiddenReason(ledgerEntryOf(v, [v], const [])),
        isNull,
        reason: 'a person voided it: Un-void shows',
      );
      final cancelled = invoice(kInv, status: 'cancelled');
      final sale = row(
        's',
        VoucherType.sale,
        kInv,
        dr: 'ar',
        cr: 'sales_umrah',
        amountPkr: 100000,
        party: 'c1',
        invoiceId: 'inv-2',
        voided: true,
      );
      expect(
        unvoidHiddenReason(ledgerEntryOf(sale, [sale], [cancelled])),
        EntryWords.hiddenCancelled('sale', kInv),
      );
      expect(
        unvoidHiddenReasonText(ledgerEntryOf(sale, [sale], [cancelled]))?.key,
        const ValueKey('voucher-detail-unvoid-reason'),
      );
      expect(correctionRows(v), isEmpty);
      expect(correctionRows(taken), hasLength(1));
      expect(
        correctionRows(
          FinTxn.fromMap('c', {...v.toMap(), 'refNo': '$kVch-C1'}),
        ),
        hasLength(1),
      );
    });

    test('entryDisplayOrder: date, then createdAt, a sale before its receipt, '
        'then id', () {
      final d1 = DateTime.utc(2026, 12, 1);
      final d2 = DateTime.utc(2026, 12, 2);
      final c1 = DateTime.utc(2026, 12, 1, 5);
      final c2 = DateTime.utc(2026, 12, 1, 6);
      final later = row('later', VoucherType.expense, 'E', date: d2);
      final rcpSame = row(
        'rcp',
        VoucherType.receipt,
        kRcp,
        date: d1,
        createdAt: c1,
      );
      final saleSame = row(
        'sale',
        VoucherType.sale,
        kInv,
        date: d1,
        createdAt: c1,
      );
      final jvSame = row(
        'jv',
        VoucherType.journal,
        kJv,
        date: d1,
        createdAt: c1,
      );
      final created2 = row(
        'c2',
        VoucherType.expense,
        'E2',
        date: d1,
        createdAt: c2,
      );
      final noCreated = FinTxn.fromMap(
        'nc',
        {...row('nc', VoucherType.expense, 'E3', date: d1).toMap()}
          ..remove('createdAt'),
      );
      final idA = row('a', VoucherType.expense, 'E4', date: d1, createdAt: c1);
      final ordered = entryDisplayOrder([
        later,
        noCreated,
        rcpSame,
        created2,
        jvSame,
        idA,
        saleSame,
      ]);
      expect(ordered.map((t) => t.id), [
        'sale',
        'a',
        'jv',
        'rcp',
        'c2',
        'nc',
        'later',
      ]);
      // Deterministic for equal dates, however the list came.
      final again = entryDisplayOrder(ordered.reversed);
      expect(again.map((t) => t.id), ordered.map((t) => t.id));
    });
  });

  // ── (2) The real repository and the real writer ────────────────────

  group('the real AdminRepo and FirestoreLedgerEntryWriter on the in-memory '
      'database, through the dialogs', () {
    const member = StaffMember(
      email: me,
      name: 'Accounts',
      department: Department.accounts,
      perms: {
        'invoices.view': true,
        'invoices.create': true,
        'invoices.edit': true,
      },
    );
    final repo = AdminRepo(member);

    List<FinTxn> txns() => [
      for (final e in store.col('finTxns'))
        FinTxn.fromMap(e.key.split('/').last, e.value),
    ];
    List<InvoiceDoc> docs() => [
      for (final e in store.col('invoices'))
        InvoiceDoc.fromMap(e.key.split('/').last, e.value),
    ];
    Map<String, dynamic> raw(String path) => store.docs[path]!;
    FinTxn at(String id) => FinTxn.fromMap(id, raw('finTxns/$id'));
    InvoiceDoc inv(String id) => InvoiceDoc.fromMap(id, raw('invoices/$id'));
    List<Map<String, dynamic>> activities() => [
      for (final e in store.col('activity')) e.value,
    ];
    num balance(String account) {
      num b = 0;
      for (final t in txns()) {
        if (!isLiveTxn(t)) continue;
        if (t.debitAccountId == account) b += t.amountPkr;
        if (t.creditAccountId == account) b -= t.amountPkr;
      }
      return b;
    }

    void seed() {
      store.clear();
      for (final a in chart) {
        store.docs['finAccounts/${a['id']}'] = {
          ...a,
          'group': '',
          'openingPkr': 0,
          'order': 1,
          'enabled': true,
        };
      }
      store.docs['parties/AG9'] = {...agency.toMap()};
      store.docs['parties/c1'] = {...traveller.toMap()};
    }

    void put(FinTxn t, [Map<String, dynamic> extra = const {}]) {
      store.docs['finTxns/${t.id}'] = {...t.toMap(), ...extra};
    }

    void putInvoice(InvoiceDoc d) => store.docs['invoices/${d.id}'] = d.toMap();

    Future<String> saveInvoice({
      String number = kInv,
      num unitPkr = 100000,
    }) async => (await repo.saveInvoice(
      InvoiceDoc(
        number: number,
        partyType: 'b2b',
        agentId: 'AG9',
        customerName: 'Sample Agency',
        agencyName: 'Sample Agency',
        phone: '0300-0000000',
        dept: 'umrah',
        items: [InvoiceItem(title: 'Umrah package', unitPkr: unitPkr)],
        paymentMethod: 'Bank Transfer',
        createdAt: DateTime.utc(2026, 12, 1, 5),
      ),
    )).id;

    Future<void> pay(String id, num pkr, {int day = 1}) =>
        repo.recordInvoicePayment(
          inv(id),
          amountPkr: pkr,
          method: 'Cheque',
          paidAt: DateTime(2026, 12, day),
          reference: 'CHQ-$day',
        );

    /// The real providers behind the host: the lists follow the store.
    Widget real(Go go, {StaffMember who = member, EntryActionReads? reads}) =>
        host(
          go,
          who: who,
          reads: reads,
          ledgerStream: () => store.live(txns),
          docsStream: () => store.live(docs),
          overrides: [adminRepoProvider.overrideWithValue(repo)],
        );

    FinTxn receiptLine(String refNo) => txns().singleWhere(
      (t) => t.voucher == VoucherType.receipt && t.refNo == refNo,
    );

    testWidgets('LINK-04: void -P40000 (line void, document cancelled, Paid '
        '0, mark 40,000); Rs 40,000 again takes -P40000-2 and Paid 40,000; '
        'a re-save posts no advance; Un-void raises Paid to 80,000', (t) async {
      seed();
      final id = await saveInvoice();
      await pay(id, 40000);
      expect(inv(id).paidPkr, 40000);
      expect(balance('bank'), 40000);
      await t.pumpWidget(
        real(
          (c, ref) => voidEntry(
            c,
            ref,
            receiptLine(kRcp),
            ledger: txns(),
            invoices: docs(),
          ),
        ),
      );
      await goInWindow(t);
      expect(
        dialogWords(t),
        contains(
          '$kInv goes back from Rs 40,000 to Rs 0 paid, with Rs 100,000 to '
          'pay',
        ),
      );
      await tap(t, button('Void receipt'));
      expect(lastResult, isTrue);
      final voided = receiptLine(kRcp);
      expect(voided.voided, isTrue);
      expect(voided.voidedBy, me);
      expect(voided.paidLoweredPkr, 40000);
      expect(raw('invoices/$kRcp')['status'], 'cancelled');
      expect(inv(id).paidPkr, 0);
      expect(inv(id).status, 'unpaid');
      expect(balance('bank'), 0);
      expect(
        activities().where(
          (a) =>
              a['summary'] ==
              'Voucher $kRcp voided '
                  '(1 line, Rs 40,000)',
        ),
        hasLength(1),
      );
      expect(bar(t), contains('$kRcp voided. $kInv now shows Rs 0 paid.'));

      await pay(id, 40000, day: 2);
      final again = txns()
          .where((x) => x.voucher == VoucherType.receipt && !x.voided)
          .toList();
      expect(again.map((x) => x.refNo), ['$kRcp-2']);
      expect(inv(id).paidPkr, 40000);
      expect(balance('bank'), 40000);
      await repo.saveInvoice(
        InvoiceDoc.fromMap(id, {...raw('invoices/$id'), 'notes': 'checked'}),
        existingId: id,
      );
      expect(txns().where((x) => x.refNo == '$kInv-ADV' && !x.voided), isEmpty);
      expect(inv(id).paidPkr, 40000);

      await t.pumpWidget(
        real(
          (c, ref) => unvoidEntry(
            c,
            ref,
            receiptLine(kRcp),
            ledger: txns(),
            invoices: docs(),
          ),
        ),
      );
      await goInWindow(t);
      expect(
        dialogWords(t),
        contains('$kInv goes from Rs 40,000 to Rs 80,000 paid'),
      );
      await tap(t, button('Un-void entry'));
      expect(lastResult, isTrue);
      expect(inv(id).paidPkr, 80000);
      expect(inv(id).status, 'partial');
      expect(receiptLine(kRcp).voided, isFalse);
      expect(receiptLine(kRcp).paidLoweredPkr, isNull);
      expect(raw('invoices/$kRcp')['status'], 'paid');
      expect(balance('bank'), 80000);
    });

    group('a riyal receipt with its exchange line (P2 figures)', () {
      const rcp = 'MF-RCP-261218-1002-F1';
      const invNo = 'MF-INV-261218-1002';
      FinTxn riyal({bool voided = false}) => row(
        'r',
        VoucherType.receipt,
        rcp,
        dr: 'bank',
        cr: 'ar',
        amountPkr: 75000,
        party: 'c1',
        invoiceId: 'inv-f',
        currency: 'SAR',
        fxRate: 75,
        amountFx: 1000,
        voided: voided,
        date: DateTime.utc(2026, 12, 18, 5),
      );
      FinTxn fxd({bool voided = false}) => row(
        'fxd',
        VoucherType.journal,
        'FXD-$rcp',
        dr: 'bank',
        cr: 'fx_gain',
        amountPkr: 1000,
        party: 'c1',
        invoiceId: 'inv-f',
        voided: voided,
        date: DateTime.utc(2026, 12, 18, 5),
      );
      void seedRiyal({
        bool receiptVoided = false,
        bool fxdVoided = false,
        num paid = 75000,
        String status = 'paid',
        String docStatus = 'paid',
      }) {
        seed();
        put(riyal(voided: receiptVoided));
        put(fxd(voided: fxdVoided));
        putInvoice(
          invoice(
            invNo,
            id: 'inv-f',
            paidPkr: paid,
            totalPkr: 75000,
            status: status,
          ),
        );
        putInvoice(receiptDoc(rcp, invNo, status: docStatus, pkr: 75000));
      }

      testWidgets('Void on the exchange line: both lines void, bank 0, '
          'exchange gain 0, the document cancelled, Paid 0, the mark on the '
          'receipt line; Un-void puts all of it back', (t) async {
        seedRiyal();
        expect(balance('bank'), 76000);
        await t.pumpWidget(
          real(
            (c, ref) =>
                voidEntry(c, ref, at('fxd'), ledger: txns(), invoices: docs()),
          ),
        );
        await goInWindow(t);
        final words = dialogWords(t);
        expect(words, contains('Void $rcp?'));
        expect(
          words,
          contains(
            '$invNo goes back from Rs 75,000 to Rs 0 paid, with Rs '
            '75,000 to pay.',
          ),
        );
        expect(
          words,
          contains('Its exchange line FXD-$rcp is voided with it.'),
        );
        await tap(t, button('Void receipt'));
        expect(lastResult, isTrue);
        expect(at('r').voided, isTrue);
        expect(at('fxd').voided, isTrue);
        expect(at('r').paidLoweredPkr, 75000);
        expect(at('fxd').paidLoweredPkr, isNull);
        expect(balance('bank'), 0);
        expect(balance('fx_gain'), 0);
        expect(raw('invoices/$rcp')['status'], 'cancelled');
        expect(inv('inv-f').paidPkr, 0);
        expect(inv('inv-f').status, 'unpaid');

        await t.pumpWidget(
          real(
            (c, ref) =>
                unvoidEntry(c, ref, at('r'), ledger: txns(), invoices: docs()),
          ),
        );
        await goInWindow(t);
        expect(
          dialogWords(t),
          contains('$invNo goes from Rs 0 to Rs 75,000 paid'),
        );
        await tap(t, button('Un-void all 2 lines'));
        expect(lastResult, isTrue);
        expect(at('r').voided, isFalse);
        expect(at('fxd').voided, isFalse);
        expect(at('r').paidLoweredPkr, isNull);
        expect(inv('inv-f').paidPkr, 75000);
        expect(inv('inv-f').status, 'paid');
        expect(raw('invoices/$rcp')['status'], 'paid');
        expect(balance('bank'), 76000);
      });

      testWidgets('the half state of a one-line void before Release 3 '
          '(receipt void without a mark, exchange line live): Un-void brings '
          'the receipt only and leaves Paid, saying so; Void on the exchange '
          'line finishes the void with the "voided before" sentence', (
        t,
      ) async {
        seedRiyal(receiptVoided: true, paid: 75000, docStatus: 'cancelled');
        await t.pumpWidget(
          real(
            (c, ref) =>
                unvoidEntry(c, ref, at('r'), ledger: txns(), invoices: docs()),
          ),
        );
        await goInWindow(t);
        final words = dialogWords(t);
        expect(words, contains(EntryWords.unvoidBeforeTracking(invNo)));
        expect(words, isNot(contains('all 2 lines')));
        await tap(t, button('Un-void entry'));
        expect(lastResult, isTrue);
        expect(at('r').voided, isFalse);
        expect(inv('inv-f').paidPkr, 75000, reason: 'left alone');
        expect(raw('invoices/$rcp')['status'], 'paid');
        expect(bar(t), contains(EntryWords.unvoidBeforeTracking(invNo)));

        seedRiyal(receiptVoided: true, paid: 75000, docStatus: 'cancelled');
        await t.pumpWidget(
          real(
            (c, ref) =>
                voidEntry(c, ref, at('fxd'), ledger: txns(), invoices: docs()),
          ),
        );
        await goInWindow(t);
        final finish = dialogWords(t);
        expect(
          finish,
          contains(
            '1 of 2 lines of $rcp are already void. Voiding now takes '
            'out the rest, so the entry is void as a whole:',
          ),
        );
        expect(
          finish,
          contains(
            "$rcp was voided before and $invNo's Paid was not lowered "
            'then',
          ),
        );
        await tap(t, button('Void the remaining 1 line'));
        expect(lastResult, isTrue);
        expect(at('fxd').voided, isTrue);
        expect(balance('bank'), 0);
        expect(balance('fx_gain'), 0);
        expect(inv('inv-f').paidPkr, 75000, reason: 'no receipt line voided');
      });
    });

    testWidgets('a combined receipt over three invoices: each share\'s Paid '
        'before and after in the confirm, three lines, three documents and '
        'three Paid figures in one write; Un-void brings all three back', (
      t,
    ) async {
      seed();
      final ids = [
        for (final n in ['0003', '0004', '0005'])
          await saveInvoice(number: 'MF-INV-261201-$n', unitPkr: 100000),
      ];
      const group = 'MF-CRV-261201-0001';
      await repo.recordCombinedPayment(
        [
          (invoice: inv(ids[0]), amountPkr: 40000),
          (invoice: inv(ids[1]), amountPkr: 30000),
          (invoice: inv(ids[2]), amountPkr: 20000),
        ],
        group: group,
        method: 'Bank Transfer',
        paidAt: DateTime(2026, 12, 1),
        reference: 'HBL-1',
      );
      final shares = txns()
          .where((x) => x.voucher == VoucherType.receipt)
          .toList();
      expect(shares, hasLength(3));
      expect(inv(ids[0]).paidPkr, 40000);
      final pressed = shares.firstWhere((x) => x.amountPkr == 30000);
      await t.pumpWidget(
        real(
          (c, ref) =>
              voidEntry(c, ref, pressed, ledger: txns(), invoices: docs()),
        ),
      );
      await goInWindow(t);
      final words = dialogWords(t);
      expect(words, contains('Void payment $group?'));
      expect(words, contains('MF-INV-261201-0003: paid Rs 40,000 › Rs 0'));
      expect(words, contains('MF-INV-261201-0004: paid Rs 30,000 › Rs 0'));
      expect(words, contains('MF-INV-261201-0005: paid Rs 20,000 › Rs 0'));
      final writesBefore = store.writes.length;
      await tap(t, button('Void all 3 shares'));
      expect(lastResult, isTrue);
      for (final s in shares) {
        expect(at(s.id).voided, isTrue, reason: s.refNo);
        expect(at(s.id).paidLoweredPkr, s.amountPkr, reason: s.refNo);
        expect(raw('invoices/${s.refNo}')['status'], 'cancelled');
      }
      for (final id in ids) {
        expect(inv(id).paidPkr, 0, reason: id);
        expect(inv(id).status, 'unpaid', reason: id);
      }
      expect(
        store.writes.length - writesBefore,
        10,
        reason:
            'one transaction: three lines, three receipt documents, '
            'three invoices and the log',
      );
      expect(
        activities().where((a) => '${a['summary']}'.contains('voided')),
        hasLength(1),
        reason: 'one activity line for the whole combined receipt',
      );
      expect(balance('bank'), 0);

      await t.pumpWidget(
        real(
          (c, ref) => unvoidEntry(
            c,
            ref,
            at(pressed.id),
            ledger: txns(),
            invoices: docs(),
          ),
        ),
      );
      await goInWindow(t);
      await tap(t, button('Un-void all 3 lines'));
      expect(lastResult, isTrue);
      for (final s in shares) {
        expect(at(s.id).voided, isFalse, reason: s.refNo);
        expect(raw('invoices/${s.refNo}')['status'], 'paid');
      }
      expect(inv(ids[0]).paidPkr, 40000);
      expect(inv(ids[1]).paidPkr, 30000);
      expect(inv(ids[2]).paidPkr, 20000);
      expect(balance('bank'), 90000);
    });

    testWidgets('a cancelled invoice: Void refused while its refund stands '
        '(decision 2, refundedReceiptText), allowed when none does and the '
        'status stays cancelled', (t) async {
      seed();
      final id = await saveInvoice();
      await pay(id, 40000);
      final result = await repo.cancelInvoiceDoc(
        inv(id),
        refund: true,
        refundPkr: 40000,
      );
      expect(result.refunded, isNotEmpty);
      expect(inv(id).status, 'cancelled');
      final refund = txns().singleWhere(
        (x) => x.refNo.contains('-REFUND') && !x.voided,
      );
      await t.pumpWidget(
        real(
          (c, ref) => voidEntry(
            c,
            ref,
            receiptLine(kRcp),
            ledger: txns(),
            invoices: docs(),
          ),
        ),
      );
      await goInWindow(t);
      expect(refusalBox, findsOneWidget);
      expect(
        wordsOf(t, refusalBox),
        contains(
          refundedReceiptText(
            invoiceNumber: kInv,
            paidBackPkr: 40000,
            on: refund.date,
            entry: refund.refNo,
            notDone: 'Not voided',
          ),
        ),
      );
      await tap(t, button('OK'));
      expect(lastResult, isFalse);
      expect(receiptLine(kRcp).voided, isFalse);
      expect(raw('invoices/$kRcp')['status'], 'paid');

      // No refund: the void goes ahead, Paid down, the status stays.
      seed();
      final id2 = await saveInvoice(number: 'MF-INV-261201-0009');
      await pay(id2, 40000);
      await repo.cancelInvoiceDoc(inv(id2));
      expect(inv(id2).status, 'cancelled');
      expect(inv(id2).paidPkr, 40000);
      const rcp2 = 'MF-RCP-261201-0009-P40000';
      await t.pumpWidget(
        real(
          (c, ref) => voidEntry(
            c,
            ref,
            receiptLine(rcp2),
            ledger: txns(),
            invoices: docs(),
          ),
        ),
      );
      await goInWindow(t);
      expect(
        dialogWords(t),
        contains(
          'MF-INV-261201-0009 was cancelled; its Paid goes back from Rs '
          '40,000 to Rs 0 and its status stays cancelled.',
        ),
      );
      await tap(t, button('Void receipt'));
      expect(lastResult, isTrue);
      expect(receiptLine(rcp2).voided, isTrue);
      expect(inv(id2).paidPkr, 0);
      expect(inv(id2).status, 'cancelled');
      expect(raw('invoices/$rcp2')['status'], 'cancelled');
    });

    testWidgets('Un-void refused when the invoice was paid again meanwhile', (
      t,
    ) async {
      seed();
      final id = await saveInvoice();
      await pay(id, 40000);
      await t.pumpWidget(
        real(
          (c, ref) => voidEntry(
            c,
            ref,
            receiptLine(kRcp),
            ledger: txns(),
            invoices: docs(),
          ),
        ),
      );
      await goInWindow(t);
      await tap(t, button('Void receipt'));
      expect(inv(id).paidPkr, 0);
      await pay(id, 100000, day: 3);
      expect(inv(id).paidPkr, 100000);
      expect(inv(id).status, 'paid');
      await t.pumpWidget(
        real(
          (c, ref) => unvoidEntry(
            c,
            ref,
            receiptLine(kRcp),
            ledger: txns(),
            invoices: docs(),
          ),
        ),
      );
      await goInWindow(t);
      expect(refusalBox, findsOneWidget);
      expect(
        wordsOf(t, refusalBox),
        contains(
          '$kInv shows Rs 100,000 of Rs 100,000 paid. Un-voiding $kRcp would '
          'make it Rs 140,000, more than the invoice.',
        ),
      );
      expect(receiptLine(kRcp).voided, isTrue);
      expect(inv(id).paidPkr, 100000);
    });

    testWidgets('OVERLAP C3\'s limit case as L-1 settles it: Rs 150,000 '
        'applied, Paid saved earlier at Rs 200,000, receipt Rs 100,000: not a '
        'refusal, Paid stops at Rs 150,000 and the mark is 50,000', (t) async {
      seed();
      const invNo = 'MF-INV-261201-0007';
      const rcp = 'MF-RCP-261201-0007-P100000';
      put(receipt(id: 'r7', refNo: rcp, invoiceId: 'inv-7', amountPkr: 100000));
      putInvoice(
        invoice(invNo, id: 'inv-7', paidPkr: 200000, totalPkr: 300000),
      );
      putInvoice(receiptDoc(rcp, invNo, pkr: 100000));
      await t.pumpWidget(
        real(
          (c, ref) =>
              voidEntry(c, ref, at('r7'), ledger: txns(), invoices: docs()),
          reads: FakeReads(applied: {invNo: 150000}),
        ),
      );
      await goInWindow(t);
      expect(refusalBox, findsNothing);
      expect(
        dialogWords(t),
        contains(
          '$invNo goes back from Rs 200,000 to Rs 150,000 paid, with Rs '
          '150,000 to pay.',
        ),
      );
      await tap(t, button('Void receipt'));
      expect(lastResult, isTrue);
      expect(at('r7').voided, isTrue);
      expect(at('r7').paidLoweredPkr, 50000);
      expect(inv('inv-7').paidPkr, 150000);
      expect(inv('inv-7').status, 'partial');
    });

    testWidgets('a receipt voided before Release 3 (no mark): Un-void brings '
        'it back, leaves Paid alone and says decision 3\'s sentence', (
      t,
    ) async {
      seed();
      put(receipt(voided: true));
      putInvoice(invoice(kInv, paidPkr: 0, status: 'unpaid'));
      putInvoice(receiptDoc(kRcp, kInv, status: 'cancelled'));
      await t.pumpWidget(
        real(
          (c, ref) =>
              unvoidEntry(c, ref, at('r'), ledger: txns(), invoices: docs()),
        ),
      );
      await goInWindow(t);
      expect(dialogWords(t), contains(EntryWords.unvoidBeforeTracking(kInv)));
      await tap(t, button('Un-void entry'));
      expect(lastResult, isTrue);
      expect(at('r').voided, isFalse);
      expect(inv('inv-2').paidPkr, 0);
      expect(raw('invoices/$kRcp')['status'], 'paid');
      expect(bar(t), contains(EntryWords.unvoidBeforeTracking(kInv)));
    });

    testWidgets('the D8 correction with the real writer: SAR 95 › 100 at 77: '
        'the old line voided with "Corrected by …-C1" and its allocations '
        'moved to the copy; the copy approved for an approver; -C2 on the '
        'copy', (t) async {
      seed();
      final old = row(
        'x',
        VoucherType.bill,
        kVch,
        dr: 'cos_hotels',
        cr: 'ap',
        amountPkr: 7315,
        party: 'AG9',
        currency: 'SAR',
        fxRate: 77,
        amountFx: 95,
        description: 'Hotel deposit',
        allocations: const [(invoiceNumber: 'MF-INV-X', amountPkr: 7315)],
      );
      put(old);
      store.docs['finTxns/x/blob/main'] = {'data': 'data:…', 'name': 'd.pdf'};
      putInvoice(invoice('MF-INV-X', id: 'ix', status: 'cancelled'));
      Future<void> edit(String id) async {
        await t.pumpWidget(
          real(
            (c, ref) => editEntry(
              c,
              ref,
              at(id),
              ledger: txns(),
              invoices: docs(),
              onEditInvoice: (_) {},
              onEditReceipt: (_) {},
            ),
          ),
        );
        await goInWindow(t);
      }

      await edit('x');
      await t.enterText(key('voucher-edit-amount'), '100');
      await t.pump();
      expect(button('Void and post correction'), findsOneWidget);
      await tap(t, key('voucher-edit-save'));
      expect(lastResult, isTrue);
      final was = at('x');
      expect(was.voided, isTrue);
      expect(was.voidReason, 'Corrected by $kVch-C1');
      expect(was.voidedBy, me);
      expect(was.invoiceAllocations, isEmpty, reason: 'C4: moved');
      final made = at('corr_x');
      expect(made.refNo, '$kVch-C1');
      expect(made.amountPkr, 7700);
      expect(made.amountFx, 100);
      expect(made.approved, isTrue);
      expect(made.voided, isFalse);
      expect(made.invoiceAllocations.single.invoiceNumber, 'MF-INV-X');
      expect(raw('finTxns/corr_x/blob/main')['name'], 'd.pdf');
      expect(
        activities().last['summary'],
        'Voucher $kVch corrected as $kVch-C1: Rs 7,315 to Rs 7,700',
      );
      expect(bar(t), contains('$kVch voided and corrected as $kVch-C1.'));

      await edit('corr_x');
      expect(
        dialogWords(t),
        contains(EntryWords.editIntro('$kVch-C1', '$kVch-C2')),
      );
      await t.enterText(key('voucher-edit-amount'), '110');
      await tap(t, key('voucher-edit-save'));
      expect(lastResult, isTrue);
      expect(at('corr_x').voided, isTrue);
      expect(at('corr_x').voidReason, 'Corrected by $kVch-C2');
      expect(at('corr_corr_x').refNo, '$kVch-C2');
      expect(at('corr_corr_x').amountPkr, 8470);
    });
  });
}
