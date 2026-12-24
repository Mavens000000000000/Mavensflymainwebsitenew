/// The one door every Release 3 action writes through, and the one it reads
/// an invoice through: interfaces, so the planners in ledger_entry.dart and
/// the widget tests see a fake, and [FirestoreLedgerEntryWriter], which
/// runs the real transaction (brief P4, design R-7, the Paid writes of L-1).
/// [FirestoreEntryInvoiceReader] is the real reader and [resolveEntryDocs]
/// the one call that reads everything an entry's plan needs outside the
/// console's 250-document window (R-2 step two, G3). The screens' actions
/// file (lib/features/admin/ledger_entry_actions.dart) only wires these to
/// the buttons and the signed-in member.
///
/// One write, or nothing. The real writer runs `runTransaction`, does
/// `tx.get` of every planned line and checks it is still in the state it
/// was planned for ([FinTxn.voided], [FinTxn.approved], [FinTxn.amountPkr],
/// [FinTxn.date], [FinTxn.voidReason]; for Void and Correct the invoice of
/// every allocation re-read by id and missing or cancelled; for an Un-void
/// `invoices/<id>` re-read and not cancelled; for a receipt share the
/// invoice's `paidPkr` and `status` and the receipt document's `status` as
/// [ReceiptPaidChange] planned them). Any change throws
/// `StateError(EntryWords.changedWhileOpen(ref))`, which `failureText` shows
/// as it is. Then it writes every line, the receipt documents and invoices
/// of [ReceiptPaidChange], and ONE `activity` document. Nothing is written
/// through `AdminRepo.saveDoc`, so Release 2's backstop does not see it: the
/// writer re-checks open allocations itself. The closed month is refused in
/// words before the transaction (the planner, with `settings/books` as the
/// repository reads it: `refuseVoidInClosedMonth`), and by the database rule
/// `booksOpen` as a whole if a stale screen gets that far.
library;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/format.dart' show money2;
import 'invoice_allocation.dart'
    show
        OpenAllocation,
        allocationsUnreadText,
        amountLockText,
        openAllocationsOf,
        voidLockText;
import 'invoice_money_move.dart' show invoiceChangesAccount;
import 'invoice_payment.dart' show refundedReceiptText;
import 'ledger_entry.dart';
import 'models/cms_models.dart' show ActivityEntry, InvoiceDoc;
import 'models/finance_models.dart' show FinTxn, VoucherType;
import 'safeguards_api.dart' show monthKey, monthName;

/// What the actions write. [logAs] is the activity-log summary of the plan
/// ([EntryGo.activity] with the opener's suffix).
abstract class LedgerEntryWriter {
  /// Void ([voided] true) or un-void every line of [lines] in one
  /// transaction. On a void each line gets `voided: true`, `voidedBy` (the
  /// signed-in address) and `voidedAt`, never a `voidReason`; on an un-void
  /// `voided: false` and both fields removed. [receipts] carries, per
  /// receipt share, the receipt document's new `status`, the invoice's new
  /// `paidPkr` and `status` and the `paidLoweredPkr` mark on the line
  /// (L-1), written in the same transaction; empty for every other entry.
  /// At most [kEntryVoidMaxLines] lines (the planner refuses before).
  Future<void> setVoided(
    List<FinTxn> lines, {
    required bool voided,
    List<ReceiptPaidChange> receipts = const [],
    required String logAs,
  });

  /// `approved: true` on every line of [lines], in one transaction.
  Future<void> approve(List<FinTxn> lines, {required String logAs});

  /// The in-place edit of one line's [date] (null: unchanged; one-line
  /// entries only) and [description]; nothing else moves. Refused when the
  /// line is void or its amount changed since the window was drawn.
  Future<void> setDetails({
    required FinTxn line,
    DateTime? date,
    required String description,
    required String logAs,
  });

  /// The D8 correction in one transaction: [old] gets `voided: true`,
  /// `voidedBy`, `voidedAt`, `voidReason: "Corrected by <newRef>"` and
  /// `invoiceAllocations: []`; [copy] (from `buildCorrection`) is created as
  /// `finTxns/corr_<old.id>` (`correctionDocId`); [blob], when given, is
  /// written to the copy's `blob/main` (the old line's `blob/main` copied,
  /// or `{data, name}` from inline `attachmentData`). A copy that already
  /// exists writes nothing and throws
  /// `StateError(EntryWords.alreadyCorrected(old.refNo, newRef))`.
  Future<void> correct({
    required FinTxn old,
    required String newRef,
    required Map<String, dynamic> copy,
    Map<String, dynamic>? blob,
    required String logAs,
  });
}

/// The reading half of the door (R-2 step two): one document by id
/// (`invoices/<id>`; receipt documents are keyed by their number, so the
/// same call reads a receipt), and the documents that carry a number
/// (`where('number' == N).limit(2)`: two means the number is doubled). A
/// read that fails throws; [resolveEntryInvoice] turns that into
/// [InvoiceLookup.failed], and the action refuses with
/// `EntryWords.invoiceUnreadable`.
abstract class EntryInvoiceReader {
  Future<InvoiceDoc?> byId(String id);

  Future<List<InvoiceDoc>> byNumber(String number);
}

/// What the direct read found.
class InvoiceLookup {
  const InvoiceLookup({
    this.invoice,
    this.receiptDoc,
    this.doubled = false,
    this.failed = false,
  });

  /// The invoice, when exactly one was found.
  final InvoiceDoc? invoice;

  /// The receipt document read on the way, when the claim named one.
  final InvoiceDoc? receiptDoc;

  /// Two invoice documents carry the number: still an invoice line for R-3
  /// and R-5, and Edit says `EntryWords.twoInvoicesEdit`.
  final bool doubled;

  /// A read failed: nothing may be decided, nothing is changed.
  final bool failed;

  bool get found => invoice != null;
}

/// R-2 step two, with the brief's P3 order: `invoices/<id>` when the claim
/// carries an id; else the documents numbered [InvoiceClaim.number]; else,
/// for a receipt, its receipt document `invoices/<receiptNumber>` and the
/// invoice its `relatedNumber` names. A claim whose invoice really does not
/// exist (deleted) comes back as no invoice. Any failure is
/// [InvoiceLookup.failed], never a guess.
Future<InvoiceLookup> resolveEntryInvoice(
  InvoiceClaim claim,
  EntryInvoiceReader reader,
) async {
  try {
    if (claim.invoiceId.isNotEmpty) {
      final byId = await reader.byId(claim.invoiceId);
      if (byId != null) return InvoiceLookup(invoice: byId);
    }
    if (claim.number.isNotEmpty) {
      final byNumber = await _invoicesNumbered(reader, claim.number);
      if (byNumber != null) return byNumber;
    }
    if (claim.receiptNumber.isNotEmpty) {
      final receipt = await reader.byId(claim.receiptNumber);
      final related = receipt?.relatedNumber ?? '';
      if (receipt != null && related.isNotEmpty && related != claim.number) {
        final byRelated = await _invoicesNumbered(reader, related);
        if (byRelated != null) {
          return InvoiceLookup(
            invoice: byRelated.invoice,
            receiptDoc: receipt,
            doubled: byRelated.doubled,
          );
        }
      }
      return InvoiceLookup(receiptDoc: receipt);
    }
    return const InvoiceLookup();
  } catch (_) {
    return const InvoiceLookup(failed: true);
  }
}

/// The invoice documents (not receipts) numbered [number]: null when none,
/// the one found, or [InvoiceLookup.doubled].
Future<InvoiceLookup?> _invoicesNumbered(
  EntryInvoiceReader reader,
  String number,
) async {
  final found = [
    for (final d in await reader.byNumber(number))
      if (d.kind != 'receipt') d,
  ];
  if (found.isEmpty) return null;
  if (found.length > 1) return const InvoiceLookup(doubled: true);
  return InvoiceLookup(invoice: found.single);
}

/// The real reader: `invoices/<id>` and `invoices.where('number' == N)
/// .limit(2)`, the single-field reads `receiptInLedger` makes today (no new
/// index). A failed read throws, and [resolveEntryInvoice] says so.
class FirestoreEntryInvoiceReader implements EntryInvoiceReader {
  FirestoreEntryInvoiceReader(this._db);

  final FirebaseFirestore _db;

  @override
  Future<InvoiceDoc?> byId(String id) async {
    final d = await _db.collection('invoices').doc(id).get();
    return d.exists ? InvoiceDoc.fromMap(d.id, d.data()!) : null;
  }

  @override
  Future<List<InvoiceDoc>> byNumber(String number) async {
    final s = await _db
        .collection('invoices')
        .where('number', isEqualTo: number)
        .limit(2)
        .get();
    return [for (final d in s.docs) InvoiceDoc.fromMap(d.id, d.data())];
  }
}

/// What the direct reads of an entry found: the entry with its invoice and
/// receipt document resolved, the other shares' documents for a combined
/// receipt ([ShareDocs], by line id), or [failed] when any read failed, in
/// which case nothing may be decided and the action refuses with
/// [EntryWords.invoiceUnreadable].
class EntryDocs {
  const EntryDocs({
    required this.entry,
    this.shares = const {},
    this.failed = false,
    this.paperHidden = false,
  });

  final LedgerEntry entry;
  final Map<String, ShareDocs> shares;
  final bool failed;

  /// The entry is money on account, and this login may not read its receipt.
  final bool paperHidden;
}

/// R-2 step two for a whole entry, before planning (C-2 step 2, G3): the
/// claimed invoice when the loaded list did not resolve it; the entry's
/// receipt document when the list did not hold it (the void marks it), also
/// that of money on account, which claims no invoice; and, for a combined
/// receipt, every other share's receipt document and invoice. One or two
/// small reads per press on older entries; none for an entry whose documents
/// the list already had.
Future<EntryDocs> resolveEntryDocs(
  LedgerEntry e,
  EntryInvoiceReader reader,
) async {
  var entry = e;
  var paperHidden = false;
  try {
    final claim = e.invoiceClaim;
    if (claim != null && !e.invoiceResolved) {
      final look = await resolveEntryInvoice(claim, reader);
      if (look.failed) return EntryDocs(entry: e, failed: true);
      var doc = look.receiptDoc ?? e.receiptDoc;
      if (doc == null && claim.receiptNumber.isNotEmpty) {
        doc = await reader.byId(claim.receiptNumber);
      }
      entry = withInvoice(
        e,
        look.invoice,
        receiptDoc: doc,
        doubled: look.doubled,
      );
    } else if (unreadReceiptOf(e) case final number when number.isNotEmpty) {
      final InvoiceDoc? doc;
      if (claim == null) {
        final paper = await _paperOnAccount(number, reader);
        doc = paper.doc;
        paperHidden = paper.hidden;
      } else {
        doc = await reader.byId(number);
      }
      if (doc != null) {
        entry = withInvoice(
          e,
          e.invoice,
          receiptDoc: doc,
          doubled: e.invoiceDoubled,
        );
      }
    }
    final shares = <String, ShareDocs>{};
    if (entry.kind == EntryKind.combinedReceipt) {
      for (final t in entry.receiptLines) {
        if (t.id == entry.pressed.id) continue;
        final doc = await reader.byId(t.refNo);
        final c = entryInvoiceOf([t], receiptDoc: doc);
        if (c == null) {
          shares[t.id] = ShareDocs(receiptDoc: doc);
          continue;
        }
        final look = await resolveEntryInvoice(c, reader);
        if (look.failed) return EntryDocs(entry: entry, failed: true);
        shares[t.id] = ShareDocs(
          invoice: look.invoice,
          receiptDoc: doc ?? look.receiptDoc,
          doubled: look.doubled,
        );
      }
    }
    return EntryDocs(entry: entry, shares: shares, paperHidden: paperHidden);
  } catch (_) {
    return EntryDocs(entry: e, failed: true);
  }
}

/// The receipt of money on account; null when there is none under [number],
/// and hidden when this login may not read papers: whether there is one is not
/// known then.
Future<({InvoiceDoc? doc, bool hidden})> _paperOnAccount(
  String number,
  EntryInvoiceReader reader,
) async {
  try {
    final doc = await reader.byId(number);
    return (doc: doc?.kind == 'receipt' ? doc : null, hidden: false);
  } on FirebaseException catch (e) {
    if (e.code == 'permission-denied') return (doc: null, hidden: true);
    rethrow;
  }
}

/// The real writer: one `runTransaction` per action, every planned line
/// re-read and held against its planned state, the receipt documents and
/// invoices of [ReceiptPaidChange] re-read and held against the figures
/// shown, `settings/books` re-read for the closed month, the invoices an
/// allocation names re-read for D6 (found by number before the
/// transaction, read again by id inside it), then every write and ONE
/// activity document. Any difference throws a [StateError] with the words
/// of [EntryWords.changedWhileOpen] (or Release 2's lock words), as it was
/// thrown: the web SDK would otherwise hand back a boxed error without
/// them.
class FirestoreLedgerEntryWriter implements LedgerEntryWriter {
  FirestoreLedgerEntryWriter(this._db, {required this.byEmail, this.dept = ''});

  final FirebaseFirestore _db;

  /// The signed-in address, written to `voidedBy` and the activity line.
  final String byEmail;
  final String dept;

  CollectionReference<Map<String, dynamic>> get _txns =>
      _db.collection('finTxns');
  CollectionReference<Map<String, dynamic>> get _invoices =>
      _db.collection('invoices');
  DocumentReference<Map<String, dynamic>> get _books =>
      _db.doc('settings/books');

  @override
  Future<void> setVoided(
    List<FinTxn> lines, {
    required bool voided,
    List<ReceiptPaidChange> receipts = const [],
    required String logAs,
  }) async {
    if (lines.isEmpty) return;
    List<ReceiptPaidChange> of(List<FinTxn> part) {
      final ids = {for (final t in part) t.id};
      return [
        for (final c in receipts)
          if (ids.contains(c.lineId)) c,
      ];
    }

    await _together(
      lines,
      write: (part, step) => _setVoided(
        part,
        voided: voided,
        receipts: of(part),
        logAs: '$logAs$step',
      ),
      takeBack: (part, step) => _setVoided(
        [
          for (final t in part)
            FinTxn.fromMap(t.id, {...t.toMap(), 'voided': voided}),
        ],
        voided: !voided,
        receipts: [for (final c in of(part)) c.back(part)],
        logAs: '$logAs$step',
        was: {for (final t in part) t.id: t},
      ),
    );
  }

  /// [write] for all of [lines] in one transaction: every line or none.
  ///
  /// Only a payment over more invoices than the database looks up at once is
  /// refused as a whole. It then goes in steps of [kEntryInvoicesPerStep]
  /// invoices, each step a transaction with its lines, their receipts and the
  /// invoices' Paid. When a step is refused, [takeBack] undoes those before
  /// it. When there is no answer, the step may have landed: nothing is taken
  /// back then, the entry says that it stands half done, and the next press
  /// does the rest ([LedgerEntry.halfVoided]).
  Future<void> _together(
    List<FinTxn> lines, {
    required Future<void> Function(List<FinTxn> part, String step) write,
    required Future<void> Function(List<FinTxn> part, String step) takeBack,
  }) async {
    final steps = _steps(lines);
    if (steps.length == 1) return write(lines, '');
    try {
      return await write(lines, '');
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
    }
    final done = <List<FinTxn>>[];
    final group = combinedGroupOf(lines.first);
    Never stopped() => throw StateError(
      EntryWords.stoppedOnTheWay(
        group.isEmpty ? lines.first.refNo : group,
        done.fold(0, (n, part) => n + part.length),
        lines.length,
      ),
    );
    for (final (i, part) in steps.indexed) {
      try {
        await write(part, ' (step ${i + 1} of ${steps.length})');
        done.add(part);
      } catch (e) {
        if (done.isEmpty) rethrow;
        if (!_refused(e)) stopped();
        try {
          while (done.isNotEmpty) {
            await takeBack(done.last, ' (taken back: a part was refused)');
            done.removeLast();
          }
        } catch (_) {
          stopped();
        }
        rethrow;
      }
    }
  }

  /// Whether [e] says for certain that nothing of its transaction was written.
  static bool _refused(Object e) =>
      e is StateError ||
      e is FirebaseException &&
          const {'permission-denied', 'aborted', 'not-found'}.contains(e.code);

  /// [lines] with no more than [kEntryInvoicesPerStep] invoices in each part;
  /// what names none goes with the first.
  static List<List<FinTxn>> _steps(List<FinTxn> lines) {
    final byInvoice = <String, List<FinTxn>>{};
    for (final t in lines) {
      byInvoice.putIfAbsent(t.invoiceId ?? '', () => []).add(t);
    }
    final none = byInvoice.remove('') ?? const <FinTxn>[];
    final named = byInvoice.values.toList();
    if (named.length <= kEntryInvoicesPerStep) return [lines];
    return [
      for (var i = 0; i < named.length; i += kEntryInvoicesPerStep)
        [
          if (i == 0) ...none,
          for (final of in named.skip(i).take(kEntryInvoicesPerStep)) ...of,
        ],
    ];
  }

  /// One transaction of [setVoided]. [was]: the lines as they stood before a
  /// step that is taken back, with who had voided them and when.
  Future<void> _setVoided(
    List<FinTxn> lines, {
    required bool voided,
    List<ReceiptPaidChange> receipts = const [],
    required String logAs,
    Map<String, FinTxn> was = const {},
  }) async {
    final action = voided ? EntryAction.voidEntry : EntryAction.unvoidEntry;
    final List<DocumentReference<Map<String, dynamic>>> allocated = voided
        ? await _allocatedInvoiceRefs(lines)
        : const [];
    final List<DocumentReference<Map<String, dynamic>>> refunds = voided
        ? await _refundRefsOf(lines, receipts)
        : const [];
    final byLine = {for (final c in receipts) c.lineId: c};
    await _run((tx) async {
      final snaps = await _getAll(tx, [for (final t in lines) _txns.doc(t.id)]);
      final books = await tx.get(_books);
      final allocSnaps = await _getAll(tx, allocated);
      final refundSnaps = await _getAll(tx, refunds);
      final invoiceSnaps = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      final docSnaps = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final c in receipts) {
        if (c.invoiceId.isNotEmpty && !invoiceSnaps.containsKey(c.invoiceId)) {
          invoiceSnaps[c.invoiceId] = await tx.get(_invoices.doc(c.invoiceId));
        }
        if (c.receiptNumber.isNotEmpty &&
            !docSnaps.containsKey(c.receiptNumber)) {
          docSnaps[c.receiptNumber] = await tx.get(
            _invoices.doc(c.receiptNumber),
          );
        }
      }
      final now = [for (final (i, d) in snaps.indexed) _held(d, lines[i])];
      _refuseClosed(books, snaps, lines, action);
      // A step that is taken back stands as it stood before it.
      if (voided && was.isEmpty) {
        _refuseApplied(now, allocSnaps, lock: voidLockText);
        _refusePaidBack(now, receipts, [
          ...allocSnaps,
          ...invoiceSnaps.values,
        ], refundSnaps);
      }
      for (final c in receipts) {
        final inv = invoiceSnaps[c.invoiceId];
        if (inv != null) {
          if (!inv.exists) {
            throw StateError(EntryWords.changedWhileOpen(c.invoiceNumber));
          }
          final live = InvoiceDoc.fromMap(inv.id, inv.data()!);
          final planned = c.invoice;
          if (money2(live.paidPkr) != money2(c.paidBefore) ||
              live.status != c.statusBefore ||
              planned != null && invoiceChangesAccount(planned, live)) {
            throw StateError(EntryWords.changedWhileOpen(c.invoiceNumber));
          }
        }
        final paper = docSnaps[c.receiptNumber];
        if (paper != null) {
          if (!paper.exists) {
            throw StateError(EntryWords.changedWhileOpen(c.receiptNumber));
          }
          // A void refuses a document somebody else voided meanwhile. An
          // un-void accepts a document that still says 'paid': before
          // Release 3 a void wrote only the line, so every receipt voided
          // then kept its 'paid' document (decision 3, 23 Dec); only a
          // document this release cancelled is written back to 'paid'.
          if (voided && _paperStatus(paper) == 'cancelled') {
            throw StateError(EntryWords.changedWhileOpen(c.receiptNumber));
          }
        }
      }
      final at = DateTime.now().toUtc().toIso8601String();
      for (final t in lines) {
        final c = byLine[t.id];
        final before = was[t.id];
        // An un-void clears who and when with nulls, not FieldValue.delete():
        // FinTxn.fromMap reads both as "none", and a null stays visible to
        // the books check and the in-memory store of the tests.
        tx.update(
          _txns.doc(t.id),
          voided
              ? {
                  'voided': true,
                  'voidedBy': before == null ? byEmail : before.voidedBy,
                  'voidedAt': before == null
                      ? at
                      : before.voidedAt?.toUtc().toIso8601String(),
                  if (c != null && c.markPkr != null)
                    'paidLoweredPkr': c.markPkr,
                }
              : {
                  'voided': false,
                  'voidedBy': null,
                  'voidedAt': null,
                  if (c != null && !c.onAccount) 'paidLoweredPkr': null,
                },
        );
      }
      for (final c in receipts) {
        final paper = docSnaps[c.receiptNumber];
        if (c.receiptNumber.isNotEmpty &&
            (voided || (paper != null && _paperStatus(paper) == 'cancelled'))) {
          tx.update(_invoices.doc(c.receiptNumber), {
            'status': c.documentStatus,
          });
        }
        if (c.invoiceId.isNotEmpty &&
            (money2(c.paidAfter) != money2(c.paidBefore) ||
                c.statusAfter != c.statusBefore)) {
          tx.update(_invoices.doc(c.invoiceId), {
            'paidPkr': money2(c.paidAfter),
            'status': c.statusAfter,
          });
        }
      }
      _logActivity(tx, logAs);
    });
  }

  @override
  Future<void> approve(List<FinTxn> lines, {required String logAs}) async {
    if (lines.isEmpty) return;
    await _together(
      lines,
      write: (part, step) => _setApproved(part, true, logAs: '$logAs$step'),
      takeBack: (part, step) => _setApproved(
        [
          for (final t in part)
            FinTxn.fromMap(t.id, {...t.toMap(), 'approved': true}),
        ],
        false,
        logAs: '$logAs$step',
      ),
    );
  }

  Future<void> _setApproved(
    List<FinTxn> lines,
    bool approved, {
    required String logAs,
  }) async {
    await _run((tx) async {
      final snaps = await _getAll(tx, [for (final t in lines) _txns.doc(t.id)]);
      final books = await tx.get(_books);
      for (final (i, d) in snaps.indexed) {
        final now = _held(d, lines[i]);
        if (now.voided || now.approved == approved) {
          throw StateError(EntryWords.changedWhileOpen(now.refNo));
        }
      }
      _refuseClosed(books, snaps, lines, EntryAction.approveEntry);
      for (final t in lines) {
        tx.update(_txns.doc(t.id), {'approved': approved});
      }
      _logActivity(tx, logAs);
    });
  }

  /// Ticks [lines] against the bank's statement, or takes their tick off: a
  /// payment with all its parts or not at all, as the bank has one deposit of
  /// it.
  ///
  /// In one plain write, which the screen shows at once. When the database
  /// refuses that, it is done once more with care ([_setReconciled]): an entry
  /// whose invoice went to another department since follows it, a payment over
  /// more invoices than the database looks up at once goes in steps
  /// ([_together]), and what cannot be ticked is said with its reason.
  Future<void> setReconciled(List<FinTxn> lines, bool reconciled) async {
    if (lines.isEmpty) return;
    final batch = _db.batch();
    for (final t in lines) {
      batch.update(_txns.doc(t.id), {'reconciled': reconciled});
    }
    try {
      return await batch.commit();
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
    }
    final depts = await _departmentsOf(lines);
    await _together(
      lines,
      write: (part, _) => _setReconciled(part, reconciled, depts),
      takeBack: (part, _) => _setReconciled(part, !reconciled, depts),
    );
  }

  /// One transaction of [setReconciled].
  ///
  /// The database holds an entry against the department of its invoice
  /// (`invoiceDeptAgrees`). A receipt that stayed on the department its
  /// invoice had left refused the tick of the whole deposit, to everybody, the
  /// CEO too: it goes to the department in [depts], as it does when the
  /// invoice is cancelled.
  Future<void> _setReconciled(
    List<FinTxn> lines,
    bool reconciled,
    Map<String, Object?> depts,
  ) => _run((tx) async {
    final snaps = await _getAll(tx, [for (final t in lines) _txns.doc(t.id)]);
    final books = await tx.get(_books);
    _refuseClosed(
      books,
      snaps,
      lines,
      EntryAction.reconcile,
      ref: combinedGroupOf(lines.first),
    );
    for (final (i, d) in snaps.indexed) {
      final now = _held(d, lines[i]);
      if (!now.agreesWithItsRate) {
        throw StateError(
          EntryWords.disagreesWithRate(
            ref: now.refNo,
            currency: now.currency,
            amountFx: now.amountFx,
            fxRate: now.fxRate,
            impliedPkr: now.impliedPkr,
            amountPkr: now.amountPkr,
          ),
        );
      }
      final id = now.invoiceId ?? '';
      tx.update(_txns.doc(now.id), {
        'reconciled': reconciled,
        if (depts.containsKey(id) && depts[id] != d.data()!['dept'])
          'dept': depts[id],
      });
    }
  });

  /// The department each invoice of [lines] is on, by the invoice's id.
  ///
  /// Who works as Accounts from another department may read the ledger and not
  /// every invoice: the invoice's sale then says it, which stands on the same
  /// department. What cannot be found is left out, and its entry is written as
  /// it is.
  Future<Map<String, Object?>> _departmentsOf(List<FinTxn> lines) async {
    Future<Map<String, Object?>> of(String id) async {
      try {
        final d = await _invoices.doc(id).get();
        return d.exists ? {id: d.data()!['dept']} : const {};
      } catch (_) {
        final own = await _txns.where('invoiceId', isEqualTo: id).get();
        return {
          for (final d in own.docs)
            if (d.data()['voucher'] == VoucherType.sale.name &&
                d.data()['voided'] != true)
              id: d.data()['dept'],
        };
      }
    }

    final found = await Future.wait([
      for (final id in {for (final t in lines) t.invoiceId ?? ''})
        if (id.isNotEmpty) of(id),
    ]);
    return {for (final m in found) ...m};
  }

  @override
  Future<void> setDetails({
    required FinTxn line,
    DateTime? date,
    required String description,
    required String logAs,
  }) async {
    await _run((tx) async {
      final snap = await tx.get(_txns.doc(line.id));
      final books = await tx.get(_books);
      final now = _held(snap, line);
      if (now.voided) throw StateError(EntryWords.changedWhileOpen(now.refNo));
      _refuseClosed(books, [snap], [line], EntryAction.editDetails);
      if (date != null) _refuseNewDate(books, date);
      tx.update(_txns.doc(line.id), {
        'description': description,
        if (date != null) 'date': date.toUtc().toIso8601String(),
      });
      _logActivity(tx, logAs);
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
    final allocated = await _allocatedInvoiceRefs([old]);
    final oldRef = _txns.doc(old.id);
    final copyRef = _txns.doc(correctionDocId(old.id));
    await _run((tx) async {
      final oldSnap = await tx.get(oldRef);
      final copySnap = await tx.get(copyRef);
      final oldBlob = await tx.get(oldRef.collection('blob').doc('main'));
      final books = await tx.get(_books);
      final allocSnaps = await _getAll(tx, allocated);
      if (copySnap.exists) {
        throw StateError(
          EntryWords.alreadyCorrected(
            old.refNo,
            '${copySnap.data()!['refNo'] ?? newRef}',
          ),
        );
      }
      final now = _held(oldSnap, old);
      if (now.voided) throw StateError(EntryWords.changedWhileOpen(now.refNo));
      _refuseClosed(books, [oldSnap], [old], EntryAction.correct);
      final copyDate = DateTime.tryParse('${copy['date'] ?? ''}');
      if (copyDate != null) _refuseNewDate(books, copyDate);
      _refuseApplied([now], allocSnaps, lock: amountLockText);
      tx.update(oldRef, {
        'voided': true,
        'voidedBy': byEmail,
        'voidedAt': DateTime.now().toUtc().toIso8601String(),
        'voidReason': EntryWords.correctedByReason(newRef),
        'invoiceAllocations': <Map<String, dynamic>>[],
      });
      tx.set(copyRef, {...copy, 'refNo': newRef});
      final paper = oldBlob.exists ? oldBlob.data() : blob;
      if (paper != null) {
        tx.set(copyRef.collection('blob').doc('main'), paper);
      }
      _logActivity(tx, logAs);
    });
  }

  // ── Inside the transaction ──────────────────────────────────────────

  /// The invoices the allocations of [lines] name, found by number here so
  /// the transaction can read them by id (a client transaction cannot run
  /// a query). Receipt documents under a number are not invoices.
  Future<List<DocumentReference<Map<String, dynamic>>>> _allocatedInvoiceRefs(
    Iterable<FinTxn> lines,
  ) async {
    final numbers = {
      for (final t in lines)
        for (final a in t.invoiceAllocations)
          if (a.invoiceNumber.isNotEmpty) a.invoiceNumber,
    };
    if (numbers.isEmpty) return const [];
    try {
      final found = await Future.wait([
        for (final n in numbers) _invoices.where('number', isEqualTo: n).get(),
      ]);
      return [
        for (final s in found)
          for (final d in s.docs)
            if (d.data()['kind'] != 'receipt') d.reference,
      ];
    } catch (_) {
      throw StateError(
        allocationsUnreadText(
          lines.firstWhere((t) => t.invoiceAllocations.isNotEmpty),
        ),
      );
    }
  }

  /// Every document at once, not one round trip after another: a journal
  /// of [kEntryVoidMaxLines] lines is read in the time of one (the
  /// repository reads its transactions the same way).
  Future<List<DocumentSnapshot<Map<String, dynamic>>>> _getAll(
    Transaction tx,
    Iterable<DocumentReference<Map<String, dynamic>>> refs,
  ) => Future.wait([for (final r in refs) tx.get(r)]);

  /// A receipt document's status as it stands in the transaction.
  static String _paperStatus(DocumentSnapshot<Map<String, dynamic>> paper) =>
      '${paper.data()?['status'] ?? ''}';

  /// The line as it stands, held against the state it was planned in
  /// (R-7): voided, approved, amount, date, reason and the number of
  /// allocations. Any difference refuses in words.
  FinTxn _held(DocumentSnapshot<Map<String, dynamic>> d, FinTxn planned) {
    if (!d.exists) throw StateError(EntryWords.changedWhileOpen(planned.refNo));
    final now = FinTxn.fromMap(d.id, d.data()!);
    if (now.voided != planned.voided ||
        now.approved != planned.approved ||
        money2(now.amountPkr) != money2(planned.amountPkr) ||
        !now.date.isAtSameMomentAs(planned.date) ||
        now.voidReason != planned.voidReason ||
        now.invoiceAllocations.length != planned.invoiceAllocations.length) {
      throw StateError(EntryWords.changedWhileOpen(planned.refNo));
    }
    return now;
  }

  /// Whether a cancellation may have paid back what [c] took off its invoice:
  /// the invoice was cancelled, or is not there any more.
  static bool _maybePaidBack(ReceiptPaidChange c) =>
      !c.onAccount &&
      c.invoiceNumber.isNotEmpty &&
      (c.invoiceId.isEmpty || c.statusBefore == 'cancelled');

  /// The refund entries over the money of [lines], found by their reference
  /// here so the transaction can read them by id (decision 2): of the invoices
  /// it was put on with Excess Amount (money review M4), and of a receipt's own
  /// invoice in [receipts] that was cancelled or deleted.
  Future<List<DocumentReference<Map<String, dynamic>>>> _refundRefsOf(
    Iterable<FinTxn> lines,
    Iterable<ReceiptPaidChange> receipts,
  ) async {
    final numbers = {
      for (final t in lines)
        for (final a in t.invoiceAllocations)
          if (a.invoiceNumber.isNotEmpty) a.invoiceNumber,
      for (final c in receipts)
        if (_maybePaidBack(c)) c.invoiceNumber,
    };
    if (numbers.isEmpty) return const [];
    try {
      final found = await Future.wait([
        for (final n in numbers)
          _txns
              .where('refNo', isGreaterThanOrEqualTo: '$n-REFUND')
              .where('refNo', isLessThan: '$n-REFUND\uf8ff')
              .get(),
      ]);
      return [
        for (final s in found)
          for (final d in s.docs) d.reference,
      ];
    } catch (_) {
      final carrier = lines
          .where((t) => t.invoiceAllocations.isNotEmpty)
          .firstOrNull;
      throw StateError(
        carrier != null
            ? allocationsUnreadText(carrier)
            : EntryWords.invoiceUnreadable(numbers.first),
      );
    }
  }

  /// Decision 2 inside the transaction: money that a cancellation paid back
  /// keeps its receipt while the refund stands, in the words of the refund. A
  /// screen may not have seen the refund yet.
  void _refusePaidBack(
    List<FinTxn> lines,
    List<ReceiptPaidChange> receipts,
    List<DocumentSnapshot<Map<String, dynamic>>> invoiceSnaps,
    List<DocumentSnapshot<Map<String, dynamic>>> refundSnaps,
  ) {
    if (refundSnaps.isEmpty) return;
    final invoices = [
      for (final d in invoiceSnaps)
        if (d.exists) InvoiceDoc.fromMap(d.id, d.data()!),
    ];
    final refunds = [
      for (final d in refundSnaps)
        if (d.exists) FinTxn.fromMap(d.id, d.data()!),
    ];
    void refuse(FinTxn t, String number, num paidBackPkr, {String id = ''}) {
      final refund = refundOver(
        t,
        number,
        invoices: invoices,
        ledger: refunds,
        invoiceId: id,
      );
      if (refund == null) return;
      throw StateError(
        refundedReceiptText(
          invoiceNumber: number,
          paidBackPkr: paidBackPkr,
          on: refund.date,
          entry: refund.refNo,
          notDone: 'Not voided',
        ),
      );
    }

    final byId = {for (final t in lines) t.id: t};
    for (final c in receipts) {
      final t = byId[c.lineId];
      if (t == null || !_maybePaidBack(c)) continue;
      refuse(t, c.invoiceNumber, t.amountPkr, id: t.invoiceId ?? '');
    }
    for (final t in lines) {
      for (final a in t.invoiceAllocations) {
        refuse(t, a.invoiceNumber, a.amountPkr);
      }
    }
  }

  /// D6 inside the transaction: the allocated invoices as they stand now.
  void _refuseApplied(
    List<FinTxn> lines,
    List<DocumentSnapshot<Map<String, dynamic>>> allocSnaps, {
    required String Function(FinTxn, List<OpenAllocation>) lock,
  }) {
    if (allocSnaps.isEmpty) return;
    final invoices = [
      for (final d in allocSnaps)
        if (d.exists) InvoiceDoc.fromMap(d.id, d.data()!),
    ];
    final open = openAllocationsOf(lines, invoices);
    if (open.isEmpty) return;
    final carrier = lines.firstWhere(
      (t) => t.invoiceAllocations.isNotEmpty,
      orElse: () => lines.first,
    );
    throw StateError(lock(carrier, open));
  }

  /// The closed month, as the database rule `booksOpen` compares it: the
  /// line's stored date against `settings/books.closedUntilIso`. The
  /// planner said it first; a stale screen gets the same words here. [ref]
  /// names the whole payment where its parts have numbers of their own.
  void _refuseClosed(
    DocumentSnapshot<Map<String, dynamic>> books,
    List<DocumentSnapshot<Map<String, dynamic>>> snaps,
    List<FinTxn> lines,
    EntryAction action, {
    String ref = '',
  }) {
    final until = '${books.data()?['closedUntilIso'] ?? ''}';
    if (until.isEmpty) return;
    for (final (i, d) in snaps.indexed) {
      final stored = '${d.data()?['date'] ?? ''}';
      if (stored.isNotEmpty && stored.compareTo(until) < 0) {
        final month = monthName(monthKey(lines[i].date));
        throw StateError(
          EntryWords.closedMonth(
            month,
            ref.isEmpty ? lines[i].refNo : ref,
            EntryWords.verb(action),
          ),
        );
      }
    }
  }

  void _refuseNewDate(
    DocumentSnapshot<Map<String, dynamic>> books,
    DateTime date,
  ) {
    final until = '${books.data()?['closedUntilIso'] ?? ''}';
    if (until.isEmpty) return;
    if (date.toUtc().toIso8601String().compareTo(until) < 0) {
      throw StateError(EntryWords.newDateClosed(monthName(monthKey(date))));
    }
  }

  void _logActivity(Transaction tx, String summary) {
    tx.set(
      _db.collection('activity').doc(),
      ActivityEntry(
        byEmail: byEmail,
        dept: dept,
        action: 'finance',
        summary: summary,
      ).toMap(),
    );
  }

  /// A transaction whose body may refuse in words. On the web the error
  /// comes back boxed without its type and words, so it is thrown again
  /// here as it was (the repository's `_inTransaction`).
  Future<T> _run<T>(Future<T> Function(Transaction tx) body) async {
    (Object, StackTrace)? thrown;
    try {
      return await _db.runTransaction((tx) async {
        thrown = null;
        try {
          return await body(tx);
        } catch (e, at) {
          thrown = (e, at);
          rethrow;
        }
      });
    } catch (_) {
      if (thrown case (final e, final at)) Error.throwWithStackTrace(e, at);
      rethrow;
    }
  }
}
