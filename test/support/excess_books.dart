/// Gill Travel's books as the audit of 21 December 2026 had them, for the
/// tests of the screens: a Rs 300,000 invoice, Rs 100,000 received on it,
/// Rs 150,000 received on account and applied to it with Excess Amount.
///
/// The invoices and the ledger are streams, as in the console: what a test
/// (or [FakeRepo]) changes in [ExcessBooks] shows on the screen. Nothing is
/// read from or written to a database; that is the job of
/// excess_amount_resave_test.dart.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/format.dart' show money2;
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_allocation.dart';
import 'package:mavensfly/data/ledger_entry.dart'
    show EntryWords, ReceiptPaidChange, correctionDocId;
import 'package:mavensfly/data/ledger_entry_writer.dart'
    show EntryInvoiceReader, LedgerEntryWriter;
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/repositories.dart' show paymentSettingsProvider;
import 'package:mavensfly/data/safeguards_api.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/excess_allocation_dialog.dart';
import 'package:mavensfly/features/admin/ledger_entry_actions.dart'
    show
        EntryActionReads,
        entryActionReadsProvider,
        entryInvoiceReaderProvider,
        ledgerEntryWriterProvider;

const kInv = 'MF-INV-261219-0001';
const kOnAccount = 'MF-VCH-261220-000077';
const kCreditNote = 'MF-CN-261220-101530';

const gill = Party(
    id: 'AG1',
    name: 'Gill Travel',
    type: 'agent',
    code: 'AG-0001',
    phone: '0300-7777777');

const accounts = <FinAccount>[
  FinAccount(
      id: 'cash', name: 'Cash in Hand', type: AccountType.asset, isCash: true),
  FinAccount(
      id: 'bank', name: 'Bank Account', type: AccountType.asset, isCash: true),
  FinAccount(id: 'ar', name: 'Accounts Receivable', type: AccountType.asset),
  FinAccount(
      id: 'ar_agents',
      name: 'Receivable - Travel Agents',
      type: AccountType.asset,
      parentId: 'ar'),
  FinAccount(
      id: 'sales_umrah', name: 'Sales - Umrah', type: AccountType.income),
  FinAccount(
      id: 'bad_debts', name: 'Bad Debts', type: AccountType.expense),
];

/// The Accounts & Finance Manager: posts, voids and edits entries.
const manager = StaffMember(
    email: 'accounts@example.test',
    name: 'Nida Akram',
    department: Department.accounts,
    role: 'deptAdmin',
    enabled: true);
const managerPerms = FinanceUser(
    email: 'accounts@example.test', admin: true, role: 'financeManager');

InvoiceDoc gillInvoice(
        {String id = 'inv1',
        String number = kInv,
        num paidPkr = 250000,
        String status = 'partial',
        String customer = 'Gill Travel',
        String agentId = 'AG1'}) =>
    InvoiceDoc(
      id: id,
      number: number,
      partyType: 'b2b',
      agentId: agentId,
      customerName: customer,
      agencyName: customer,
      phone: '0300-7777777',
      dept: 'umrah',
      serviceCategory: 'Umrah Package',
      items: const [InvoiceItem(title: 'Umrah package x 2', unitPkr: 300000)],
      paidPkr: paidPkr,
      status: status,
      paymentMethod: 'Bank Transfer',
      createdBy: 'accounts@example.test',
      createdAt: DateTime.utc(2026, 12, 19, 5),
    );

/// The receipt document of the Rs 100,000 received on the invoice.
final receiptDoc = InvoiceDoc(
  id: 'MF-RCP-261219-0001-P100000',
  number: 'MF-RCP-261219-0001-P100000',
  kind: 'receipt',
  partyType: 'b2b',
  agentId: 'AG1',
  customerName: 'Gill Travel',
  phone: '0300-7777777',
  dept: 'umrah',
  items: const [
    InvoiceItem(title: 'Payment against MF-INV-261219-0001', unitPkr: 100000),
  ],
  paidPkr: 100000,
  status: 'paid',
  paymentMethod: 'Bank Transfer',
  relatedNumber: kInv,
  paidAt: DateTime.utc(2026, 12, 19, 7),
  createdAt: DateTime.utc(2026, 12, 19, 7),
);

final sale = FinTxn(
  id: 'sale1',
  voucher: VoucherType.sale,
  date: DateTime(2026, 12, 19),
  debitAccountId: 'ar',
  creditAccountId: 'sales_umrah',
  amountPkr: 300000,
  partyId: 'AG1',
  invoiceId: 'inv1',
  refNo: kInv,
  description: 'AUTO · Invoice $kInv — Gill Travel',
);

final receipt = FinTxn(
  id: 'rcp1',
  voucher: VoucherType.receipt,
  date: DateTime(2026, 12, 19),
  debitAccountId: 'bank',
  creditAccountId: 'ar',
  amountPkr: 100000,
  partyId: 'AG1',
  invoiceId: 'inv1',
  refNo: 'MF-RCP-261219-0001-P100000',
  description: 'AUTO · Payment $kInv — Gill Travel via Bank Transfer',
);

/// Rs 150,000 received on account; [applied] of it on [on].
FinTxn onAccount(
        {num amountPkr = 150000,
        num applied = 150000,
        String on = kInv,
        String ref = kOnAccount,
        String id = 'onacc1',
        bool voided = false}) =>
    FinTxn(
      id: id,
      voucher: VoucherType.receipt,
      date: DateTime(2026, 12, 20),
      debitAccountId: 'bank',
      creditAccountId: 'ar_agents',
      amountPkr: amountPkr,
      partyId: 'AG1',
      refNo: ref,
      description: 'Gill Travel deposit · via Bank Transfer · Ref: MZN-77',
      createdBy: 'accounts@example.test',
      voided: voided,
      invoiceAllocations: [
        if (applied > 0) (invoiceNumber: on, amountPkr: applied),
      ],
    );

/// A Rs 20,000 credit note as the note dialog posts it.
FinTxn creditNote({num applied = 0}) => FinTxn(
      id: 'cn1',
      voucher: VoucherType.journal,
      date: DateTime(2026, 12, 20),
      debitAccountId: 'sales_umrah',
      creditAccountId: 'ar',
      amountPkr: 20000,
      partyId: 'AG1',
      refNo: kCreditNote,
      description: 'AUTO · Credit note $kCreditNote — Gill Travel: discount',
      invoiceAllocations: [
        if (applied > 0) (invoiceNumber: kInv, amountPkr: applied),
      ],
    );

/// Rs 5,000 written off by hand.
final badDebt = FinTxn(
  id: 'jv2',
  voucher: VoucherType.journal,
  date: DateTime(2026, 12, 21),
  debitAccountId: 'bad_debts',
  creditAccountId: 'ar',
  amountPkr: 5000,
  partyId: 'AG1',
  refNo: 'JV-2',
  description: 'Written off',
);

/// What the console has loaded, and a stand-in for the repository.
class ExcessBooks {
  ExcessBooks(
      {List<InvoiceDoc>? invoices,
      List<FinTxn>? txns,
      this.older = const [],
      this.parties = const [gill]})
      : invoices = ValueNotifier(invoices ?? [gillInvoice(), receiptDoc]),
        txns = ValueNotifier(txns ?? [sale, receipt, onAccount()]);

  final ValueNotifier<List<InvoiceDoc>> invoices;

  /// Invoices in the database that the console has not loaded: it holds the
  /// newest 250 only.
  final List<InvoiceDoc> older;
  final ValueNotifier<List<FinTxn>> txns;
  final List<Party> parties;
  late final repo = FakeRepo(this);

  /// The month-end lock as the server answers it.
  Future<Books> Function() lock = () async => const Books();

  InvoiceDoc invoice(String id) =>
      invoices.value.firstWhere((d) => d.id == id);
  FinTxn txn(String id) => txns.value.firstWhere((t) => t.id == id);

  void change(String id, Map<String, dynamic> fields) =>
      invoices.value = [
        for (final d in invoices.value)
          d.id == id ? InvoiceDoc.fromMap(id, {...d.toMap(), ...fields}) : d,
      ];
  void changeTxn(String id, Map<String, dynamic> fields) =>
      txns.value = [
        for (final t in txns.value)
          t.id == id ? FinTxn.fromMap(id, {...t.toMap(), ...fields}) : t,
      ];

  static Stream<T> _live<T>(ValueNotifier<T> v) {
    late final StreamController<T> out;
    void push() => out.add(v.value);
    out = StreamController<T>(
        onListen: () {
          push();
          v.addListener(push);
        },
        onCancel: () => v.removeListener(push));
    return out.stream;
  }

  /// [child] on these books, in the console's own theme.
  Widget console(Widget child,
          {StaffMember me = manager, FinanceUser fin = managerPerms}) =>
      ProviderScope(
        overrides: [
          staffSelfProvider.overrideWith((ref) => Stream.value(me)),
          finPermsProvider.overrideWithValue(fin),
          invoicesProvider.overrideWith((ref) => _live(invoices)),
          finTxnsProvider.overrideWith((ref) => _live(txns)),
          partiesProvider.overrideWith((ref) => Stream.value(parties)),
          finAccountsProvider.overrideWith((ref) => Stream.value(accounts)),
          docSettingsProvider.overrideWith((ref) => Stream.value(null)),
          paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
          documentEmailApiProvider.overrideWithValue(_NoEmails()),
          docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
          booksFetchProvider.overrideWithValue(() => lock()),
          adminRepoProvider.overrideWithValue(repo),
          // Release 3's doors write through the entry writer and read the
          // invoice directly: here they go through [FakeRepo] and these
          // books, so `calls`, `written` and `refuses` keep their meaning.
          ledgerEntryWriterProvider.overrideWithValue(BooksEntryWriter(this)),
          entryInvoiceReaderProvider.overrideWithValue(_BooksReader(this)),
          entryActionReadsProvider.overrideWithValue(_BooksReads(this)),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: Scaffold(body: child),
        ),
      );
}

/// Records what a screen asks of the repository, and does it to the books
/// for the two Excess Amount steps. Anything else a screen calls is an
/// error in the test.
class FakeRepo implements AdminRepo {
  FakeRepo(this._books);
  final ExcessBooks _books;

  /// `void onacc1`, `take off onacc1 from MF-INV-…`: in the order asked.
  final calls = <String>[];

  /// What the last write carried.
  Map<String, dynamic> written = const {};

  /// The month-end lock the last Take off was handed.
  Books? books;

  /// Thrown by the next call instead of doing it.
  Object? refuses;

  /// Thrown by every delete, and by every voucher posted.
  Object? deleteRefuses;
  Object? postRefuses;

  /// What saving an invoice answers.
  InvoiceSaveResult saveResult =
      const InvoiceSaveResult(id: 'inv1', ledgerPosted: true);
  InvoiceDoc? saved;
  num? paidWhenOpened;

  void _ask(String what) {
    calls.add(what);
    final no = refuses;
    refuses = null;
    if (no != null) throw no;
  }

  @override
  Future<void> takeOffExcessAllocation(
      {required FinTxn txn, required InvoiceDoc invoice, Books? books}) async {
    this.books = books;
    _ask('take off ${txn.id} from ${invoice.number}');
    final t = _books.txn(txn.id);
    final off = appliedTotalPkr(appliedToInvoice(invoice.number, [t]));
    final stays = money2(
        appliedTotalPkr(appliedToInvoice(invoice.number, _books.txns.value)) -
            off);
    _books.changeTxn(txn.id, {
      'invoiceAllocations': [
        for (final a in t.invoiceAllocations)
          if (a.invoiceNumber != invoice.number)
            {'invoiceNumber': a.invoiceNumber, 'amountPkr': a.amountPkr},
      ],
    });
    if (_books.invoices.value.every((d) => d.id != invoice.id)) return;
    final left = paidAfterTakeOff(_books.invoice(invoice.id), off,
        stillAppliedPkr: stays,
        own: ownMoneyOf(invoice.number, _books.txns.value));
    _books.change(
        invoice.id, {'paidPkr': left.paidPkr, 'status': left.status});
  }

  @override
  Future<void> allocateExcessAmount(
      {required FinTxn txn,
      required InvoiceDoc invoice,
      required num amountPkr}) async {
    _ask('apply $amountPkr of ${txn.id} to ${invoice.number}');
    final t = _books.txn(txn.id);
    _books.changeTxn(txn.id, {
      'invoiceAllocations': [
        for (final a in t.invoiceAllocations)
          {'invoiceNumber': a.invoiceNumber, 'amountPkr': a.amountPkr},
        {'invoiceNumber': invoice.number, 'amountPkr': amountPkr},
      ],
    });
    if (_books.invoices.value.every((d) => d.id != invoice.id)) return;
    final d = _books.invoice(invoice.id);
    _books.change(invoice.id, {
      'paidPkr': money2(d.paidPkr + amountPkr),
      'status': statusAfterAllocation(d, amountPkr),
    });
  }

  /// False while the invoices a voucher names cannot be read.
  bool canReadInvoices = true;

  @override
  Future<List<InvoiceDoc>?> invoicesNamedBy(Iterable<FinTxn> lines) async {
    if (!canReadInvoices) return null;
    final named = {
      for (final t in lines)
        for (final a in t.invoiceAllocations) a.invoiceNumber,
    };
    return [
      for (final d in [..._books.invoices.value, ..._books.older])
        if (named.contains(d.number)) d,
    ];
  }

  @override
  Future<void> saveDoc(String collection, String? id, Map<String, dynamic> data,
      {String? logAs}) async {
    _ask('save $collection/$id');
    // A write takes a moment, so the screen shows that it is saving.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    written = data;
    if (collection == 'finTxns' && id != null) _books.changeTxn(id, data);
  }

  @override
  Future<int> deleteInvoiceDoc(InvoiceDoc doc,
      {void Function(String note)? said}) async {
    if (deleteRefuses != null) throw deleteRefuses!;
    _ask('delete ${doc.number}');
    return 0;
  }

  @override
  Future<AutoPostResult> autoPost(
      {required VoucherType voucher,
      required String refNo,
      required num amountPkr,
      String? debitAccountId,
      String? creditAccountId,
      String debitAccount = '',
      AccountType debitType = AccountType.asset,
      String creditAccount = '',
      AccountType creditType = AccountType.income,
      String debitGroup = '',
      String creditGroup = '',
      bool debitIsCash = false,
      String description = '',
      String? dept,
      String? partyId,
      String? invoiceId,
      DateTime? date,
      String currency = 'PKR',
      double fxRate = 0,
      num amountFx = 0,
      bool onlyNew = false}) async {
    if (postRefuses != null) throw postRefuses!;
    _ask('post $refNo');
    return AutoPostResult.posted;
  }

  /// The combined receipt number of every press of Post, in order.
  final groups = <String>[];

  @override
  Future<InvoiceDoc> recordInvoicePayment(InvoiceDoc invoice,
      {required num amountPkr,
      required String method,
      required DateTime paidAt,
      String reference = '',
      String? accountId,
      String payerName = '',
      String remarks = '',
      String currency = 'PKR',
      double fxRate = 0,
      num amountFx = 0}) async {
    _ask('receive $amountPkr on ${invoice.number}');
    return receiptDoc;
  }

  @override
  Future<List<InvoiceDoc>> recordCombinedPayment(
      List<({InvoiceDoc invoice, num amountPkr})> shares,
      {required String group,
      required String method,
      required DateTime paidAt,
      String reference = '',
      String? accountId,
      String payerName = '',
      String remarks = '',
      String currency = 'PKR',
      double fxRate = 0,
      num? receivedPkr}) async {
    groups.add(group);
    _ask([
      'share',
      for (final s in shares) '${s.amountPkr} on ${s.invoice.number}',
    ].join(' '));
    return [for (final _ in shares) receiptDoc];
  }

  @override
  Future<InvoiceSaveResult> saveInvoice(InvoiceDoc doc,
      {String? existingId, num? paidWhenOpened, InvoiceDoc? opened}) async {
    _ask('save invoice ${doc.number}');
    saved = doc;
    this.paidWhenOpened = paidWhenOpened;
    return saveResult;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Release 3's entry writer over [FakeRepo]: every line goes through
/// `saveDoc`, so a test reads the write in `calls` and `written` as before,
/// the books follow, and `refuses` refuses it; a receipt's invoice follows
/// the Paid change the plan worked out.
class BooksEntryWriter implements LedgerEntryWriter {
  BooksEntryWriter(this._books);
  final ExcessBooks _books;

  @override
  Future<void> setVoided(List<FinTxn> lines,
      {required bool voided,
      List<ReceiptPaidChange> receipts = const [],
      required String logAs}) async {
    for (final t in lines) {
      await _books.repo
          .saveDoc('finTxns', t.id, {'voided': voided}, logAs: logAs);
    }
    for (final c in receipts) {
      if (c.invoiceId.isEmpty ||
          _books.invoices.value.every((d) => d.id != c.invoiceId)) {
        continue;
      }
      _books.change(
          c.invoiceId, {'paidPkr': c.paidAfter, 'status': c.statusAfter});
    }
  }

  @override
  Future<void> approve(List<FinTxn> lines, {required String logAs}) async {
    for (final t in lines) {
      await _books.repo
          .saveDoc('finTxns', t.id, {'approved': true}, logAs: logAs);
    }
  }

  @override
  Future<void> setDetails(
          {required FinTxn line,
          DateTime? date,
          required String description,
          required String logAs}) =>
      _books.repo.saveDoc(
          'finTxns',
          line.id,
          {
            if (date != null) 'date': date.toUtc().toIso8601String(),
            'description': description,
          },
          logAs: logAs);

  @override
  Future<void> correct(
      {required FinTxn old,
      required String newRef,
      required Map<String, dynamic> copy,
      Map<String, dynamic>? blob,
      required String logAs}) async {
    await _books.repo.saveDoc(
        'finTxns',
        old.id,
        {
          'voided': true,
          'voidReason': EntryWords.correctedByReason(newRef),
          'invoiceAllocations': const [],
        },
        logAs: logAs);
    final id = correctionDocId(old.id);
    final row = {...copy, 'refNo': newRef};
    await _books.repo.saveDoc('finTxns', id, row, logAs: logAs);
    // The copy is a new row: the books learn it here.
    if (_books.txns.value.every((t) => t.id != id)) {
      _books.txns.value = [..._books.txns.value, FinTxn.fromMap(id, row)];
    }
  }
}

/// The direct invoice read, from these books (the loaded ones and the
/// older ones the console has not loaded); it fails like the repository
/// while [FakeRepo.canReadInvoices] is off.
class _BooksReader implements EntryInvoiceReader {
  _BooksReader(this._books);
  final ExcessBooks _books;

  List<InvoiceDoc> get _all => [..._books.invoices.value, ..._books.older];

  void _check() {
    if (!_books.repo.canReadInvoices) throw StateError('unavailable');
  }

  @override
  Future<InvoiceDoc?> byId(String id) async {
    _check();
    return _all.where((d) => d.id == id).firstOrNull;
  }

  @override
  Future<List<InvoiceDoc>> byNumber(String number) async {
    _check();
    return _all.where((d) => d.number == number).take(2).toList();
  }
}

/// What the actions read before planning, from these books: the month-end
/// lock as the server answers it, the money applied with Excess Amount,
/// the invoices the allocations name.
class _BooksReads implements EntryActionReads {
  _BooksReads(this._books);
  final ExcessBooks _books;

  @override
  Future<Map<String, dynamic>?> books() async {
    final closed = (await _books.lock()).closedThrough;
    final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(closed);
    if (m == null) return null;
    final after = DateTime.utc(int.parse(m[1]!), int.parse(m[2]!) + 1);
    return {'closedUntilIso': after.toIso8601String()};
  }

  @override
  Future<num?> appliedPkr(InvoiceDoc invoice) async => appliedTotalPkr(
      appliedToInvoice(invoice.number, _books.txns.value));

  @override
  Future<List<InvoiceDoc>?> invoicesNamedBy(Iterable<FinTxn> lines) =>
      _books.repo.invoicesNamedBy(lines);
}

class _NoEmails implements DocumentEmailApi {
  @override
  Future<Set<String>?> sentNumbers(DocEmailKind kind) async => const {};
  @override
  Future<List<DocEmailRecord>?> history(DocEmailKind k, String n) async =>
      const [];
  @override
  Future<MailboxStatus?> mailboxes() async => (company: true, gmail: true);
  @override
  Future<void> send(DocumentEmailRequest request) async {}
}

/// The two sizes the owner's staff work at.
const laptop = Size(1280, 900);
const phone = Size(390, 844);

/// Shows [child] on [books] at [size] and lets it settle.
Future<void> pumpConsole(WidgetTester t, ExcessBooks books, Widget child,
    {Size size = laptop,
    StaffMember me = manager,
    FinanceUser fin = managerPerms}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(books.console(child, me: me, fin: fin));
  await t.pumpAndSettle();
}

/// Every word on the screen that [of] holds, in reading order.
String wordsIn(WidgetTester t, Finder of) => [
      for (final e
          in find.descendant(of: of, matching: find.byType(Text)).evaluate())
        (e.widget as Text).data ??
            (e.widget as Text).textSpan?.toPlainText() ??
            '',
    ].join(' | ');

Finder key(String k) => find.byKey(ValueKey(k));
