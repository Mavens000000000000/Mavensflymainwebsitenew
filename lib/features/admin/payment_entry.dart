/// The window of one payment, whole.
///
/// What an agent or a customer hands over once is posted as one entry for
/// each invoice it pays, and what we pay a vendor once as one for each bill.
/// Every list shows it as one line (lib/data/payment_rows.dart), and that line
/// opens here: all of its money, how and when it came, the invoices it went
/// on, and one receipt for the whole of it. It is one entry too
/// (lib/data/ledger_entry.dart): Void takes all of it off in one step, Un-void
/// brings all of it back, and Edit asks which part is wrong. Each part still
/// has its own window, and what Void does there is the same.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/invoice_pdf.dart';
import '../../core/utils/export/pdf_deliver.dart' show runPdfGuarded;
import '../../core/utils/export/voucher_pdf.dart' show printVoucherPdf;
import '../../core/utils/format.dart';
import '../../data/cost_steps.dart' show takenBackWords;
import '../../data/document_vault.dart' show DocLink;
import '../../data/finance_providers.dart';
import '../../data/invoice_costs.dart' show statementServiceOf;
import '../../data/ledger_entry.dart'
    show EntryKind, EntryWords, LedgerEntry, ledgerEntryOf;
import '../../data/models/cms_models.dart'
    show Department, InvoiceDoc, StaffMember, serviceCategoryLabel;
import '../../data/models/finance_models.dart';
import '../../data/payment_rows.dart';
import '../../data/repositories.dart' show paymentSettingsProvider;
import 'admin_finance.dart'
    show
        editVoucherEntry,
        showVoucherDetail,
        unvoidVoucherEntry,
        voidVoucherEntry;
import 'admin_providers.dart';
import 'combined_receipt_dialog.dart' show receiptPaper;
import 'documents/document_widgets.dart' show DocumentsIconButton;
import 'finance_statement.dart'
    show showLedgerEntry, statementBalanceAfter, statementInvoiceNo;
import 'ledger_entry_actions.dart'
    show staffNameOf, unvoidHiddenReason, unvoidHiddenReasonText, voidedByRows;
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart' show StatusChip;
import 'widgets/payment_tags.dart';

/// What a part of a payment was for, by number: the invoice a receipt is on,
/// the bill a payment to a vendor settles, as its own words name it. '' when
/// it is on none, or names none.
String paidNumberOf(FinTxn t, Map<String, InvoiceDoc> invoiceByNumber) {
  if (t.moneyOnAccount) return '';
  if (t.voucher == VoucherType.payment) return billPaidBy(t);
  return statementInvoiceNo(t, invoiceByNumber);
}

/// The tags of [row] ([paymentTags]): the invoices, or a vendor's bills, that
/// this money went on. None for what is no payment, and none for a payment
/// typed by hand that says nothing of an invoice.
List<PaymentTag> tagsOfPayment(
  LedgerRow row,
  Map<String, InvoiceDoc> invoiceByNumber,
) => _tellsWhere(row, invoiceByNumber)
    ? paymentTags(row, invoiceOf: (t) => paidNumberOf(t, invoiceByNumber))
    : const [];

/// How much of each of [tagsOfPayment] came in the payment's own currency.
List<num> tagsFxOfPayment(
  LedgerRow row,
  Map<String, InvoiceDoc> invoiceByNumber,
) => row.first.isForeign && _tellsWhere(row, invoiceByNumber)
    ? paymentTagsFx(row, invoiceOf: (t) => paidNumberOf(t, invoiceByNumber))
    : const [];

bool _tellsWhere(LedgerRow row, Map<String, InvoiceDoc> byNumber) {
  final t = row.first;
  if (t.voucher != VoucherType.receipt && t.voucher != VoucherType.payment) {
    return false;
  }
  return row.isShared ||
      t.moneyOnAccount ||
      t.invoiceAllocations.isNotEmpty ||
      paidNumberOf(t, byNumber).isNotEmpty;
}

/// The services that the money of [row] was for, each once: `Umrah / Hajj ·
/// Ticketing`.
String servicesOfPayment(LedgerRow row) => {
  for (final t in row.txns)
    statementServiceOf(t, t.dept == null ? '' : serviceCategoryLabel(t.dept)),
}.where((s) => s.isNotEmpty).join(' · ');

/// Opens one line of a list, whole: a payment of several parts in its own
/// window, any other entry in the window it always had ([showLedgerEntry]).
/// Answers false when there is no window for it (an entry of no account, a
/// plain expense): the list then keeps its own detail. [from] is what the
/// activity log says of the list a void was made from; [balance] is what the
/// customer, the agent or the vendor owes or is owed beside the line that was
/// pressed, where the list has it: the window says the same.
bool showPaymentEntry(
  BuildContext context,
  WidgetRef ref,
  LedgerRow row, {
  String from = '',
  num? balance,
}) {
  if (!row.isShared) {
    return showLedgerEntry(context, ref, row.first, balance: balance);
  }
  showDialog<void>(
    context: context,
    builder: (_) => _PaymentEntryDialog(row, from: from, balance: balance),
  );
  return true;
}

/// Edit of a payment, from its window or from its line in a list. Each part
/// stands in the books by itself, with an amount of its own, so a payment of
/// several asks which one is wrong; the editor of that part does the rest
/// (`editEntry`). Never a part of its own choice.
Future<void> editPaymentEntry(
  BuildContext context,
  WidgetRef ref,
  LedgerRow row, {
  String from = '',
}) async {
  final parts = [
    for (final t in row.txns)
      if (!t.voided) t,
  ];
  if (parts.isEmpty) return;
  final byNumber = {
    for (final d in ref.read(invoicesProvider).value ?? const <InvoiceDoc>[])
      if (d.kind == 'invoice') d.number: d,
  };
  final part = parts.length == 1
      ? parts.single
      : await showDialog<FinTxn>(
          context: context,
          builder: (_) => _WhichPart(row.number, parts, byNumber),
        );
  if (part == null || !context.mounted) return;
  await editVoucherEntry(context, ref, part, from: from);
}

/// Opens the invoice, or the vendor's bill, that a payment went on: the entry
/// of that number, whole, as a press on its own line does. The document alone
/// when the ledger has no such entry.
void openPaidNumber(BuildContext context, WidgetRef ref, String number) {
  final entries = [
    for (final t in ref.read(finTxnsProvider).value ?? const <FinTxn>[])
      if (t.refNo == number &&
          (t.voucher == VoucherType.sale || t.voucher == VoucherType.bill))
        t,
  ];
  // The one that stands before one that was voided.
  final entry =
      entries.where((t) => !t.voided).firstOrNull ?? entries.firstOrNull;
  if (entry != null && showLedgerEntry(context, ref, entry)) return;
  final doc = (ref.read(invoicesProvider).value ?? const <InvoiceDoc>[])
      .where((d) => d.number == number)
      .firstOrNull;
  if (doc != null) {
    runPdfGuarded(
      () => previewInvoicePdf(
        doc,
        bankDetails: ref.read(paymentSettingsProvider).value,
        docSettings: ref.read(docSettingsProvider).value,
      ),
      label: 'PDF for $number',
    );
    return;
  }
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('$number is not in the ledger any more.')),
  );
}

/// The one receipt for all of [row], as Receive payment prints it after
/// posting: a line for each invoice, and one for what stays on the account. It
/// is the paper every part of the payment has ([receiptPaper]), and says VOID
/// when the payment was voided.
///
/// [docs] is what the screens hold, the newest papers only, [ledger] the
/// entries. A part whose own receipt is not among them is written from its
/// entry, so that the paper always comes to the money of the payment.
InvoiceDoc receiptOfPayment(
  LedgerRow row,
  Iterable<InvoiceDoc> docs, {
  Party? party,
  Iterable<FinTxn> ledger = const [],
}) {
  final numbers = {for (final t in row.txns) t.refNo};
  final own = docs
      .where((d) => d.kind == 'receipt' && numbers.contains(d.number))
      .firstOrNull;
  return receiptPaper(
    own ??
        _paperFromEntry(row, party, {
          for (final d in docs)
            if (d.kind == 'invoice') d.number: d,
        }),
    docs,
    ledger: ledger.isEmpty ? row.txns : ledger,
  );
}

/// The receipt of the first part of [row], from its entry, when the screens
/// hold no paper of the payment at all.
InvoiceDoc _paperFromEntry(
  LedgerRow row,
  Party? party,
  Map<String, InvoiceDoc> invoices,
) {
  final t = row.first;
  final said = paymentFacts(t.narration);
  return InvoiceDoc(
    number: t.refNo,
    kind: 'receipt',
    partyType: party?.isAgent ?? false ? 'b2b' : 'b2c',
    customerName: party?.name ?? '',
    phone: party?.phone ?? '',
    email: party?.email ?? '',
    dept: t.dept ?? Department.accounts.id,
    items: const [],
    currency: t.currency,
    fxRate: t.isForeign ? '${t.fxRate}' : '',
    totalFx: t.isForeign ? t.amountFx : 0,
    paidPkr: t.amountPkr,
    status: t.voided ? 'cancelled' : 'paid',
    notes: said.reference.isEmpty ? '' : 'Ref: ${said.reference}',
    payerName: said.payer,
    createdBy: t.createdBy,
    createdAt: t.createdAt,
    paidAt: t.date,
    paymentMethod: said.method,
    relatedNumber: paidNumberOf(t, invoices),
    receiptGroup: row.number,
    onAccount: t.onAccount,
    offInvoice: t.offInvoice,
  );
}

/// The one voucher for all of a payment to a vendor.
FinTxn voucherOfPayment(LedgerRow row) => FinTxn.fromMap('', {
  ...row.first.toMap(),
  'refNo': row.number,
  'amountPkr': row.amountPkr,
  if (row.first.isForeign) ...{'amountFx': row.amountFx, 'fxRate': row.fxRate},
  'description': paymentWords(row),
});

/// The paper of all of [row], from a list, without its window: the one receipt
/// for money received, the one voucher for money paid to a vendor.
void printPaymentEntry(WidgetRef ref, LedgerRow row) {
  final first = row.first;
  final party = (ref.read(partiesProvider).value ?? const <Party>[])
      .where((p) => p.id == first.partyId)
      .firstOrNull;
  final docs = ref.read(invoicesProvider).value ?? const <InvoiceDoc>[];
  if (first.voucher != VoucherType.payment) {
    runPdfGuarded(
      () => previewInvoicePdf(
        receiptOfPayment(
          row,
          docs,
          party: party,
          ledger: ref.read(finTxnsProvider).value ?? const [],
        ),
        bankDetails: ref.read(paymentSettingsProvider).value,
        docSettings: ref.read(docSettingsProvider).value,
      ),
      label: 'PDF for ${row.number}',
    );
    return;
  }
  final accounts = {
    for (final a in ref.read(finAccountsProvider).value ?? const <FinAccount>[])
      a.id: a.name,
  };
  final byNumber = {
    for (final d in docs)
      if (d.kind == 'invoice') d.number: d,
  };
  final whole = wholeOfEntry(
    row,
    ledgerEntryOf(first, ref.read(finTxnsProvider).value ?? const [], docs),
  );
  runPdfGuarded(
    () => printVoucherPdf(
      txn: voucherOfPayment(row),
      debitAccount: accounts[first.debitAccountId] ?? first.debitAccountId,
      creditAccount: accounts[first.creditAccountId] ?? first.creditAccountId,
      partyName: party?.name,
      details: [
        for (final t in tagsOfPayment(row, byNumber)) paymentTagText(t),
        if (whole != null) partOfPayment(whole),
      ],
    ),
    label: 'voucher PDF',
  );
}

/// All that counts of the payment [row] is only a part of, from the [entry] it
/// belongs to; null when the line is all of it, or does not count itself.
LedgerRow? wholeOfEntry(LedgerRow row, LedgerEntry entry) {
  if (!isLiveTxn(row.first)) return null;
  final counts = [
    for (final t in entry.lines)
      if (t.voucher == row.first.voucher && isLiveTxn(t)) t,
  ];
  return counts.length > row.txns.length ? LedgerRow(counts) : null;
}

/// Said wherever a part of a payment stands as a line of its own, in the words
/// of the statement and its paper.
String partOfPayment(LedgerRow whole) =>
    'Part of a payment of ${rs(whole.amountPkr)}';

class _PaymentEntryDialog extends ConsumerWidget {
  const _PaymentEntryDialog(this.opened, {this.from = '', this.balance});

  /// The payment as it stood when its line was pressed, and the balance beside
  /// that line where its list has one.
  final LedgerRow opened;
  final num? balance;
  final String from;

  /// Whether [row] is still the payment that was opened, to the rupee and the
  /// day: then [balance] holds.
  bool _asOpened(LedgerRow row) =>
      row.txns.length == opened.txns.length &&
      row.amountPkr == opened.amountPkr &&
      row.first.date == opened.first.date &&
      isLiveTxn(row.first) == isLiveTxn(opened.first);

  /// The payment as the ledger has it now: a part that was corrected, voided
  /// or deleted from its own window since is out of it, as it is out of the
  /// line of the list ([ledgerRows]).
  ///
  /// Void in part it had two lines there, and this window is opened from one
  /// of them: once Void or Un-void did the rest, all of it is one line again.
  LedgerRow _now(List<FinTxn> ledger, List<InvoiceDoc> docs) {
    final ids = {for (final t in opened.txns) t.id};
    String place(FinTxn t) =>
        '${t.partyId}|${t.debitAccountId}|${t.creditAccountId}';
    final places = {for (final t in opened.txns) place(t)};
    final there = ledger.where((t) => ids.contains(t.id)).firstOrNull;
    final all = {
      ...ids,
      if (there != null)
        for (final t in ledgerEntryOf(there, ledger, docs).lines)
          if (places.contains(place(t))) t.id,
    };
    final rows = [
      for (final r in ledgerRows(
        [
          for (final t in ledger)
            if (all.contains(t.id)) t,
        ],
        byParty: false,
        onPaper: paymentNumbersOnPaper(docs),
      ))
        if (r.txns.any((t) => ids.contains(t.id))) r,
    ];
    if (rows.isEmpty) return opened;
    // What still counts before what was voided, then the larger part.
    rows.sort((a, b) {
      if (a.first.voided != b.first.voided) return a.first.voided ? 1 : -1;
      return b.txns.length.compareTo(a.txns.length);
    });
    return rows.first;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledger = ref.watch(finTxnsProvider).value ?? const <FinTxn>[];
    final docs = ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[];
    final row = _now(ledger, docs);
    final first = row.first;
    final vendor = first.voucher == VoucherType.payment;
    final parties = {
      for (final p in ref.watch(partiesProvider).value ?? const <Party>[])
        p.id: p,
    };
    final party = parties[first.partyId];
    final accounts = {
      for (final a
          in ref.watch(finAccountsProvider).value ?? const <FinAccount>[])
        a.id: a.name,
    };
    final byNumber = {
      for (final d in docs)
        if (d.kind == 'invoice') d.number: d,
    };
    final me = ref.watch(staffSelfProvider).value;
    final canEdit = canEditStatementEntries(
      isCeo: me?.department == Department.superAdmin,
      worksAccounts: me?.worksAccounts ?? false,
      staffRole: me?.role ?? '',
      finance: ref.watch(finPermsProvider),
    );
    final day = DateFormat('d MMM yyyy');
    final said = paymentFacts(paymentWords(row));
    final into = moneyAccountOf(first);
    final tags = tagsOfPayment(row, byNumber);
    final what = vendor ? 'bill' : 'invoice';
    final numbers = tags.where((t) => t.number.isNotEmpty).length;
    final several = {for (final t in opened.txns) t.partyId}.length > 1;
    final there = {for (final t in ledger) t.id: t};
    // The payment as one entry: what Void takes off, Un-void brings back. A
    // part of it that is not in this line of the list stands here all the
    // same, with the reason.
    final entry = ledgerEntryOf(first, ledger, docs);
    final here = {for (final t in row.txns) t.id};
    final gone = {
      for (final t in [...entry.lines, ...opened.txns])
        if (t.voucher == first.voucher && !here.contains(t.id)) t.id: t,
    }.values.toList();
    // What it is a part of, when not all of the payment is on this line: the
    // bank's paper and the receipt say the whole sum.
    final whole = wholeOfEntry(row, entry);
    final mayVoid = canEdit || ref.watch(finPermsProvider).can('void');
    // Void in part: each of the two lines it has in a list opens here, says so
    // and has the buttons for the rest of it.
    final half = entry.halfVoided;
    final dead = first.voided
        ? first
        : half
        ? entry.personVoided.first
        : null;
    final voided = dead == null ? null : ledgerEntryOf(dead, ledger, docs);
    final unvoidHidden = voided == null ? null : unvoidHiddenReason(voided);
    final canUnvoid = voided != null && canEdit && unvoidHidden == null;
    // What the account comes to after the whole payment.
    final after = several || party == null || !isLiveTxn(first)
        ? null
        : _asOpened(row) && balance != null
        ? balance
        : statementBalanceAfter(party, ledger, first, papers: docs);
    final bank = ref.watch(paymentSettingsProvider).value;
    final settings = ref.watch(docSettingsProvider).value;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final kind = Wrap(
      spacing: AppSpace.sm,
      runSpacing: AppSpace.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: cc.ink100,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Text(
            party == null
                ? first.voucher.label
                : statementVoucherLabel(party, first),
            style: AppType.bodySmall(
              color: cc.ink800,
            ).copyWith(fontWeight: FontWeight.w700, fontSize: 11),
          ),
        ),
        // In the heading, which stays where the rest is scrolled.
        if (first.voided) const StatusChip.cancelled('VOID'),
      ],
    );

    return AlertDialog(
      key: const ValueKey('payment-entry-dialog'),
      title: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // A number stands in one piece, on a phone on its own line.
                Wrap(
                  spacing: AppSpace.xs2,
                  children: [
                    Text('Payment', style: AppType.h2Page()),
                    _whole(row.number, AppType.h2Page()),
                  ],
                ),
                Text(
                  [
                    if (party != null && !several) party.name,
                    day.format(first.date),
                    if (!mayVoid) 'View only',
                  ].join('  ·  '),
                  style: AppType.bodySmall(color: cc.textSecondary),
                ),
                if (narrow) ...[const SizedBox(height: AppSpace.sm), kind],
              ],
            ),
          ),
          if (!narrow) kind,
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 720),
        child: _BackToTop(
          when: first.voided,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                rs(row.amountPkr),
                key: const ValueKey('payment-entry-amount'),
                style: AppType.h2Page().copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                [
                  '${first.voided ? 'Voided. ' : ''}'
                      '${whole == null ? 'One payment' : '${partOfPayment(whole)},'}',
                  if (said.method.isNotEmpty) 'by ${said.method}',
                  if (numbers > 0)
                    'on $numbers $what${numbers == 1 ? '' : 's'}',
                  if (tags.length > numbers)
                    '${numbers > 0 ? 'and ' : ''}on account',
                ].join(' '),
                style: AppType.bodySmall(color: cc.textSecondary),
              ),
              if (voided != null)
                _voidBox(ref, voided, mayVoid: mayVoid, canUnvoid: canUnvoid),
              _section('WHAT IT IS FOR'),
              for (final (i, t) in row.txns.indexed)
                _part(
                  context,
                  ref,
                  i,
                  t,
                  tagsOfPayment(LedgerRow([t]), byNumber),
                  canEdit: canEdit,
                  ledger: ledger,
                  account: parties[t.partyId]?.name ?? '',
                  several: several,
                ),
              for (final (i, t) in gone.indexed)
                _part(
                  context,
                  ref,
                  row.txns.length + i,
                  there[t.id] ?? t,
                  tagsOfPayment(LedgerRow([there[t.id] ?? t]), byNumber),
                  canEdit: canEdit,
                  ledger: ledger,
                  account: parties[t.partyId]?.name ?? '',
                  out: _whyNotHere(there[t.id], first, parties),
                ),
              _section('PAYMENT'),
              DetailRow('Number', row.number),
              DetailRow('Date', day.format(first.date)),
              if (party != null && !several) ...[
                DetailRow(
                  vendor ? 'Paid to' : 'Received from',
                  '${party.name}'
                  '${party.code.isEmpty ? '' : ' · ${party.code}'}'
                  ' · ${party.type}',
                ),
                if (party.phone.isNotEmpty)
                  DetailRow('Account phone', party.phone),
              ],
              DetailRow('Method', said.method),
              DetailRow('Reference', said.reference),
              DetailRow('Paid by', said.payer),
              // Every service the payment was for: the line has not always the
              // room for all of them.
              DetailRow('Service', servicesOfPayment(row)),
              DetailRow(
                vendor ? 'Paid from' : 'Received into',
                accounts[into] ?? into,
              ),
              DetailRow('Amount', rs(row.amountPkr)),
              if (first.isForeign)
                DetailRow(
                  'In ${first.currency}',
                  '${first.currency} ${money(row.amountFx)} '
                      'at ${rateText(row.fxRate)} = ${rs(row.amountPkr)}',
                ),
              if (after != null) DetailRow('Balance after', rs(after)),
              DetailRow(
                'Status',
                first.voided
                    ? 'Voided'
                    : !first.approved
                    ? 'Pending approval'
                    : row.reconciled
                    ? 'Approved · Reconciled'
                    : 'Approved',
              ),
              DetailRow('Entered by', first.createdBy),
              if (first.createdAt != null)
                DetailRow(
                  'Entered on',
                  EntryWords.enteredOn(first.createdAt!),
                ),
              DetailRow('Narration', paymentWords(row)),
            ],
          ),
        ),
      ),
      actions: [
        // ONE Wrap, as in the window of a statement's entry: on a phone the
        // buttons stood one under the other and left the payment no height.
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: dialogWidth(context, 720)),
          child: Wrap(
            key: const ValueKey('payment-entry-actions'),
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
              // The two doors of an entry (Release 3), for the whole payment. Off
              // until the ledger is there: an entry is never judged by one part.
              if ((!first.voided || half) && mayVoid)
                _Door(
                  key: const ValueKey('payment-entry-void'),
                  icon: Icons.block_outlined,
                  label: EntryWords.voidPaymentButton,
                  busy: 'Voiding…',
                  color: cc.error,
                  run: ledger.isEmpty
                      ? null
                      : (working) => voidVoucherEntry(
                          context,
                          ref,
                          first.voided ? entry.live.first : first,
                          from: from,
                          working: working,
                        ),
                ),
              if (canUnvoid)
                _Door(
                  key: const ValueKey('payment-entry-unvoid'),
                  icon: Icons.restore_outlined,
                  label: EntryWords.unvoidPaymentButton,
                  run: ledger.isEmpty
                      ? null
                      : (_) => unvoidVoucherEntry(
                          context,
                          ref,
                          voided.pressed,
                          from: from,
                        ),
                ),
              if (!first.voided && canEdit)
                _Door(
                  key: const ValueKey('payment-entry-edit'),
                  icon: Icons.edit_outlined,
                  label: EntryWords.editPaymentButton,
                  run: ledger.isEmpty
                      ? null
                      : (_) => editPaymentEntry(context, ref, row, from: from),
                ),
              if (vendor)
                FilledButton.icon(
                  key: const ValueKey('payment-entry-download'),
                  icon: const Icon(Icons.download_outlined, size: 16),
                  label: const Text('Download voucher'),
                  onPressed: () => runPdfGuarded(
                    () => printVoucherPdf(
                      txn: voucherOfPayment(row),
                      debitAccount:
                          accounts[first.debitAccountId] ??
                          first.debitAccountId,
                      creditAccount:
                          accounts[first.creditAccountId] ??
                          first.creditAccountId,
                      partyName: party?.name,
                      details: [
                        for (final t in tags) paymentTagText(t),
                        if (whole != null) partOfPayment(whole),
                      ],
                    ),
                    label: 'voucher PDF',
                  ),
                )
              else ...[
                OutlinedButton.icon(
                  key: const ValueKey('payment-entry-print'),
                  icon: const Icon(Icons.print_outlined, size: 16),
                  label: const Text('Print receipt'),
                  onPressed: () => runPdfGuarded(
                    () => previewInvoicePdf(
                      receiptOfPayment(row, docs, party: party, ledger: ledger),
                      bankDetails: bank,
                      docSettings: settings,
                    ),
                    label: 'PDF for ${row.number}',
                  ),
                ),
                FilledButton.icon(
                  key: const ValueKey('payment-entry-download'),
                  icon: const Icon(Icons.download_outlined, size: 16),
                  label: const Text('Download receipt'),
                  onPressed: () => runPdfGuarded(
                    () => printInvoicePdf(
                      receiptOfPayment(row, docs, party: party, ledger: ledger),
                      bankDetails: bank,
                      docSettings: settings,
                    ),
                    label: 'PDF for ${row.number}',
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// That the payment is void, or how much of it, who voided it and when, and
  /// why it cannot be brought back where it cannot. [entry] is that of a part
  /// that is void.
  Widget _voidBox(
    WidgetRef ref,
    LedgerEntry entry, {
    required bool mayVoid,
    required bool canUnvoid,
  }) {
    final t = entry.pressed;
    final style = AppType.bodySmall(color: cc.error);
    // (The exchange line of a payment in riyals is no part of it.)
    bool part(FinTxn x) => x.voucher == t.voucher;
    return Container(
      key: const ValueKey('payment-entry-void-box'),
      width: double.infinity,
      margin: const EdgeInsets.only(top: AppSpace.sm),
      padding: const EdgeInsets.all(AppSpace.smd),
      decoration: BoxDecoration(
        color: cc.error.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.error.withValues(alpha: .35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            entry.halfVoided
                ? EntryWords.paymentHalfVoid(
                    entry.personVoided.where(part).length,
                    [...entry.personVoided, ...entry.live].where(part).length,
                    mayVoid: mayVoid,
                    canUnvoid: canUnvoid,
                  )
                : EntryWords.paymentIsVoid(canUnvoid: canUnvoid),
            style: style.copyWith(fontWeight: FontWeight.w600),
          ),
          ...voidedByRows(
            t,
            nameOf: staffNameOf(
              t.voidedBy.isEmpty
                  ? const <StaffMember>[]
                  : ref.watch(staffListProvider).value ?? const <StaffMember>[],
            ),
            style: style,
          ),
          unvoidHiddenReasonText(entry, style: style) ??
              (canUnvoid
                  ? const SizedBox.shrink()
                  : Text(EntryWords.whoUnvoids, style: style)),
        ],
      ),
    );
  }

  /// Why a part of the payment is not in this line of the list. [now] is the
  /// part as the ledger has it, null when it was deleted.
  static String _whyNotHere(
    FinTxn? now,
    FinTxn first,
    Map<String, Party> parties,
  ) => switch (now) {
    null => 'Deleted. Not in this payment any more.',
    FinTxn(voided: true) => 'Voided. Not in this payment.',
    _ when first.voided => 'Not voided. It counts, with a line of its own.',
    _ when now.partyId != first.partyId =>
      'On the account of ${parties[now.partyId]?.name ?? 'somebody else'}, '
          'with a line of its own there.',
    _ when !now.approved && first.approved =>
      'Waits for approval, with a line of its own until then.',
    _ => 'Corrected. It has a line of its own now.',
  };

  /// One part: the invoice and its money, a button that opens the invoice, its
  /// receipt's files, and one that opens the part's own entry. [out] says why a
  /// part is not in the payment any more; [account] is whose account it is on,
  /// said where the parts of one deposit are on [several].
  Widget _part(
    BuildContext context,
    WidgetRef ref,
    int i,
    FinTxn t,
    List<PaymentTag> tags, {
    required bool canEdit,
    required List<FinTxn> ledger,
    String account = '',
    bool several = false,
    String out = '',
  }) {
    final vendor = t.voucher == VoucherType.payment;
    final numbers = [
      for (final x in tags)
        if (x.number.isNotEmpty) x.number,
    ];
    final faded = out.isNotEmpty;
    final style = AppType.bodySmall(
      color: faded ? cc.textTertiary : cc.textPrimary,
    ).copyWith(fontWeight: FontWeight.w700);
    final amount = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          rs(t.amountPkr),
          softWrap: false,
          style: style.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
            decoration: faded ? TextDecoration.lineThrough : null,
          ),
        ),
        // What the invoice was settled with: its rupees stand at another rate.
        if (t.isForeign)
          Text(
            '${t.currency} ${money(t.amountFx)}',
            softWrap: false,
            style: AppType.bodySmall(
              color: cc.textSecondary,
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
      ],
    );
    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          tags.isEmpty
              ? t.refNo
              : paymentTagsInShort(tags, what: vendor ? 'bill' : 'invoice'),
          style: style,
        ),
        // A vendor's parts all have the number of the payment.
        if (!vendor && t.refNo != opened.number)
          _whole(
            'Receipt ${t.refNo}',
            AppType.bodySmall(color: cc.textSecondary),
          ),
        for (final s in [
          if (several && account.isNotEmpty) account,
          // Void, it counts nowhere and can be put on none.
          if (numbers.isEmpty && !faded && !vendor && !t.voided)
            'On no invoice yet. Excess Amount puts it on one.',
          if (out.isNotEmpty) out,
          if (vendor)
            for (final n in numbers)
              if (takenBackWords(n, ledger) case final s when s.isNotEmpty) s,
        ])
          Text(s, style: AppType.bodySmall(color: cc.textSecondary)),
        if (tags.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xs),
            child: PaymentTags(
              tags,
              onOpen: (number) => openPaidNumber(context, ref, number),
            ),
          ),
      ],
    );
    final buttons = Wrap(
      spacing: AppSpace.xs,
      alignment: WrapAlignment.end,
      children: [
        if (numbers.length == 1)
          TextButton.icon(
            key: ValueKey('payment-part-invoice-$i'),
            icon: const Icon(Icons.receipt_long_outlined, size: 16),
            label: Text(vendor ? 'Open bill' : 'Open invoice'),
            onPressed: () => openPaidNumber(context, ref, numbers.single),
          ),
        // The files that were put on this part's own receipt.
        if (!vendor)
          DocumentsIconButton(
            link: DocLink('receipt', t.refNo, '${t.refNo} · $account'),
            category: 'receipt',
            title: 'Files · ${t.refNo}',
            partyId: t.partyId ?? '',
            partyName: account,
          ),
        TextButton.icon(
          key: ValueKey('payment-part-entry-$i'),
          icon: const Icon(Icons.open_in_new_outlined, size: 16),
          label: Text(
            canEdit && !t.voided ? 'Open / edit entry' : 'Open entry',
          ),
          // Of no account any more, it opens as a voucher.
          onPressed: () {
            if (showLedgerEntry(context, ref, t)) return;
            showVoucherDetail(context, t);
          },
        ),
      ],
    );
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return Container(
      key: ValueKey('payment-part-$i'),
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: cc.line)),
      ),
      child: narrow
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: name),
                    const SizedBox(width: AppSpace.sm),
                    amount,
                  ],
                ),
                Align(alignment: Alignment.centerRight, child: buttons),
              ],
            )
          : Row(
              children: [
                Expanded(child: name),
                const SizedBox(width: AppSpace.sm),
                amount,
                const SizedBox(width: AppSpace.sm),
                buttons,
              ],
            ),
    );
  }
}

/// What scrolls in the window, back at its top once [when] comes true: who had
/// scrolled down to press Void saw the pressed button change and nothing else,
/// the red box above it out of sight.
class _BackToTop extends StatefulWidget {
  const _BackToTop({required this.when, required this.child});

  final bool when;
  final Widget child;

  @override
  State<_BackToTop> createState() => _BackToTopState();
}

class _BackToTopState extends State<_BackToTop> {
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(_BackToTop old) {
    super.didUpdateWidget(old);
    if (widget.when && !old.when && _scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SingleChildScrollView(controller: _scroll, child: widget.child);
}

/// A button of the window that is off while it works: a second press on a slow
/// line asked the question twice and could void twice. [busy] is what it says
/// once the question was answered; [run] null leaves it off.
class _Door extends StatefulWidget {
  const _Door({
    super.key,
    required this.icon,
    required this.label,
    required this.run,
    this.busy = '',
    this.color,
  });

  final IconData icon;
  final String label;
  final String busy;
  final Color? color;
  final Future<void> Function(VoidCallback working)? run;

  @override
  State<_Door> createState() => _DoorState();
}

class _DoorState extends State<_Door> {
  bool _off = false;
  bool _working = false;

  Future<void> _press() async {
    if (_off) return;
    setState(() => _off = true);
    try {
      await widget.run!(() {
        if (mounted) setState(() => _working = true);
      });
    } finally {
      if (mounted) {
        setState(() {
          _off = false;
          _working = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: Icon(widget.icon, size: 16, color: widget.color),
    label: Text(
      _working && widget.busy.isNotEmpty ? widget.busy : widget.label,
      style: widget.color == null ? null : TextStyle(color: widget.color),
    ),
    onPressed: _off || widget.run == null ? null : _press,
  );
}

/// Asked before Edit: which part of the payment is wrong.
class _WhichPart extends StatelessWidget {
  const _WhichPart(this.number, this.parts, this.byNumber);

  final String number;
  final List<FinTxn> parts;
  final Map<String, InvoiceDoc> byNumber;

  @override
  Widget build(BuildContext context) {
    final vendor = parts.first.voucher == VoucherType.payment;
    return AlertDialog(
      key: const ValueKey('payment-edit-which'),
      title: Wrap(
        spacing: AppSpace.xs2,
        children: [
          Text(EntryWords.editPaymentButton, style: AppType.h2Page()),
          _whole(number, AppType.h2Page()),
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 460),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                EntryWords.editWhich(
                  vendor ? EntryKind.vendorPayment : EntryKind.combinedReceipt,
                ),
                style: AppType.bodySmall(color: cc.textSecondary),
              ),
              const SizedBox(height: AppSpace.smd),
              for (final (i, t) in parts.indexed)
                InkWell(
                  key: ValueKey('payment-edit-part-$i'),
                  onTap: () => Navigator.pop(context, t),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: cc.line)),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 16, color: cc.ink600),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: _whole(
                            _nameOf(t, vendor: vendor),
                            AppType.bodySmall(
                              color: cc.textPrimary,
                            ).copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Text(
                          rs(t.amountPkr),
                          softWrap: false,
                          style: AppType.bodySmall(color: cc.textPrimary)
                              .copyWith(
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  String _nameOf(FinTxn t, {required bool vendor}) {
    final number = paidNumberOf(t, byNumber);
    return number.isNotEmpty
        ? number
        : t.moneyOnAccount
        ? 'On account'
        : t.refNo;
  }
}

/// A number in one piece, in smaller letters where its line is short.
Widget _whole(String number, TextStyle style) => FittedBox(
  fit: BoxFit.scaleDown,
  alignment: Alignment.centerLeft,
  child: Text(number, softWrap: false, style: style),
);

Widget _section(String label) => Padding(
  padding: const EdgeInsets.only(top: AppSpace.lg, bottom: AppSpace.sm),
  child: Text(label, style: AppType.eyebrow(color: cc.textTertiary)),
);
