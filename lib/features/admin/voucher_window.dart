/// The Voucher window, and what each voucher of the register can do.
///
/// The owner, 19 Dec: "There is no option to edit it. There is no option
/// to share this. There is no option to download this. There is no
/// option to open, no option to view." Each row of the register carried
/// five small unlabelled icons, squeezed to fit, and tapping a voucher
/// did nothing.
///
/// Now a tap on a row or card, or its View button, opens the voucher in
/// a window (full screen on a phone, like the file viewer): every fact
/// the voucher holds, and labelled buttons to Open, Download and Share
/// its PDF (the approved proforma, voucher_pdf.dart), Edit it, see its
/// Files, Approve it and Void it. A row keeps View in sight and puts the
/// rest in a More menu.
///
/// ── EDIT, THE WAY AN ACCOUNTANT CORRECTS A VOUCHER ─────────────────────
///
/// - Not approved yet, made by hand in the register: it is changed in
///   place, in the same voucher form, and stays pending. Same document,
///   same number.
/// - Approved (posted): its narration and attachment can be corrected in
///   place. Money is never changed in place: the voucher is voided (kept
///   for the audit trail) and a corrected copy is posted, the two linked
///   (`corrects` on the copy, `correctedBy` on the original).
/// - Entries another screen owns (an invoice's sale, receipts and cost
///   bills, vendor payments, exchange differences, notes, refunds,
///   compound journals, Posting Center entries) are not edited here:
///   Edit says where they are changed, and opens it when it can.
/// - A void voucher is never edited.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/app_messenger.dart';
import '../../core/utils/format.dart' show MoneyFormat;
import '../../core/utils/export/file_ready_sheet.dart' show savesThroughSheet;
import '../../core/utils/export/pdf_deliver.dart';
import '../../core/utils/export/voucher_pdf.dart';
import '../../data/document_vault.dart' show DocLink;
import '../../data/finance_providers.dart';
import '../../data/invoice_costs.dart' show kCostServices;
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import '../../data/vendor_payables.dart' show voidsWith;
import '../../data/voucher_party.dart' show isPartyAccount;
import 'admin_finance.dart'
    show
        showVoucherCorrection,
        showVoucherEditor,
        viewVoucherAttachment,
        voucherDetailLines;
import 'admin_invoices.dart' show kInvoiceCategories, showInvoiceEditor;
import 'admin_providers.dart';
import 'documents/document_widgets.dart' show showDocumentsFor;
import 'invoice_costs_dialog.dart' show showInvoiceCosts;
import 'receipt_edit_dialog.dart' show showReceiptEditor;
import 'vendor_payment_dialog.dart'
    show showVendorPayment, voucherVoidWriterProvider;
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart' show StatusChip;
import 'widgets/entry_shell.dart';

final _day = DateFormat('d MMM y');
final _stamp = DateFormat('d MMM y, HH:mm');

// ---------------------------------------------------------------------------
// Where an entry is changed
// ---------------------------------------------------------------------------

/// Which screen owns a voucher: the register itself, or another one.
enum VoucherHome {
  register,
  invoice,
  invoiceReceipt,
  invoiceCost,
  refund,
  note,
  exchange,
  vendorPayment,
  compoundJournal,
  postingEntry,
  bookingImport,
  automatic,
  unknown,
}

/// Where a voucher is changed, in plain words.
class VoucherPlace {
  const VoucherPlace(this.home, {this.words = '', this.invoiceNumber = ''});

  final VoucherHome home;

  /// What Edit says. Empty for a voucher of the register.
  final String words;

  /// The invoice the entry belongs to, when it names one.
  final String invoiceNumber;

  /// Made by hand in the register, so it is edited here.
  bool get here => home == VoucherHome.register;
}

/// The description without the "AUTO ·" stamp autoPost puts on it.
String _bare(String d) => d.startsWith('AUTO · ') ? d.substring(7) : d;

/// The invoice number a voucher reference names: the invoice's own sale
/// (`MF-INV-…`), its tax (`-TAX`), advance (`-ADV`), refund (`-REFUND`),
/// cost bills (`-COST-n`, `-COST-n-REV`), receipts (`MF-RCP-…-P…`,
/// `MF-RCP-…-F…`) and their exchange differences (`FXD-…`). Empty when
/// it names none.
String invoiceNumberInRef(String refNo) {
  if (refNo.startsWith(kFxDiffPrefix)) {
    return invoiceNumberInRef(refNo.substring(kFxDiffPrefix.length));
  }
  final cost = refNo.indexOf('-COST-');
  if (cost > 0) return refNo.substring(0, cost);
  for (final s in const ['-ADV', '-TAX', '-REFUND']) {
    if (refNo.endsWith(s) && refNo.startsWith('MF-INV')) {
      return refNo.substring(0, refNo.length - s.length);
    }
  }
  final receipt = RegExp(r'^(MF-RCP.*)-[PF][0-9.]+$').firstMatch(refNo);
  if (receipt != null) return receipt.group(1)!.replaceFirst('RCP', 'INV');
  if (refNo.startsWith('MF-INV')) return refNo;
  return '';
}

/// Where [t] is changed. Pure, so the rules can be tested on their own.
VoucherPlace voucherPlaceOf(FinTxn t) {
  final d = _bare(t.description);
  final auto = t.description.startsWith('AUTO ·');
  final inv = invoiceNumberInRef(t.refNo);
  final ofInvoice = inv.isEmpty ? 'its invoice' : 'invoice $inv';
  if (d.startsWith('Credit note ') || d.startsWith('Debit note ')) {
    return const VoucherPlace(VoucherHome.note,
        words: 'Credit and debit notes are not changed in the Voucher '
            'Register. They are made in Posting Center (Credit note, Debit '
            'note), and a note posted by mistake is voided.');
  }
  if (t.refNo.endsWith('-REFUND') || d.contains('Refund —')) {
    return VoucherPlace(VoucherHome.refund,
        invoiceNumber: inv,
        words: 'This refund was posted when $ofInvoice was cancelled in '
            'Invoices & Receipts. It belongs to that cancellation and is '
            'not changed here.');
  }
  if (t.refNo.contains('-COST-')) {
    return VoucherPlace(VoucherHome.invoiceCost,
        invoiceNumber: inv,
        words: 'This is a cost bill of $ofInvoice. It is changed in that '
            "invoice's Costs and vendors (Invoices & Receipts, open the "
            'invoice, Costs and vendors).');
  }
  final fx = t.debitAccountId == kFxGainId ||
      t.debitAccountId == kFxLossId ||
      t.creditAccountId == kFxGainId ||
      t.creditAccountId == kFxLossId;
  if (t.refNo.startsWith(kFxDiffPrefix) || fx) {
    return VoucherPlace(VoucherHome.exchange,
        invoiceNumber: inv,
        words: t.payGroup.isNotEmpty
            ? 'This exchange difference goes with vendor payment '
                '${t.payGroup}. It is not changed on its own: voiding that '
                'payment voids it too, and the payment is made again in '
                'Posting Center (Pay a vendor).'
            : (t.invoiceId ?? '').isNotEmpty || inv.isNotEmpty
                ? 'This exchange difference was posted with a receipt of '
                    '$ofInvoice and goes with that receipt. It is not '
                    'changed here.'
                : 'This exchange difference was posted from a statement in '
                    'Statements. It is not changed here: void it and post '
                    'it again from the statement.');
  }
  if (t.payGroup.isNotEmpty) {
    return VoucherPlace(VoucherHome.vendorPayment,
        words: 'This payment was made with Pay a vendor in Posting Center '
            '(payment ${t.payGroup}). It is not changed here: void it, then '
            'pay the vendor again there.');
  }
  final invoiceId = (t.invoiceId ?? '').isNotEmpty;
  if (t.voucher == VoucherType.receipt &&
      (invoiceId || t.refNo.startsWith('MF-RCP')) &&
      !t.refNo.endsWith('-ADV')) {
    return VoucherPlace(VoucherHome.invoiceReceipt,
        invoiceNumber: inv,
        words: 'This receipt belongs to $ofInvoice. Receipts are changed in '
            'the invoice window (Invoices & Receipts, open the receipt, '
            'Edit), and the ledger follows.');
  }
  if (invoiceId || t.refNo.startsWith('MF-INV') || (auto && inv.isNotEmpty)) {
    return VoucherPlace(VoucherHome.invoice,
        invoiceNumber: inv,
        words: 'This entry was posted from $ofInvoice. Change the invoice in '
            'Invoices & Receipts, and its voucher follows.');
  }
  if (d.contains('(compound ')) {
    return const VoucherPlace(VoucherHome.compoundJournal,
        words: 'This is one line of a compound journal made in Journal '
            'Entry. A line is never changed on its own: the journal is '
            'voided and posted again there.');
  }
  if (t.service.isNotEmpty || t.refNo.startsWith('MF-SE-')) {
    return const VoucherPlace(VoucherHome.postingEntry,
        words: 'This entry was made in Posting Center (Add entry). It is '
            'not changed here: void it, then enter it again there.');
  }
  if (t.refNo.startsWith('MF-VCH-BK')) {
    return const VoucherPlace(VoucherHome.bookingImport,
        words: 'This entry was posted when a booking was imported into File '
            'Costing, not in the Voucher Register, so it is not changed '
            'here.');
  }
  if (auto) {
    return const VoucherPlace(VoucherHome.automatic,
        words: 'This entry was posted automatically by another screen, not '
            'in the Voucher Register, so it is not changed here.');
  }
  if (t.refNo.startsWith('MF-VCH-')) {
    return const VoucherPlace(VoucherHome.register);
  }
  return const VoucherPlace(VoucherHome.unknown,
      words: 'This entry was not made in the Voucher Register, so it is not '
          'changed here. It can still be voided.');
}

// ---------------------------------------------------------------------------
// Facts
// ---------------------------------------------------------------------------

/// Who entered a voucher, for the window and the PDF: the staff name when
/// the console knows it. An owner address is never printed.
String voucherEnteredBy(String createdBy, List<StaffMember> staff) {
  final key = createdBy.trim().toLowerCase();
  if (key.isEmpty) return '';
  if (key == 'auto-post') return 'Posted automatically';
  for (final s in staff) {
    if (s.email.trim().toLowerCase() == key && s.name.trim().isNotEmpty) {
      return s.name.trim();
    }
  }
  for (final o in kSuperAdminEmails) {
    if (o.trim().toLowerCase() == key) return 'CEO office';
  }
  return createdBy.trim();
}

/// The words a shared voucher PDF travels with: ref, type, party, amount.
String voucherShareText(FinTxn t, {String? partyName}) => [
      'Voucher ${t.refNo}',
      t.voucher.label,
      if ((partyName ?? '').isNotEmpty) partyName!,
      rs(t.amountPkr),
      if (t.voided) 'VOID',
    ].join(' · ');

/// Status in the window's words.
String voucherStatusLabel(FinTxn t) => t.voided
    ? 'Void'
    : t.approved
        ? 'Posted'
        : 'Pending approval';

/// Everything the window and the PDF say about one voucher.
class VoucherFacts {
  const VoucherFacts({
    required this.txn,
    required this.debit,
    required this.credit,
    this.party,
    required this.details,
    required this.enteredBy,
    required this.invoiceNumber,
    required this.partyAccount,
  });

  factory VoucherFacts.of(
    FinTxn txn, {
    required List<FinAccount> accounts,
    required List<Party> parties,
    required List<InvoiceDoc> invoices,
    required List<StaffMember> staff,
  }) {
    final byId = {for (final a in accounts) a.id: a};
    Party? party;
    for (final p in parties) {
      if (p.id == txn.partyId) party = p;
    }
    var invoice = '';
    final id = txn.invoiceId ?? '';
    if (id.isNotEmpty) {
      for (final d in invoices) {
        if (d.id == id) invoice = d.number;
      }
    }
    if (invoice.isEmpty) invoice = invoiceNumberInRef(txn.refNo);
    final side = isPartyAccount(txn.debitAccountId)
        ? txn.debitAccountId
        : isPartyAccount(txn.creditAccountId)
            ? txn.creditAccountId
            : party == null
                ? ''
                : subHeadIdOf(party);
    return VoucherFacts(
      txn: txn,
      // The register's own fallback: an account it cannot name is '?',
      // which the PDF prints as a dash.
      debit: byId[txn.debitAccountId]?.name ?? '?',
      credit: byId[txn.creditAccountId]?.name ?? '?',
      party: party,
      details: voucherDetailLines(txn, invoices, staff: staff),
      enteredBy: voucherEnteredBy(txn.createdBy, staff),
      invoiceNumber: invoice,
      partyAccount: side.isEmpty
          ? ''
          : byId[side]?.name ?? kDefaultAccounts[side]?.name ?? side,
    );
  }

  final FinTxn txn;
  final String debit;
  final String credit;
  final Party? party;

  /// What the voucher is for, line by line (the PDF's Particulars).
  final List<String> details;
  final String enteredBy;
  final String invoiceNumber;

  /// The agent's, customer's or vendor's account the voucher posts to.
  final String partyAccount;

  String? get partyName => party?.name;
}

/// The facts of [txn] as the console knows them now.
VoucherFacts readVoucherFacts(WidgetRef ref, FinTxn txn) => VoucherFacts.of(
      txn,
      accounts: ref.read(finAccountsProvider).value ?? const [],
      parties: ref.read(partiesProvider).value ?? const [],
      invoices: ref.read(invoicesProvider).value ?? const [],
      staff: ref.read(staffListProvider).value ?? const [],
    );

// ---------------------------------------------------------------------------
// The voucher PDF: Open, Download, Share
// ---------------------------------------------------------------------------

Future<Uint8List> _buildPdf(VoucherFacts f) => buildVoucherPdfBytes(
    txn: f.txn,
    debitAccount: f.debit,
    creditAccount: f.credit,
    partyName: f.partyName,
    details: f.details);

/// Builds the voucher PDF. A test stands in for it.
@visibleForTesting
Future<Uint8List> Function(VoucherFacts f) voucherPdfBuilder = _buildPdf;

/// Opens the voucher PDF to read (on an iPhone, through the "Your file
/// is ready" sheet).
Future<bool> openVoucherPdf(VoucherFacts f) => runPdfGuarded(
    () async =>
        previewPdf(await voucherPdfBuilder(f), voucherPdfTitle(f.txn)),
    label: 'voucher PDF');

/// Saves the voucher PDF, named after the voucher.
Future<bool> downloadVoucherPdf(VoucherFacts f) => runPdfGuarded(
    () async =>
        deliverPdf(await voucherPdfBuilder(f), voucherPdfTitle(f.txn)),
    label: 'voucher PDF');

/// Hands the voucher PDF to the phone's share sheet (WhatsApp, Mail,
/// Files) with a short covering text. A browser that cannot share a
/// file saves it instead, and says so.
Future<bool> shareVoucherPdf(VoucherFacts f) => runPdfGuarded(() async {
      final bytes = await voucherPdfBuilder(f);
      final title = voucherPdfTitle(f.txn);
      final result = await sharePdf(bytes, title,
          text: voucherShareText(f.txn, partyName: f.partyName));
      if (result != PdfShareResult.unsupported) return;
      await deliverPdf(bytes, title);
      if (!savesThroughSheet) {
        showRootSnack('This browser cannot share a file. The voucher PDF is '
            'in your downloads: attach it in WhatsApp or an email.');
      }
    }, label: 'voucher PDF');

// ---------------------------------------------------------------------------
// Files, Approve, Void (the same gates and confirmations as before)
// ---------------------------------------------------------------------------

/// Opens the voucher's files, filed exactly where the register always
/// filed them.
Future<void> showVoucherFiles(
        BuildContext context, FinTxn txn, String? partyName) =>
    showDocumentsFor(context,
        link: DocLink(
            switch (txn.voucher) {
              // A refund and a credit / debit note are filed as such.
              _ when txn.refNo.endsWith('-REFUND') => 'refund',
              _ when txn.description.startsWith('Credit note ') ||
                    txn.description.startsWith('Debit note ') =>
                'adjustment',
              VoucherType.receipt => 'receipt',
              VoucherType.bill => 'vendorBill',
              VoucherType.payment => 'payment',
              _ => 'journal',
            },
            txn.refNo,
            '${txn.refNo} · $partyName'),
        category: switch (txn.voucher) {
          VoucherType.receipt => 'receipt',
          VoucherType.bill => 'supplierInvoice',
          VoucherType.payment => 'paymentProof',
          _ => 'other',
        },
        title: 'Files · ${txn.refNo}',
        partyId: txn.partyId ?? '',
        partyName: partyName ?? '');

/// Approves a pending voucher, after the read-back.
Future<void> approveVoucher(
    BuildContext context, WidgetRef ref, FinTxn txn) async {
  // Confirmed, then awaited through runGuarded: the old fire-and-forget
  // write gave no feedback either way, and approval is an irreversible
  // post that never asked.
  final sure = await confirmDialog(context,
      title: 'Approve voucher ${txn.refNo}?',
      message: '${txn.voucher.label} of ${rs(txn.amountPkr)} '
          'will count in balances and reports.',
      confirmLabel: 'Approve',
      destructive: false);
  if (!sure || !context.mounted) return;
  await runGuarded(
      context,
      () => ref.read(adminRepoProvider).saveDoc(
          'finTxns', txn.id, {'approved': true},
          logAs: 'Voucher ${txn.refNo} approved'),
      success: 'Voucher ${txn.refNo} approved.');
}

/// Voids a voucher (kept for the audit trail), after the read-back.
Future<void> voidVoucher(BuildContext context, WidgetRef ref, FinTxn txn) {
  // A vendor payment share takes its exchange-difference journal with
  // it: voiding the payment alone left the exchange loss and the extra
  // payable in the books.
  final also = voidsWith(txn, ref.read(finTxnsProvider).value ?? const []);
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Void this voucher?'),
      content: Text(
          '${txn.voucher.label} of ${rs(txn.amountPkr)} will '
          'be excluded from all balances and reports, but '
          'stays visible for the audit trail.'
          '${also.isEmpty ? '' : '\n\nIts exchange difference '
              '${also.map((t) => '${t.refNo} of ${rs(t.amountPkr)}').join(', ')} '
              'is voided with it.'}',
          key: const ValueKey('void-voucher-message')),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          key: const ValueKey('void-voucher-confirm'),
          onPressed: () async {
            final voided = await runGuarded(
                context,
                () => also.isEmpty
                    ? ref.read(adminRepoProvider).saveDoc(
                        'finTxns', txn.id, {'voided': true},
                        logAs: 'Voucher ${txn.refNo} voided')
                    : ref.read(voucherVoidWriterProvider).voidTogether(
                        [txn, ...also],
                        logAs: 'Voucher ${txn.refNo} voided '
                            'with its exchange difference '
                            '${also.map((t) => t.refNo).join(', ')}'),
                success: also.isEmpty
                    ? 'Voucher ${txn.refNo} voided.'
                    : 'Voucher ${txn.refNo} and its exchange '
                        'difference voided.');
            if (voided && context.mounted) Navigator.pop(context);
          },
          child: const Text('Void'),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Edit
// ---------------------------------------------------------------------------

/// How a voucher edit reaches the ledger. A test stands in for it.
abstract class VoucherEditWriter {
  /// Changes fields of [txn] in place: the same document and number.
  /// Refused when it was voided meanwhile, or (with [mustBePending])
  /// approved meanwhile.
  Future<void> update(FinTxn txn, Map<String, Object?> changes,
      {required String logAs, required bool mustBePending});

  /// Saves the attachment bytes of a voucher beside it.
  Future<void> saveAttachment(String voucherId, String data, String name);

  /// Posts [copy] under [copyId] and voids [original], in one write,
  /// linked both ways. Refused when the original is already void.
  Future<void> correct(FinTxn original,
      {required String copyId,
      required Map<String, Object?> copy,
      required String logAs});
}

class FirestoreVoucherEditWriter implements VoucherEditWriter {
  FirestoreVoucherEditWriter(this._ref);
  final Ref _ref;

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  Future<void> _log(String summary) async {
    try {
      await _ref
          .read(adminRepoProvider)
          .logChange(action: 'voucher', summary: summary);
    } catch (_) {
      // The change is in the ledger; only its audit note is missing.
    }
  }

  @override
  Future<void> update(FinTxn txn, Map<String, Object?> changes,
      {required String logAs, required bool mustBePending}) async {
    final doc = _db.collection('finTxns').doc(txn.id);
    await _db.runTransaction((tx) async {
      final now = await tx.get(doc);
      final m = now.data();
      if (!now.exists || m == null) {
        throw StateError('Voucher ${txn.refNo} is no longer in the '
            'register. Nothing was changed.');
      }
      if (m['voided'] == true) {
        throw StateError('Voucher ${txn.refNo} was voided meanwhile. '
            'Nothing was changed.');
      }
      if (mustBePending && m['approved'] != false) {
        throw StateError('Voucher ${txn.refNo} was approved meanwhile, so '
            'it is no longer changed in place. Nothing was changed.');
      }
      tx.update(doc, changes);
    });
    await _log(logAs);
  }

  @override
  Future<void> saveAttachment(String voucherId, String data, String name) =>
      _db
          .doc('finTxns/$voucherId/blob/main')
          .set({'data': data, 'name': name});

  @override
  Future<void> correct(FinTxn original,
      {required String copyId,
      required Map<String, Object?> copy,
      required String logAs}) async {
    final orig = _db.collection('finTxns').doc(original.id);
    final made = _db.collection('finTxns').doc(copyId);
    var already = false;
    await _db.runTransaction((tx) async {
      final o = await tx.get(orig);
      final c = await tx.get(made);
      // An earlier attempt that landed: nothing to post twice.
      if (c.exists) {
        already = true;
        return;
      }
      if (!o.exists || o.data()?['voided'] == true) {
        throw StateError('Voucher ${original.refNo} is already void. '
            'Nothing was posted.');
      }
      tx.set(made, copy);
      tx.update(orig, {'voided': true, 'correctedBy': copy['refNo']});
    });
    if (!already) await _log(logAs);
  }
}

final voucherEditWriterProvider =
    Provider<VoucherEditWriter>((ref) => FirestoreVoucherEditWriter(ref));

/// What a refused write says, in words.
String voucherWriteRefusal(Object e) {
  if (e is StateError) return e.message;
  return e.toString().contains('permission-denied')
      ? 'This voucher could not be changed. Its month may be closed, or '
          'your login may not change it (replacing an attachment needs '
          'finance admin rights).'
      : 'Not saved: $e';
}

/// Edit: where the voucher is changed, and how.
Future<void> editVoucher(
    BuildContext context, WidgetRef ref, FinTxn txn) async {
  if (txn.voided) return;
  final place = voucherPlaceOf(txn);
  if (!place.here) return showVoucherElsewhere(context, ref, txn, place);
  if (!txn.approved) return showVoucherEditor(context, txn);
  final outer = context;
  return showDialog<void>(
    context: context,
    builder: (dialog) => PostedVoucherEdit(
      txn: txn,
      onCorrect: () {
        Navigator.pop(dialog);
        if (outer.mounted) showVoucherCorrection(outer, txn);
      },
    ),
  );
}

/// Says where an entry another screen owns is changed, and opens that
/// place when the console has a door to it.
Future<void> showVoucherElsewhere(BuildContext context, WidgetRef ref,
    FinTxn txn, VoucherPlace place) {
  final invoices = ref.read(invoicesProvider).value ?? const <InvoiceDoc>[];
  InvoiceDoc? find(bool Function(InvoiceDoc) test) {
    for (final d in invoices) {
      if (test(d)) return d;
    }
    return null;
  }

  InvoiceDoc? invoice() =>
      find((d) => d.kind != 'receipt' && d.id == (txn.invoiceId ?? '-')) ??
      (place.invoiceNumber.isEmpty
          ? null
          : find((d) =>
              d.kind != 'receipt' && d.number == place.invoiceNumber));

  // The door, when there is one: (label, opens).
  final (String, void Function(BuildContext))? door = switch (place.home) {
    VoucherHome.invoice => switch (invoice()) {
        final d? => (
            'Open invoice ${d.number}',
            (c) => showInvoiceEditor(c, ProviderScope.containerOf(c),
                existing: d, partyType: d.partyType)
          ),
        null => null,
      },
    VoucherHome.invoiceCost => switch (invoice()) {
        final d? => (
            'Open Costs and vendors',
            (c) => showInvoiceCosts(c, d),
          ),
        null => null,
      },
    VoucherHome.invoiceReceipt => switch (
          find((d) => d.kind == 'receipt' && d.number == txn.refNo)) {
        final d? => (
            'Open receipt ${d.number}',
            (c) => showReceiptEditor(c, ref, d),
          ),
        null => null,
      },
    VoucherHome.vendorPayment => (
        'Open Pay a vendor',
        (c) => showVendorPayment(c, vendorId: txn.partyId ?? ''),
      ),
    _ => null,
  };
  return showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      key: const ValueKey('voucher-elsewhere'),
      title: Text('Where ${txn.refNo} is changed'),
      content: SizedBox(
        width: dialogWidth(dialog, 460),
        child: Text(place.words,
            key: const ValueKey('voucher-elsewhere-words'),
            style: AppType.body()),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Close')),
        if (door != null)
          FilledButton(
            key: const ValueKey('voucher-elsewhere-open'),
            onPressed: () {
              Navigator.pop(dialog);
              if (context.mounted) door.$2(context);
            },
            child: Text(door.$1),
          ),
      ],
    ),
  );
}

/// Picks a voucher attachment: an image or a PDF up to 600 KB, as a
/// data URI. Null when nothing was picked; throws a StateError with the
/// reason when the file is refused.
Future<({String data, String name})?> pickVoucherAttachment() async {
  const typeGroup = XTypeGroup(
      label: 'Images & PDF', extensions: ['png', 'jpg', 'jpeg', 'webp', 'pdf']);
  final file = await openFile(acceptedTypeGroups: [typeGroup]);
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  if (bytes.length > 600 * 1024) {
    throw StateError('File too large (max 600 KB).');
  }
  final lower = file.name.toLowerCase();
  final mime = lower.endsWith('.pdf')
      ? 'application/pdf'
      : lower.endsWith('.png')
          ? 'image/png'
          : 'image/jpeg';
  return (data: 'data:$mime;base64,${base64Encode(bytes)}', name: file.name);
}

String _short(String s) => s.length > 60 ? '${s.substring(0, 57)}...' : s;

/// A posted voucher: its narration and attachment corrected in place;
/// money corrected only by voiding it and posting a corrected copy.
class PostedVoucherEdit extends ConsumerStatefulWidget {
  const PostedVoucherEdit(
      {super.key, required this.txn, required this.onCorrect});

  final FinTxn txn;

  /// Opens the corrected copy (the voucher form, prefilled).
  final VoidCallback onCorrect;

  @override
  ConsumerState<PostedVoucherEdit> createState() => _PostedVoucherEditState();
}

class _PostedVoucherEditState extends ConsumerState<PostedVoucherEdit> {
  late final _narration = TextEditingController(text: widget.txn.description);
  String? _newData;
  String _newName = '';
  bool _removed = false;
  bool _saving = false;
  String _error = '';

  FinTxn get txn => widget.txn;

  @override
  void dispose() {
    _narration.dispose();
    super.dispose();
  }

  bool get _hasAttachment =>
      txn.attachmentName.isNotEmpty || (txn.attachmentData ?? '').isNotEmpty;

  Future<void> _pick() async {
    try {
      final got = await pickVoucherAttachment();
      if (got == null || !mounted) return;
      setState(() {
        _newData = got.data;
        _newName = got.name;
        _removed = false;
        _error = '';
      });
    } on StateError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _save() async {
    final desc = _narration.text.trim();
    final changes = <String, Object?>{};
    final said = <String>[];
    if (desc != txn.description.trim()) {
      changes['description'] = desc;
      said.add('narration "${_short(txn.description)}" › "${_short(desc)}"');
    }
    if (_newData != null) {
      changes['attachmentName'] = _newName;
      changes['attachmentData'] = null;
      said.add(_hasAttachment
          ? 'attachment ${txn.attachmentName} › $_newName'
          : 'attachment $_newName added');
    } else if (_removed && _hasAttachment) {
      changes['attachmentName'] = '';
      changes['attachmentData'] = null;
      said.add('attachment ${txn.attachmentName} removed');
    }
    if (changes.isEmpty) {
      setState(() => _error = 'Nothing was changed.');
      return;
    }
    final perms = ref.read(finPermsProvider);
    changes['editedBy'] = perms.email;
    changes['editedAt'] = DateTime.now().toUtc().toIso8601String();
    setState(() {
      _saving = true;
      _error = '';
    });
    final writer = ref.read(voucherEditWriterProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      if (_newData != null) {
        await writer.saveAttachment(txn.id, _newData!, _newName);
      }
      await writer.update(txn, changes,
          logAs: 'Voucher ${txn.refNo} edited: ${said.join('; ')}',
          mustBePending: false);
      if (!mounted) return;
      Navigator.pop(context);
      messenger?.showSnackBar(
          SnackBar(content: Text('Voucher ${txn.refNo} saved.')));
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = voucherWriteRefusal(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final perms = ref.watch(finPermsProvider);
    final canCorrect = perms.can('void') && perms.can('post');
    final shown = _newData != null
        ? _newName
        : (_removed ? '' : txn.attachmentName);
    return PopScope(
      canPop: !_saving,
      child: EntryDialogShell(
        icon: Icons.edit_note_outlined,
        title: 'Edit ${txn.refNo}',
        subtitle: 'Posted ${txn.voucher.label} of ${rs(txn.amountPkr)}',
        maxWidth: 580,
        canClose: !_saving,
        error: _error,
        body: SingleChildScrollView(
          key: const ValueKey('voucher-edit-posted'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              EntrySection(
                'NARRATION & ATTACHMENT',
                Icons.notes_outlined,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        'This voucher is posted. Its narration and '
                        'attachment can be corrected here.',
                        style: AppType.bodySmall(color: cc.textSecondary)),
                    const SizedBox(height: AppSpace.smd),
                    TextField(
                      key: const ValueKey('voucher-edit-narration'),
                      controller: _narration,
                      maxLines: 3,
                      minLines: 1,
                      decoration: const InputDecoration(
                          labelText: 'Description / narration',
                          isDense: true),
                    ),
                    const SizedBox(height: AppSpace.md),
                    Row(children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const ValueKey('voucher-edit-attach'),
                          onPressed: _saving ? null : _pick,
                          icon: const Icon(Icons.attach_file, size: 16),
                          label: Text(
                              shown.isEmpty
                                  ? 'Attach document (optional)'
                                  : 'Attached: $shown',
                              overflow: TextOverflow.ellipsis),
                        ),
                      ),
                      if (shown.isNotEmpty)
                        IconButton(
                          tooltip: 'Remove attachment',
                          onPressed: _saving
                              ? null
                              : () => setState(() {
                                    _newData = null;
                                    _newName = '';
                                    _removed = true;
                                  }),
                          icon: const Icon(Icons.close, size: 16),
                        ),
                    ]),
                  ],
                ),
              ),
              EntrySection(
                'AMOUNT & ACCOUNTS',
                Icons.payments_outlined,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        'A posted voucher is not changed in place. To change '
                        'its amount, accounts, party, date or currency, it '
                        'is voided (it stays in the register for the audit '
                        'trail) and a corrected copy is posted. The two '
                        'are linked.',
                        key: const ValueKey('voucher-edit-posted-rule'),
                        style: AppType.bodySmall(color: cc.textSecondary)),
                    const SizedBox(height: AppSpace.smd),
                    if (canCorrect)
                      OutlinedButton.icon(
                        key: const ValueKey('voucher-edit-correct'),
                        onPressed: _saving ? null : widget.onCorrect,
                        icon: const Icon(Icons.change_circle_outlined, size: 16),
                        label: const Text('Correct amounts'),
                      )
                    else
                      Text(
                          'Correcting the amount needs the rights to void '
                          'and to post vouchers. Ask an admin.',
                          style: AppType.bodySmall(color: cc.warning)),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: _saving ? null : () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton.icon(
            key: const ValueKey('voucher-edit-save'),
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.check, size: 18),
            label: Text(_saving ? 'Saving…' : 'Save'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// The actions of one voucher
// ---------------------------------------------------------------------------

/// One thing that can be done with a voucher.
class VoucherAction {
  const VoucherAction(this.id, this.label, this.icon, this.run,
      {this.danger = false});

  /// 'open' | 'download' | 'share' | 'edit' | 'attachment' | 'files' |
  /// 'approve' | 'void'
  final String id;
  final String label;
  final IconData icon;
  final Future<void> Function() run;
  final bool danger;
}

bool voucherHasAttachment(FinTxn t) =>
    (t.attachmentData ?? '').isNotEmpty || t.attachmentName.isNotEmpty;

/// What [perms] may do with [txn], in the order the menu lists it. Each
/// keeps the gate it had as a row icon: the PDF the `export` right,
/// Approve `approve`, Void `void`; Edit needs `post` and never shows
/// on a void voucher.
List<VoucherAction> voucherActions(
    BuildContext context, WidgetRef ref, FinTxn txn, FinanceUser perms) {
  VoucherFacts facts() => readVoucherFacts(ref, txn);
  return [
    if (perms.can('export')) ...[
      VoucherAction('open', 'Open', Icons.open_in_new,
          () => openVoucherPdf(facts())),
      VoucherAction('download', 'Download', Icons.download_outlined,
          () => downloadVoucherPdf(facts())),
      VoucherAction('share', 'Share', Icons.ios_share,
          () => shareVoucherPdf(facts())),
    ],
    if (!txn.voided && perms.can('post'))
      VoucherAction('edit', 'Edit', Icons.edit_outlined,
          () => editVoucher(context, ref, txn)),
    if (voucherHasAttachment(txn))
      VoucherAction('attachment', 'Attachment', Icons.attach_file,
          () => viewVoucherAttachment(context, txn)),
    VoucherAction('files', 'Files', Icons.folder_open_outlined,
        () => showVoucherFiles(context, txn, facts().partyName)),
    if (!txn.approved && !txn.voided && perms.can('approve'))
      VoucherAction('approve', 'Approve', Icons.task_alt,
          () => approveVoucher(context, ref, txn)),
    if (!txn.voided && perms.can('void'))
      VoucherAction('void', 'Void', Icons.block,
          () => voidVoucher(context, ref, txn),
          danger: true),
  ];
}

/// The More menu (three dots) of a register row. [large] is the phone
/// card's button: a 44 px touch target with its word.
class VoucherMoreButton extends ConsumerWidget {
  const VoucherMoreButton({super.key, required this.txn, this.large = false});

  final FinTxn txn;
  final bool large;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions =
        voucherActions(context, ref, txn, ref.watch(finPermsProvider));
    return PopupMenuButton<String>(
      key: ValueKey('voucher-more-${txn.id}'),
      tooltip: 'More actions',
      onSelected: (id) {
        for (final a in actions) {
          if (a.id == id) a.run();
        }
      },
      itemBuilder: (_) => [
        for (final a in actions)
          PopupMenuItem<String>(
            key: ValueKey('voucher-menu-${a.id}'),
            value: a.id,
            child: Row(children: [
              Icon(a.icon, size: 18, color: a.danger ? cc.error : cc.ink500),
              const SizedBox(width: AppSpace.sm2),
              Text(a.label,
                  style: a.danger ? TextStyle(color: cc.error) : null),
            ]),
          ),
      ],
      icon: large ? null : Icon(Icons.more_vert, size: 20, color: cc.ink500),
      child: large
          ? const VoucherCardButton(icon: Icons.more_horiz, label: 'More')
          : null,
    );
  }
}

/// The look of a phone card's buttons: a 44 px touch target, icon and
/// word, the console's outlined grammar.
class VoucherCardButton extends StatelessWidget {
  const VoucherCardButton(
      {super.key, required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;

  /// Null inside a menu button, which takes the tap itself.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final look = Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        border: Border.all(color: cc.line),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: cc.ink500),
          const SizedBox(width: 6),
          Flexible(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.button()
                    .copyWith(fontSize: 13.5, color: cc.textPrimary)),
          ),
        ],
      ),
    );
    if (onTap == null) return look;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: look,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// The window
// ---------------------------------------------------------------------------

/// Opens [txn] in the Voucher window.
Future<void> showVoucherWindow(BuildContext context, FinTxn txn) =>
    showDialog<void>(context: context, builder: (_) => VoucherWindow(txn: txn));

class VoucherWindow extends ConsumerWidget {
  const VoucherWindow({super.key, required this.txn});

  /// The voucher as it was when opened; the window follows the live one.
  final FinTxn txn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    FinTxn live = txn;
    if (txn.id.isNotEmpty) {
      for (final t in ref.watch(finTxnsProvider).value ?? const <FinTxn>[]) {
        if (t.id == txn.id) live = t;
      }
    }
    final facts = VoucherFacts.of(
      live,
      accounts: ref.watch(finAccountsProvider).value ?? const [],
      parties: ref.watch(partiesProvider).value ?? const [],
      invoices: ref.watch(invoicesProvider).value ?? const [],
      staff: ref.watch(staffListProvider).value ?? const [],
    );
    final perms = ref.watch(finPermsProvider);
    final size = MediaQuery.sizeOf(context);
    final phone = size.width < 600;
    final t = live;
    final strike = t.voided ? TextDecoration.lineThrough : null;
    final actions = [
      for (final a in voucherActions(context, ref, t, perms))
        if (a.id != 'attachment') a,
    ];
    final dept = t.dept ?? '';
    final deptLabel = dept.isEmpty
        ? ''
        : kInvoiceCategories[dept] ?? kCostServices[dept] ?? dept;
    final details = [
      // The entered-by line has its own row above.
      for (final l in facts.details)
        if (!l.startsWith('Entered by ')) l,
    ];

    final header = Container(
      color: cc.surface,
      padding: EdgeInsets.fromLTRB(phone ? 12 : 20, 14, 8, 14),
      child: Row(children: [
        EntryBadge(switch (t.voucher) {
          VoucherType.receipt => Icons.payments_outlined,
          VoucherType.payment => Icons.account_balance_wallet_outlined,
          VoucherType.bill => Icons.receipt_long_outlined,
          VoucherType.expense => Icons.request_quote_outlined,
          VoucherType.transfer => Icons.swap_horiz,
          VoucherType.sale => Icons.point_of_sale_outlined,
          _ => Icons.edit_note_outlined,
        }, size: phone ? 36 : 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.voucher.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.h3().copyWith(fontSize: phone ? 16 : 18)),
              const SizedBox(height: 2),
              Text(t.refNo,
                  key: const ValueKey('voucher-window-ref'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall(color: cc.textSecondary)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        KeyedSubtree(
          key: const ValueKey('voucher-window-status'),
          child: t.voided
              ? const StatusChip.cancelled('Void')
              : t.approved
                  ? const StatusChip.confirmed('Posted')
                  : const StatusChip.followUp('Pending approval'),
        ),
        IconButton(
            key: const ValueKey('voucher-window-close'),
            tooltip: 'Close',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close, size: 20)),
      ]),
    );

    final body = SingleChildScrollView(
      key: const ValueKey('voucher-window-body'),
      padding: EdgeInsets.fromLTRB(phone ? 16 : 24, 16, phone ? 16 : 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('AMOUNT',
              style: AppType.eyebrow(color: cc.textTertiary)
                  .copyWith(fontSize: 10, letterSpacing: 1.4)),
          const SizedBox(height: 2),
          Text(rs(t.amountPkr),
              key: const ValueKey('voucher-window-amount'),
              style: AppType.h2Page().copyWith(
                  fontSize: 26,
                  decoration: strike,
                  color: t.voided ? cc.textTertiary : cc.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()])),
          if (t.isForeign)
            Text(
                '${t.currency} ${MoneyFormat().format(t.amountFx)} at '
                '${t.fxRate} = ${rs(t.amountPkr)}',
                style: AppType.bodySmall(color: cc.textSecondary)),
          if (t.voided)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                  'Void: kept for the audit trail, counts in no balance or '
                  'report.',
                  style: AppType.bodySmall(color: cc.error)),
            ),
          const SizedBox(height: AppSpace.md),
          Divider(height: 1, color: cc.line),
          const SizedBox(height: AppSpace.sm),
          DetailRow('Voucher No', t.refNo),
          DetailRow('Type', t.voucher.label),
          DetailRow('Status', voucherStatusLabel(t)),
          DetailRow('Date', _day.format(t.date)),
          DetailRow(
              'Party',
              facts.party == null
                  ? ''
                  : [
                      facts.party!.name,
                      if (facts.party!.code.isNotEmpty) facts.party!.code,
                    ].join(' · ')),
          DetailRow('Party account', facts.partyAccount),
          DetailRow('Debit', facts.debit),
          DetailRow('Credit', facts.credit),
          DetailRow('Amount (PKR)', rs(t.amountPkr)),
          if (t.isForeign) ...[
            DetailRow('Foreign amount',
                '${t.currency} ${MoneyFormat().format(t.amountFx)}'),
            DetailRow('Rate', '1 ${t.currency} = PKR ${t.fxRate}'),
          ],
          // The words of the voucher form: Category, or the service a
          // vendor payment was for.
          DetailRow(
              t.voucher == VoucherType.payment
                  ? 'Service paid for'
                  : 'Category',
              deptLabel),
          DetailRow('Narration', t.description),
          DetailRow('Invoice', facts.invoiceNumber),
          DetailRow(
              'Entered by',
              facts.enteredBy.isEmpty
                  ? ''
                  : '${facts.enteredBy}'
                      '${t.createdAt == null ? '' : ', ${_stamp.format(t.createdAt!.toLocal())}'}'),
          if (details.isNotEmpty) ...[
            const SizedBox(height: AppSpace.smd),
            Text('DETAILS',
                style: AppType.eyebrow(color: cc.textTertiary)
                    .copyWith(fontSize: 10, letterSpacing: 1.4)),
            const SizedBox(height: 4),
            for (final l in details)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(l,
                    style: AppType.bodySmall(color: cc.textPrimary)),
              ),
          ],
          if (voucherHasAttachment(t)) ...[
            const SizedBox(height: AppSpace.smd),
            Text('ATTACHMENT',
                style: AppType.eyebrow(color: cc.textTertiary)
                    .copyWith(fontSize: 10, letterSpacing: 1.4)),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              key: const ValueKey('voucher-window-attachment'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
              onPressed: () => viewVoucherAttachment(context, t),
              icon: const Icon(Icons.attach_file, size: 16),
              label: Text(
                  t.attachmentName.isEmpty ? 'Open attachment' : t.attachmentName,
                  overflow: TextOverflow.ellipsis),
            ),
          ],
        ],
      ),
    );

    Widget button(VoucherAction a) {
      final key = ValueKey('voucher-window-${a.id}');
      final icon = Icon(a.icon, size: 17);
      final label = Text(a.label);
      const min = Size(0, 42);
      if (a.id == 'approve') {
        return FilledButton.icon(
            key: key,
            style: FilledButton.styleFrom(minimumSize: min),
            onPressed: a.run,
            icon: icon,
            label: label);
      }
      return OutlinedButton.icon(
          key: key,
          style: OutlinedButton.styleFrom(
              minimumSize: min,
              foregroundColor: a.danger ? cc.error : null,
              side: a.danger
                  ? BorderSide(color: cc.error.withValues(alpha: .5))
                  : null),
          onPressed: a.run,
          icon: icon,
          label: label);
    }

    final bar = Container(
      key: const ValueKey('voucher-window-actions'),
      width: double.infinity,
      color: cc.surface,
      padding: EdgeInsets.fromLTRB(phone ? 12 : 20, 12, phone ? 12 : 20, 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: phone ? WrapAlignment.start : WrapAlignment.end,
        children: [for (final a in actions) button(a)],
      ),
    );

    final content = Column(
      mainAxisSize: phone ? MainAxisSize.max : MainAxisSize.min,
      children: [
        header,
        Divider(height: 1, color: cc.line),
        // A phone: the buttons sit at the foot of the screen.
        if (phone) Expanded(child: body) else Flexible(child: body),
        if (actions.isNotEmpty) ...[
          Divider(height: 1, color: cc.line),
          bar,
        ],
      ],
    );

    return Dialog(
      key: const ValueKey('voucher-window'),
      // A phone: the window is the whole screen, like the file viewer.
      insetPadding: phone
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
      shape: phone
          ? const RoundedRectangleBorder()
          : RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      backgroundColor: cc.paper,
      child: phone
          ? SizedBox(
              width: size.width,
              height: size.height,
              child: SafeArea(child: content))
          : ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: content),
    );
  }
}
