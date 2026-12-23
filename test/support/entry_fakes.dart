/// Fakes for the three providers of lib/features/admin/ledger_entry_actions.dart
/// (the writer, the direct invoice read and the reads before planning), for
/// tests of the screens that call Release 3's entry actions: a writer that
/// records what it was asked to write and, when told how, applies it to a
/// test's books; a reader over a list of documents; the reads before
/// planning (the closed month, the Excess Amount money, the invoices the
/// lines' allocations name). The actions themselves are proved against the
/// real writer in test/ledger_entry_actions_test.dart; these let a screen's
/// test hold a button's whole path without a database.
///
///     final writer = FakeEntryWriter();
///     ProviderScope(overrides: [
///       ...entryActionFakes(writer: writer, reader: FakeEntryReader(() => docs)),
///     ], ...)
// ignore_for_file: depend_on_referenced_packages
library;

import 'package:mavensfly/data/invoice_allocation.dart'
    show appliedToInvoice, appliedTotalPkr;
import 'package:mavensfly/data/ledger_entry.dart';
import 'package:mavensfly/data/ledger_entry_writer.dart';
import 'package:mavensfly/data/models/cms_models.dart' show InvoiceDoc;
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/ledger_entry_actions.dart';

/// Records every write the actions ask for, in order, as
/// `setVoided <ids>`, `approve <ids>`, `setDetails <id>`, `correct <id>`.
/// With [apply] and [create] the write lands on a test's books too: the
/// lines' fields, the correction's copy under its new id.
class FakeEntryWriter implements LedgerEntryWriter {
  FakeEntryWriter({this.apply, this.create});

  /// Lays [fields] over the line [id] in the test's books.
  final void Function(String id, Map<String, dynamic> fields)? apply;

  /// Puts a new line [id] with [data] into the test's books.
  final void Function(String id, Map<String, dynamic> data)? create;

  final calls = <String>[];
  String? logAs;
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

  /// Thrown by the next write instead of doing it, then forgotten: the
  /// database refused once.
  Object? refuses;

  /// Thrown by every write while set: the writer refuses for good.
  Object? fail;

  void _call(String what, String log) {
    calls.add(what);
    logAs = log;
    if (fail != null) throw fail!;
    final no = refuses;
    refuses = null;
    if (no != null) throw no;
  }

  static String _ids(Iterable<FinTxn> lines) =>
      lines.map((t) => t.id).join(',');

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
    _call('setVoided ${_ids(lines)}', logAs);
    // A write takes a moment, so the screen shows that it is working.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    for (final t in lines) {
      apply?.call(t.id, {
        'voided': voided,
        'voidedBy': voided ? 'tester@example.test' : null,
        'voidedAt': voided ? DateTime.now().toUtc().toIso8601String() : null,
      });
    }
  }

  @override
  Future<void> approve(List<FinTxn> lines, {required String logAs}) async {
    approvedLines = lines;
    _call('approve ${_ids(lines)}', logAs);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    for (final t in lines) {
      apply?.call(t.id, {'approved': true});
    }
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
    _call('setDetails ${line.id}', logAs);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    apply?.call(line.id, {
      'description': description,
      if (date != null) 'date': date.toUtc().toIso8601String(),
    });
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
    _call('correct ${old.id}', logAs);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    apply?.call(old.id, {
      'voided': true,
      'voidReason': EntryWords.correctedByReason(newRef),
      'invoiceAllocations': <Map<String, dynamic>>[],
    });
    create?.call(correctionDocId(old.id), {...copy, 'refNo': newRef});
  }
}

/// The direct read of an invoice or receipt document, over the documents
/// [docs] gives when asked (a test's live list); [fail] makes every read
/// throw, as without a connection.
class FakeEntryReader implements EntryInvoiceReader {
  FakeEntryReader(this.docs, {this.fail = false});

  final List<InvoiceDoc> Function() docs;
  bool fail;
  final reads = <String>[];

  @override
  Future<InvoiceDoc?> byId(String id) async {
    reads.add('id:$id');
    if (fail) throw StateError('unavailable');
    return docs().where((d) => d.id == id).firstOrNull;
  }

  @override
  Future<List<InvoiceDoc>> byNumber(String number) async {
    reads.add('number:$number');
    if (fail) throw StateError('unavailable');
    return docs().where((d) => d.number == number).take(2).toList();
  }
}

/// What an action reads before planning: `settings/books` as [booksMap]
/// gives it (null: none closed), the money applied with Excess Amount
/// from the ledger [ledger] gives (Release 2's own arithmetic) or from
/// [applied] by invoice number when a test states it, and the invoices the
/// lines' allocations name among [docs] (or [named] when a test states
/// them). [unreadable], [namedFails] and a false [canRead] make the
/// allocation read fail, as the repository does without a connection;
/// [appliedFails] makes the Excess Amount read fail.
class FakeEntryReads implements EntryActionReads {
  FakeEntryReads({
    this.booksMap,
    List<FinTxn> Function()? ledger,
    List<InvoiceDoc> Function()? docs,
    this.unreadable = false,
    this.canRead,
    this.applied,
    this.appliedFails = false,
    this.named,
    this.namedFails = false,
  })  : ledger = ledger ?? (() => const []),
        docs = docs ?? (() => const []);

  final Future<Map<String, dynamic>?> Function()? booksMap;
  final List<FinTxn> Function() ledger;
  final List<InvoiceDoc> Function() docs;
  bool unreadable;

  /// Asked before every allocation read: false makes it fail, as the
  /// repository's reader does without a connection.
  final bool Function()? canRead;

  /// The Excess Amount money by invoice number, when a test states it
  /// instead of letting [ledger] answer.
  Map<String, num>? applied;
  bool appliedFails;

  /// The invoices the allocations name, when a test states them instead of
  /// letting [docs] answer.
  List<InvoiceDoc>? named;
  bool namedFails;

  @override
  Future<Map<String, dynamic>?> books() async => await booksMap?.call();

  @override
  Future<num?> appliedPkr(InvoiceDoc invoice) async {
    if (appliedFails) return null;
    final stated = applied;
    if (stated != null) return stated[invoice.number] ?? 0;
    return appliedTotalPkr(appliedToInvoice(invoice.number, ledger()));
  }

  @override
  Future<List<InvoiceDoc>?> invoicesNamedBy(Iterable<FinTxn> lines) async {
    if (unreadable || namedFails || !(canRead?.call() ?? true)) return null;
    final stated = named;
    if (stated != null) return stated;
    final wanted = {
      for (final t in lines)
        for (final a in t.invoiceAllocations) a.invoiceNumber,
    };
    return [
      for (final d in docs())
        if (wanted.contains(d.number)) d,
    ];
  }
}

/// The three providers overridden at once; a fake left out is a quiet one
/// (a writer that records, a reader over no documents, reads with nothing
/// applied and no closed month).
List entryActionFakes({
  FakeEntryWriter? writer,
  FakeEntryReader? reader,
  FakeEntryReads? reads,
}) =>
    [
      ledgerEntryWriterProvider.overrideWithValue(writer ?? FakeEntryWriter()),
      entryInvoiceReaderProvider
          .overrideWithValue(reader ?? FakeEntryReader(() => const [])),
      entryActionReadsProvider.overrideWithValue(reads ?? FakeEntryReads()),
    ];

/// `settings/books` with [month] (`2026-11`) closed, as the server writes
/// it; the planners read `closedUntilIso`.
///
/// A screen's test hands its `ProviderScope` the three overrides itself
/// (`ledgerEntryWriterProvider.overrideWithValue(writer)`,
/// `entryInvoiceReaderProvider.overrideWithValue(reader)`,
/// `entryActionReadsProvider.overrideWithValue(reads)`) or spreads
/// [entryActionFakes].
Map<String, dynamic> booksClosedThrough(String month) {
  final parts = month.split('-');
  final y = int.parse(parts[0]);
  final m = int.parse(parts[1]);
  final first = DateTime.utc(m == 12 ? y + 1 : y, m == 12 ? 1 : m + 1, 1);
  return {'closedThrough': month, 'closedUntilIso': first.toIso8601String()};
}
