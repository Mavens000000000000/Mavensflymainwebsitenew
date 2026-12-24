/// The one place every screen's Void, Approve, Un-void and Edit go through
/// (Release 3, design C-2; brief P5-P9, P12, P14). A button hands this file
/// the pressed row and the lists its screen has loaded; this file finds the
/// whole entry (`ledgerEntryOf`), reads what the plan needs outside the
/// loaded window (`resolveEntryDocs`, the closed month, the Excess Amount
/// money), plans with the pure rules of lib/data/ledger_entry.dart, shows
/// the confirm or the refusal where the person is looking, and writes
/// through `LedgerEntryWriter` in one transaction, or nothing. The static
/// rig tool/rules/entrywrite.test.mjs holds that no screen writes a
/// voucher's `voided`, `approved` or `amountPkr` itself any more, and that
/// this file changes an amount only by a correction ([_correctLine]).
///
/// No screen is imported here: the invoice and receipt editors and the
/// cost desk are reached through the callbacks of [editEntry], so the
/// Register, the voucher window, the statement window, the General Ledger
/// and the Posting Center entry list can all call the same functions. The
/// three providers ([ledgerEntryWriterProvider], [entryInvoiceReaderProvider],
/// [entryActionReadsProvider]) are overridden with fakes in the widget
/// tests (test/ledger_entry_actions_test.dart).
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart' show money2;
import '../../data/finance_providers.dart'
    show finAccountsProvider, partiesProvider;
import '../../data/invoice_allocation.dart' show allocationsUnreadText;
import '../../data/ledger_entry.dart';
import '../../data/ledger_entry_writer.dart';
import '../../data/models/cms_models.dart' show InvoiceDoc, StaffMember;
import '../../data/models/finance_models.dart';
import '../../data/models/permissions.dart' show staffCan;
import 'admin_providers.dart'
    show AdminRepo, adminRepoProvider, finPermsProvider, staffSelfProvider;
import 'excess_allocation_dialog.dart' show refuseIfApplied;
import 'widgets/admin_ui.dart'
    show
        DetailRow,
        confirmDialog,
        dialogWidth,
        entryDialogTitle,
        failureBar,
        failureText,
        inWindow,
        runGuarded;

// ── Who writes, who reads ───────────────────────────────────────────────

/// The writer every action calls: the real transaction, signed as the
/// member who is in, found the way release 23's cost writer finds them
/// (`invoiceCostWriterProvider`: the staff record behind the sign-in).
/// Tests override it with a fake that records what it was asked to write.
final ledgerEntryWriterProvider = Provider<LedgerEntryWriter>((ref) {
  final me = ref.watch(staffSelfProvider).value;
  return FirestoreLedgerEntryWriter(
    FirebaseFirestore.instance,
    byEmail: me?.email ?? '',
    dept: me?.department.id ?? '',
  );
});

/// The direct read of an invoice or receipt document the loaded list does
/// not hold (R-2 step two, P3, G3). Tests override it with a fake over a
/// list, or one that fails.
final entryInvoiceReaderProvider = Provider<EntryInvoiceReader>(
  (ref) => FirestoreEntryInvoiceReader(FirebaseFirestore.instance),
);

/// What an action reads before planning, beside the invoice itself: the
/// closed month from `settings/books`, the money applied to an invoice
/// with Excess Amount (Release 2's `excessAppliedTo`), and the invoices the
/// lines' allocations name (D6, Release 2's one reader `invoicesNamedBy`).
/// Null from [appliedPkr] or [invoicesNamedBy] means the read failed: the
/// plan refuses and nothing is changed. Null from [books] means the closed
/// month could not be read: the plan goes on with none and the writer, and
/// the database rule `booksOpen`, still refuse a closed month (C-2 step 3).
abstract class EntryActionReads {
  Future<Map<String, dynamic>?> books();

  Future<num?> appliedPkr(InvoiceDoc invoice);

  Future<List<InvoiceDoc>?> invoicesNamedBy(Iterable<FinTxn> lines);
}

/// The real reads: `settings/books` as the repository reads it, and the
/// repository's own Excess Amount and allocation readers.
class FirestoreEntryActionReads implements EntryActionReads {
  FirestoreEntryActionReads(this._db, this._repo);

  final FirebaseFirestore _db;
  final AdminRepo _repo;

  @override
  Future<Map<String, dynamic>?> books() async {
    try {
      return (await _db.doc('settings/books').get()).data();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<num?> appliedPkr(InvoiceDoc invoice) async =>
      (await _repo.excessAppliedTo(invoice))?.totalPkr;

  @override
  Future<List<InvoiceDoc>?> invoicesNamedBy(Iterable<FinTxn> lines) =>
      _repo.invoicesNamedBy(lines);
}

final entryActionReadsProvider = Provider<EntryActionReads>(
  (ref) => FirestoreEntryActionReads(
    FirebaseFirestore.instance,
    ref.watch(adminRepoProvider),
  ),
);

/// How wide a confirm, a refusal or the editor is at most: a few sentences
/// read well at this width, and on a phone the window is narrower anyway.
const double kEntryDialogWidth = 460;

/// Whether this login may change invoices, as the database rule for
/// `invoices/{id}` decides it (`hasPerm('invoices.edit')`: the CEO, a
/// system admin, a permission map that says so, else the department's
/// defaults). A receipt's void lowers its invoice's Paid in the same
/// transaction, so a login that may void but not change invoices is
/// refused in words before trying (L-1), and the rules refuse the whole
/// transaction behind it.
bool canEditInvoicesFor(StaffMember? me) => staffCan(me, 'invoices.edit');

/// The account and party names the confirm's lines and the lines section
/// show ("• Dr Rent Rs 50,000 (Sample Agency)"), from the lists the screen
/// has loaded. An id stands in for a name the lists do not hold.
EntryNames entryNamesOf(WidgetRef ref) => _namesFrom(
  ref.read(finAccountsProvider).value ?? const [],
  ref.read(partiesProvider).value ?? const [],
);

EntryNames _namesFrom(List<FinAccount> accounts, List<Party> parties) {
  final accountNames = {for (final a in accounts) a.id: a.name};
  final partyNames = {for (final p in parties) p.id: p.name};
  return (
    account: (id) => accountNames[id] ?? id,
    party: (id) => id == null || id.isEmpty ? '' : partyNames[id] ?? id,
  );
}

// ── The actions ─────────────────────────────────────────────────────────

/// Void, from any screen (R-3, L-1; P5, P8). [pressed] is the row the
/// button sits on, [ledger] and [invoices] the lists the screen has
/// loaded, [from] the opener's suffix for the activity line (G5:
/// [EntryWords.fromStatementOf], [EntryWords.fromGeneralLedger], or ''
/// from the Register). The caller sends a vendor cost bill to the cost
/// desk first, as the Register does today (`costBillRef`).
///
/// Finds the entry, reads its invoice outside the loaded window (a failed
/// read refuses: nothing is decided on a guess), reads the invoices its
/// allocations name (D6, Release 2's reader), the money applied with
/// Excess Amount and the closed month, plans ([planVoid]), then: hidden,
/// nothing is shown; refused, the words in the box ([showEntryRefused]);
/// else the confirm with every line, and the one write. True when the
/// write landed.
///
/// [working] is called once the question is answered yes, before the
/// write: the button that asked may say "Voiding…" from then until the
/// write comes back, and nothing is voiding while the question stands.
/// [confirmKey], when given, is the key of the confirm's yes button (the
/// Posting Center's entry list keeps `entry-void-confirm`, which its test
/// presses); without it the confirm is release 24's `confirmDialog`.
/// The ledger's current copy of [pressed] when the ledger has it: a window
/// shows the line as it was opened, and the plan must see the line as it
/// is now (money taken off with Excess Amount meanwhile, a void that
/// landed from another screen). Release 2's `_now`, for the actions.
FinTxn currentLineOf(FinTxn pressed, Iterable<FinTxn> ledger) =>
    ledger.firstWhere((t) => t.id == pressed.id, orElse: () => pressed);

Future<bool> voidEntry(
  BuildContext context,
  WidgetRef ref,
  FinTxn pressed, {
  required List<FinTxn> ledger,
  required List<InvoiceDoc> invoices,
  String from = '',
  void Function()? working,
  Key? confirmKey,
}) async {
  pressed = currentLineOf(pressed, ledger);
  final found = await _resolved(
    context,
    ref,
    pressed,
    ledger,
    invoices,
    titleOf: EntryWords.cannotVoidHereTitle,
  );
  if (found == null) return false;
  final entry = found.entry;
  final live = entry.live;
  final reads = ref.read(entryActionReadsProvider);

  // D6 with one reader (L-2): the invoices the allocations name, read
  // fresh; a read that fails refuses with Release 2's words.
  var named = const <InvoiceDoc>[];
  if (live.any((t) => t.invoiceAllocations.isNotEmpty)) {
    final read = await reads.invoicesNamedBy(live);
    if (!context.mounted) return false;
    if (read == null) {
      await _say(
        context,
        EntryWords.cannotVoidHereTitle(entry.ref),
        allocationsUnreadText(
          live.firstWhere((t) => t.invoiceAllocations.isNotEmpty),
        ),
      );
      return false;
    }
    named = read;
  }
  final applied = await _appliedFor(entry, found.shares, reads);
  final books = await reads.books();
  if (!context.mounted) return false;
  final plan = planVoid(
    entry,
    closedThrough: closedThroughOf(books),
    invoices: named,
    all: ledger,
    appliedPkr: applied,
    canEditInvoices: canEditInvoicesFor(ref.read(staffSelfProvider).value),
    refundStands: _refundStands(entry, ledger),
    names: entryNamesOf(ref),
    shares: found.shares,
    paperHidden: found.paperHidden,
  );
  return _carryOut(
    context,
    ref,
    plan,
    write: (go, writer) => writer.setVoided(
      go.lines,
      voided: true,
      receipts: go.receipts,
      logAs: go.activity + from,
    ),
    success: _voidedWords,
    lines: live,
    invoices: named,
    working: working,
    confirmKey: confirmKey,
  );
}

/// Approve, from the Register (R-4; P6): every pending live line of the
/// entry in one write, or the refusal (a line a person voided, a closed
/// month, nothing pending). True when the write landed. [working] and
/// [confirmKey] as on [voidEntry].
Future<bool> approveEntry(
  BuildContext context,
  WidgetRef ref,
  FinTxn pressed, {
  required List<FinTxn> ledger,
  required List<InvoiceDoc> invoices,
  String from = '',
  void Function()? working,
  Key? confirmKey,
}) async {
  pressed = currentLineOf(pressed, ledger);
  final entry = ledgerEntryOf(pressed, ledger, invoices);
  final books = await ref.read(entryActionReadsProvider).books();
  if (!context.mounted) return false;
  final plan = planApprove(
    entry,
    closedThrough: closedThroughOf(books),
    names: entryNamesOf(ref),
  );
  return _carryOut(
    context,
    ref,
    plan,
    write: (go, writer) => writer.approve(go.lines, logAs: go.activity + from),
    success: _approvedWords,
    working: working,
    confirmKey: confirmKey,
  );
}

/// Un-void, from the voucher window (R-5, L-1; P7, P8): the lines a person
/// voided come back in one write, a receipt's document and its invoice's
/// Paid with them. Hidden ([EntryHidden]: the system took the line off, or
/// it is the sale, tax or advance of a cancelled invoice): nothing is shown
/// and false comes back, the window shows [unvoidHiddenReason] instead of
/// the button. True when the write landed. [working] and [confirmKey] as
/// on [voidEntry].
Future<bool> unvoidEntry(
  BuildContext context,
  WidgetRef ref,
  FinTxn pressed, {
  required List<FinTxn> ledger,
  required List<InvoiceDoc> invoices,
  String from = '',
  void Function()? working,
  Key? confirmKey,
}) async {
  pressed = currentLineOf(pressed, ledger);
  // What the rows alone decide (the system took the line off) needs no
  // read; the cancelled-invoice rule may need the invoice read first.
  if (planUnvoid(ledgerEntryOf(pressed, ledger, invoices)) is EntryHidden) {
    return false;
  }
  final found = await _resolved(
    context,
    ref,
    pressed,
    ledger,
    invoices,
    titleOf: EntryWords.cannotUnvoidHereTitle,
  );
  if (found == null) return false;
  final entry = found.entry;
  final books = await ref.read(entryActionReadsProvider).books();
  if (!context.mounted) return false;
  final plan = planUnvoid(
    entry,
    closedThrough: closedThroughOf(books),
    invoices: invoices,
    all: ledger,
    canEditInvoices: canEditInvoicesFor(ref.read(staffSelfProvider).value),
    names: entryNamesOf(ref),
    shares: found.shares,
    paperHidden: found.paperHidden,
  );
  return _carryOut(
    context,
    ref,
    plan,
    write: (go, writer) => writer.setVoided(
      go.lines,
      voided: false,
      receipts: go.receipts,
      logAs: go.activity + from,
    ),
    success: _unvoidedWords,
    lines: entry.personVoided,
    working: working,
    confirmKey: confirmKey,
  );
}

/// Opens the document a route points at: the invoice editor with the
/// invoice, the receipt editor with the receipt document.
typedef EntryDocumentOpener = void Function(InvoiceDoc document);

/// Opens the cost desk for a cost reversal (`-REV`); [route] carries the
/// pointer words ([EntryWords.costTitle], [EntryWords.costPointer]).
typedef CostDeskOpener = void Function(LedgerEntry entry, EditRoute route);

/// Edit, from any screen (R-6, D8; P9): the route of [editRouteOf], with
/// the claimed invoice read first when the loaded list did not hold it
/// (the button read "Edit entry" until now). The invoice and receipt
/// editors and the cost desk are the screen's own, reached through
/// [onEditInvoice], [onEditReceipt] and [onCostDesk] (without the last,
/// the pointer words are shown); a refused route shows its words; a
/// one-line entry and the narration of a line of several open
/// [showEntryEditor]. True when an editor opened or a save landed.
Future<bool> editEntry(
  BuildContext context,
  WidgetRef ref,
  FinTxn pressed, {
  required List<FinTxn> ledger,
  required List<InvoiceDoc> invoices,
  required EntryDocumentOpener onEditInvoice,
  required EntryDocumentOpener onEditReceipt,
  CostDeskOpener? onCostDesk,
  String from = '',
}) async {
  pressed = currentLineOf(pressed, ledger);
  var entry = ledgerEntryOf(pressed, ledger, invoices);
  var route = editRouteOf(entry);
  if (route.kind == EditRouteKind.none) return false;
  // The claimed invoice is read first when the loaded list did not hold
  // it (P3); so is a receipt's own document (SCR-9): the receipt editor is
  // the door for money on a receipt, the invoice editor only for a receipt
  // from before the receipt documents, which has none.
  final wantsReceiptDoc =
      route.kind == EditRouteKind.receiptEditor && entry.receiptDoc == null;
  if (entry.claimsUnreadInvoice || wantsReceiptDoc) {
    final docs = await resolveEntryDocs(
      entry,
      ref.read(entryInvoiceReaderProvider),
    );
    if (!context.mounted) return false;
    if (docs.failed) {
      await _say(
        context,
        EntryWords.cannotChangeHereTitle(pressed.refNo),
        EntryWords.invoiceUnreadable(_claimedNumber(entry)),
      );
      return false;
    }
    entry = docs.entry;
    route = editRouteOf(entry, paperRead: true);
  }
  switch (route.kind) {
    case EditRouteKind.none:
      return false;
    case EditRouteKind.invoiceEditor:
      final invoice = entry.invoice;
      if (invoice == null) return false;
      onEditInvoice(invoice);
      return true;
    case EditRouteKind.receiptEditor:
      final receipt = entry.receiptDoc;
      if (receipt != null) {
        onEditReceipt(receipt);
        return true;
      }
      // No receipt document under this number (a receipt from before the
      // documents): the invoice it paid, as before (SCR-9).
      final invoice = entry.invoice;
      if (invoice == null) {
        await _say(
          context,
          EntryWords.cannotChangeHereTitle(pressed.refNo),
          EntryWords.invoiceUnreadable(_claimedNumber(entry)),
        );
        return false;
      }
      onEditInvoice(invoice);
      return true;
    case EditRouteKind.costDesk:
      if (onCostDesk != null) {
        onCostDesk(entry, route);
        return true;
      }
      await _say(context, route.title, route.message);
      return false;
    case EditRouteKind.refused:
      await _say(context, route.title, route.message);
      return false;
    case EditRouteKind.narrationOnly:
    case EditRouteKind.oneLine:
      return showEntryEditor(
        context,
        ref,
        entry,
        ledger: ledger,
        route: route,
        from: from,
      );
  }
}

/// The edit dialog (C-5): for an entry of several lines the narration of
/// the pressed line only, under the box "Edit the whole voucher" (key
/// `voucher-edit-whole`; no date, no amount); for one line today's editor
/// shape (keys `voucher-edit-date`, `voucher-edit-narration`,
/// `voucher-edit-amount`, `voucher-edit-save`), whose Save keeps the date
/// and narration in place while the amount is unchanged and posts the D8
/// correction once it differs ([entrySaveOf]). [ledger] gives the
/// references in use, so the correction takes the next free `-C<n>`.
/// True when a save landed.
Future<bool> showEntryEditor(
  BuildContext context,
  WidgetRef ref,
  LedgerEntry entry, {
  required List<FinTxn> ledger,
  EditRoute? route,
  String from = '',
}) {
  final r = route ?? editRouteOf(entry);
  return switch (r.kind) {
    EditRouteKind.narrationOnly => _editNarration(context, ref, entry, r, from),
    EditRouteKind.oneLine => _editOneLine(context, ref, entry, r, ledger, from),
    _ => Future.value(false),
  };
}

/// A plan's refusal, where the person is looking: inside a window the box
/// of release 24 (key `refusal`, the plan's title, one OK button), on a
/// page the red bar. A D6 refusal ([EntryRefusal.applied]) is Release 2's
/// `refuseIfApplied` dialog with its own words, as today, when [ref] and
/// the [lines] are given; [invoices] are the ones already read for it.
Future<void> showEntryRefused(
  BuildContext context,
  EntryRefused refused, {
  WidgetRef? ref,
  Iterable<FinTxn> lines = const [],
  Iterable<InvoiceDoc>? invoices,
}) async {
  if (refused.why == EntryRefusal.applied && ref != null) {
    await refuseIfApplied(context, ref, lines, invoices: invoices);
    return;
  }
  await _say(context, refused.title, refused.message);
}

// ── The window's pieces (C-3, P10, P12) ─────────────────────────────────

/// Every line of an entry, for the voucher window and the statement window
/// (key `entry-lines-section`): "This line" for the pressed one, "Line"
/// for the others, each as `Dr <account> · Cr <account> · Rs <amount>`,
/// the party, then `· VOID` or `· PENDING`; under them the total line,
/// "Total — entry balances" or why it does not, in the error colour; and
/// the shared-number sentence when R-1 kept the pressed line alone.
/// Names come from the loaded accounts and parties unless [names] is
/// given.
class EntryLinesSection extends ConsumerWidget {
  const EntryLinesSection(
    this.entry, {
    super.key,
    this.highlight,
    this.names,
    this.heading = 'ALL LINES OF THIS ENTRY',
  });

  final LedgerEntry entry;

  /// The line to call "This line"; the entry's pressed line by default.
  final FinTxn? highlight;

  final EntryNames? names;
  final String heading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n =
        names ??
        _namesFrom(
          ref.watch(finAccountsProvider).value ?? const [],
          ref.watch(partiesProvider).value ?? const [],
        );
    final pressed = highlight ?? entry.pressed;
    final balance = entryBalance(entry);
    return Column(
      key: const ValueKey('entry-lines-section'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 6),
          child: Text(
            heading,
            style: AppType.eyebrow(
              color: cc.ink600,
            ).copyWith(fontSize: 11, letterSpacing: 1.1),
          ),
        ),
        for (final t in entry.lines)
          DetailRow(t.id == pressed.id ? 'This line' : 'Line', lineWords(t, n)),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            balance.balances
                ? '${EntryWords.totalBalances} · ${EntryWords.rs(balance.debit)}'
                : balance.why,
            key: const ValueKey('entry-lines-total'),
            style: AppType.bodySmall(
              color: balance.balances ? cc.textSecondary : cc.error,
            ).copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        if (entry.sharedNumber)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              EntryWords.sharedNumber,
              style: AppType.bodySmall(color: cc.textSecondary),
            ),
          ),
      ],
    );
  }

  /// One line's words: `Dr <account> · Cr <account> · Rs <amount>`, the
  /// party when it has one, `VOID` or `PENDING`, and its narration under.
  static String lineWords(FinTxn t, EntryNames names) {
    final party = names.party(t.partyId);
    final parts = [
      'Dr ${names.account(t.debitAccountId)}',
      'Cr ${names.account(t.creditAccountId)}',
      EntryWords.rs(t.amountPkr),
      if (party.isNotEmpty) party,
      if (t.voided) 'VOID' else if (!t.approved) 'PENDING',
    ];
    return parts.join(' · ') +
        (t.description.isEmpty ? '' : '\n${t.description}');
  }
}

/// The VOID box's lines for a voided row (C-3): "Voided by `<name>` on
/// `<d MMM yyyy>`" and "Reason: `<voidReason>`", each only when the row
/// has it. [nameOf] turns the stored address into a name (the staff list, see
/// [staffNameOf]); without it the address's local part stands, never the
/// whole address.
List<String> voidedByLines(
  FinTxn t, {
  String Function(String address)? nameOf,
}) {
  final at = t.voidedAt;
  return [
    if (t.voidedBy.isNotEmpty && at != null)
      EntryWords.voidedBy((nameOf ?? addressLocalPart)(t.voidedBy), at),
    if (t.voidReason.isNotEmpty) EntryWords.reason(t.voidReason),
  ];
}

/// [voidedByLines] as text rows for the VOID box: who and when under
/// `voucher-detail-voided-by`, the reason under `voucher-detail-void-reason`
/// (one key per row: a corrected line carries both, and two children under
/// one key broke the window of the old line behind the editor).
List<Widget> voidedByRows(
  FinTxn t, {
  String Function(String address)? nameOf,
  TextStyle? style,
}) {
  final at = t.voidedAt;
  return [
    if (t.voidedBy.isNotEmpty && at != null)
      Text(
        EntryWords.voidedBy((nameOf ?? addressLocalPart)(t.voidedBy), at),
        key: const ValueKey('voucher-detail-voided-by'),
        style: style,
      ),
    if (t.voidReason.isNotEmpty)
      Text(
        EntryWords.reason(t.voidReason),
        key: const ValueKey('voucher-detail-void-reason'),
        style: style,
      ),
  ];
}

/// A name for a signed-in address from the staff list, else the address's
/// local part.
String Function(String address) staffNameOf(Iterable<StaffMember> staff) =>
    (address) {
      for (final m in staff) {
        if (m.email == address && m.name.trim().isNotEmpty) return m.name;
      }
      return addressLocalPart(address);
    };

/// Why Un-void is not offered on [e] (R-5), for the VOID box (key
/// `voucher-detail-unvoid-reason`); null when the button may show. With a
/// claimed invoice not yet read the button shows and the press reads it.
String? unvoidHiddenReason(LedgerEntry e) => switch (planUnvoid(e)) {
  EntryHidden(:final reason) => reason,
  _ => null,
};

/// [unvoidHiddenReason] as the text the VOID box shows; null when none.
Widget? unvoidHiddenReasonText(LedgerEntry e, {TextStyle? style}) {
  final why = unvoidHiddenReason(e);
  if (why == null) return null;
  return Text(
    why,
    key: const ValueKey('voucher-detail-unvoid-reason'),
    style: style,
  );
}

/// The DETAILS rows of a correction (C-3): "Correction of `<old ref>`" on
/// a corrected copy and "Corrected by `<new ref>`" on the line it replaced.
List<Widget> correctionRows(FinTxn t) => [
  if (correctionOf(t) case final of?) DetailRow(EntryWords.correctionOfRow, of),
  if (correctedBy(t) case final by?) DetailRow(EntryWords.correctedByRow, by),
];

/// The ONE order of the statement screen, the entry window's "Balance
/// after", the General Ledger and the statement PDF (G4, J7; P12): date,
/// then `createdAt` (a row without one after those with one), then a sale
/// before its receipt, then id. Callers count with `isLiveTxn` over the
/// rows in this order; Dart's sort keeps no order for equal dates, which
/// is why every list must sort with this comparison and not by date alone.
int compareEntryDisplay(FinTxn a, FinTxn b) {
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
  final byKind = _displayRank(a).compareTo(_displayRank(b));
  if (byKind != 0) return byKind;
  return a.id.compareTo(b.id);
}

int _displayRank(FinTxn t) => switch (t.voucher) {
  VoucherType.sale => 0,
  VoucherType.receipt => 2,
  _ => 1,
};

/// [lines] in the order of [compareEntryDisplay], as a new list.
List<FinTxn> entryDisplayOrder(Iterable<FinTxn> lines) =>
    [...lines]..sort(compareEntryDisplay);

// ── Behind the actions ──────────────────────────────────────────────────

/// The entry with its documents read (C-2 step 2); null when a read failed
/// and the refusal was shown, with [titleOf] the action's title.
Future<EntryDocs?> _resolved(
  BuildContext context,
  WidgetRef ref,
  FinTxn pressed,
  List<FinTxn> ledger,
  List<InvoiceDoc> invoices, {
  required String Function(String ref) titleOf,
}) async {
  final e = ledgerEntryOf(pressed, ledger, invoices);
  final docs = await resolveEntryDocs(e, ref.read(entryInvoiceReaderProvider));
  if (!context.mounted) return null;
  if (docs.failed) {
    await _say(
      context,
      titleOf(e.ref),
      EntryWords.invoiceUnreadable(_claimedNumber(e)),
    );
    return null;
  }
  return docs;
}

String _claimedNumber(LedgerEntry e) {
  final claimed = e.invoiceClaim?.number ?? '';
  if (claimed.isNotEmpty) return claimed;
  final related = e.receiptDoc?.relatedNumber ?? '';
  return related.isNotEmpty ? related : e.ref;
}

/// The money applied with Excess Amount to the invoice of every receipt
/// line the void would write, by invoice number; null when one read
/// failed (the plan then refuses, L-1). An entry without a receipt on an
/// invoice costs no read.
Future<Map<String, num>?> _appliedFor(
  LedgerEntry entry,
  Map<String, ShareDocs> shares,
  EntryActionReads reads,
) async {
  final out = <String, num>{};
  for (final t in entry.live) {
    if (t.voucher != VoucherType.receipt) continue;
    final own =
        t.id == entry.pressed.id || entry.kind != EntryKind.combinedReceipt;
    final invoice = own ? entry.invoice : shares[t.id]?.invoice;
    if (invoice == null || out.containsKey(invoice.number)) continue;
    final applied = await reads.appliedPkr(invoice);
    if (applied == null) return null;
    out[invoice.number] = applied;
  }
  return out;
}

/// Decision 2 (23 Dec): a live refund of the entry's cancelled invoice
/// stands in the ledger, so its receipt is not voided.
bool _refundStands(LedgerEntry entry, List<FinTxn> ledger) {
  final invoice = entry.invoice;
  if (invoice == null || invoice.status != 'cancelled') return false;
  return liveRefundOf(ledger, invoice, entry.pressed.debitAccountId) != null;
}

/// The plan's outcome on the screen: nothing for a hidden plan, the words
/// for a refusal, else the confirm and then [write] through the writer
/// under `runGuarded` (a `StateError` from the writer is the sentence to
/// show: nothing was written; a database denial says
/// [EntryWords.denied]). True when the write landed. [working] is called
/// once the question is answered yes; [confirmKey] keys the yes button
/// ([_keyedConfirm]) when a screen's test needs it.
Future<bool> _carryOut(
  BuildContext context,
  WidgetRef ref,
  EntryPlan plan, {
  required Future<void> Function(EntryGo go, LedgerEntryWriter writer) write,
  required String Function(EntryGo go) success,
  Iterable<FinTxn> lines = const [],
  Iterable<InvoiceDoc>? invoices,
  void Function()? working,
  Key? confirmKey,
}) async {
  switch (plan) {
    case EntryHidden():
      return false;
    case EntryRefused():
      await showEntryRefused(
        context,
        plan,
        ref: ref,
        lines: lines,
        invoices: invoices,
      );
      return false;
    case EntryGo():
      final ok = confirmKey == null
          ? await confirmDialog(
              context,
              title: plan.title,
              message: plan.message,
              confirmLabel: plan.confirmLabel,
              destructive: plan.destructive,
              maxWidth: kEntryDialogWidth,
              // The reference on its own line on a phone (SCR-7).
              titleBuilder: entryDialogTitle,
            )
          : await _keyedConfirm(context, plan, confirmKey);
      if (!ok || !context.mounted) return false;
      working?.call();
      final writer = ref.read(ledgerEntryWriterProvider);
      return runGuarded(
        context,
        () => write(plan, writer),
        denied: EntryWords.denied,
        success: success(plan),
      );
  }
}

/// Release 24's confirm with the yes button under [confirmKey]: the same
/// shape as `confirmDialog` (its content scrolls, a long list of lines
/// fits a phone), for the one screen whose test presses the button by key
/// (the Posting Center's `entry-void-confirm`).
Future<bool> _keyedConfirm(
  BuildContext context,
  EntryGo plan,
  Key confirmKey,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: plan.destructive
                  ? cc.error.withValues(alpha: .1)
                  : cc.gold100,
              borderRadius: BorderRadius.circular(AppRadius.xs),
            ),
            child: Icon(
              plan.destructive
                  ? Icons.warning_amber_outlined
                  : Icons.help_outline,
              size: 17,
              color: plan.destructive ? cc.error : cc.gold600,
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(child: entryDialogTitle(plan.title)),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kEntryDialogWidth),
        child: SingleChildScrollView(
          child: Text(plan.message, style: AppType.body()),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: confirmKey,
          style: plan.destructive
              ? FilledButton.styleFrom(backgroundColor: cc.error)
              : FilledButton.styleFrom(
                  backgroundColor: cc.ink800,
                  foregroundColor: cc.onAccent,
                ),
          autofocus: !plan.destructive,
          onPressed: () => Navigator.pop(context, true),
          child: Text(plan.confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// The posted card after a void: L-1's sentence for a receipt whose
/// invoice's Paid moved, or what is off the account; of a payment of several
/// parts the payment once, and then what each of its invoices shows now.
/// Else the activity line. Money that waited for approval was on no account.
String _voidedWords(EntryGo go) {
  final paid = [
    for (final c in go.receipts)
      if (c.invoiceId.isNotEmpty) c,
  ];
  final left = [
    for (final t in go.lines)
      if (t.moneyOnAccount && t.approved) t,
  ];
  final receipts = go.lines.where((t) => t.voucher == VoucherType.receipt);
  if (receipts.length == 1 && paid.length + left.length == 1) {
    return left.isEmpty
        ? EntryWords.receiptVoided(
            _lineOf(go, paid.single).refNo,
            paid.single.invoiceNumber,
            paid.single.paidAfter,
          )
        : EntryWords.onAccountVoided(left.single.refNo, left.single.amountPkr);
  }
  return [
    '${go.activity}.',
    for (final c in paid) EntryWords.nowPaid(c.invoiceNumber, c.paidAfter),
    if (left.isNotEmpty)
      EntryWords.offAccount(
        money2(left.fold<num>(0, (s, t) => s + t.amountPkr)),
      ),
  ].join(' ');
}

String _approvedWords(EntryGo go) => '${go.activity}.';

/// The posted card after an un-void: the activity line, and decision 3's
/// sentence for a receipt voided before the books tracked Paid.
String _unvoidedWords(EntryGo go) => [
  '${go.activity}.',
  for (final c in go.receipts)
    if (c.invoiceId.isNotEmpty && _lineOf(go, c).paidLoweredPkr == null)
      EntryWords.unvoidBeforeTracking(c.invoiceNumber),
].join(' ');

FinTxn _lineOf(EntryGo go, ReceiptPaidChange c) =>
    go.lines.firstWhere((t) => t.id == c.lineId, orElse: () => go.lines.first);

/// Words that stop an action, where the person is looking: release 24's
/// box inside a window, the red bar on a page.
Future<void> _say(BuildContext context, String title, String message) async {
  if (!context.mounted) return;
  if (inWindow(context)) {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('refusal'),
        title: entryDialogTitle(title),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kEntryDialogWidth),
          child: SingleChildScrollView(child: Text(message)),
        ),
        actions: [
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    return;
  }
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(failureBar(message));
}

// ── The edit dialogs (R-6, D8; P9) ──────────────────────────────────────

/// A figure as a person typed it: `95`, `6000.5`, never `95.0`.
String _plainNumber(num v) {
  if (v == v.roundToDouble()) return v.round().toString();
  return money2(v).toString();
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// The words of a save that failed, for the line at the top of the dialog.
String _saveFailure(Object e) => e is StateError
    ? e.message
    : 'Could not save: ${failureText(e, denied: EntryWords.denied)}';

/// Several lines: the narration of the pressed line only, under the
/// "Edit the whole voucher" box (C-5). Save writes `description` alone.
Future<bool> _editNarration(
  BuildContext context,
  WidgetRef ref,
  LedgerEntry entry,
  EditRoute route,
  String from,
) async {
  final old = entry.pressed;
  final narration = TextEditingController(text: old.description);
  String? error;
  var saving = false;
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(route.title),
        content: SizedBox(
          width: dialogWidth(context, kEntryDialogWidth),
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: AppSpace.xs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (error != null) ...[
                  Text(error!, style: AppType.bodySmall(color: cc.error)),
                  const SizedBox(height: AppSpace.sm),
                ],
                _WholeVoucherBox(route.message),
                const SizedBox(height: AppSpace.smd),
                TextField(
                  key: const ValueKey('voucher-edit-narration'),
                  controller: narration,
                  maxLines: null,
                  decoration: InputDecoration(
                    labelText: EntryWords.narrationFieldLabel,
                    // Which one it is: a journal's card and the Recent 10
                    // open this without a line having been pressed.
                    helperText: EntryLinesSection.lineWords(
                      old,
                      entryNamesOf(ref),
                    ).split('\n').first,
                    helperMaxLines: 3,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('voucher-edit-save'),
            onPressed: saving
                ? null
                : () async {
                    setState(() {
                      saving = true;
                      error = null;
                    });
                    try {
                      await ref
                          .read(ledgerEntryWriterProvider)
                          .setDetails(
                            line: old,
                            description: narration.text.trim(),
                            logAs:
                                EntryWords.activityEdited(
                                  old.refNo,
                                  'narration',
                                ) +
                                from,
                          );
                      if (context.mounted) Navigator.pop(context, true);
                    } catch (e) {
                      if (context.mounted) {
                        setState(() {
                          saving = false;
                          error = _saveFailure(e);
                        });
                      }
                    }
                  },
            child: Text(
              saving ? EntryWords.savingLabel : EntryWords.saveNarrationButton,
            ),
          ),
        ],
      ),
    ),
  );
  _disposeLater([narration]);
  if (saved == true && context.mounted) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(EntryWords.narrationSaved(old.refNo))),
    );
  }
  return saved == true;
}

/// One line: date, narration and amount, as today. The date and the
/// narration are saved in place while the amount is unchanged
/// (`setDetails`); a new amount voids the line and posts the linked
/// corrected copy ([_correctLine]). A foreign line is typed in its own
/// currency at the kept rate, and the rupees are shown.
Future<bool> _editOneLine(
  BuildContext context,
  WidgetRef ref,
  LedgerEntry entry,
  EditRoute route,
  List<FinTxn> ledger,
  String from,
) async {
  final old = entry.pressed;
  final foreign = old.isForeign;
  final currency = foreign ? old.currency : 'PKR';
  final newRef = correctionRef(old.refNo, [for (final t in ledger) t.refNo]);
  final narration = TextEditingController(text: old.description);
  final amount = TextEditingController(
    text: _plainNumber(foreign ? old.amountFx : old.amountPkr),
  );
  final scroll = ScrollController();
  var date = old.date;
  String? error;
  var saving = false;
  num? typed() => double.tryParse(amount.text.replaceAll(',', '').trim());

  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        // At the top, which a phone's keyboard may have pushed out of sight.
        void say(String why) {
          setState(() {
            saving = false;
            error = why;
          });
          if (scroll.hasClients) scroll.jumpTo(0);
        }

        final v = typed();
        final correcting = v != null && amountChanged(old, v);

        Future<void> save() async {
          final value = typed();
          if (value == null || value <= 0) {
            return say('Enter an amount above zero.');
          }
          setState(() {
            saving = true;
            error = null;
          });
          final writer = ref.read(ledgerEntryWriterProvider);
          try {
            final String? said;
            if (entrySaveOf(old, value) == EntrySave.details) {
              said = await _saveDetails(
                writer,
                old,
                date: date,
                narration: narration.text.trim(),
                from: from,
              );
            } else {
              // Money an invoice shows as paid stays the money it was
              // (Release 2's W-5, D6): the date and the narration still
              // save.
              if (await refuseIfApplied(context, ref, [old], amount: true)) {
                if (context.mounted) setState(() => saving = false);
                return;
              }
              if (!context.mounted) return;
              said = await _correctLine(
                ref,
                writer,
                old,
                newRef: newRef,
                date: date,
                narration: narration.text.trim(),
                typed: value,
                from: from,
              );
            }
            if (!context.mounted) return;
            if (said != null) {
              ScaffoldMessenger.maybeOf(
                context,
              )?.showSnackBar(SnackBar(content: Text(said)));
            }
            Navigator.pop(context, said != null);
          } catch (e) {
            if (context.mounted) say(_saveFailure(e));
          }
        }

        return AlertDialog(
          title: Text(route.title),
          content: SizedBox(
            width: dialogWidth(context, kEntryDialogWidth),
            child: SingleChildScrollView(
              controller: scroll,
              padding: const EdgeInsets.only(top: AppSpace.xs),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (error != null) ...[
                    Text(error!, style: AppType.bodySmall(color: cc.error)),
                    const SizedBox(height: AppSpace.sm),
                  ],
                  Text(
                    EntryWords.editIntro(old.refNo, newRef),
                    style: AppType.bodySmall(color: cc.textSecondary),
                  ),
                  const SizedBox(height: AppSpace.smd),
                  InkWell(
                    key: const ValueKey('voucher-edit-date'),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: date,
                        firstDate: DateTime(2015),
                        lastDate: DateTime.now().add(const Duration(days: 1)),
                      );
                      if (picked != null) setState(() => date = picked);
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: EntryWords.dateLabel,
                        isDense: true,
                        suffixIcon: Icon(Icons.event_outlined, size: 18),
                      ),
                      child: Text(DateFormat('d MMM yyyy').format(date)),
                    ),
                  ),
                  const SizedBox(height: AppSpace.smd),
                  TextField(
                    key: const ValueKey('voucher-edit-narration'),
                    controller: narration,
                    decoration: const InputDecoration(
                      labelText: EntryWords.narrationLabel,
                    ),
                  ),
                  const SizedBox(height: AppSpace.smd),
                  TextField(
                    key: const ValueKey('voucher-edit-amount'),
                    controller: amount,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: EntryWords.amountLabel(currency),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  if (foreign && v != null) ...[
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      EntryWords.rateKept(
                        currency,
                        old.fxRate,
                        v,
                        money2(v * old.fxRate),
                      ),
                      key: const ValueKey('voucher-edit-rate'),
                      style: AppType.bodySmall(color: cc.textSecondary),
                    ),
                  ],
                  if (correcting && old.reconciled) ...[
                    const SizedBox(height: AppSpace.sm),
                    Text(
                      EntryWords.reconciledCorrect(old.refNo),
                      style: AppType.bodySmall(color: cc.error),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const ValueKey('voucher-edit-save'),
              onPressed: saving ? null : save,
              child: Text(
                saving
                    ? (correcting
                          ? EntryWords.postingLabel
                          : EntryWords.savingLabel)
                    : (correcting
                          ? EntryWords.correctButton
                          : EntryWords.saveButton),
              ),
            ),
          ],
        );
      },
    ),
  );
  _disposeLater([narration, amount, scroll]);
  return saved == true;
}

/// The in-place save of the date and the narration (the amount is
/// unchanged). Answers the posted card's words, or null when nothing
/// differed and nothing was written.
Future<String?> _saveDetails(
  LedgerEntryWriter writer,
  FinTxn old, {
  required DateTime date,
  required String narration,
  required String from,
}) async {
  final dateChanged = !_sameDay(date, old.date);
  final narrationChanged = narration != old.description;
  if (!dateChanged && !narrationChanged) return null;
  final what = dateChanged && narrationChanged
      ? 'date and narration'
      : dateChanged
      ? 'date'
      : 'narration';
  await writer.setDetails(
    line: old,
    date: dateChanged ? date : null,
    description: narration,
    logAs: EntryWords.activityEdited(old.refNo, what) + from,
  );
  return EntryWords.saved(old.refNo);
}

/// The D8 correction (R-6, C4): the copy from [buildCorrection] with the
/// new amount (a foreign line's rupees at the kept rate), approved only
/// when the old line was and the person may approve, the inline
/// attachment carried to the copy's `blob/main`; the writer voids the old
/// line with "Corrected by `<new ref>`" and moves its allocations. The
/// only place this file changes an amount, as the static rig holds.
Future<String> _correctLine(
  WidgetRef ref,
  LedgerEntryWriter writer,
  FinTxn old, {
  required String newRef,
  required DateTime date,
  required String narration,
  required num typed,
  required String from,
}) async {
  final foreign = old.isForeign;
  final newPkr = foreign ? money2(typed * old.fxRate) : money2(typed);
  final copy = buildCorrection(
    old.toMap(),
    oldId: old.id,
    newRef: newRef,
    date: date,
    narration: narration,
    amountPkr: newPkr,
    amountFx: foreign ? typed : 0,
    approved: old.approved && ref.read(finPermsProvider).can('approve'),
    by: ref.read(staffSelfProvider).value?.email ?? '',
  );
  final inline = old.attachmentData ?? '';
  await writer.correct(
    old: old,
    newRef: newRef,
    copy: copy,
    blob: inline.isEmpty ? null : {'data': inline, 'name': old.attachmentName},
    logAs:
        EntryWords.activityCorrected(old.refNo, newRef, old.amountPkr, newPkr) +
        from,
  );
  return EntryWords.corrected(old.refNo, newRef);
}

/// After the dialog's exit animation, or its fields rebuild against
/// disposed controllers.
void _disposeLater(List<ChangeNotifier> owned) {
  Future<void>.delayed(const Duration(milliseconds: 500), () {
    for (final o in owned) {
      o.dispose();
    }
  });
}

/// "Edit the whole voucher" (C-5), above the narration field of a line of
/// several.
class _WholeVoucherBox extends StatelessWidget {
  const _WholeVoucherBox(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('voucher-edit-whole'),
    width: double.infinity,
    padding: const EdgeInsets.all(AppSpace.smd),
    decoration: BoxDecoration(
      color: cc.gold100,
      borderRadius: BorderRadius.circular(AppRadius.xs),
      border: Border.all(color: cc.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          EntryWords.wholeVoucherHeading,
          style: AppType.bodySmall(
            color: cc.textPrimary,
          ).copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: AppSpace.xs),
        Text(message, style: AppType.bodySmall(color: cc.textSecondary)),
      ],
    ),
  );
}
