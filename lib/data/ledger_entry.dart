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
import 'invoice_allocation.dart'
    show
        appliedToInvoice,
        appliedTotalPkr,
        openAllocationsOf,
        paidAfterLowering,
        voidLockText;
import 'invoice_cancel.dart' show isRefundEntry;
import 'invoice_payment.dart'
    show
        instalmentRefPrefix,
        invoiceNumberFromReceipt,
        refundedReceiptText,
        statusAfterPayment;
import 'models/cms_models.dart' show InvoiceDoc;
import 'models/finance_models.dart';
import 'payment_rows.dart' show billPaidBy;
import 'safeguards_api.dart' show monthKey, monthName;

// ── Named constants ─────────────────────────────────────────────────────

/// The most lines one Void, Un-void or Approve writes in one transaction:
/// the size guard M of the lead's decision 4 (23 Dec), the number rig (g)
/// of tool/rules/entryvoid.test.mjs proves against the rules as they are:
/// a 12-line, a 24-line and a 490-line journal each voided in one
/// transaction with one activity write (23 Dec 2026). The rig holds this
/// constant to the largest size it proves.
///
/// Why 490 is safe on the live database too: the rules of a `finTxns`
/// write read only documents every line of the entry shares (the staff
/// record, `settings/books`, the finance-user record) and, for a line that
/// names an invoice, that one invoice; the database counts a document read
/// once per request however many writes read it, so the budget of rule
/// reads does not grow with the number of lines. What does grow is the
/// number of writes, and one transaction takes at most 500: the lines plus
/// one activity document. The journal screen itself posts at most 490
/// lines in one batch (admin_journal.dart), so every journal the console
/// can make can be voided, approved and brought back whole; a larger entry
/// is refused in words ([EntryWords.tooManyLines]) rather than tried.
const int kEntryVoidMaxLines = 490;

/// The most shares of a combined receipt one Void or Un-void writes: each
/// share costs three writes (its line, its receipt document, its invoice),
/// and the transaction's 500 take those and one activity document. More
/// shares void the pressed share alone and name the others
/// ([EntryWords.combinedTooMany]).
const int kEntryVoidMaxShares = (500 - 1) ~/ 3;

/// The invoices the lines of one transaction may name for certain. The rules
/// look up the invoice of every line that names one (its department must
/// agree), and the database answers at most twenty look-ups in one
/// transaction, the staff record, the finance login and the closed month
/// among them. A payment over nine invoices is refused as a whole for that
/// reason alone (`tool/rules/entryvoid.test.mjs`, which proves this number
/// for every login that may void). A payment over more invoices goes in one
/// transaction where the database takes it, else in steps of this many
/// (`FirestoreLedgerEntryWriter`).
const int kEntryInvoicesPerStep = 6;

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
/// 5 finds a share whose document is gone by that mark). What a payment
/// leaves on the account is a share like the others: its line carries the
/// payment's own number, `onAccount` and the same mark.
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
  combinedReceipt('payment', 'Receive payment');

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
///    carries [kCombinedReceiptMark]: every share of the group, over the
///    invoices and on the account ([EntryKind.combinedReceipt]). The shares
///    of one payment were posted by one login: two desks that drew one number
///    in the same second (before 23 Dec 2026) posted two payments, and voiding
///    one must not take the other agent's money with it (`otherPartsOf`,
///    invoice_payment.dart, tells them apart the same way). A payment of one
///    share is one line.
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
        if (x.voucher == VoucherType.sale &&
            x.refNo == t.refNo &&
            _agrees(x, t))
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
      final shares = [
        for (final x in all)
          if (x.voucher == VoucherType.receipt &&
              x.createdBy == t.createdBy &&
              _combinedGroupOf(x, receiptDocs) == group)
            x,
      ];
      if (shares.length > 1) {
        kind = EntryKind.combinedReceipt;
        ref = group;
        lines = shares;
      }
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
      final clearing = _sharedAccount(group);
      if (clearing == null || !_journalBalances(group, clearing)) {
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
  lines = _sortedLines(
    lines,
    clearing: kind == EntryKind.journalVoucher ? _sharedAccount(lines) : null,
  );

  // The receipt document and the claim.
  final receiptLine = kind == EntryKind.combinedReceipt
      ? (t.voucher == VoucherType.receipt ? t : null)
      : lines.where((x) => x.voucher == VoucherType.receipt).singleOrNull;
  final receiptDoc = receiptLine == null
      ? null
      : receiptDocs[receiptLine.refNo];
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

/// Rule 2's second belt (money review M3): the rows of one journal balance
/// through their clearing account, voided rows counted too (a journal
/// half-voided by the old one-line Void is still one journal). Two one-row
/// vouchers that drew one old number minutes apart and were both paid from
/// the bank share an account but do not balance through it: debits on one
/// side, nothing on the other. They stay apart.
bool _journalBalances(List<FinTxn> group, String clearing) {
  num debit = 0;
  num credit = 0;
  for (final t in group) {
    if (t.creditAccountId == clearing) {
      debit += t.amountPkr;
    } else if (t.debitAccountId == clearing) {
      credit += t.amountPkr;
    }
  }
  return money2(debit) == money2(credit);
}

String _combinedGroupOf(FinTxn t, Map<String, InvoiceDoc> receiptDocs) =>
    combinedGroupOf(t, receiptDoc: receiptDocs[t.refNo]);

/// Rule 5: the combined receipt's group a receipt line belongs to, from
/// its receipt document or the mark in its description; '' when none.
String combinedGroupOf(FinTxn t, {InvoiceDoc? receiptDoc}) {
  if (receiptDoc != null && receiptDoc.receiptGroup.isNotEmpty) {
    return receiptDoc.receiptGroup;
  }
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

/// A journal's debit lines (the ones crediting the clearing account) come
/// before its credit lines, as a clerk reads a journal and as the printed
/// voucher lists it (screens review SCR-3): the journal screen stamps each
/// line's `createdAt` a millisecond apart in the order they were typed,
/// which interleaved the sides.
int _sideRank(FinTxn t, String clearing) =>
    t.creditAccountId == clearing ? 0 : 1;

/// Date, then (for a journal, [clearing] given) the side, then `createdAt`,
/// then the main line before the journal lines, then id.
List<FinTxn> _sortedLines(List<FinTxn> lines, {String? clearing}) => [...lines]
  ..sort((a, b) {
    final byDate = a.date.compareTo(b.date);
    if (byDate != 0) return byDate;
    if (clearing != null) {
      final bySide = _sideRank(a, clearing).compareTo(_sideRank(b, clearing));
      if (bySide != 0) return bySide;
    }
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
bool looksLikeInvoiceNumber(String s) => RegExp(r'(^|-)INV(-|$)').hasMatch(s);

/// Whether a reference is a receipt number of the RCP›INV shape.
bool looksLikeReceiptNumber(String s) => RegExp(r'(^|-)RCP(-|$)').hasMatch(s);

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

/// The receipt document an action has to read before it decides, by its
/// number, which is its id: the one of the entry's own receipt line (the
/// pressed share of a combined receipt) when the loaded list did not hold
/// it. '' when it is known already, or there is none to look for.
///
/// Money on account names no invoice, so it has no [InvoiceClaim] to carry
/// the number: its paper goes under the number of its entry.
String unreadReceiptOf(LedgerEntry e) {
  if (e.receiptDoc != null) return '';
  final claim = e.invoiceClaim;
  if (claim != null) return claim.receiptNumber;
  final own = e.kind == EntryKind.combinedReceipt
      ? e.pressed
      : e.receiptLines.singleOrNull;
  return own != null && own.moneyOnAccount ? own.refNo : '';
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
/// mentions an invoice. Money on account (`moneyOnAccount`) is on no
/// invoice, whatever its number looks like.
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
  if (receipt != null && receipt.moneyOnAccount) return null;
  final receiptNumber =
      receipt != null &&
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
enum EntryAction {
  voidEntry,
  approveEntry,
  unvoidEntry,
  editDetails,
  correct,

  /// The tick against the bank's statement (`setReconciled`).
  reconcile,
}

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
  /// stands, also once the invoice was deleted: the receipt is not voided
  /// (decision 2; [refundOver], `refundedReceiptText`).
  refundStands,

  /// Un-void would take Paid past the invoice's total (L-1).
  paidWouldPassTotal,

  /// Un-void would mark an invoice as paid that went to another account since,
  /// with money that is not that account's.
  otherAccount,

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
    this.onAccount = false,
    this.invoice,
  });

  /// The part of a payment that is on no invoice ([FinTxn.moneyOnAccount]):
  /// its paper is marked with its entry, and there is no Paid to move, nor a
  /// mark to keep of it.
  const ReceiptPaidChange.onAccount({
    required this.lineId,
    required this.receiptNumber,
    required this.documentStatus,
  }) : invoiceId = '',
       invoiceNumber = '',
       paidBefore = 0,
       paidAfter = 0,
       statusBefore = '',
       statusAfter = '',
       markPkr = null,
       invoice = null,
       onAccount = true;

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

  /// Whether this is money on account ([ReceiptPaidChange.onAccount]).
  final bool onAccount;

  /// The invoice as an un-void was planned on it: the writer refuses when it
  /// went to another account since.
  final InvoiceDoc? invoice;

  num get movedPkr => money2(paidAfter - paidBefore);

  /// The same the other way round, for a step that is taken back. [lines] are
  /// the entry's as they stood before it: an un-void that is taken back leaves
  /// the mark of the void there was.
  ReceiptPaidChange back(List<FinTxn> lines) {
    final document = documentStatus == 'cancelled' ? 'paid' : 'cancelled';
    return onAccount
        ? ReceiptPaidChange.onAccount(
            lineId: lineId,
            receiptNumber: receiptNumber,
            documentStatus: document,
          )
        : ReceiptPaidChange(
            lineId: lineId,
            receiptNumber: receiptNumber,
            invoiceId: invoiceId,
            invoiceNumber: invoiceNumber,
            paidBefore: paidAfter,
            paidAfter: paidBefore,
            statusBefore: statusAfter,
            statusAfter: statusBefore,
            documentStatus: document,
            markPkr: lines
                .where((t) => t.id == lineId)
                .firstOrNull
                ?.paidLoweredPkr,
          );
  }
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

/// What the direct read found for one receipt share of a combined receipt
/// (R-2 step two), handed to [planVoid] and [planUnvoid] by line id: the
/// share's invoice (null: it does not exist any more), its receipt
/// document (null: none, an old receipt) and whether two invoices carry
/// its number. A share with a claim and no entry here was not read: the
/// plan refuses with [EntryWords.invoiceUnreadable]. The pressed share's
/// documents are the entry's own ([LedgerEntry.invoice],
/// [LedgerEntry.receiptDoc]).
class ShareDocs {
  const ShareDocs({this.invoice, this.receiptDoc, this.doubled = false});

  final InvoiceDoc? invoice;
  final InvoiceDoc? receiptDoc;
  final bool doubled;
}

/// `2026-11`, the last closed month, from `settings/books` as the server
/// writes it (`closedUntilIso`: the first instant after the closed month,
/// UTC, the field the database rule `booksOpen` reads); '' when no month
/// is closed. What the planners take as `closedThrough`, so the console
/// refuses in words before the rule refuses as a missing permission.
String closedThroughOf(Map<String, dynamic>? books) {
  final until = DateTime.tryParse('${books?['closedUntilIso'] ?? ''}');
  if (until == null) return '';
  return monthKey(until.subtract(const Duration(seconds: 1)));
}

/// The name of the first closed month among the dates of [lines], or null
/// when every line is in an open month. [Books.isClosed]'s arithmetic:
/// `monthKey(date) <= closedThrough`.
String? closedMonthAmong(Iterable<FinTxn> lines, String closedThrough) {
  if (closedThrough.isEmpty) return null;
  for (final t in lines) {
    final key = monthKey(t.date);
    if (key.compareTo(closedThrough) <= 0) return monthName(key);
  }
  return null;
}

/// Whether a date falls in a closed month ([closedThrough] as `2026-11`).
bool inClosedMonth(DateTime date, String closedThrough) =>
    closedThrough.isNotEmpty && monthKey(date).compareTo(closedThrough) <= 0;

/// The money the books hold for [inv] beside the lines [excluding]: its
/// live receipts (by `invoiceId`, or by its number shapes `<RCP>`,
/// `<RCP>-P…`, `<RCP>-F…` when the line names no other invoice) and its
/// live advance `<INV>-ADV`, as `ownMoneyOf` counts them. Money on account
/// (`moneyOnAccount`) and another invoice's entries under the same number do
/// not count. Live means not void: a receipt waiting for approval raised
/// Paid when it was recorded.
({num receiptsPkr, num advancePkr}) liveInvoiceMoney(
  InvoiceDoc inv,
  Iterable<FinTxn> all, {
  Set<String> excluding = const {},
}) {
  final rcp = inv.number.replaceFirst('INV', 'RCP');
  final instalment = instalmentRefPrefix(inv.number);
  num receipts = 0;
  num advance = 0;
  for (final t in all) {
    if (t.voided ||
        t.voucher != VoucherType.receipt ||
        excluding.contains(t.id) ||
        t.moneyOnAccount) {
      continue;
    }
    final id = t.invoiceId ?? '';
    if (id.isNotEmpty && inv.id.isNotEmpty && id != inv.id) continue;
    if (t.refNo == '${inv.number}-ADV') {
      advance += t.amountPkr;
      continue;
    }
    final byNumber =
        t.refNo == rcp ||
        t.refNo.startsWith(instalment) ||
        t.refNo.startsWith('$rcp-F');
    if (byNumber || (id.isNotEmpty && id == inv.id)) receipts += t.amountPkr;
  }
  return (receiptsPkr: money2(receipts), advancePkr: money2(advance));
}

/// The live refund a cancellation of [inv] posted, among [all]: the one
/// that credits [accountId] first, else any (`_liveRefund` in the
/// repository); null when none stands.
FinTxn? liveRefundOf(Iterable<FinTxn> all, InvoiceDoc inv, String accountId) =>
    _liveRefund(all, inv.number, accountId, invoiceId: inv.id);

/// [invoiceId] null: whichever invoice the refund names.
FinTxn? _liveRefund(
  Iterable<FinTxn> all,
  String number,
  String accountId, {
  String? invoiceId,
}) {
  final live = [
    for (final t in all)
      if (!t.voided &&
          isRefundEntry(
            t,
            invoiceNumber: number,
            invoiceId: invoiceId ?? t.invoiceId ?? '',
          ))
        t,
  ];
  return live.where((t) => t.creditAccountId == accountId).firstOrNull ??
      live.firstOrNull;
}

/// The live refund in [ledger] that paid back what [line] put on the invoice
/// [number]: the invoice was cancelled, and money that was paid back stays in
/// the books (decision 2). Null while the invoice stands.
///
/// [invoices] are the ones that are there. When [number] is on none of them,
/// the invoice was deleted since: its refund stands under its number all the
/// same (`_refusePaidBack` in the repository). [invoiceId] is the invoice
/// [line] names, '' when it names none: two old invoices may carry one number.
FinTxn? refundOver(
  FinTxn line,
  String number, {
  required Iterable<InvoiceDoc> invoices,
  required Iterable<FinTxn> ledger,
  String invoiceId = '',
}) {
  if (number.isEmpty) return null;
  final there = [
    for (final i in invoices)
      if (i.kind != 'receipt' && i.number == number) i,
  ];
  final cancelled = there.where((i) => i.status == 'cancelled').firstOrNull;
  if (cancelled != null) {
    return liveRefundOf(ledger, cancelled, line.debitAccountId);
  }
  return there.isNotEmpty
      ? null
      : _liveRefund(
          ledger,
          number,
          line.debitAccountId,
          invoiceId: invoiceId.isEmpty ? null : invoiceId,
        );
}

num _appliedOn(String number, Map<String, num>? appliedPkr, List<FinTxn> all) {
  if (appliedPkr != null && appliedPkr.containsKey(number)) {
    return money2(appliedPkr[number]!);
  }
  return appliedTotalPkr(appliedToInvoice(number, all));
}

/// The documents a receipt line of [e] stands on: the entry's own for the
/// pressed line and for every kind but a combined receipt; for another
/// share of a combined receipt what [shares] holds.
({
  InvoiceClaim? claim,
  InvoiceDoc? invoice,
  InvoiceDoc? receiptDoc,
  bool resolved,
  bool doubled,
})
_docsOf(LedgerEntry e, FinTxn t, Map<String, ShareDocs> shares) {
  if (t.id == e.pressed.id || e.kind != EntryKind.combinedReceipt) {
    return (
      claim: e.invoiceClaim,
      invoice: e.invoice,
      receiptDoc: e.receiptDoc,
      resolved: e.invoiceResolved,
      doubled: e.invoiceDoubled,
    );
  }
  final s = shares[t.id];
  final claim = entryInvoiceOf([t], receiptDoc: s?.receiptDoc);
  if (s == null) {
    return (
      claim: claim,
      invoice: null,
      receiptDoc: null,
      resolved: claim == null,
      doubled: false,
    );
  }
  return (
    claim: claim,
    invoice: s.invoice,
    receiptDoc: s.receiptDoc,
    resolved: true,
    doubled: s.doubled,
  );
}

/// One listed line of a confirm: for a journal the side away from the
/// clearing account ("• Dr Rent Rs 50,000"), for any other kind both
/// sides ("• Dr Bank · Cr Accounts Receivable Rs 40,000 (Sample Agency)").
String _lineWords(LedgerEntry e, FinTxn t, EntryNames names) {
  final party = names.party(t.partyId);
  if (e.kind == EntryKind.journalVoucher) {
    final counted = [
      for (final x in e.lines)
        if (!takenOff(x)) x,
    ];
    final clearing = counted.length > 1 ? _sharedAccount(counted) : null;
    if (clearing != null && t.creditAccountId == clearing) {
      return EntryWords.line(
        'Dr',
        names.account(t.debitAccountId),
        t.amountPkr,
        party: party,
      );
    }
    if (clearing != null && t.debitAccountId == clearing) {
      return EntryWords.line(
        'Cr',
        names.account(t.creditAccountId),
        t.amountPkr,
        party: party,
      );
    }
  }
  return EntryWords.pairLine(
    names.account(t.debitAccountId),
    names.account(t.creditAccountId),
    t.amountPkr,
    party: party,
    // Three bills paid with one transfer were three lines that differed in
    // nothing but the amount.
    bill: t.voucher == VoucherType.payment ? billPaidBy(t) : '',
  );
}

EntryRefused _refused(EntryRefusal why, String title, String message) =>
    EntryRefused(why: why, title: title, message: message);

/// The first line of [lines] the database would refuse to change: a
/// foreign line whose rupees are more than [kFxSlackPkr] from its amount
/// at its rate (`fxAgrees`).
EntryRefused? _disagreeing(Iterable<FinTxn> lines) {
  for (final t in lines) {
    if (t.agreesWithItsRate) continue;
    return _refused(
      EntryRefusal.disagreesWithRate,
      EntryWords.cannotVoidHereTitle(t.refNo),
      EntryWords.disagreesWithRate(
        ref: t.refNo,
        currency: t.currency,
        amountFx: t.amountFx,
        fxRate: t.fxRate,
        impliedPkr: t.impliedPkr,
        amountPkr: t.amountPkr,
      ),
    );
  }
  return null;
}

/// Whether [t] is the exchange line of [e]: what the rupees of a foreign
/// payment or receipt differ by from the rate the bill or invoice was booked
/// at. It counts in the books and is no money: the bank paid, or received,
/// the other lines.
bool isExchangeLine(LedgerEntry e, FinTxn t) =>
    t.voucher == VoucherType.journal &&
    (e.kind == EntryKind.vendorPayment ||
        e.kind == EntryKind.receiptWithExchange);

/// What [lines] of [e] come to, for words: an exchange line is left out
/// ([isExchangeLine]) unless there is nothing else.
num _sumPkr(LedgerEntry e, Iterable<FinTxn> lines) {
  final money = [
    for (final t in lines)
      if (!isExchangeLine(e, t)) t,
  ];
  return money2(
    (money.isEmpty ? lines : money).fold<num>(0, (s, t) => s + t.amountPkr),
  );
}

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
/// [appliedPkr] is the money applied with Excess Amount by invoice number
/// (Release 2's `excessAppliedTo`, read before planning); null means it
/// could not be read and a receipt's void refuses; a number the map lacks
/// is summed from [all]. [shares] carries the other shares' documents for
/// a combined receipt ([ShareDocs]). A receipt whose invoice does not
/// exist any more is voided with its document; there is no Paid to lower
/// and the line is marked 0.
///
/// Money on account is on no invoice: its share of a payment, or a payment
/// that is all of it, is voided with its paper. A login that may void and
/// not change papers is refused: the receipt would go on saying "paid" for
/// money that is void, to everybody who sees it and not the ledger.
/// [paperHidden] says that this login may not even read whether there is one.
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
  Map<String, ShareDocs> shares = const {},
  bool paperHidden = false,
}) {
  final ref = e.ref;
  var targets = e.live;

  // D6 first: Release 2's rule, reader and dialog (OVERLAP C1).
  final open = openAllocationsOf(targets, invoices);
  if (open.isNotEmpty) {
    final carrier = targets.firstWhere(
      (t) => t.invoiceAllocations.isNotEmpty,
      orElse: () => e.pressed,
    );
    return _refused(
      EntryRefusal.applied,
      EntryWords.cannotVoidHereTitle(ref),
      voidLockText(carrier, open),
    );
  }

  // The advance is never voided by hand (OVERLAP C2).
  for (final t in targets) {
    if (t.voucher != VoucherType.receipt || !t.refNo.endsWith('-ADV')) {
      continue;
    }
    final invoice = entryBaseRef(t.refNo);
    final applied = _appliedOn(invoice, appliedPkr, all);
    return _refused(
      EntryRefusal.advance,
      EntryWords.cannotVoidHereTitle(t.refNo),
      [
        EntryWords.advanceRefused(invoice),
        if (applied > 0) EntryWords.advanceAppliedExtra(invoice),
      ].join('\n\n'),
    );
  }

  // The receipt shares: what each one's void does to its invoice (L-1).
  final changes = <ReceiptPaidChange>[];
  final invoiceOfLine = <String, InvoiceDoc>{};
  final sentences = <String, String>{};
  EntryRefused? floor;
  for (final t in targets) {
    if (t.voucher != VoucherType.receipt) continue;
    final d = _docsOf(e, t, shares);
    if (t.moneyOnAccount) {
      final paper = d.receiptDoc?.number ?? (paperHidden ? t.refNo : '');
      if (paper.isNotEmpty) {
        changes.add(
          ReceiptPaidChange.onAccount(
            lineId: t.id,
            receiptNumber: paper,
            documentStatus: 'cancelled',
          ),
        );
      }
      sentences[t.id] = EntryWords.receiptVoidOnAccount(
        t.amountPkr,
        party: names.party(t.partyId),
      );
      continue;
    }
    if (d.claim == null && d.receiptDoc == null) continue;
    final number = d.claim?.number ?? d.receiptDoc?.relatedNumber ?? '';
    if (!d.resolved) {
      return _refused(
        EntryRefusal.invoiceUnreadable,
        EntryWords.cannotVoidHereTitle(t.refNo),
        EntryWords.invoiceUnreadable(number),
      );
    }
    if (d.doubled) {
      return _refused(
        EntryRefusal.invoiceDoubled,
        EntryWords.cannotVoidHereTitle(t.refNo),
        EntryWords.twoInvoices(number, t.refNo),
      );
    }
    final inv = d.invoice;
    final receiptNumber = d.receiptDoc?.number ?? '';
    if (inv == null) {
      changes.add(
        ReceiptPaidChange(
          lineId: t.id,
          receiptNumber: receiptNumber,
          invoiceId: '',
          invoiceNumber: number,
          paidBefore: 0,
          paidAfter: 0,
          statusBefore: '',
          statusAfter: '',
          documentStatus: 'cancelled',
          markPkr: 0,
        ),
      );
      if (number.isNotEmpty) {
        sentences[t.id] = EntryWords.receiptInvoiceGone(number);
      }
      continue;
    }
    if (appliedPkr == null) {
      return _refused(
        EntryRefusal.invoiceUnreadable,
        EntryWords.cannotVoidHereTitle(t.refNo),
        EntryWords.invoiceUnreadable(inv.number),
      );
    }
    final applied = _appliedOn(inv.number, appliedPkr, all);
    final books = liveInvoiceMoney(
      inv,
      all,
      excluding: {for (final x in e.lines) x.id},
    );
    final after = paidAfterVoid(
      paidPkr: inv.paidPkr,
      amountPkr: t.amountPkr,
      booksAfterPkr: books.receiptsPkr + books.advancePkr + applied,
    );
    final stands = paidAfterLowering(
      inv,
      after.loweredPkr,
      appliedPkr: applied,
    );
    if (stands == null) {
      floor ??= _refused(
        EntryRefusal.paidFloor,
        EntryWords.cannotVoidHereTitle(t.refNo),
        EntryWords.paidFloor(
          ref: t.refNo,
          invoice: inv.number,
          appliedPkr: applied,
          afterPkr: after.paidPkr,
        ),
      );
      continue;
    }
    invoiceOfLine[t.id] = inv;
    changes.add(
      ReceiptPaidChange(
        lineId: t.id,
        receiptNumber: receiptNumber,
        invoiceId: inv.id,
        invoiceNumber: inv.number,
        paidBefore: money2(inv.paidPkr),
        paidAfter: stands.paidPkr,
        statusBefore: inv.status,
        statusAfter: stands.status,
        documentStatus: 'cancelled',
        markPkr: after.loweredPkr,
      ),
    );
    sentences[t.id] = after.loweredPkr == 0
        ? EntryWords.receiptVoidPaidStays(inv.number, inv.paidPkr)
        : inv.status == 'cancelled'
        ? EntryWords.receiptVoidCancelled(
            inv.number,
            inv.paidPkr,
            stands.paidPkr,
          )
        : EntryWords.receiptVoid(
            invoice: inv.number,
            paidPkr: inv.paidPkr,
            newPaidPkr: stands.paidPkr,
            balancePkr: money2(inv.totalPkr - stands.paidPkr),
          );
  }

  // A login that may void but may not change invoices, while Paid or a
  // receipt document must move.
  final movesInvoices = changes.any(
    (c) => c.invoiceId.isNotEmpty || c.receiptNumber.isNotEmpty,
  );
  if (!canEditInvoices && movesInvoices) {
    final on = _invoicesOf(changes);
    return _refused(
      EntryRefusal.permission,
      EntryWords.cannotVoidHereTitle(ref),
      changes.every((c) => c.onAccount)
          ? EntryWords.paperRefused(ref)
          : e.kind == EntryKind.combinedReceipt && on.isNotEmpty
          ? EntryWords.paymentPermissionRefused(ref, on)
          : EntryWords.permissionRefused(
              on.firstOrNull ?? e.invoiceClaim?.number ?? ref,
            ),
    );
  }

  // A receipt of a cancelled invoice whose refund stands (decision 2), also
  // when the invoice itself was deleted since.
  for (final c in changes) {
    if (c.onAccount) continue;
    final line = targets.firstWhere((t) => t.id == c.lineId);
    final refund = refundOver(
      line,
      c.invoiceNumber,
      invoices: [?invoiceOfLine[c.lineId]],
      ledger: all,
      invoiceId: line.invoiceId ?? '',
    );
    if (refund == null && !(refundStands && c.statusBefore == 'cancelled')) {
      continue;
    }
    return _refused(
      EntryRefusal.refundStands,
      EntryWords.cannotVoidHereTitle(line.refNo),
      refund != null
          ? refundedReceiptText(
              invoiceNumber: c.invoiceNumber,
              paidBackPkr: line.amountPkr,
              on: refund.date,
              entry: refund.refNo,
              notDone: 'Not voided',
            )
          : EntryWords.refundStands(c.invoiceNumber, line.amountPkr),
    );
  }

  // Decision 2 reaches money applied with Excess Amount too (money review
  // M4): an allocation of a receipt line to an invoice that was cancelled
  // and paid back stands with the refund, so the on-account receipt it
  // came from is not voided while that refund is live.
  for (final t in targets) {
    for (final a in t.invoiceAllocations) {
      final refund = refundOver(
        t,
        a.invoiceNumber,
        invoices: invoices,
        ledger: all,
      );
      if (refund == null) continue;
      return _refused(
        EntryRefusal.refundStands,
        EntryWords.cannotVoidHereTitle(t.refNo),
        refundedReceiptText(
          invoiceNumber: a.invoiceNumber,
          paidBackPkr: a.amountPkr,
          on: refund.date,
          entry: refund.refNo,
          notDone: 'Not voided',
        ),
      );
    }
  }

  final closed = closedMonthAmong(targets, closedThrough);
  if (closed != null) {
    return _refused(
      EntryRefusal.closedMonth,
      EntryWords.closedMonthTitle(closed),
      EntryWords.closedMonth(
        closed,
        ref,
        EntryWords.verb(EntryAction.voidEntry),
      ),
    );
  }
  final disagrees = _disagreeing(targets);
  if (disagrees != null) return disagrees;

  // The size guard (decision 4): a combined receipt of more shares than
  // one transaction may write voids the pressed share alone and names
  // the others; any other entry refuses.
  var onlyPressed = false;
  final cap = e.kind == EntryKind.combinedReceipt
      ? min(maxLines, kEntryVoidMaxShares)
      : maxLines;
  if (targets.length > cap) {
    if (e.kind != EntryKind.combinedReceipt ||
        !targets.any((t) => t.id == e.pressed.id)) {
      return _refused(
        EntryRefusal.tooManyLines,
        EntryWords.cannotVoidHereTitle(ref),
        EntryWords.tooManyLines(targets.length, max: cap),
      );
    }
    onlyPressed = true;
  }
  if (targets.isEmpty) {
    return _refused(
      EntryRefusal.allVoid,
      EntryWords.cannotVoidHereTitle(ref),
      EntryWords.alreadyVoid(ref),
    );
  }
  if (floor != null) return floor;

  // The words.
  final counted = [
    for (final t in e.lines)
      if (!takenOff(t)) t,
  ];
  final k = e.personVoided.length;
  final waiting = targets.every((t) => !t.approved);
  final String title;
  final String message;
  final String button;
  final extra = <String>[];
  if (e.kind == EntryKind.combinedReceipt) {
    final changeOf = {for (final c in changes) c.lineId: c};
    // One share's line: its invoice's Paid before and after, or the money
    // that leaves the account.
    String? share(FinTxn t) {
      if (t.moneyOnAccount) {
        return EntryWords.onAccountLine(
          t.amountPkr,
          party: names.party(t.partyId),
          waiting: !t.approved,
        );
      }
      final c = changeOf[t.id];
      return c == null
          ? null
          : EntryWords.shareLine(
              c.invoiceNumber.isEmpty ? c.receiptNumber : c.invoiceNumber,
              c.paidBefore,
              c.paidAfter,
            );
    }

    if (onlyPressed) {
      final others = [
        for (final t in targets)
          if (t.id != e.pressed.id) t,
      ];
      targets = [e.pressed];
      changes.removeWhere((c) => c.lineId != e.pressed.id);
      title = EntryWords.voidTitle(e.pressed.refNo);
      message = [
        ?share(e.pressed),
        EntryWords.combinedTooMany(
          ref,
          e.receiptLines.where((t) => !t.moneyOnAccount).length,
          [
            for (final t in others)
              t.moneyOnAccount
                  ? EntryWords.onAccountShare(t.refNo)
                  : _docsOf(e, t, shares).claim?.number ?? t.refNo,
          ],
          onAccount: e.receiptLines.any((t) => t.moneyOnAccount),
        ),
      ].join('\n');
      button = EntryWords.voidReceiptButton;
    } else {
      title = EntryWords.combinedTitle(ref);
      // The payment as it came: what an older void took off one by one is a
      // part of it too, and is said below.
      final onAccount = counted.where((t) => t.moneyOnAccount).length;
      message = EntryWords.combinedVoid(
        targets.length,
        [
          for (final t in targets) ?share(t),
          for (final t in e.personVoided)
            if (t.voucher == VoucherType.receipt)
              t.moneyOnAccount
                  ? EntryWords.onAccountVoidedBefore(t.refNo)
                  : EntryWords.shareVoidedBefore(
                      t.refNo,
                      _docsOf(e, t, shares).claim?.number ?? t.refNo,
                    ),
        ],
        before: k,
        onAccount: onAccount,
        amountPkr: _sumPkr(e, counted),
        waiting: waiting ? ref : '',
      );
      button = targets.length == 1
          ? EntryWords.voidReceiptButton
          : EntryWords.voidPartsButton(targets.length);
    }
  } else if (sentences.isNotEmpty || changes.isNotEmpty) {
    // A receipt on an invoice or on the account, with or without its
    // exchange line.
    final receipt = targets.firstWhere(
      (t) => t.voucher == VoucherType.receipt && sentences.containsKey(t.id),
      orElse: () => targets.firstWhere((t) => t.voucher == VoucherType.receipt),
    );
    title = EntryWords.voidTitle(receipt.refNo);
    final fxd = targets.where((t) => t.voucher == VoucherType.journal);
    message = [
      // Money on account that waits for approval is on no account yet.
      if (!(waiting && receipt.moneyOnAccount))
        sentences[receipt.id] ?? EntryWords.voidOneLine(receipt.amountPkr),
      for (final f in fxd) EntryWords.withExchangeLine(f.refNo),
      if (waiting) EntryWords.waitingVoid(receipt.refNo),
    ].join('\n\n');
    button = EntryWords.voidReceiptButton;
  } else if (k > 0 && e.kind != EntryKind.single) {
    // The half state the old one-line Void left behind.
    title = EntryWords.voidTitle(ref);
    final voidedReceipt = e.personVoided
        .where((t) => t.voucher == VoucherType.receipt)
        .firstOrNull;
    message = [
      EntryWords.voidRemaining(k, counted.length, ref, [
        for (final t in targets) _lineWords(e, t, names),
      ]),
      if (voidedReceipt != null && e.invoiceClaim != null)
        EntryWords.shareVoidedBefore(
          voidedReceipt.refNo,
          e.invoiceClaim!.number,
        ),
    ].join('\n');
    button = EntryWords.voidRemainingButton(targets.length);
  } else if (targets.length == 1) {
    final t = targets.single;
    title = EntryWords.voidTitle(ref);
    message = waiting
        ? EntryWords.waitingVoid(ref)
        : EntryWords.voidOneLine(t.amountPkr);
    button = EntryWords.voidButton;
  } else {
    title = EntryWords.voidTitle(ref);
    message = EntryWords.voidWhole(targets.length, [
      for (final t in targets) _lineWords(e, t, names),
    ], waiting: waiting);
    button = EntryWords.voidAllButton(targets.length);
  }
  if (targets.any((t) => t.reconciled)) {
    extra.add(EntryWords.reconciledVoid(ref));
  }
  final amount = e.kind == EntryKind.journalVoucher
      ? entryBalance(e).debit
      : _sumPkr(e, targets);
  return EntryGo(
    action: EntryAction.voidEntry,
    lines: targets,
    title: title,
    message: [message, ...extra].join('\n\n'),
    confirmLabel: button,
    activity: EntryWords.activityVoided(ref, targets.length, amount),
    receipts: changes,
    destructive: true,
  );
}

/// R-4: Approve acts on every pending live line in one write. Refused when
/// a person voided a line (half an entry would post: [EntryRefusal.halfVoided]),
/// when a line it writes is in a closed month, or when nothing is pending;
/// a line the system took off does not block. The vendor share and its
/// `-FX` go together (LINK-03 (e)).
///
/// [maxLines] is the size guard of decision 4, as for Void.
EntryPlan planApprove(
  LedgerEntry e, {
  String closedThrough = '',
  int maxLines = kEntryVoidMaxLines,
  EntryNames names = entryNamesByIds,
}) {
  final ref = e.ref;
  final targets = e.pendingLive;
  final counted = [
    for (final t in e.lines)
      if (!takenOff(t)) t,
  ];
  if (targets.isEmpty) {
    return _refused(
      EntryRefusal.nothingToDo,
      EntryWords.approveTitle(ref),
      EntryWords.nothingToApprove(ref),
    );
  }
  final k = e.personVoided.length;
  if (k > 0) {
    return _refused(
      EntryRefusal.halfVoided,
      EntryWords.approveTitle(ref),
      EntryWords.approveHalfVoided(k, counted.length, ref),
    );
  }
  final closed = closedMonthAmong(targets, closedThrough);
  if (closed != null) {
    return _refused(
      EntryRefusal.closedMonth,
      EntryWords.closedMonthTitle(closed),
      EntryWords.closedMonth(
        closed,
        ref,
        EntryWords.verb(EntryAction.approveEntry),
      ),
    );
  }
  final disagrees = _disagreeing(targets);
  if (disagrees != null) return disagrees;
  if (targets.length > maxLines) {
    return _refused(
      EntryRefusal.tooManyLines,
      EntryWords.approveTitle(ref),
      EntryWords.tooManyLines(
        targets.length,
        max: maxLines,
        verb: EntryWords.verb(EntryAction.approveEntry),
      ),
    );
  }
  final amount = e.kind == EntryKind.journalVoucher && targets.length > 1
      ? entryBalance(
          LedgerEntry(
            kind: e.kind,
            ref: ref,
            pressed: e.pressed,
            lines: targets,
          ),
        ).debit
      : _sumPkr(e, targets);
  final one = targets.length == 1;
  return EntryGo(
    action: EntryAction.approveEntry,
    lines: targets,
    title: EntryWords.approveTitle(ref),
    message: one
        ? EntryWords.approveOneLine(targets.single.voucher.label, amount)
        : EntryWords.approveWhole(targets.length, e.kind, amount),
    confirmLabel: one
        ? EntryWords.approveButton
        : EntryWords.approveAllButton(targets.length),
    activity: EntryWords.activityApproved(ref, targets.length),
  );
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
/// [canEditInvoices] false refuses when Paid or a receipt document must
/// move (the same rule as Void); [shares] and [paperHidden] as for [planVoid].
/// A receipt whose invoice does not exist any more comes back with its document
/// and the mark removed; there is no Paid to raise. Refused too when the
/// invoice went to another account while its receipt was void: one account's
/// money would mark another's invoice as paid.
EntryPlan planUnvoid(
  LedgerEntry e, {
  String closedThrough = '',
  List<InvoiceDoc> invoices = const [],
  List<FinTxn> all = const [],
  bool canEditInvoices = true,
  int maxLines = kEntryVoidMaxLines,
  EntryNames names = entryNamesByIds,
  Map<String, ShareDocs> shares = const {},
  bool paperHidden = false,
}) {
  final ref = e.ref;
  final p = e.pressed;
  if (!p.voided) {
    return _refused(
      EntryRefusal.nothingToDo,
      EntryWords.cannotUnvoidHereTitle(ref),
      EntryWords.nothingToUnvoid(ref),
    );
  }
  // (a) The system took the pressed line off.
  if (p.voidReason.isNotEmpty) {
    final newRef = correctedBy(p);
    return EntryHidden(
      newRef != null
          ? EntryWords.hiddenCorrected(newRef)
          : p.voucher == VoucherType.bill
          ? EntryWords.hiddenReplacedBill(p.voidReason)
          : EntryWords.hiddenAutomatic(p.voidReason),
    );
  }
  final targets = e.personVoided;
  // (b) The sale, tax or advance of a cancelled invoice; the reason names
  // the pressed line first.
  final inv = e.invoice;
  if (inv != null && inv.status == 'cancelled') {
    for (final t in [p, ...targets.where((t) => t.id != p.id)]) {
      final what = _cancelledPart(t, inv);
      if (what != null) {
        return EntryHidden(EntryWords.hiddenCancelled(what, inv.number));
      }
    }
  }
  if (targets.isEmpty) {
    return _refused(
      EntryRefusal.nothingToDo,
      EntryWords.cannotUnvoidHereTitle(ref),
      EntryWords.nothingToUnvoid(ref),
    );
  }
  final closed = closedMonthAmong(targets, closedThrough);
  if (closed != null) {
    return _refused(
      EntryRefusal.closedMonth,
      EntryWords.closedMonthTitle(closed),
      EntryWords.closedMonth(
        closed,
        ref,
        EntryWords.verb(EntryAction.unvoidEntry),
      ),
    );
  }
  final disagrees = _disagreeing(targets);
  if (disagrees != null) return disagrees;
  // The size guard (decision 4): a combined receipt's shares cost three
  // writes each ([kEntryVoidMaxShares]).
  final cap = e.kind == EntryKind.combinedReceipt
      ? min(maxLines, kEntryVoidMaxShares)
      : maxLines;
  if (targets.length > cap) {
    return _refused(
      EntryRefusal.tooManyLines,
      EntryWords.cannotUnvoidHereTitle(ref),
      EntryWords.tooManyLines(
        targets.length,
        max: cap,
        verb: EntryWords.verb(EntryAction.unvoidEntry),
      ),
    );
  }

  // The receipt shares: Paid goes back up by the mark (L-1).
  final changes = <ReceiptPaidChange>[];
  final sentences = <String>[];
  final one = targets.length == 1;
  final payment = e.kind == EntryKind.combinedReceipt;
  for (final t in targets) {
    if (t.voucher != VoucherType.receipt) continue;
    final d = _docsOf(e, t, shares);
    if (t.moneyOnAccount) {
      // Its paper comes back with it. One that says "paid" all the while was
      // left so by an older void, and a login that may not change papers has
      // nothing to change.
      final doc = d.receiptDoc;
      final paper = doc?.number ?? (paperHidden ? t.refNo : '');
      if (paper.isNotEmpty &&
          (canEditInvoices || doc == null || doc.status == 'cancelled')) {
        changes.add(
          ReceiptPaidChange.onAccount(
            lineId: t.id,
            receiptNumber: paper,
            documentStatus: 'paid',
          ),
        );
      }
      // What waits for approval is on no account until then.
      if (targets.length > 1 && t.approved) {
        sentences.add(
          EntryWords.unvoidOnAccount(
            t.amountPkr,
            party: names.party(t.partyId),
          ),
        );
      }
      continue;
    }
    if (d.claim == null && d.receiptDoc == null) continue;
    final number = d.claim?.number ?? d.receiptDoc?.relatedNumber ?? '';
    if (!d.resolved) {
      return _refused(
        EntryRefusal.invoiceUnreadable,
        EntryWords.cannotUnvoidHereTitle(ref),
        EntryWords.invoiceUnreadable(number),
      );
    }
    if (d.doubled) {
      return _refused(
        EntryRefusal.invoiceDoubled,
        EntryWords.cannotUnvoidHereTitle(ref),
        EntryWords.twoInvoices(number, t.refNo),
      );
    }
    final its = d.invoice;
    final receiptNumber = d.receiptDoc?.number ?? '';
    final mark = t.paidLoweredPkr;
    if (its == null) {
      changes.add(
        ReceiptPaidChange(
          lineId: t.id,
          receiptNumber: receiptNumber,
          invoiceId: '',
          invoiceNumber: number,
          paidBefore: 0,
          paidAfter: 0,
          statusBefore: '',
          statusAfter: '',
          documentStatus: 'paid',
        ),
      );
      if (number.isNotEmpty && (mark ?? 0) > 0) {
        sentences.add(EntryWords.unvoidInvoiceGone(number));
      }
      continue;
    }
    final stands = _accountOf(its, all);
    if (its.status != 'cancelled' &&
        stands.isNotEmpty &&
        (t.partyId ?? '').isNotEmpty &&
        stands != t.partyId) {
      return _refused(
        EntryRefusal.otherAccount,
        EntryWords.cannotUnvoidHereTitle(ref),
        EntryWords.unvoidOtherAccount(
          invoice: its.number,
          ref: ref,
          amountPkr: t.amountPkr,
          stands: names.party(stands),
          party: names.party(t.partyId),
        ),
      );
    }
    final paid = money2(its.paidPkr);
    var after = paid;
    var status = its.status;
    if (mark == null) {
      sentences.add(EntryWords.unvoidBeforeTracking(its.number));
    } else if (money2(mark) == 0) {
      sentences.add(EntryWords.unvoidPaidNotLowered(its.number, paid));
    } else {
      after = money2(paid + mark);
      if (its.totalPkr > 0 && after > money2(its.totalPkr)) {
        return _refused(
          EntryRefusal.paidWouldPassTotal,
          EntryWords.cannotUnvoidHereTitle(ref),
          EntryWords.unvoidWouldPassTotal(
            invoice: its.number,
            paidPkr: paid,
            totalPkr: its.totalPkr,
            ref: t.refNo,
            wouldBePkr: after,
          ),
        );
      }
      status = statusAfterPayment(
        totalPkr: its.totalPkr,
        paidAfterPkr: after,
        status: its.status,
      );
      sentences.add(
        its.status == 'cancelled'
            ? EntryWords.unvoidReceiptCancelled(its.number, paid, after)
            : payment && !one
            ? EntryWords.shareLine(its.number, paid, after)
            : EntryWords.unvoidReceiptPaid(its.number, paid, after),
      );
    }
    changes.add(
      ReceiptPaidChange(
        lineId: t.id,
        receiptNumber: receiptNumber,
        invoiceId: its.id,
        invoiceNumber: its.number,
        paidBefore: paid,
        paidAfter: after,
        statusBefore: its.status,
        statusAfter: status,
        documentStatus: 'paid',
        invoice: its,
      ),
    );
  }
  final movesInvoices = changes.any(
    (c) => c.invoiceId.isNotEmpty || c.receiptNumber.isNotEmpty,
  );
  if (!canEditInvoices && movesInvoices) {
    final on = _invoicesOf(changes);
    return _refused(
      EntryRefusal.permission,
      EntryWords.cannotUnvoidHereTitle(ref),
      changes.every((c) => c.onAccount)
          ? EntryWords.unvoidPaperRefused(ref)
          : payment && on.isNotEmpty
          ? EntryWords.unvoidPaymentPermissionRefused(ref, on)
          : EntryWords.unvoidPermissionRefused(on.firstOrNull ?? ref),
    );
  }
  return EntryGo(
    action: EntryAction.unvoidEntry,
    lines: targets,
    title: payment
        ? EntryWords.unvoidPaymentTitle(ref)
        : EntryWords.unvoidTitle(ref),
    message: [
      targets.every((t) => !t.approved)
          ? EntryWords.unvoidWaiting(targets.length, parts: payment)
          : one
          ? EntryWords.unvoidOneLine(targets.single.amountPkr)
          : EntryWords.unvoidWhole(targets.length, parts: payment),
      // Of a payment one line for each part, as its void has them.
      if (sentences.isNotEmpty) sentences.join(payment ? '\n' : '\n\n'),
    ].join('\n\n'),
    confirmLabel: one
        ? EntryWords.unvoidButton
        : EntryWords.unvoidAllButton(targets.length, parts: payment),
    activity: EntryWords.activityUnvoided(ref, targets.length),
    receipts: changes,
  );
}

/// The invoices whose Paid [changes] moves, each once.
List<String> _invoicesOf(Iterable<ReceiptPaidChange> changes) => {
  for (final c in changes)
    if (c.invoiceNumber.isNotEmpty) c.invoiceNumber,
}.toList();

/// The account [inv] stands on: the one its live sale is posted to, else the
/// travel agent saved on it; '' when neither says.
String _accountOf(InvoiceDoc inv, Iterable<FinTxn> all) {
  for (final t in all) {
    if (t.voided || t.voucher != VoucherType.sale || t.refNo != inv.number) {
      continue;
    }
    // Another invoice may carry the same number.
    final of = t.invoiceId ?? '';
    if (of.isNotEmpty && inv.id.isNotEmpty && of != inv.id) continue;
    if ((t.partyId ?? '').isNotEmpty) return t.partyId!;
  }
  return inv.agentId;
}

/// R-5 (b): what [t] is to the cancelled invoice [inv] when Cancel would
/// have voided it (`voidsOnCancel`): 'sale', 'tax' or 'advance'; null for
/// everything Cancel leaves alone (cost bills, reversals, refunds,
/// receipts, hand entries).
String? _cancelledPart(FinTxn t, InvoiceDoc inv) {
  final id = t.invoiceId ?? '';
  if (id.isNotEmpty && inv.id.isNotEmpty && id != inv.id) return null;
  if (t.voucher == VoucherType.sale && t.refNo == inv.number) return 'sale';
  if (t.voucher == VoucherType.journal && t.refNo == '${inv.number}-TAX') {
    return 'tax';
  }
  if (t.voucher == VoucherType.receipt && t.refNo == '${inv.number}-ADV') {
    return 'advance';
  }
  return null;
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
/// Decision 5 (23 Dec): a vendor cost bill (`bill`, `-COST-`) keeps today's
/// invoice editor; only the cost reversal `-REV` points to the cost desk.
/// A riyal receipt routes to the receipt editor like a rupee one
/// (`editReceipt` moves the `FXD-` line since release 24; brief 1.3).
/// The one-line route's intro ([EntryWords.editIntro]) needs the new
/// reference, which the dialog works out with [correctionRef]; the route
/// carries the title only.
///
/// Money on account has its receipt and no invoice: it goes to the receipt
/// editor too, also while the list does not hold that receipt (the press
/// reads it, [unreadReceiptOf]). [paperRead] says that it was looked for:
/// an entry that has none after all is edited as a line of its own.
EditRoute editRouteOf(LedgerEntry e, {bool paperRead = false}) {
  final p = e.pressed;
  if (p.voided) return const EditRoute(kind: EditRouteKind.none, label: '');
  final claim = e.invoiceClaim;
  final number = claim?.number ?? entryBaseRef(p.refNo);
  if (p.voucher == VoucherType.journal &&
      p.refNo.contains(kCostMarker) &&
      p.refNo.endsWith(kReversalSuffix)) {
    return EditRoute(
      kind: EditRouteKind.costDesk,
      label: EntryWords.editEntryLabel,
      title: EntryWords.costTitle,
      message: EntryWords.costPointer(p.refNo, number),
    );
  }
  final isReceiptLine =
      p.voucher == VoucherType.receipt && !p.refNo.endsWith('-ADV');
  final isExchangeLine =
      p.voucher == VoucherType.journal &&
      p.refNo.startsWith(kExchangeLinePrefix) &&
      e.kind == EntryKind.receiptWithExchange;
  if (claim != null) {
    if (!e.invoiceResolved) {
      // The press reads the invoice first; the label stays "Edit entry".
      return const EditRoute(
        kind: EditRouteKind.invoiceEditor,
        label: EntryWords.editEntryLabel,
      );
    }
    if (e.invoiceDoubled) {
      return EditRoute(
        kind: EditRouteKind.refused,
        label: EntryWords.editEntryLabel,
        title: EntryWords.cannotChangeHereTitle(p.refNo),
        message: EntryWords.twoInvoicesEdit(number),
      );
    }
    // A receipt with a document, or one whose document the loaded list
    // did not hold (older than the window; the press reads it, SCR-9):
    // the receipt editor, not the invoice's.
    if ((isReceiptLine || isExchangeLine) &&
        (e.receiptDoc != null || claim.receiptNumber.isNotEmpty)) {
      return const EditRoute(
        kind: EditRouteKind.receiptEditor,
        label: EntryWords.editReceiptLabel,
      );
    }
    if (e.invoice != null) {
      return const EditRoute(
        kind: EditRouteKind.invoiceEditor,
        label: EntryWords.editInvoiceLabel,
      );
    }
  } else if ((isReceiptLine || isExchangeLine) &&
      (e.receiptDoc != null || (!paperRead && unreadReceiptOf(e).isNotEmpty))) {
    return const EditRoute(
      kind: EditRouteKind.receiptEditor,
      label: EntryWords.editReceiptLabel,
    );
  }
  if (e.lines.length > 1) {
    return EditRoute(
      kind: EditRouteKind.narrationOnly,
      label: EntryWords.editEntryLabel,
      title: EntryWords.editTitle(e.ref),
      message: EntryWords.wholeVoucherBox(e.ref, e.lines.length, e.kind),
    );
  }
  return EditRoute(
    kind: EditRouteKind.oneLine,
    label: EntryWords.editEntryLabel,
    title: EntryWords.editTitle(p.refNo),
  );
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
/// [approved] is also held to the old line's own `approved`: a copy of a
/// waiting entry waits, whoever corrects it.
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
  final copy = Map<String, dynamic>.from(old)
    ..remove('voidReason')
    ..remove('voidedBy')
    ..remove('voidedAt')
    ..remove('paidLoweredPkr');
  final oldRef = '${old['refNo'] ?? ''}';
  final currency = '${old['currency'] ?? 'PKR'}';
  final fxRate = (old['fxRate'] as num?)?.toDouble() ?? 1;
  final foreign = currency != 'PKR' && amountFx > 0 && fxRate > 0;
  copy['refNo'] = newRef;
  copy['date'] = date.toUtc().toIso8601String();
  copy['description'] = EntryWords.correctionNarration(oldRef, narration);
  copy['amountPkr'] = foreign ? money2(amountFx * fxRate) : money2(amountPkr);
  if (foreign) {
    copy['amountFx'] = amountFx;
    copy['fxRate'] = fxRate;
    copy['currency'] = currency;
  }
  copy['voided'] = false;
  copy['approved'] = approved && (old['approved'] as bool? ?? true);
  copy['reconciled'] = false;
  copy['createdBy'] = by;
  copy['createdAt'] = DateTime.now().toUtc().toIso8601String();
  copy['attachmentData'] = null;
  if ('${old['payGroup'] ?? ''}'.isNotEmpty) copy['payGroup'] = newRef;
  return copy;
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
/// whose tax was reduced to zero balances. A wholly void entry shows what it
/// came to, each of its lines marked VOID.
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
  final shown = live.isEmpty ? counted : live;
  final clearing = e.kind == EntryKind.journalVoucher && counted.length > 1
      ? _sharedAccount(counted)
      : null;
  if (clearing != null) {
    num debit = 0;
    num credit = 0;
    for (final t in shown) {
      if (t.creditAccountId == clearing) {
        debit += t.amountPkr;
      } else if (t.debitAccountId == clearing) {
        credit += t.amountPkr;
      }
    }
    debit = money2(debit);
    credit = money2(credit);
    if (debit == credit || live.isEmpty) {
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
  final total = money2(shown.fold<num>(0, (s, t) => s + t.amountPkr));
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
/// total, otherwise the sum of its live lines without an exchange line; when
/// nothing is live (an un-void), the lines a person voided.
num entryAmountPkr(LedgerEntry e) {
  if (e.kind == EntryKind.journalVoucher && e.live.isNotEmpty) {
    return entryBalance(e).debit;
  }
  return _sumPkr(e, e.live.isNotEmpty ? e.live : e.personVoided);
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

  /// A rate as a person writes it: `75`, `77.5`, `281.35` (a line holds it
  /// as a double, which would otherwise print `75.0`).
  static String rate(num r) {
    if (r == r.roundToDouble()) return r.round().toString();
    final s = r.toStringAsFixed(4);
    return s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }

  static String _lines(int n) => n == 1 ? 'line' : 'lines';

  /// The verb of the closed-month refusal for each action.
  static String verb(EntryAction a) => switch (a) {
    EntryAction.voidEntry => 'voided',
    EntryAction.approveEntry => 'approved',
    EntryAction.unvoidEntry => 'un-voided',
    EntryAction.editDetails || EntryAction.correct => 'changed',
    EntryAction.reconcile => 'ticked',
  };

  // Void (C-5, G9).
  static String voidTitle(String ref) => 'Void $ref?';
  static const String voidButton = 'Void entry';
  static String voidAllButton(int n) => 'Void all $n lines';
  static String voidRemainingButton(int m) =>
      'Void the remaining $m ${_lines(m)}';
  static const String voidReceiptButton = 'Void receipt';
  static String voidPartsButton(int n) => 'Void all $n parts';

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

  /// One listed line with both its sides, for an entry without a clearing
  /// account: "• Dr Bank · Cr Accounts Receivable Rs 40,000 (Sample Agency)".
  /// [bill] is the vendor's bill that this part of a payment is for.
  static String pairLine(
    String debit,
    String credit,
    num amountPkr, {
    String party = '',
    String bill = '',
  }) =>
      '• ${bill.isEmpty ? '' : '$bill · '}Dr $debit · Cr $credit '
      '${rs(amountPkr)}${party.isEmpty ? '' : ' ($party)'}';

  /// [waiting]: every line is still waiting for approval (G9), so the
  /// closing sentence says it counts nowhere yet instead of "leave every
  /// balance".
  static String voidWhole(int n, List<String> lines, {bool waiting = false}) =>
      [
        'This voids the whole entry: all $n lines.',
        ...lines,
        waiting
            ? 'They are waiting for approval and count nowhere yet. Voiding '
                  'takes them off the list to approve; they stay in the '
                  'Register, struck through.'
            : 'They leave every balance, statement and report but stay '
                  'visible for the audit trail. Entries are voided, never '
                  'deleted.',
      ].join('\n');

  /// A stale screen: every line is void already.
  static String alreadyVoid(String ref) =>
      '$ref is already void. Nothing was changed.';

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

  /// L-1: a receipt of a cancelled invoice (no refund standing). Paid goes
  /// down; the status stays cancelled, so "to pay" is not said.
  static String receiptVoidCancelled(
    String invoice,
    num paidPkr,
    num newPaidPkr,
  ) =>
      'Use this for a returned cheque, or money that never arrived. '
      '$invoice was cancelled; its Paid goes back from ${rs(paidPkr)} to '
      '${rs(newPaidPkr)} and its status stays cancelled. The receipt stays '
      'in the Register, struck through.';

  /// L-1: the claimed invoice does not exist any more.
  static String receiptInvoiceGone(String invoice) =>
      'Invoice $invoice no longer exists, so there is no Paid to lower: '
      'the receipt and its document are voided.';

  /// Decision 2 (23 Dec) when the refund entry itself could not be named:
  /// the same rule as `refundedReceiptText`.
  static String refundStands(String invoice, num paidBackPkr) =>
      'Not voided: $invoice was cancelled and the ${rs(paidBackPkr)} it '
      'received was paid back. Money that was paid back stays in the books.';

  /// Money on account ([FinTxn.moneyOnAccount]): on no invoice, so what goes
  /// down is the account. [party] is its name, '' when it is not known.
  static String receiptVoidOnAccount(num amountPkr, {String party = ''}) =>
      'Use this for a returned cheque, or money that never arrived. '
      '${rs(amountPkr)} comes off ${_theAccount(party)}. The receipt stays in '
      'the Register, struck through.\n\nIf only the amount is wrong, use Edit '
      'receipt instead.';

  static String _theAccount(String party) =>
      party.isEmpty ? 'the account' : 'the account of $party';

  static String withExchangeLine(String fxdRef) =>
      'Its exchange line $fxdRef is voided with it.';

  static String receiptVoided(String ref, String invoice, num newPaidPkr) =>
      '$ref voided. ${nowPaid(invoice, newPaidPkr)}';

  static String nowPaid(String invoice, num paidPkr) =>
      '$invoice now shows ${rs(paidPkr)} paid.';

  static String onAccountVoided(String ref, num amountPkr) =>
      '$ref voided. ${offAccount(amountPkr)}';

  static String offAccount(num amountPkr) =>
      '${rs(amountPkr)} is off the account.';

  // Combined receipt (L-1).
  static String combinedTitle(String group) => 'Void payment $group?';

  // The window of a payment of several parts, and its line in a list.
  static const String voidPaymentButton = 'Void payment';
  static const String unvoidPaymentButton = 'Un-void payment';
  static const String editPaymentButton = 'Edit payment';

  /// Asked before Edit when a payment has several parts: each stands in the
  /// books by itself, and is corrected there.
  static String editWhich(EntryKind kind) =>
      'Which part is wrong? The others stay as they are.\n\nIf it is the whole '
      'payment, another day or another bank, void it and record it again in '
      '${kind.screen}.';

  static String paymentIsVoid({required bool canUnvoid}) =>
      'This payment is VOID: it counts in no balance, statement or report.'
      '${canUnvoid ? ' Un-void below brings all of it back exactly as '
                'posted.' : ''}';

  /// Of a payment of [n] parts [k] are void and the rest is not: its void or
  /// its un-void stopped on the way (a payment over many invoices goes in
  /// steps), or a part was voided by itself before 24 December 2026.
  static String paymentHalfVoid(
    int k,
    int n, {
    required bool mayVoid,
    required bool canUnvoid,
  }) =>
      '$k of the $n parts of this payment ${k == 1 ? 'is' : 'are'} void, the '
      'other ${n - k == 1 ? 'one still counts' : '${n - k} still count'}.'
      '${mayVoid ? ' Void payment below takes out the rest.' : ''}'
      '${canUnvoid ? ' Un-void payment brings back what is void.' : ''}';

  /// In the VOID box of a login that may void and not un-void.
  static const String whoUnvoids =
      'The CEO or the Accounts Manager can bring it back.';

  /// One share's line in the question before a payment is voided, and before it
  /// comes back.
  static String shareLine(String invoice, num paidPkr, num newPaidPkr) =>
      '$invoice: paid ${rs(paidPkr)} › ${rs(newPaidPkr)}';

  /// The line of the part of a payment that is on no invoice. While it waits
  /// for approval it is on no account either.
  static String onAccountLine(
    num amountPkr, {
    String party = '',
    bool waiting = false,
  }) =>
      'On account: ${rs(amountPkr)} '
      '${waiting ? 'is not counted yet' : 'comes off ${_theAccount(party)}'}';

  /// How that part is named among the others ([combinedTooMany]).
  static String onAccountShare(String receipt) => 'on account ($receipt)';

  /// All of a payment, whichever part was pressed: the [n] parts that are
  /// voided now, beside [before] that were voided one by one earlier;
  /// [onAccount] of them all are on no invoice, and the whole of it was
  /// [amountPkr]. [waiting] is its number while all of it waits for approval.
  ///
  /// The way to correct an amount is "Edit payment" in the payment's window
  /// and "Edit receipt" in that of a part: both begin with Edit.
  static String combinedVoid(
    int n,
    List<String> shares, {
    int before = 0,
    int onAccount = 0,
    num amountPkr = 0,
    String waiting = '',
  }) => [
    if (waiting.isNotEmpty) '${waitingVoid(waiting)}\n',
    'This payment${amountPkr > 0 ? ' of ${rs(amountPkr)}' : ''} '
        '${_wentOn(n + before - onAccount, onAccount: onAccount > 0)}. '
        '${_together(n, left: before > 0)}:',
    ...shares,
    'Use this for a returned cheque, or money that never arrived.'
        '${waiting.isEmpty ? ' The receipts stay in the Register, struck '
                  'through.' : ''}\n\nIf only the amount is wrong, use Edit '
        'instead.',
  ].join('\n');

  static String shareVoidedBefore(String receipt, String invoice) =>
      "$receipt was voided before and $invoice's Paid was not lowered then";

  static String onAccountVoidedBefore(String receipt) =>
      '$receipt, the part on account, was voided before';

  static String _invoices(int n) => '$n invoice${n == 1 ? '' : 's'}';

  static String _wentOn(int invoices, {required bool onAccount}) => !onAccount
      ? 'was shared over ${_invoices(invoices)}'
      : 'is ${invoices > 0 ? 'on ${_invoices(invoices)} and ' : ''}on account';

  static String _together(int n, {required bool left}) => !left
      ? 'All $n parts are voided together'
      : n == 1
      ? 'The part that is left is voided'
      : 'The $n parts that are left are voided together';

  /// More shares than one transaction may write (decision 4): the pressed
  /// share alone, and the others named. [n] invoices, and [onAccount] when a
  /// part of the payment is on none.
  static String combinedTooMany(
    String group,
    int n,
    List<String> others, {
    bool onAccount = false,
  }) =>
      'This payment was shared over ${_invoices(n)}'
      '${onAccount ? ' and the account' : ''}; only this part is voided '
      'now. Void the other ${others.length} too: ${others.join(', ')}.';

  // Refusals (L-1, OVERLAP C2 and C3, R-2, R-7, decision 4).
  static String cannotVoidHereTitle(String ref) => '$ref cannot be voided here';

  /// The title of an un-void that is refused (SCR-5): a refusal, not the
  /// question [unvoidTitle] asks.
  static String cannotUnvoidHereTitle(String ref) =>
      '$ref cannot be un-voided here';
  static String cannotChangeHereTitle(String ref) =>
      '$ref cannot be changed here';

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

  /// The same for a payment of several parts: it is one payment, and every
  /// invoice it is on is named. It begins with the payment's number, for the
  /// bar of a list says no more than this.
  static String paymentPermissionRefused(String ref, List<String> invoices) =>
      '$ref: voiding this payment also lowers Paid on ${_named(invoices)}, '
      'and your account may not change invoices. Ask the CEO or the Accounts '
      'Manager. Nothing was changed.';

  /// `MF-INV-1`, or `3 invoices (MF-INV-1, MF-INV-2, MF-INV-3)`; of a long
  /// list the first six.
  static String _named(List<String> invoices) {
    if (invoices.length == 1) return invoices.single;
    final more = invoices.length - 6;
    return '${_invoices(invoices.length)} (${invoices.take(6).join(', ')}'
        '${more > 0 ? ' and $more more' : ''})';
  }

  /// Money on account is on no invoice: what its void changes beside the
  /// ledger is its receipt.
  static String paperRefused(String ref) =>
      'Voiding $ref also marks its receipt VOID, and your account may not '
      'change receipts. Ask the CEO or the Accounts Manager. Nothing was '
      'changed.';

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

  /// Decision 4 (23 Dec): the size guard, said in words, with the verb of
  /// the action that refused ([verb]: voided, approved, un-voided).
  static String tooManyLines(
    int n, {
    int max = kEntryVoidMaxLines,
    String verb = 'voided',
  }) =>
      'This entry has $n lines; up to $max can be $verb at once today. Ask '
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
      '$ref records $currency ${money(amountFx)} at ${rate(fxRate)} = '
      '${rs(impliedPkr)}, but its rupee amount is ${rs(amountPkr)}. The '
      'database refuses any change to it until the two agree. Tell the '
      'Finance Manager. Nothing was changed.';

  /// A payment over more invoices than the database takes at once goes in
  /// steps, and the connection went between two of them.
  static String stoppedOnTheWay(String ref, int done, int all) =>
      'The connection failed on the way: $done of the $all lines of $ref are '
      'done, the rest may not be. Open it again and press the same button: it '
      'does the rest.';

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

  /// A stale screen: no live line of the entry waits for approval.
  static String nothingToApprove(String ref) =>
      'Nothing on $ref is waiting for approval. Nothing was changed.';

  // Un-void (C-5, L-1, decision 3).
  static String unvoidTitle(String ref) => 'Un-void $ref?';
  static String unvoidPaymentTitle(String ref) => 'Un-void payment $ref?';
  static const String unvoidButton = 'Un-void entry';

  /// [parts]: of a payment, as its void says them.
  static String unvoidAllButton(int n, {bool parts = false}) =>
      'Un-void all $n ${parts ? 'parts' : 'lines'}';

  /// Today's one-line sentence, kept.
  static String unvoidOneLine(num amountPkr) =>
      '${rs(amountPkr)} will count again in every balance, statement and '
      'report, exactly as originally posted.';

  static String unvoidWhole(int n, {bool parts = false}) =>
      'All $n ${parts ? 'parts' : 'lines'} will count again in every balance, '
      'statement and report, exactly as originally posted.';

  /// What waited for approval when it was voided comes back waiting.
  static String unvoidWaiting(int n, {bool parts = false}) => n == 1
      ? 'It comes back as it was posted: it waits for approval, and counts '
            'nowhere until then.'
      : 'All $n ${parts ? 'parts' : 'lines'} come back as they were posted: '
            'they wait for approval, and count nowhere until then.';

  static String unvoidReceiptPaid(String invoice, num paidPkr, num againPkr) =>
      '$invoice goes from ${rs(paidPkr)} to ${rs(againPkr)} paid';

  /// The same on an invoice that was cancelled: nothing is owed on it, so the
  /// money stands to the account's credit.
  static String unvoidReceiptCancelled(
    String invoice,
    num paidPkr,
    num againPkr,
  ) =>
      '$invoice was cancelled: its Paid goes from ${rs(paidPkr)} to '
      '${rs(againPkr)} and its status stays cancelled. The money is then a '
      'credit on the account.';

  /// The invoice went to another account while the payment [ref] was void.
  /// [stands] is whose it is now, [party] whose money it was; '' when the
  /// names are not known.
  static String unvoidOtherAccount({
    required String invoice,
    required String ref,
    required num amountPkr,
    String stands = '',
    String party = '',
  }) =>
      '$invoice is on ${stands.isEmpty ? 'another account' : _theAccount(stands)}'
      ' now, and $ref on ${party.isEmpty ? 'the one it left' : _theAccount(party)}: '
      'un-voiding would mark the invoice as paid with ${rs(amountPkr)} that is '
      "not that account's. Nothing was changed. If this money did arrive, post "
      'it as a receipt on ${_theAccount(party)} and use Excess Amount.';

  /// The part of a payment that is on no invoice, back on its account.
  static String unvoidOnAccount(num amountPkr, {String party = ''}) =>
      '${rs(amountPkr)} is on ${_theAccount(party)} again';

  /// A stale screen: the pressed line is not void.
  static String nothingToUnvoid(String ref) =>
      '$ref is not void. Nothing was changed.';

  /// L-1: the receipt's invoice does not exist any more.
  static String unvoidInvoiceGone(String invoice) =>
      'Invoice $invoice no longer exists, so there is no Paid to raise: the '
      'receipt and its document come back as they were.';

  /// The lead's last paragraph (23 Dec), for an un-void that raises Paid.
  static String unvoidPermissionRefused(String invoice) =>
      'Un-voiding this receipt also raises Paid on $invoice, and your '
      'account may not change invoices. Ask the CEO or the Accounts '
      'Manager. Nothing was changed.';

  /// The same for a payment of several parts ([paymentPermissionRefused]).
  static String unvoidPaymentPermissionRefused(
    String ref,
    List<String> invoices,
  ) =>
      '$ref: un-voiding this payment also raises Paid on ${_named(invoices)}, '
      'and your account may not change invoices. Ask the CEO or the Accounts '
      'Manager. Nothing was changed.';

  /// And for money on account ([paperRefused]).
  static String unvoidPaperRefused(String ref) =>
      'Un-voiding $ref also takes VOID off its receipt, and your account may '
      'not change receipts. Ask the CEO or the Accounts Manager. Nothing was '
      'changed.';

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
      'line would leave it out of balance. To change them: void the whole '
      'entry (all $n lines go together), then post the corrected one from '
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
  ) =>
      'Rate ${rate(fxRate)} kept: $currency ${money(amountFx)} = '
      '${rs(amountPkr)}';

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
  static const String totalBalances = 'Total of all lines — entry balances';

  /// Over it the window has a total of the line that was pressed, when the
  /// entry has several.
  static const String totalOfThisLine = 'Total of this line';

  static String outOfBalanceVoid(int k, int n) =>
      'Out of balance: $k of $n ${_lines(n)} ${k == 1 ? 'is' : 'are'} void';

  static String outOfBalance(num debitPkr, num creditPkr) =>
      'Out of balance: Dr ${rs(debitPkr)}, Cr ${rs(creditPkr)}';

  static String voidedBy(String name, DateTime at) =>
      'Voided by $name on ${DateFormat('d MMM yyyy').format(at.toLocal())}';

  /// When an entry was made, to the minute: it tells two of one day apart.
  static String enteredOn(DateTime at) =>
      DateFormat('d MMM yyyy, HH:mm').format(at.toLocal());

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
