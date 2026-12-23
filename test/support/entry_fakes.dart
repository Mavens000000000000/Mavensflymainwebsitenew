/// Fakes for the three providers of lib/features/admin/ledger_entry_actions.dart
/// (the writer, the direct invoice read and the reads before planning), for
/// tests of the screens that call the actions. The writer records what it
/// was asked to write and writes nowhere; the reader answers from a list;
/// the reads answer with what the test gives them.
///
///     final writer = FakeEntryWriter();
///     ProviderScope(overrides: [
///       ...entryActionFakes(writer: writer, reader: FakeEntryReader(docs)),
///     ], ...)
library;

import 'package:mavensfly/data/ledger_entry.dart';
import 'package:mavensfly/data/ledger_entry_writer.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/ledger_entry_actions.dart';

class FakeEntryWriter implements LedgerEntryWriter {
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

class FakeEntryReader implements EntryInvoiceReader {
  FakeEntryReader(this.docs, {this.fail = false});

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

class FakeEntryReads implements EntryActionReads {
  FakeEntryReads({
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

/// The three providers overridden at once; a fake left out is a quiet one
/// (a writer that records, a reader over no documents, reads with nothing
/// applied and no closed month).
List entryActionFakes({
  FakeEntryWriter? writer,
  FakeEntryReader? reader,
  FakeEntryReads? reads,
}) => [
  ledgerEntryWriterProvider.overrideWithValue(writer ?? FakeEntryWriter()),
  entryInvoiceReaderProvider.overrideWithValue(
    reader ?? FakeEntryReader(const []),
  ),
  entryActionReadsProvider.overrideWithValue(reads ?? FakeEntryReads()),
];
