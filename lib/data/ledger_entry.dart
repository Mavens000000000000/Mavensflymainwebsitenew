/// One entry means all its lines (Release 3: plan step 6, decisions D8 and
/// D6; audit items LINK-03, LINK-04, LIVE-07, LIVE-09, CTL-13).
///
/// A journal voucher, a vendor payment with its exchange lines, a sale with
/// its tax line, a riyal receipt with its exchange line and the shares of a
/// combined receipt are several ledger rows that mean ONE thing. Void,
/// Approve, Un-void and Edit act on all of them or refuse, so the books
/// never hold half an entry. This file is the one rule for what an entry is
/// and what each action may do to it, as arithmetic on [FinTxn] rows: no
/// widget, Firestore or provider code, so every case can be asserted without
/// a database behind it (test/ledger_entry_test.dart, and the shared cases
/// in tool/rules/ledgerentry.fixtures.json that the books check reads too).
///
/// Who does what:
/// - [ledgerEntryOf] finds the entry a pressed row belongs to (design R-1 as
///   the build brief P1 fixes it); [withInvoice] adds the invoice once it
///   was read directly;
/// - [entryInvoiceOf] says which invoice an entry claims, from the rows' own
///   fields (R-2, P3); the direct read is `resolveEntryInvoice` in
///   ledger_entry_writer.dart, never the console's windowed list alone;
/// - [planVoid], [planApprove], [planUnvoid] decide each action and word its
///   confirm or refusal (R-3, R-4, R-5; P5, P6, P7; L-1 for receipts);
/// - [editRouteOf], [entrySaveOf], [buildCorrection], [correctionRef] route
///   Edit and build the D8 corrected copy (R-6, P9);
/// - [paidAfterVoid] is L-1's arithmetic for the invoice's Paid (P8);
/// - [entryBalance] says whether the entry still balances (C-3);
/// - [EntryWords] holds every staff-facing sentence of the release (C-5,
///   G9, L-1, OVERLAP C2 and C3, the lead's decisions of 23 Dec; P14).
///
/// Release 3 is built in stages. This file was written names first: a body
/// that throws [UnimplementedError] carries its rule in the comment above it
/// and is filled in by the Data builder (the brief's 1.2 names the stage);
/// what is small and fully fixed by the brief is implemented here. The
/// static rig tool/rules/entrywrite.test.mjs fails if this file ever imports
/// Flutter.
library;

import 'dart:math' show max, min;

import 'package:intl/intl.dart' show DateFormat;

import '../core/utils/format.dart' show money, money2;
import 'doc_numbers.dart' show docNumber;
import 'invoice_payment.dart' show invoiceNumberFromReceipt;
import 'models/cms_models.dart' show InvoiceDoc;
import 'models/finance_models.dart';

// ── Named constants ─────────────────────────────────────────────────────

/// The most lines one Void, Un-void or Approve writes in one transaction:
/// the size guard M of the lead's decision 4 (23 Dec). The database rules
/// read at most 20 documents per transaction, so the number is whatever rig
/// (g) of tool/rules/entryvoid.test.mjs proves on the emulator. 24 is the
/// largest size the rig tries and stands here until the rig has run: if 24
/// fails and 12 passes this becomes 12; if 12 fails too, large journals are
/// refused in words ([EntryWords.tooManyLines]) until the rules are
/// revisited, which is the owner's decision, not this release's.
const int kEntryVoidMaxLines = 24;

/// Journal rows under one number belong together only when their
/// `createdAt` lie within this window of the pressed row's (R-1 rule 2). A
/// journal's lines are written in one batch and share `createdAt` to the
/// second; two journals that drew one old number (before 21 Aug 2026 the
/// suffix was `ms % 9000 + 1000`) are hours apart.
const Duration kJournalEntryWindow = Duration(minutes: 10);

/// The rupee of slack `fxAgrees` (firestore.rules) allows between
/// `amountPkr` and `amountFx × fxRate`. A line further off disagrees with
/// itself and the database refuses every change to it, even a void; the
/// planner says so first ([EntryWords.disagreesWithRate]).
const num kFxSlackPkr = 1;

/// The document id of a D8 corrected copy is `corr_<old id>`, so a retry
/// finds the copy and posts nothing twice ([correctionDocId]).
const String kCorrectionIdPrefix = 'corr_';

/// How a correction names its original in `voidReason`: "Corrected by
/// `<new ref>`". Any non-empty `voidReason` means the system took the line off
/// (R-1); this prefix tells this kind apart ([correctedBy]).
const String kCorrectedByPrefix = 'Corrected by ';

/// A combined receipt's group number (`recordCombinedPayment`): the receipt
/// documents of its shares carry it in `receiptGroup`, and each share's
/// ledger line names it in its description, "· Receipt MF-CRV-…" (R-1 rule
/// 5 finds a share whose document is gone by that mark).
const String kCombinedReceiptPrefix = 'MF-CRV-';
const String kCombinedReceiptMark = '· Receipt $kCombinedReceiptPrefix';

/// The shapes a reference takes around an invoice number (R-2, R-6): the
/// suffixes stripped to reach the number, the cost marker everything after
/// which is dropped, the cost reversal, the exchange lines of a receipt
/// (`FXD-<receipt>`) and of a vendor payment share (`<group>-<n>-FX`), and
/// the journal numbers New Voucher and Journal Voucher write since 22 Dec.
const List<String> kInvoiceLineSuffixes = ['-TAX', '-ADV', '-REFUND'];
const String kCostMarker = '-COST-';
const String kReversalSuffix = '-REV';
const String kExchangeLinePrefix = 'FXD-';
const String kVendorExchangeSuffix = '-FX';
const String kJournalRefPrefix = 'JV-';

// ── What one entry is (R-1, R-2) ────────────────────────────────────────

/// The shapes one entry takes (R-1). [noun] fills "All `<n>` lines of this
/// `<noun>`"; [screen] is where an entry of this kind is posted again, named
/// in the "Edit the whole voucher" box ([EntryWords.wholeVoucherBox]).
enum EntryKind {
  single('entry', 'New Voucher'),
  journalVoucher('journal', 'Journal Voucher'),
  vendorPayment('payment', 'Pay a vendor'),
  saleWithTax('sale', 'Edit invoice'),
  receiptWithExchange('receipt', 'Edit receipt'),
  combinedReceipt('combined receipt', 'Receive payment');

  const EntryKind(this.noun, this.screen);

  final String noun;
  final String screen;
}

/// How a line names its invoice (R-2), in the order the rule tries them.
enum ClaimBasis {
  /// `invoiceId` on the row: the invoice document's id (Posting Center
  /// invoices use the number as id).
  invoiceId,

  /// The base reference equals an invoice number: `R`, the refNo without
  /// `-TAX`, `-ADV` or `-REFUND`, or the part before `-COST-`
  /// ([entryBaseRef]).
  baseNumber,

  /// A receipt: its receipt document `invoices/<refNo>` (receipt documents
  /// are keyed by their number) names the invoice in `relatedNumber`.
  receiptDocument,

  /// A receipt with none of the above: the RCP›INV guess, `<RCP>-P…` or
  /// `<RCP>-F…` becomes `<INV>` (`invoiceNumberFromReceipt`,
  /// invoice_payment.dart, widened to `-F<n>` in P3).
  receiptNumberGuess,
}

/// What an entry says about its invoice, from the rows' own fields only
/// (R-2, step one). Whether that invoice exists is step two: the loaded
/// list when it is there, else one direct read (`resolveEntryInvoice`). A
/// hand-posted receipt that only MENTIONS an invoice in its narration claims
/// nothing: it never raised that invoice's Paid.
class InvoiceClaim {
  const InvoiceClaim({
    required this.basis,
    this.invoiceId = '',
    required this.number,
    this.receiptNumber = '',
  });

  final ClaimBasis basis;

  /// The invoice document's id when the rows carry one, else ''.
  final String invoiceId;

  /// The invoice number claimed (a guess when [basis] says so).
  final String number;

  /// For a receipt line: its receipt document's number, which is also the
  /// document's id; '' on every other line.
  final String receiptNumber;
}

/// A ledger entry: the pressed row and every row that belongs with it.
class LedgerEntry {
  const LedgerEntry({
    required this.kind,
    required this.ref,
    required this.pressed,
    required this.lines,
    this.invoiceClaim,
    this.invoice,
    this.invoiceResolved = true,
    this.invoiceDoubled = false,
    this.receiptDoc,
    this.sharedNumber = false,
  });

  final EntryKind kind;

  /// What the entry is known by: the pressed row's `refNo` for a one-line
  /// entry, the journal number, the payment group, the sale's number, the
  /// receipt's number or the combined receipt's group.
  final String ref;

  final FinTxn pressed;

  /// Every line, voided or not, date then id. Always holds [pressed].
  final List<FinTxn> lines;

  final InvoiceClaim? invoiceClaim;

  /// The claimed invoice when it was found (in the loaded list or by the
  /// direct read); null when none is claimed or none exists.
  final InvoiceDoc? invoice;

  /// False while a claimed invoice has not been looked up yet: it is not in
  /// the loaded list, or the list has not arrived (G3: the General Ledger
  /// after a refresh). Decisions never rest on "not in the list": the action
  /// reads it first and rebuilds with [withInvoice].
  final bool invoiceResolved;

  /// Two invoice documents carry the claimed number and no line names one
  /// by id (old shared numbers): the claim is resolved, no invoice is
  /// taken, and a void that must move Paid refuses
  /// ([EntryWords.twoInvoices]); Edit says [EntryWords.twoInvoicesEdit].
  final bool invoiceDoubled;

  /// The entry's receipt line's receipt document (`kind == 'receipt'`,
  /// number == the line's refNo) when it is known: the pressed line's for
  /// a combined receipt, the one receipt line's for a receipt with its
  /// exchange line.
  final InvoiceDoc? receiptDoc;

  /// R-1 rule 3 found more than one candidate under the number (old shared
  /// invoice numbers): the entry is the pressed row alone and the window
  /// says so ([EntryWords.sharedNumber]).
  final bool sharedNumber;

  List<FinTxn> get live => [
    for (final t in lines)
      if (!t.voided) t,
  ];

  List<FinTxn> get voidedLines => [
    for (final t in lines)
      if (t.voided) t,
  ];

  List<FinTxn> get pendingLive => [
    for (final t in live)
      if (!t.approved) t,
  ];

  /// Lines the system took off (R-1): void with a non-empty `voidReason`.
  /// Listed as VOID, ignored by every half-void rule.
  List<FinTxn> get takenOffLines => [
    for (final t in lines)
      if (takenOff(t)) t,
  ];

  /// Lines a person voided: void, no reason. What Un-void brings back.
  List<FinTxn> get personVoided => [
    for (final t in lines)
      if (t.voided && !takenOff(t)) t,
  ];

  /// Some lines a person voided, some still live: the state the old one-line
  /// Void left behind. Void takes out the rest; Approve refuses.
  bool get halfVoided => personVoided.isNotEmpty && live.isNotEmpty;

  /// No line is live any more (lines the system took off count as void).
  bool get wholeVoid => live.isEmpty;

  /// A receipt line of this entry claims an invoice that exists: voiding it
  /// lowers that invoice's Paid (L-1) and un-voiding raises it again.
  bool get invoiceMoneyIn =>
      invoice != null && lines.any((t) => t.voucher == VoucherType.receipt);

  bool get cancelledInvoice => invoice?.status == 'cancelled';

  /// An invoice is claimed but was not looked up yet.
  bool get claimsUnreadInvoice => invoiceClaim != null && !invoiceResolved;

  /// Some line is ticked in Bank Reconciliation (a sentence in the confirm).
  bool get reconciledLine => lines.any((t) => t.reconciled);

  /// The receipt lines of the entry: the shares of a combined receipt, the
  /// one receipt of a receipt with its exchange line, an instalment, an
  /// advance, a hand receipt voucher.
  List<FinTxn> get receiptLines => [
    for (final t in lines)
      if (t.voucher == VoucherType.receipt) t,
  ];
}

/// Whether the system took [t] off (R-1): void with a non-empty
/// `voidReason`. Writers of a reason: the Posting Center replacing or taking
/// back a vendor bill, "tax on … reduced to zero" (`_voidAutoVoucher` and
/// functions/invoice-ledger.js), and from this release "Corrected by `<ref>`".
/// A plain void by a person writes who and when, never a reason, so it can
/// still be un-voided.
bool takenOff(FinTxn t) => t.voided && t.voidReason.isNotEmpty;

/// The entry the pressed row [t] belongs to, among [all] ledger rows and the
/// loaded invoice and receipt documents [docs] (R-1, as the brief's P1 fixes
/// it). The first rule that matches wins; never by a bare voucher number
/// (CTL-13: 5,018 of 50,000 same-second pairs share one):
///
/// 1. `payGroup` set: every row of the group, the shares `<group>-<n>` and
///    their `-FX` lines ([EntryKind.vendorPayment]).
/// 2. A journal row: every journal row with the same `refNo` (any prefix:
///    live has `JV-…`, one-row `MF-VCH-…` before 22 Dec, the statement
///    test's fixture `MF-JV-…`) whose `createdAt` is within
///    [kJournalEntryWindow] of the pressed row's, when both have one
///    ([EntryKind.journalVoucher]). Two different `MF-VCH-…` vouchers stay
///    two one-line entries.
/// 3. A `sale` row R plus the journal row `R-TAX`, joined only when
///    `invoiceId` (when both have one) and `partyId` agree. More than one
///    candidate: the pressed row alone with [LedgerEntry.sharedNumber]
///    ([EntryKind.saleWithTax]).
/// 4. A `receipt` row R plus the journal row `FXD-R` without `payGroup`
///    (`receiptsOwnEntries`, invoice_cancel.dart); an `FXD-` row whose
///    receipt is not there is one line ([EntryKind.receiptWithExchange]).
/// 5. A receipt whose document carries `receiptGroup`, or whose description
///    carries [kCombinedReceiptMark]: every share of the group
///    ([EntryKind.combinedReceipt]).
/// 6. Else one line ([EntryKind.single]).
///
/// If a rule's lookup drops the pressed row itself, the entry falls back to
/// that one row. The entry's [LedgerEntry.invoiceClaim] comes from
/// [entryInvoiceOf]; [LedgerEntry.invoice] and [LedgerEntry.receiptDoc] from
/// [docs] when they are there, with [LedgerEntry.invoiceResolved] false when
/// a claimed invoice is not (G3: a list that has not loaded counts as "not
/// in the list"). Lines are sorted date, then `createdAt`, then the main
/// line before the journal lines posted with it (the sale before its tax,
/// the receipt before its exchange line, the shares before their `-FX`),
/// then id.
///
/// Rule 2's second belt (decided 23 Dec, Data builder): the journal rows
/// found under one number must share one account, the clearing account
/// every row of a journal is written against. Two one-row journals that
/// drew one old `MF-VCH-…` number in the same ten minutes and touch
/// different accounts therefore stay apart (the pressed row alone,
/// [LedgerEntry.sharedNumber]); two that happen to touch one account in
/// common cannot be told apart by any field and the window is the only
/// guard, as the design accepted. A `-TAX`, `FXD-` or `-FX` journal row is
/// never grouped by rule 2: those shapes belong to rules 1, 3 and 4.
LedgerEntry ledgerEntryOf(FinTxn t, List<FinTxn> all, List<InvoiceDoc> docs) {
  final receiptDocs = <String, InvoiceDoc>{
    for (final d in docs)
      if (d.kind == 'receipt' && d.number.isNotEmpty) d.number: d,
  };
  var kind = EntryKind.single;
  var ref = t.refNo;
  var lines = <FinTxn>[t];
  var shared = false;

  void alone() {
    kind = EntryKind.single;
    ref = t.refNo;
    lines = [t];
    shared = true;
  }

  if (t.payGroup.isNotEmpty) {
    // 1. A vendor payment: the shares and their exchange lines.
    kind = EntryKind.vendorPayment;
    ref = t.payGroup;
    lines = [
      for (final x in all)
        if (x.payGroup == t.payGroup) x,
    ];
  } else if (t.voucher == VoucherType.journal && _isTaxRef(t.refNo)) {
    // 3, from the tax line.
    final base = entryBaseRef(t.refNo);
    final sales = [
      for (final x in all)
        if (x.voucher == VoucherType.sale && x.refNo == base && _agrees(x, t))
          x,
    ];
    final taxes = [
      for (final x in all)
        if (x.voucher == VoucherType.journal &&
            x.refNo == t.refNo &&
            _agrees(x, t))
          x,
    ];
    if (sales.length > 1 || taxes.length > 1) {
      alone();
    } else if (sales.length == 1) {
      kind = EntryKind.saleWithTax;
      ref = base;
      lines = [sales.single, t];
    }
  } else if (t.voucher == VoucherType.sale) {
    // 3, from the sale.
    final sales = [
      for (final x in all)
        if (x.voucher == VoucherType.sale && x.refNo == t.refNo && _agrees(x, t))
          x,
    ];
    final taxes = [
      for (final x in all)
        if (x.voucher == VoucherType.journal &&
            x.refNo == '${t.refNo}-TAX' &&
            _agrees(x, t))
          x,
    ];
    if (sales.length > 1 || taxes.length > 1) {
      alone();
    } else if (taxes.length == 1) {
      kind = EntryKind.saleWithTax;
      lines = [t, taxes.single];
    }
  } else if (t.voucher == VoucherType.journal &&
      t.refNo.startsWith(kExchangeLinePrefix)) {
    // 4, from the exchange line.
    final number = t.refNo.substring(kExchangeLinePrefix.length);
    final receipts = [
      for (final x in all)
        if (x.voucher == VoucherType.receipt &&
            x.refNo == number &&
            _agreesOnInvoice(x, t))
          x,
    ];
    if (receipts.length > 1) {
      alone();
    } else if (receipts.length == 1) {
      kind = EntryKind.receiptWithExchange;
      ref = number;
      lines = [receipts.single, t];
    }
  } else if (t.voucher == VoucherType.receipt) {
    // 4, from the receipt; else 5.
    final fxd = [
      for (final x in all)
        if (x.voucher == VoucherType.journal &&
            x.payGroup.isEmpty &&
            x.refNo == '$kExchangeLinePrefix${t.refNo}' &&
            _agreesOnInvoice(x, t))
          x,
    ];
    final group = _combinedGroupOf(t, receiptDocs);
    if (fxd.isNotEmpty) {
      kind = EntryKind.receiptWithExchange;
      lines = [t, ...fxd];
    } else if (group.isNotEmpty) {
      kind = EntryKind.combinedReceipt;
      ref = group;
      lines = [
        for (final x in all)
          if (x.voucher == VoucherType.receipt &&
              _combinedGroupOf(x, receiptDocs) == group)
            x,
      ];
    }
  } else if (t.voucher == VoucherType.journal) {
    // 2. A journal: every journal row of the number within the window.
    final group = [
      for (final x in all)
        if (x.voucher == VoucherType.journal &&
            x.refNo == t.refNo &&
            x.payGroup.isEmpty &&
            !_isTaxRef(x.refNo) &&
            !x.refNo.startsWith(kExchangeLinePrefix) &&
            _withinWindow(x.createdAt, t.createdAt))
          x,
    ];
    if (group.length > 1) {
      if (_sharedAccount(group) == null) {
        alone();
      } else {
        kind = EntryKind.journalVoucher;
        lines = group;
      }
    }
  }

  if (!lines.any((x) => x.id == t.id)) {
    kind = EntryKind.single;
    ref = t.refNo;
    lines = [t];
  }
  lines = _sortedLines(lines);

  // The receipt document and the claim.
  final receiptLine = kind == EntryKind.combinedReceipt
      ? (t.voucher == VoucherType.receipt ? t : null)
      : lines.where((x) => x.voucher == VoucherType.receipt).singleOrNull;
  final receiptDoc =
      receiptLine == null ? null : receiptDocs[receiptLine.refNo];
  final claim = entryInvoiceOf(
    kind == EntryKind.combinedReceipt ? [t] : lines,
    receiptDoc: receiptDoc,
  );
  final found = _invoiceInDocs(claim, docs);
  return LedgerEntry(
    kind: kind,
    ref: ref,
    pressed: t,
    lines: lines,
    invoiceClaim: claim,
    invoice: found.invoice,
    invoiceResolved: found.resolved,
    invoiceDoubled: found.doubled,
    receiptDoc: receiptDoc,
    sharedNumber: shared,
  );
}

bool _isTaxRef(String refNo) => refNo.endsWith('-TAX');

/// Rule 3's agreement: `invoiceId` when both rows have one, and `partyId`.
bool _agrees(FinTxn a, FinTxn b) =>
    _agreesOnInvoice(a, b) && (a.partyId ?? '') == (b.partyId ?? '');

bool _agreesOnInvoice(FinTxn a, FinTxn b) {
  final ia = a.invoiceId ?? '';
  final ib = b.invoiceId ?? '';
  return ia.isEmpty || ib.isEmpty || ia == ib;
}

/// Rule 2's guard: within [kJournalEntryWindow] when both rows carry a
/// `createdAt`; rows without one cannot be told apart by it.
bool _withinWindow(DateTime? a, DateTime? b) =>
    a == null || b == null || a.difference(b).abs() <= kJournalEntryWindow;

/// Rule 5: the combined receipt's group a receipt line belongs to, from
/// its receipt document or the mark in its description; '' when none.
String _combinedGroupOf(FinTxn t, Map<String, InvoiceDoc> receiptDocs) {
  final doc = receiptDocs[t.refNo];
  if (doc != null && doc.receiptGroup.isNotEmpty) return doc.receiptGroup;
  final at = t.description.indexOf(kCombinedReceiptMark);
  if (at < 0) return '';
  final rest = t.description.substring(at + kCombinedReceiptMark.length);
  final m = RegExp(r'^[A-Za-z0-9-]+').firstMatch(rest);
  return m == null ? '' : '$kCombinedReceiptPrefix${m[0]}';
}

/// The main line of an entry comes before the journal lines posted with
/// it: the sale before `-TAX`, the receipt before `FXD-`, the payment
/// shares before `-FX`.
int _lineRank(FinTxn t) => t.voucher == VoucherType.journal ? 1 : 0;

List<FinTxn> _sortedLines(List<FinTxn> lines) => [...lines]..sort((a, b) {
  final byDate = a.date.compareTo(b.date);
  if (byDate != 0) return byDate;
  final ca = a.createdAt;
  final cb = b.createdAt;
  if (ca != null && cb != null) {
    final byCreated = ca.compareTo(cb);
    if (byCreated != 0) return byCreated;
  } else if (ca != null || cb != null) {
    return ca == null ? 1 : -1;
  }
  final byRank = _lineRank(a).compareTo(_lineRank(b));
  if (byRank != 0) return byRank;
  return a.id.compareTo(b.id);
});

/// Whether a reference has the shape of an invoice number: it carries the
/// `INV` segment (`MF-INV-261202-0001`, `MF-INV-B2B-…`). A voucher number
/// (`MF-VCH-…`), a journal number, a receipt number (`RCP`) or a combined
/// receipt (`MF-CRV-…`) does not.
bool looksLikeInvoiceNumber(String s) =>
    RegExp(r'(^|-)INV(-|$)').hasMatch(s);

/// Whether a reference is a receipt number of the RCP›INV shape.
bool looksLikeReceiptNumber(String s) =>
    RegExp(r'(^|-)RCP(-|$)').hasMatch(s);

/// R-2 step two over the documents a screen has loaded: the claimed
/// invoice by id, else the invoice documents (not receipts) numbered as
/// the claim says. Not found is NOT "no invoice": the list is windowed
/// ([LedgerEntry.invoiceResolved] false), and the action reads directly.
({InvoiceDoc? invoice, bool resolved, bool doubled}) _invoiceInDocs(
  InvoiceClaim? claim,
  List<InvoiceDoc> docs,
) {
  if (claim == null) return (invoice: null, resolved: true, doubled: false);
  if (claim.invoiceId.isNotEmpty) {
    for (final d in docs) {
      if (d.id == claim.invoiceId) {
        return (invoice: d, resolved: true, doubled: false);
      }
    }
    return (invoice: null, resolved: false, doubled: false);
  }
  if (claim.number.isEmpty) {
    return (invoice: null, resolved: false, doubled: false);
  }
  final numbered = [
    for (final d in docs)
      if (d.kind != 'receipt' && d.number == claim.number) d,
  ];
  if (numbered.length == 1) {
    return (invoice: numbered.single, resolved: true, doubled: false);
  }
  if (numbered.length > 1) {
    return (invoice: null, resolved: true, doubled: true);
  }
  return (invoice: null, resolved: false, doubled: false);
}

/// The entry once its claimed invoice was read directly (C-2 step 2):
/// [read] is the invoice found, or null when none exists any more; the
/// receipt document read with it goes in [receiptDoc]; [doubled] when two
/// invoice documents carry the number.
LedgerEntry withInvoice(
  LedgerEntry e,
  InvoiceDoc? read, {
  InvoiceDoc? receiptDoc,
  bool doubled = false,
}) => LedgerEntry(
  kind: e.kind,
  ref: e.ref,
  pressed: e.pressed,
  lines: e.lines,
  invoiceClaim: e.invoiceClaim,
  invoice: read,
  invoiceResolved: true,
  invoiceDoubled: doubled,
  receiptDoc: receiptDoc ?? e.receiptDoc,
  sharedNumber: e.sharedNumber,
);

/// The invoice number a reference points at, by its shape (R-2): `-TAX`,
/// `-ADV` and `-REFUND` stripped, everything from `-COST-` dropped.
/// `MF-INV-261202-0001-TAX` › `MF-INV-261202-0001`;
/// `MF-INV-261202-0001-COST-2-REV` › `MF-INV-261202-0001`; a plain
/// `MF-VCH-…` comes back as it is, and no invoice carries that number.
String entryBaseRef(String refNo) {
  var r = refNo;
  final cost = r.indexOf(kCostMarker);
  if (cost > 0) r = r.substring(0, cost);
  for (final s in kInvoiceLineSuffixes) {
    if (r.endsWith(s)) return r.substring(0, r.length - s.length);
  }
  return r;
}

/// Which invoice the entry's [lines] claim, from their own fields (R-2 step
/// one), in the order of [ClaimBasis]: a row's `invoiceId`; else the base
/// reference ([entryBaseRef]) when it has the shape of an invoice number;
/// else, for a receipt, its receipt document [receiptDoc] and that
/// document's `relatedNumber`; else, for a receipt, the RCP›INV guess
/// widened to `-F<n>`. Null when the lines claim nothing: a hand voucher, a
/// journal, a statement exchange difference, a narration that merely
/// mentions an invoice. [offInvoice] money is on no invoice, whatever its
/// number looks like.
///
/// The claim names the receipt document ([InvoiceClaim.receiptNumber]) when
/// a line is a receipt under a receipt number, so the direct read can
/// fetch `invoices/<number>` and its `relatedNumber` when the list did not
/// have it.
InvoiceClaim? entryInvoiceOf(List<FinTxn> lines, {InvoiceDoc? receiptDoc}) {
  final receipt = lines
      .where((t) => t.voucher == VoucherType.receipt)
      .firstOrNull;
  // Money on account is on no invoice, whatever its number looks like.
  if (receipt != null && receipt.offInvoice.isNotEmpty) return null;
  final receiptNumber = receipt != null &&
          !receipt.refNo.endsWith('-ADV') &&
          looksLikeReceiptNumber(receipt.refNo)
      ? receipt.refNo
      : '';
  String? byBase() {
    for (final t in lines) {
      final base = entryBaseRef(t.refNo);
      if (looksLikeInvoiceNumber(base)) return base;
    }
    return null;
  }

  String? byDocument() {
    final related = receiptDoc?.relatedNumber ?? '';
    return related.isEmpty ? null : related;
  }

  String? byGuess() => receipt != null && looksLikeReceiptNumber(receipt.refNo)
      ? invoiceNumberFromReceipt(receipt.refNo)
      : null;

  for (final t in lines) {
    final id = t.invoiceId ?? '';
    if (id.isEmpty) continue;
    return InvoiceClaim(
      basis: ClaimBasis.invoiceId,
      invoiceId: id,
      number: byBase() ?? byDocument() ?? byGuess() ?? '',
      receiptNumber: receiptNumber,
    );
  }
  final base = byBase();
  if (base != null) {
    return InvoiceClaim(
      basis: ClaimBasis.baseNumber,
      number: base,
      receiptNumber: receiptNumber,
    );
  }
  final related = byDocument();
  if (related != null) {
    return InvoiceClaim(
      basis: ClaimBasis.receiptDocument,
      number: related,
      receiptNumber: receiptNumber,
    );
  }
  final guess = byGuess();
  if (guess != null) {
    return InvoiceClaim(
      basis: ClaimBasis.receiptNumberGuess,
      number: guess,
      receiptNumber: receiptNumber,
    );
  }
  return null;
}

// ── Plans (R-3, R-4, R-5, L-1) ──────────────────────────────────────────

/// The actions a plan is for; [EntryWords.verb] words each one in the
/// closed-month refusal.
enum EntryAction { voidEntry, approveEntry, unvoidEntry, editDetails, correct }

/// Why a plan refused, for the caller. [applied] is shown with Release 2's
/// `refuseIfApplied` dialog (one rule, one dialog: OVERLAP C1), not with
/// words of this file; every other case carries its words in
/// [EntryRefused.message].
enum EntryRefusal {
  /// D6: a line's money is applied to an invoice with Excess Amount.
  applied,

  /// `<INV>-ADV` is never voided by hand (OVERLAP C2).
  advance,

  /// The claimed invoice could not be read, or the money applied to it
  /// could not (nothing is changed on a failed read).
  invoiceUnreadable,

  /// Two invoice documents carry the claimed number.
  invoiceDoubled,

  /// The login may void but may not change invoices while Paid must move.
  permission,

  closedMonth,

  /// Every line is already void (Void), or nothing is left to write.
  allVoid,

  /// A person voided some lines: approving the rest would post half an
  /// entry (R-4).
  halfVoided,

  /// `|amountPkr − amountFx × fxRate| > 1`: the database refuses any change.
  disagreesWithRate,

  /// More lines than [kEntryVoidMaxLines] (decision 4).
  tooManyLines,

  /// Paid would fall below the money applied with Excess Amount (C3).
  paidFloor,

  /// The invoice was cancelled and the money a cancellation paid back
  /// stands: the receipt is not voided (decision 2; `refundedReceiptText`).
  refundStands,

  /// Un-void would take Paid past the invoice's total (L-1).
  paidWouldPassTotal,

  /// Nothing to do: no pending line to approve, no person-voided line to
  /// bring back.
  nothingToDo,
}

/// The outcome of planning one action: go ahead with these words and
/// writes, refuse with these words, or (Un-void only) do not offer the
/// button and say why in the VOID box.
sealed class EntryPlan {
  const EntryPlan();
}

final class EntryGo extends EntryPlan {
  const EntryGo({
    required this.action,
    required this.lines,
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.activity,
    this.receipts = const [],
    this.destructive = false,
  });

  final EntryAction action;

  /// The lines the transaction writes; the writer re-reads each one (R-7).
  final List<FinTxn> lines;

  final String title;
  final String message;
  final String confirmLabel;

  /// The activity-log summary ([EntryWords.activityVoided] and the others),
  /// before the opener's suffix (G5).
  final String activity;

  /// The receipt documents and invoice Paid figures written in the same
  /// transaction (L-1), one per receipt share; empty for every other kind.
  final List<ReceiptPaidChange> receipts;

  /// A red confirm button (Void).
  final bool destructive;
}

final class EntryRefused extends EntryPlan {
  const EntryRefused({
    required this.why,
    required this.title,
    required this.message,
  });

  final EntryRefusal why;
  final String title;
  final String message;
}

/// Un-void only: the button is not shown; [reason] goes into the VOID box
/// (key `voucher-detail-unvoid-reason`).
final class EntryHidden extends EntryPlan {
  const EntryHidden(this.reason);

  final String reason;
}

/// One receipt share's part of a Void or Un-void (L-1, OVERLAP C11): the
/// receipt document to mark, the invoice whose Paid moves, the figures shown
/// in the confirm and re-checked inside the transaction, and the mark on
/// the line.
class ReceiptPaidChange {
  const ReceiptPaidChange({
    required this.lineId,
    required this.receiptNumber,
    required this.invoiceId,
    required this.invoiceNumber,
    required this.paidBefore,
    required this.paidAfter,
    required this.statusBefore,
    required this.statusAfter,
    required this.documentStatus,
    this.markPkr,
  });

  final String lineId;

  /// The receipt document's number, which is its id (`invoices/<number>`);
  /// '' when the receipt has no document (an old receipt): nothing to mark.
  final String receiptNumber;

  /// The invoice document's id and number; id '' when the invoice does not
  /// exist any more: the lines and the document are voided, no Paid moves.
  final String invoiceId;
  final String invoiceNumber;

  final num paidBefore;
  final num paidAfter;
  final String statusBefore;
  final String statusAfter;

  /// What the receipt document's `status` becomes: 'cancelled' on a void,
  /// 'paid' on an un-void.
  final String documentStatus;

  /// `paidLoweredPkr` to write on the receipt line: on a void the amount
  /// Paid went down by (0 when Paid did not count it); null on an un-void
  /// removes the mark.
  final num? markPkr;

  num get movedPkr => money2(paidAfter - paidBefore);
}

/// Names for the lines listed in a confirm ("• Dr Rent Rs 50,000 (Sample
/// Agency)"): the account by id, the party by id ('' when none).
typedef EntryNames = ({
  String Function(String accountId) account,
  String Function(String? partyId) party,
});

/// Names that are the ids themselves, for tests and for words that never
/// reach a screen.
const EntryNames entryNamesByIds = (account: _same, party: _partyId);

String _same(String id) => id;
String _partyId(String? id) => id ?? '';

/// R-3 and L-1: what Void does to [e], or why not. Checks in this order:
/// D6 ([invoices] is the reader's result, Release 2's `openAllocations` on
/// every line); `-ADV`; an unreadable ([appliedPkr] null, or the invoice
/// unread) or doubled invoice; permission ([canEditInvoices] false while
/// Paid must move); [refundStands] (decision 2); closed month
/// ([closedThrough], 'YYYY-MM' as `settings/books` holds it); a line that
/// disagrees with its rate; more than [maxLines] lines; already void. Then
/// the confirm: every live line listed with [names] (C-5), the half-voided
/// words, the reconciled sentence, G9 for a waiting entry; for a receipt on
/// an invoice the figures of L-1 from [paidAfterVoid] and Release 2's
/// `paidAfterLowering` (null there: [EntryRefusal.paidFloor]), one
/// [ReceiptPaidChange] per share; a combined receipt with more shares than
/// [maxLines] voids the pressed share alone and names the others.
///
/// Data builder (P5, P8): body; cases in ledger_entry_test.
EntryPlan planVoid(
  LedgerEntry e, {
  String closedThrough = '',
  List<InvoiceDoc> invoices = const [],
  List<FinTxn> all = const [],
  Map<String, num>? appliedPkr = const {},
  bool canEditInvoices = true,
  bool refundStands = false,
  int maxLines = kEntryVoidMaxLines,
  EntryNames names = entryNamesByIds,
}) {
  throw UnimplementedError(
    'planVoid: Release 3 P5 and P8 (Data builder) — R-3, L-1',
  );
}

/// R-4: Approve acts on every pending live line in one write. Refused when
/// a person voided a line (half an entry would post: [EntryRefusal.halfVoided]),
/// when a line it writes is in a closed month, or when nothing is pending;
/// a line the system took off does not block. The vendor share and its
/// `-FX` go together (LINK-03 (e)).
///
/// Data builder (P6): body; cases in ledger_entry_test.
EntryPlan planApprove(
  LedgerEntry e, {
  String closedThrough = '',
  EntryNames names = entryNamesByIds,
}) {
  throw UnimplementedError('planApprove: Release 3 P6 (Data builder) — R-4');
}

/// R-5 and L-1: Un-void writes only the lines a person voided. HIDDEN, with
/// the reason for the VOID box, when the pressed line carries a `voidReason`
/// (corrected, replaced bill, tax reduced to zero, other automatic), or when
/// a line it would write is the sale, `-TAX` or `-ADV` of an invoice whose
/// `status == 'cancelled'` (`voidsOnCancel`); cost bills, `-REV`, `-REFUND`
/// and receipts of a cancelled invoice keep it (D23). With the invoice not
/// in the list the button shows and the press reads it first. Refused on
/// press in a closed month, and for a receipt whose Paid would pass the
/// invoice's total; a receipt with `paidLoweredPkr` raises Paid by the mark
/// and removes it, one without the mark leaves Paid alone and says so
/// (decision 3).
///
/// Data builder (P7, P8): body; cases in ledger_entry_test.
EntryPlan planUnvoid(
  LedgerEntry e, {
  String closedThrough = '',
  List<InvoiceDoc> invoices = const [],
  List<FinTxn> all = const [],
  EntryNames names = entryNamesByIds,
}) {
  throw UnimplementedError(
    'planUnvoid: Release 3 P7 and P8 (Data builder) — R-5, L-1',
  );
}

// ── Edit (R-6, D8) ──────────────────────────────────────────────────────

/// Where Edit goes for an entry (R-6, with the brief's P9 and decision 5).
enum EditRouteKind {
  /// The pressed line is void: no Edit button.
  none,

  /// A sale, tax, refund or advance of an invoice that exists, and the
  /// vendor cost bill as today (decision 5: "Costs and vendors" stays beside
  /// it): the existing invoice editor, also for an invoice outside the list.
  invoiceEditor,

  /// A receipt with a receipt document, rupee or riyal (`editReceipt` moves
  /// the `FXD-` line with it since release 24): the existing receipt editor.
  receiptEditor,

  /// A cost reversal `-REV`: the cost desk owns it; words point there.
  costDesk,

  /// One hand-posted line: Date, Narration, Amount; the amount decides on
  /// Save between in-place details and a D8 correction ([entrySaveOf]).
  oneLine,

  /// Several lines: the pressed line's narration only, under the "Edit the
  /// whole voucher" box; no amount, no date.
  narrationOnly,

  /// Refused with words (the other lines could not be read).
  refused,
}

class EditRoute {
  const EditRoute({
    required this.kind,
    required this.label,
    this.title = '',
    this.message = '',
  });

  final EditRouteKind kind;

  /// The button's label: "Edit invoice", "Edit receipt" or "Edit entry".
  final String label;

  /// For [EditRouteKind.oneLine] and [EditRouteKind.narrationOnly] the
  /// dialog's title; for [EditRouteKind.refused] and [EditRouteKind.costDesk]
  /// the refusal's title.
  final String title;
  final String message;
}

/// R-6: the route for [e], in this order: a void pressed line › none; a
/// cost reversal › the cost desk; a receipt with a document › the receipt
/// editor; a line that claims an invoice that exists (or is not resolved
/// yet: the label stays "Edit entry" until the press reads it) › the
/// invoice editor; several lines › narration only; else one line.
///
/// Data builder (P9): body; cases in ledger_entry_test.
EditRoute editRouteOf(LedgerEntry e) {
  throw UnimplementedError('editRouteOf: Release 3 P9 (Data builder) — R-6');
}

/// What Save does in the one-line editor: the date and narration in place,
/// or the D8 correction when the amount changed.
enum EntrySave { details, correct }

/// Whether the amount typed in the one-line editor differs from the line's
/// (G6): compared with [money2], in the line's own currency, so Rs 6,000.50
/// opened and saved untouched is not a correction.
bool amountChanged(FinTxn old, num typed) =>
    money2(typed) != money2(old.isForeign ? old.amountFx : old.amountPkr);

EntrySave entrySaveOf(FinTxn old, num typedAmount) =>
    amountChanged(old, typedAmount) ? EntrySave.correct : EntrySave.details;

/// The D8 corrected copy of the line [old] (its stored map), the document
/// `finTxns/corr_<oldId>` (design "Data", OVERLAP C4): every field of [old]
/// with `refNo = newRef`, the new [date], the narration
/// `Correction of <old ref>: <narration>` ([EntryWords.correctionNarration]),
/// the new [amountPkr] (and [amountFx] on a
/// foreign line, `amountPkr = money2(amountFx × fxRate)` so `fxAgrees`
/// holds), `fxRate` and `currency` kept, `voided: false`, `approved:
/// old.approved && can('approve')` (passed as [approved]: a correction never
/// approves an entry that was waiting), `reconciled: false`, `createdBy:
/// by`, `createdAt` now, `attachmentData: null` (inline bytes go to the
/// copy's `blob/main`: see the writer), `payGroup = newRef` when the old line
/// had one, `invoiceAllocations` carried over unchanged (the old line gets
/// `[]` in the same transaction). Dropped: `voidReason`, `voidedBy`,
/// `voidedAt`, `paidLoweredPkr`.
///
/// Data builder (P9): body; cases in ledger_entry_test (SAR 95 › 100 at 77
/// = 7,700; pending old line + approver › false; inline attachment).
Map<String, dynamic> buildCorrection(
  Map<String, dynamic> old, {
  required String oldId,
  required String newRef,
  required DateTime date,
  required String narration,
  required num amountPkr,
  num amountFx = 0,
  required bool approved,
  required String by,
}) {
  throw UnimplementedError(
    'buildCorrection: Release 3 P9 (Data builder) — design "Data", C4',
  );
}

/// The reference of a D8 corrected copy: the base is [oldRef] without a
/// trailing `-C<n>`; n is one more than the highest `-C<n>` already used on
/// that base among [refsInLedger] (and [oldRef] itself), so a copy corrected
/// again gives `-C2`. An empty [oldRef] gets a fresh `MF-VCH` number.
String correctionRef(String oldRef, Iterable<String> refsInLedger) {
  if (oldRef.isEmpty) return docNumber('MF-VCH');
  final base = oldRef.replaceFirst(RegExp(r'-C\d+$'), '');
  final used = RegExp('^${RegExp.escape(base)}-C(\\d+)\$');
  var highest = 0;
  for (final r in [oldRef, ...refsInLedger]) {
    final m = used.firstMatch(r);
    if (m != null) highest = max(highest, int.parse(m[1]!));
  }
  return '$base-C${highest + 1}';
}

/// The document id of the corrected copy of the line [oldId]: a retry finds
/// it and the window says "already corrected".
String correctionDocId(String oldId) => '$kCorrectionIdPrefix$oldId';

/// For the DETAILS row "Correction of": the reference this copy corrects,
/// read from its own `-C<n>` suffix (`X-C1` corrects `X`, `X-C2` corrects
/// `X-C1`); null on any other line.
String? correctionOf(FinTxn t) {
  final m = RegExp(r'^(.*)-C(\d+)$').firstMatch(t.refNo);
  if (m == null) return null;
  final n = int.parse(m[2]!);
  return n <= 1 ? m[1]! : '${m[1]!}-C${n - 1}';
}

/// For the DETAILS row "Corrected by": the copy's reference, read from the
/// line's `voidReason`; null unless the line was corrected.
String? correctedBy(FinTxn t) => t.voidReason.startsWith(kCorrectedByPrefix)
    ? t.voidReason.substring(kCorrectedByPrefix.length)
    : null;

// ── Balance and money (C-3, L-1) ────────────────────────────────────────

typedef EntryBalance = ({bool balances, num debit, num credit, String why});

/// Whether the entry's live lines still balance, and the figures for the
/// total line of the window. For a journal the clearing account is the one
/// account every line shares; debit is the live lines whose credit account
/// is it, credit the live lines whose debit account is it. Any other kind
/// (and an old journal whose lines share no account, J3) balances when it is
/// wholly live or wholly void. Lines the system took off never count: a sale
/// whose tax was reduced to zero balances.
EntryBalance entryBalance(LedgerEntry e) {
  final counted = [
    for (final t in e.lines)
      if (!takenOff(t)) t,
  ];
  final live = [
    for (final t in counted)
      if (!t.voided) t,
  ];
  final gone = counted.length - live.length;
  final clearing = e.kind == EntryKind.journalVoucher && counted.length > 1
      ? _sharedAccount(counted)
      : null;
  if (clearing != null) {
    num debit = 0;
    num credit = 0;
    for (final t in live) {
      if (t.creditAccountId == clearing) {
        debit += t.amountPkr;
      } else if (t.debitAccountId == clearing) {
        credit += t.amountPkr;
      }
    }
    debit = money2(debit);
    credit = money2(credit);
    if (debit == credit) {
      return (balances: true, debit: debit, credit: credit, why: '');
    }
    return (
      balances: false,
      debit: debit,
      credit: credit,
      why: gone > 0
          ? EntryWords.outOfBalanceVoid(gone, counted.length)
          : EntryWords.outOfBalance(debit, credit),
    );
  }
  final total = money2(live.fold<num>(0, (s, t) => s + t.amountPkr));
  if (gone == 0 || live.isEmpty) {
    return (balances: true, debit: total, credit: total, why: '');
  }
  return (
    balances: false,
    debit: total,
    credit: total,
    why: EntryWords.outOfBalanceVoid(gone, counted.length),
  );
}

String? _sharedAccount(List<FinTxn> lines) {
  for (final a in [lines.first.creditAccountId, lines.first.debitAccountId]) {
    if (lines.every((t) => t.debitAccountId == a || t.creditAccountId == a)) {
      return a;
    }
  }
  return null;
}

/// The entry's money for words and the activity log: a journal's debit
/// total, otherwise the sum of its live lines; when nothing is live (an
/// un-void), the lines a person voided.
num entryAmountPkr(LedgerEntry e) {
  if (e.kind == EntryKind.journalVoucher && e.live.isNotEmpty) {
    return entryBalance(e).debit;
  }
  final lines = e.live.isNotEmpty ? e.live : e.personVoided;
  return money2(lines.fold<num>(0, (s, t) => s + t.amountPkr));
}

typedef PaidAfterVoid = ({num paidPkr, num loweredPkr});

/// L-1: what an invoice's Paid stands at once a receipt line of
/// [amountPkr] is voided, when its live receipts without this one, its live
/// `-ADV` and the money applied to it with Excess Amount come to
/// [booksAfterPkr]:
///
///     newPaid = max(Paid − amount, min(Paid, booksAfter))
///
/// In the normal case Paid − amount. Paid stays when it never counted the
/// receipt (a hand voucher tied to the invoice), and stops at what the books
/// hold when somebody already lowered it by hand. [amountPkr] is the receipt
/// LINE's amount, not the document's total: a Mark paid receipt after an
/// advance prints the whole invoice while its line is only the balance.
/// [loweredPkr] is the mark written on the line. Then Release 2's
/// `paidAfterLowering(inv, loweredPkr, appliedPkr:)` gives the status; null
/// there refuses with [EntryWords.paidFloor].
///
/// The limit case OVERLAP C3 expected to refuse (Rs 150,000 applied, Paid
/// saved earlier at Rs 200,000, receipt Rs 100,000) is not refused under
/// L-1's floor: Paid stops at Rs 150,000 (lowered 50,000), which the lower
/// limit allows. L-1 wins (brief, section 0); the fixture pins that figure.
PaidAfterVoid paidAfterVoid({
  required num paidPkr,
  required num amountPkr,
  required num booksAfterPkr,
}) {
  final paid = money2(paidPkr);
  final floor = min<num>(paid, money2(booksAfterPkr));
  final after = money2(max<num>(0, max<num>(paid - money2(amountPkr), floor)));
  return (paidPkr: after, loweredPkr: money2(paid - after));
}

/// The side of a confirm line: the local part of a staff address, for
/// "Voided by `<name>`" when the staff list has no name for it.
String addressLocalPart(String address) => address.split('@').first;

// ── Words (C-5, G9, L-1, OVERLAP C2 and C3, decisions of 23 Dec) ────────

/// Every staff-facing sentence of Release 3, in one place (P14). Amounts
/// read "Rs 150,000" ([EntryWords.rs]); no arrow glyph, "›" where one is
/// meant. test/entry_words_test.dart renders each one.
abstract final class EntryWords {
  static String rs(num v) => 'Rs ${money(v)}';

  static String _lines(int n) => n == 1 ? 'line' : 'lines';

  /// The verb of the closed-month refusal for each action.
  static String verb(EntryAction a) => switch (a) {
    EntryAction.voidEntry => 'voided',
    EntryAction.approveEntry => 'approved',
    EntryAction.unvoidEntry => 'un-voided',
    EntryAction.editDetails || EntryAction.correct => 'changed',
  };

  // Void (C-5, G9).
  static String voidTitle(String ref) => 'Void $ref?';
  static const String voidButton = 'Void entry';
  static String voidAllButton(int n) => 'Void all $n lines';
  static String voidRemainingButton(int m) =>
      'Void the remaining $m ${_lines(m)}';
  static const String voidReceiptButton = 'Void receipt';
  static String voidSharesButton(int n) => 'Void all $n shares';

  /// Today's one-line sentence, kept.
  static String voidOneLine(num amountPkr) =>
      '${rs(amountPkr)} will be excluded from every balance, statement and '
      'report, but stays visible for the audit trail. Entries are voided, '
      'never deleted.';

  /// One listed line: "• Dr Rent Rs 50,000 (Sample Agency)"; [side] is
  /// 'Dr' or 'Cr'.
  static String line(
    String side,
    String account,
    num amountPkr, {
    String party = '',
  }) => '• $side $account ${rs(amountPkr)}${party.isEmpty ? '' : ' ($party)'}';

  static String voidWhole(int n, List<String> lines) => [
    'This voids the whole entry: all $n lines.',
    ...lines,
    'They leave every balance, statement and report but stay visible '
        'for the audit trail. Entries are voided, never deleted.',
  ].join('\n');

  static String voidRemaining(int k, int n, String ref, List<String> lines) => [
    '$k of $n lines of $ref are already void. Voiding now takes out the '
        'rest, so the entry is void as a whole:',
    ...lines,
  ].join('\n');

  static String reconciledVoid(String ref) =>
      '$ref is ticked in Bank Reconciliation. Voiding it takes it off the '
      'reconciled list.';

  /// G9: a waiting entry counts nowhere yet.
  static String waitingVoid(String ref) =>
      '$ref is waiting for approval and counts nowhere yet. Voiding it takes '
      'it off the list to approve; it stays in the Register, struck through.';

  // Void of a receipt on an invoice (L-1).
  static String receiptVoid({
    required String invoice,
    required num paidPkr,
    required num newPaidPkr,
    required num balancePkr,
  }) =>
      'Use this for a returned cheque, or money that never arrived. $invoice '
      'goes back from ${rs(paidPkr)} to ${rs(newPaidPkr)} paid, with '
      '${rs(balancePkr)} to pay. The receipt stays in the Register, struck '
      'through.\n\nIf only the amount is wrong, use Edit receipt instead.';

  static String receiptVoidPaidStays(String invoice, num paidPkr) =>
      '$invoice shows ${rs(paidPkr)} paid and does not count this receipt, '
      'so its Paid stays as it is.';

  static String withExchangeLine(String fxdRef) =>
      'Its exchange line $fxdRef is voided with it.';

  static String receiptVoided(String ref, String invoice, num newPaidPkr) =>
      '$ref voided. $invoice now shows ${rs(newPaidPkr)} paid.';

  // Combined receipt (L-1).
  static String combinedTitle(String group) => 'Void combined receipt $group?';

  /// One share's line in the combined confirm.
  static String shareLine(String invoice, num paidPkr, num newPaidPkr) =>
      '$invoice: paid ${rs(paidPkr)} › ${rs(newPaidPkr)}';

  static String combinedVoid(int n, List<String> shares) => [
    'This payment was shared over $n invoices. All $n shares are voided '
        'together:',
    ...shares,
    'Use this for a returned cheque, or money that never arrived. The '
        'receipts stay in the Register, struck through.\n\nIf only the '
        'amount is wrong, use Edit receipt instead.',
  ].join('\n');

  static String shareVoidedBefore(String receipt, String invoice) =>
      "$receipt was voided before and $invoice's Paid was not lowered then";

  /// More shares than one transaction may write (decision 4): the pressed
  /// share alone, and the others named.
  static String combinedTooMany(String group, int n, List<String> others) =>
      'This payment was shared over $n invoices; only this share is voided '
      'now. Void the other ${others.length} too: ${others.join(', ')}.';

  // Refusals (L-1, OVERLAP C2 and C3, R-2, R-7, decision 4).
  static String cannotVoidHereTitle(String ref) => '$ref cannot be voided here';

  static String advanceRefused(String invoice) =>
      'This is the advance taken on invoice $invoice. Change it in Edit '
      'invoice on $invoice. Nothing was changed.';

  static String advanceAppliedExtra(String invoice) =>
      'If it was listed as counting Excess Amount money twice, correct it in '
      'Excess Amount on $invoice: Take off, save $invoice, then apply the '
      'money again.';

  /// The lead's last paragraph (23 Dec): the way out is the CEO or the
  /// Accounts Manager.
  static String permissionRefused(String invoice) =>
      'Voiding this receipt also lowers Paid on $invoice, and your account '
      'may not change invoices. Ask the CEO or the Accounts Manager. Nothing '
      'was changed.';

  static String twoInvoices(String number, String ref) =>
      'Two invoices carry $number, so the console cannot tell which one $ref '
      'paid. Nothing was changed. Tell the Finance Manager.';

  static String twoInvoicesEdit(String number) =>
      'Two invoices carry $number. Open the one you mean from Invoices & '
      'Receipts.';

  static String invoiceUnreadable(String number) =>
      'Could not check invoice $number. Nothing was changed. Try again.';

  static const String sharedNumber =
      'This number is shared with another entry. Only this line is shown '
      'and changed.';

  /// Decision 4 (23 Dec): the size guard, said in words.
  static String tooManyLines(int n, {int max = kEntryVoidMaxLines}) =>
      'This entry has $n lines; up to $max can be voided at once today. Ask '
      'the CEO.';

  static String closedMonthTitle(String month) => '$month is closed';

  /// [month] as `monthName` gives it, "November 2026"; [verb] from [verb].
  static String closedMonth(String month, String ref, String verb) =>
      '$month is closed, so $ref cannot be $verb. Ask the CEO to reopen the '
      'month. Nothing was changed.';

  static String newDateClosed(String month) =>
      'The new date falls in $month, which is closed. Choose a date in an '
      'open month.';

  static String disagreesWithRate({
    required String ref,
    required String currency,
    required num amountFx,
    required num fxRate,
    required num impliedPkr,
    required num amountPkr,
  }) =>
      '$ref records $currency ${money(amountFx)} at $fxRate = '
      '${rs(impliedPkr)}, but its rupee amount is ${rs(amountPkr)}. The '
      'database refuses any change to it until the two agree. Tell the '
      'Finance Manager. Nothing was changed.';

  static String changedWhileOpen(String ref) =>
      '$ref changed while this was open. Nothing was changed; open it again.';

  /// OVERLAP C3: Paid would fall below the money applied with Excess Amount.
  static String paidFloor({
    required String ref,
    required String invoice,
    required num appliedPkr,
    required num afterPkr,
  }) =>
      '$ref cannot be voided yet: $invoice has ${rs(appliedPkr)} applied '
      'with Excess Amount, and voiding this receipt would leave its Paid at '
      '${rs(afterPkr)}, below that money. Take the Excess Amount money off '
      '$invoice first (Excess Amount › Take off), or ask the Finance '
      'Manager. Nothing was changed.';

  /// The `runGuarded` `denied:` sentence.
  static const String denied =
      'The database refused this change. The month may be closed, your '
      'finance permissions may not allow it, or one of its lines disagrees '
      'with itself (its riyal amount and rate, or its department and '
      'invoice). Nothing was changed.';

  // Approve (C-5).
  static String approveTitle(String ref) => 'Approve $ref?';
  static const String approveButton = 'Approve';
  static String approveAllButton(int n) => 'Approve all $n lines';

  /// Today's one-line sentence, kept ([VoucherType.label] of the line).
  static String approveOneLine(String typeLabel, num amountPkr) =>
      '$typeLabel of ${rs(amountPkr)} will count in balances and reports.';

  static String approveWhole(int n, EntryKind kind, num amountPkr) =>
      'All $n lines of this ${kind.noun} (${rs(amountPkr)}) will count in '
      'balances and reports.';

  static String approveHalfVoided(int k, int n, String ref) =>
      '$k of $n lines of $ref are void. Approving the rest would post half '
      'an entry. Void the whole entry instead, or ask the CEO or Finance '
      'Manager to un-void it.';

  // Un-void (C-5, L-1, decision 3).
  static String unvoidTitle(String ref) => 'Un-void $ref?';
  static const String unvoidButton = 'Un-void entry';
  static String unvoidAllButton(int n) => 'Un-void all $n lines';

  /// Today's one-line sentence, kept.
  static String unvoidOneLine(num amountPkr) =>
      '${rs(amountPkr)} will count again in every balance, statement and '
      'report, exactly as originally posted.';

  static String unvoidWhole(int n) =>
      'All $n lines will count again in every balance, statement and report, '
      'exactly as originally posted.';

  static String unvoidReceiptPaid(String invoice, num paidPkr, num againPkr) =>
      '$invoice goes from ${rs(paidPkr)} to ${rs(againPkr)} paid';

  /// L-1: a receipt voided by Release 3 whose void lowered nothing.
  static String unvoidPaidNotLowered(String invoice, num paidPkr) =>
      "$invoice's Paid was not lowered when this receipt was voided, so it "
      'stays ${rs(paidPkr)}.';

  /// Decision 3: a receipt voided before Release 3 (no `paidLoweredPkr`),
  /// in the window and on the posted card.
  static String unvoidBeforeTracking(String invoice) =>
      'Paid on $invoice was not changed: this receipt was voided before the '
      "books tracked it. Check the invoice's Paid by hand.";

  static String unvoidWouldPassTotal({
    required String invoice,
    required num paidPkr,
    required num totalPkr,
    required String ref,
    required num wouldBePkr,
  }) =>
      '$invoice shows ${rs(paidPkr)} of ${rs(totalPkr)} paid. Un-voiding '
      '$ref would make it ${rs(wouldBePkr)}, more than the invoice. If this '
      'money did arrive, post it as a receipt on the account and use Excess '
      'Amount.';

  /// Un-void hidden: the reasons in the VOID box. [what] is 'sale', 'tax'
  /// or 'advance'.
  static String hiddenCancelled(String what, String invoice) =>
      'Un-void is not offered: this is the $what of invoice $invoice, which '
      'was cancelled. Un-voiding would put it back on the books. Raise a new '
      'invoice instead.';

  static String hiddenReplacedBill(String voidReason) =>
      'Un-void is not offered: the Posting Center replaced or took back this '
      'vendor bill ($voidReason). Un-voiding it would count the cost twice.';

  static String hiddenCorrected(String newRef) =>
      'Un-void is not offered: this entry was corrected by $newRef. '
      'Un-voiding it would count it twice. Correct $newRef instead.';

  static String hiddenAutomatic(String voidReason) =>
      'Un-void is not offered: this line was taken off automatically '
      '($voidReason). Change the invoice instead.';

  // Edit (C-5, R-6, decision 5).
  static String editTitle(String ref) => 'Edit $ref';
  static const String editInvoiceLabel = 'Edit invoice';
  static const String editReceiptLabel = 'Edit receipt';
  static const String editEntryLabel = 'Edit entry';
  static const String wholeVoucherHeading = 'Edit the whole voucher';

  static String wholeVoucherBox(String ref, int n, EntryKind kind) =>
      '$ref is one entry of $n lines. Changing the amount or date of one '
      'line would leave it out of balance. To change them: void it here (all '
      '$n lines go together), then post the corrected entry from '
      '${kind.screen}.';

  static const String narrationFieldLabel = 'Narration (this line)';
  static const String saveNarrationButton = 'Save narration';
  static String narrationSaved(String ref) => 'Narration of $ref saved.';

  static const String costTitle = 'Change this cost on its invoice';

  static String costPointer(String ref, String invoice) =>
      '$ref is the vendor cost of invoice $invoice. Change or remove it in '
      'Costs and vendors on $invoice (or in the Posting Center if it was '
      'posted there). That reverses this bill and posts the new one, so '
      'costing and Pay a vendor stay right.';

  /// The old refusal when the other lines could not be read: its "(Release
  /// 3 brings whole-entry editing)" sentence goes; this is its successor.
  static String linesUnread(String ref) =>
      'Could not read the other lines of $ref, so nothing can be changed '
      'here. Try again in a moment.';

  static String editIntro(String ref, String newRef) =>
      'A posted amount is never changed in place. A new amount voids $ref '
      'and posts a corrected copy, $newRef, linked to it; the old figure '
      'stays on record, struck through. A new date or narration alone is '
      'saved on $ref itself.';

  static const String dateLabel = 'Date';
  static const String narrationLabel = 'Narration';
  static String amountLabel(String currency) => 'Amount ($currency)';

  static String rateKept(
    String currency,
    num fxRate,
    num amountFx,
    num amountPkr,
  ) => 'Rate $fxRate kept: $currency ${money(amountFx)} = ${rs(amountPkr)}';

  static const String saveButton = 'Save';
  static const String correctButton = 'Void and post correction';
  static const String savingLabel = 'Saving…';
  static const String postingLabel = 'Posting…';

  static String reconciledCorrect(String ref) =>
      '$ref is ticked in Bank Reconciliation. The corrected copy will need '
      'ticking again.';

  static String saved(String ref) => '$ref saved.';

  static String corrected(String ref, String newRef) =>
      '$ref voided and corrected as $newRef.';

  static String alreadyCorrected(String ref, String newRef) =>
      '$ref was already corrected as $newRef. Nothing was posted again.';

  /// The `voidReason` a correction writes on the old line.
  static String correctedByReason(String newRef) =>
      '$kCorrectedByPrefix$newRef';

  /// The corrected copy's narration.
  static String correctionNarration(String oldRef, String narration) =>
      'Correction of $oldRef: $narration';

  // The voucher window (C-3, P10).
  static const String correctionOfRow = 'Correction of';
  static const String correctedByRow = 'Corrected by';
  static const String totalBalances = 'Total — entry balances';

  static String outOfBalanceVoid(int k, int n) =>
      'Out of balance: $k of $n ${_lines(n)} ${k == 1 ? 'is' : 'are'} void';

  static String outOfBalance(num debitPkr, num creditPkr) =>
      'Out of balance: Dr ${rs(debitPkr)}, Cr ${rs(creditPkr)}';

  static String voidedBy(String name, DateTime at) =>
      'Voided by $name on ${DateFormat('d MMM yyyy').format(at.toLocal())}';

  static String reason(String voidReason) => 'Reason: $voidReason';

  // The receipt (P15).
  static const String voidReceiptHeading = 'VOID RECEIPT';
  static const String voidReceiptNote =
      'This receipt was voided. No money is counted for it.';

  // Activity log (C-5, G5).
  static String activityVoided(String ref, int n, num amountPkr) =>
      'Voucher $ref voided ($n ${_lines(n)}, ${rs(amountPkr)})';

  static String activityUnvoided(String ref, int n) =>
      'Voucher $ref un-voided ($n ${_lines(n)})';

  static String activityApproved(String ref, int n) =>
      'Voucher $ref approved ($n ${_lines(n)})';

  /// [what] is 'date', 'narration' or 'date and narration'.
  static String activityEdited(String ref, String what) =>
      'Voucher $ref edited: $what';

  static String activityCorrected(
    String ref,
    String newRef,
    num oldPkr,
    num newPkr,
  ) => 'Voucher $ref corrected as $newRef: ${rs(oldPkr)} to ${rs(newPkr)}';

  static String fromStatementOf(String party) =>
      ' from the statement of $party';

  static const String fromGeneralLedger = ' from the General Ledger';
}
