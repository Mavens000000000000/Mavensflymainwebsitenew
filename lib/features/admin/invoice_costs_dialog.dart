/// Accounts' "Costs and vendors" for one invoice: pick the vendor,
/// enter the actual cost, post it to the vendor's ledger; reverse a
/// wrong line. Accounts and the CEO only.
library;

import '../../data/booking_costs.dart';
import '../../data/cost_places.dart';
import '../../data/cost_steps.dart';
import '../../data/models/booking_crm.dart';
import 'booking_cost_providers.dart';
import 'booking_providers.dart';
import 'widgets/vendor_field.dart' show vendorServiceOf;
import 'widgets/profit_gate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/invoice_costs.dart';
import '../../data/invoice_service_lines.dart'
    show
        HotelRateMode,
        costUnitsOnInvoiceLine,
        hotelModeCalculation,
        hotelModeOfInvoiceLine,
        hotelModeTotal,
        hotelStayFacts,
        isHotelLine,
        isTransportLine,
        nightsOnInvoiceLine,
        nightsStatedOnInvoiceLine,
        personsOnInvoiceLine,
        roomsOnInvoiceLine,
        roomsStatedOnInvoiceLine,
        travellerNamesOnInvoiceLine;
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import '../../data/models/permissions.dart';
import '../../data/rate_table_repo.dart';
import '../../data/safeguards_api.dart'
    show Books, fetchBooks, monthKey, monthName;
import 'admin_finance.dart' show showPartyDialog;
import 'admin_providers.dart';
import 'cost_entry_steps.dart';
import 'cost_register.dart'
    show
        costLockFor,
        entriesUnreadWords,
        groupRefusedWords,
        invoiceDeptOf,
        ledgerRefusedWords;
import 'widgets/fx_convert.dart';
import 'widgets/hotel_basis_buttons.dart';
import 'invoice_posting_queue.dart' show canPostLedger;
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';
import 'widgets/search_picker.dart';
import '../../data/invoice_days.dart';
import 'widgets/invoice_days_tag.dart';

/// Who may allocate costs: a login that can post to the ledger and has
/// been given costing (the CEO always).
bool canAllocateCosts(StaffMember? me) =>
    canPostLedger(me) &&
    (me!.department == Department.superAdmin ||
        (me.costAccess['custom'] != true &&
            staffCan(me, 'accounts.costing')) ||
        me.costAccess['post'] == true);

class CostPostRefused implements Exception {
  const CostPostRefused(this.message);
  final String message;

  @override
  String toString() => message;
}

/// True when [e] is an answer: the ledger did not take the entry. Any other
/// error may be the loss of the answer alone, with the entry written.
bool isCostPostRefusal(Object e) =>
    e is CostPostRefused ||
    e is FirebaseException && e.code == 'permission-denied';

abstract interface class InvoiceCostWriter {
  /// Posts [txn] once. Refused when its reference is already in the
  /// ledger, or when it cancels a bill that has been voided or cancelled
  /// already. A [CorrectedCost] also takes the bill it replaces out: both
  /// entries are written, or neither. What an approver posts settles the
  /// earlier costs of the service whose cancelling entry still waits; when
  /// one of them cannot be approved any more (its month is closed, the
  /// invoice has moved to another department, the entry was voided), the
  /// refusal says so and nothing is written.
  Future<void> post(FinTxn txn, {required String logAs});
}

/// A writer that can read an invoice's cost entries afresh from its own
/// store, past the list behind the window (which may lag behind another
/// desk's write while a question was open). Null means the store did not
/// answer: the window then writes nothing and says so. A writer without a
/// store of its own (the tests' fakes) has nothing fresher than the list.
abstract interface class CostEntriesReader {
  Future<List<FinTxn>?> currentCostEntries(
      String invoiceNumber, List<FinTxn> list);
}

class FirestoreInvoiceCostWriter
    implements InvoiceCostWriter, CostEntriesReader {
  FirestoreInvoiceCostWriter(this._db, this._me, {required this.ledger});
  final FirebaseFirestore _db;
  final StaffMember? _me;

  /// The list behind the windows. It says which entries belong to a cost;
  /// how they stand is read from the database. A writer given no list
  /// (`() => const []`) settles no earlier cost.
  final List<FinTxn> Function() ledger;

  @override
  Future<List<FinTxn>?> currentCostEntries(
      String invoiceNumber, List<FinTxn> list) async {
    final from = '$invoiceNumber-COST-';
    try {
      final got = await _db
          .collection('finTxns')
          .where('refNo', isGreaterThanOrEqualTo: from)
          .where('refNo', isLessThan: '$from\uf8ff')
          .get();
      return [
        for (final x in list)
          if (!x.refNo.startsWith(from)) x,
        for (final d in got.docs) FinTxn.fromMap(d.id, d.data()),
      ];
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> post(FinTxn txn, {required String logAs}) async {
    await seedDefaultAccounts();
    final entries = [
      if (txn is CorrectedCost)
        (txn.reversal, 'Cost ${txn.replaces.refNo} reversed to correct it'),
      (txn, logAs),
    ];
    final txns = _db.collection('finTxns');
    final refs = [
      for (final (entry, _) in entries) txns.doc(costDocId(entry.refNo)),
    ];
    // What an approver posts settles the whole cost. An earlier bill of it
    // whose reversal still waits was counted beside the new one.
    final approves = txn is CostReversal ? txn.byApprover : txn.approved;
    final earlier =
        approves ? settledWith(txn, ledger()) : const <CostEntries>[];
    final refused = await _db.runTransaction<String?>((tx) async {
      final there = [for (final ref in refs) (await tx.get(ref)).data()];
      // When the answer to a try is lost the Firestore client tries again
      // by itself, and so may the clerk: what stands under the number is
      // then this very entry, posted. The new bill of a correction tells
      // for its reversal, for the two are only written together.
      if (there.every((found) => found != null) &&
          sameCostEntry(FinTxn.fromMap('', there.last!), txn)) {
        return null;
      }
      for (final (i, found) in there.indexed) {
        if (found == null) continue;
        final entry = entries[i].$1;
        if (entry is! CostReversal) {
          return '${entry.refNo} is already in the ledger. Nothing was '
              'posted again.';
        }
        // The entry that cancels the bill is in the ledger already. When
        // the bill is voided too, the cost is out: nothing is to be
        // un-voided for it.
        final FinTxn(:id, :refNo) = entry.bill;
        final bill = await tx.get(txns.doc(id.isEmpty ? costDocId(refNo) : id));
        if (!bill.exists) {
          return '$refNo is not in the ledger any more. Nothing was changed.';
        }
        if (bill.data()!['voided'] == true) {
          return '$refNo was voided meanwhile. Nothing was changed.';
        }
        return found['voided'] == true
            ? '$refNo was cancelled before, and ${entry.refNo}, which did '
                'that, was voided since. Un-void ${entry.refNo} in Vouchers '
                'to cancel the cost again. Nothing was changed.'
            : '$refNo was changed or cancelled meanwhile (${entry.refNo} '
                'is already in the ledger). Nothing was changed.';
      }
      final settled = <DocumentReference<Map<String, dynamic>>, String>{};
      // Approves what waits of [docs]: all of it, or nothing when the rules
      // would refuse a part, for its month is closed. True when all counts.
      Future<bool> settle(
          List<DocumentSnapshot<Map<String, dynamic>>> docs) async {
        final waiting = [
          for (final d in docs)
            if (d.data()!['approved'] == false) d,
        ];
        if (waiting.isEmpty) return true;
        final books = await tx.get(_db.collection('settings').doc('books'));
        final open = '${books.data()?['closedUntilIso'] ?? ''}';
        if (waiting.any((d) => '${d.data()!['date']}'.compareTo(open) < 0)) {
          return false;
        }
        for (final d in waiting) {
          settled[d.reference] = '${d.data()!['refNo']}';
        }
        return true;
      }

      // The bill as it is now, not as the list showed it. Voided meanwhile
      // it is out already: taken back as well, it left the vendor at minus
      // its sum. One that waits is approved with its reversal, so that no
      // desk with an older list can approve the one without the other.
      final approved = <int, bool>{};
      for (final (i, (entry, _)) in entries.indexed) {
        if (entry is! CostReversal) continue;
        final FinTxn(:id, :refNo) = entry.bill;
        final bill =
            await tx.get(txns.doc(id.isEmpty ? costDocId(refNo) : id));
        if (!bill.exists) {
          return '$refNo is not in the ledger any more. Nothing was changed.';
        }
        if (bill.data()!['voided'] == true) {
          return '$refNo was voided meanwhile. Nothing was changed.';
        }
        if (money2(bill.data()!['amountPkr'] as num) !=
                money2(entry.amountPkr) ||
            bill.data()!['partyId'] != entry.partyId) {
          return '$refNo was changed in the ledger meanwhile: it is '
              '${moneyPkr(bill.data()!['amountPkr'] as num)} now. Nothing '
              'was changed.';
        }
        approved[i] = entry.byApprover && await settle([bill]);
      }
      // The earlier costs as they stand now, not as the list showed them.
      for (final cost in earlier) {
        final docs = [
          await tx.get(txns.doc(cost.bill.id)),
          await tx.get(txns.doc(cost.back!.id)),
        ];
        final [was, out] = [for (final d in docs) d.data()];
        // The bill is gone from under it: nothing of that cost is owed.
        if (was == null || was['voided'] == true) continue;
        final bill = FinTxn.fromMap(cost.bill.id, was);
        if (out == null || out['voided'] == true) {
          // The entry that cancelled it is gone: the cost stands again, and
          // would be owed beside this one.
          if (!bill.approved) continue;
          return '${cost.back!.refNo}, which cancelled ${bill.refNo}, was '
              'voided meanwhile, so ${bill.refNo}, '
              '${moneyPkr(bill.amountPkr)}, stands again. Nothing was '
              'changed. Look at the costs again.';
        }
        final back = FinTxn.fromMap(cost.back!.id, out);
        // Approved along, the two must cancel out: one of them may have
        // been edited alone since.
        if (!bill.approved || !back.approved) {
          final unequal = unequalWords(CostEntries(bill, back));
          if (unequal != null) return unequal;
        }
        // The rules take no change of an entry of another department than
        // the invoice's, nor of one dated in a closed month. What waits of
        // the pair is approved along when they allow it.
        final moved = bill.dept != txn.dept || back.dept != txn.dept;
        if (!moved && await settle(docs)) continue;
        // Nothing of the pair waits any more, or both halves wait: either
        // way it is left as it is, for it counts nowhere.
        if (back.approved || !bill.approved) continue;
        // The bill counts and cannot be cancelled now: the new cost would be
        // owed beside it.
        return cannotApproveWords(
            back, moved ? CostLocked.otherDepartment : CostLocked.closedMonth,
            cancels: bill);
      }
      void note(String summary) => tx.set(
            _db.collection('activity').doc(),
            ActivityEntry(
              byEmail: _me?.email ?? '',
              dept: _me?.department.id ?? '',
              action: 'finance',
              summary: summary,
            ).toMap(),
          );
      for (final ref in settled.keys) {
        tx.update(ref, {'approved': true});
      }
      if (settled.isNotEmpty) {
        note('Approved with ${txn.refNo}: ${settled.values.join(', ')}');
      }
      for (final (i, (entry, log)) in entries.indexed) {
        tx.set(refs[i], {
          ...entry.toMap()..['attachmentData'] = null,
          'approved': approved[i] ?? entry.approved,
          // A bill always says what it replaces, '' when nothing: a bill
          // without the key was written before this (FinTxn).
          if (entry.voucher == VoucherType.bill)
            'replacesRef': entry.replacesRef,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        });
        note(log);
      }
      return null;
    });
    if (refused != null) throw CostPostRefused(refused);
  }
}

final invoiceCostWriterProvider = Provider<InvoiceCostWriter>(
  (ref) => FirestoreInvoiceCostWriter(
    FirebaseFirestore.instance,
    ref.watch(staffSelfProvider).value,
    ledger: () => ref.read(finTxnsProvider).value ?? const [],
  ),
);

/// The costs of an invoice, by its number, that were sent without an
/// answer, until the clerk knows what became of them. Kept while the
/// console is open: the window may be closed before the ledger shows them.
final unansweredCostsProvider =
    Provider<Map<String, List<FinTxn>>>((ref) => {});

/// Said once, before a cost is posted again: one of [unanswered], the costs
/// of invoice [number] sent before without an answer, is in the ledger
/// after all, or went in and was taken back or changed since. It is then
/// taken off [unanswered]. Null when none is. With [quietWhenThere] a cost
/// on a line that is in the ledger as sent is taken off without a word: a
/// group post goes on with the lines still without a cost.
String? costFoundSince(String number, List<FinTxn> unanswered,
    List<FinTxn> txns, String Function(String vendorId) vendorNameOf,
    {bool quietWhenThere = false}) {
  bool isOneOf(List<FinTxn> bills, FinTxn entry, {bool orVoided = false}) =>
      bills.any((b) =>
          b.refNo == entry.refNo &&
          sameCostEntry(b, entry, orVoided: orVoided));
  final there = standingCostBills(txns)[number] ?? const <FinTxn>[];
  final found = unanswered.where((b) => isOneOf(there, b)).firstOrNull;
  if (found == null) {
    // Another desk may have corrected it or taken it back since.
    final out = [
      for (final l in invoiceCostLines(number, txns))
        if (l.reversed) l.bill
    ];
    final gone =
        unanswered.where((b) => isOneOf(out, b, orVoided: true)).firstOrNull;
    if (gone == null) return null;
    unanswered.remove(gone);
    return '${gone.refNo}, sent before without an answer, went into the '
        'ledger and was cancelled or changed since. Nothing was posted now. '
        'Look at the costs of this invoice, and press again only if this is '
        'another cost.';
  }
  unanswered.remove(found);
  // A group post goes on with the lines that are still without a cost; a
  // cost on no line is named all the same, for the lines would not show it.
  if (quietWhenThere && costLineIndexesOf(found.description).isNotEmpty) {
    return null;
  }
  final to = vendorNameOf(found.partyId ?? '');
  return '${found.refNo}, sent before without an answer, is in the ledger: '
      '${moneyPkr(found.amountPkr)}${to.isEmpty ? '' : ' to $to'}. Nothing '
      'was posted now. Press again only if this is another cost.';
}

/// Which months are closed, asked of the server before a cost is dated
/// in an earlier month.
final costBooksProvider =
    Provider<Future<Books> Function()>((ref) => fetchBooks);

/// Posts the vendor costs entered with the service lines while the
/// invoice was being made (the COST AND MARGIN box's vendor), one
/// Vendor Bill each, tagged for its line so the invoice detail, the
/// vendor ledger and the voucher all show the whole story. A bill
/// already standing for the same line, vendor and amount is left
/// alone, so saving again never posts twice. [before] are the references of
/// the bills the invoice had before its form posted any ([ownCostsOf]).
/// Returns the references posted.
Future<List<String>> postServiceCostLinks({
  required InvoiceCostWriter writer,
  required InvoiceDoc invoice,
  required String invoiceId,
  required List<({ServiceCostLink link, int lineIndex})> costs,
  required List<FinTxn> existingTxns,
  Set<String>? before,
  required String by,
  required bool approved,
  DateTime? now,
}) async {
  final posted = <String>[];
  var next = nextCostNumber(invoice.number, existingTxns);
  for (final c in costs) {
    final link = c.link;
    if (link.vendorId.isEmpty || link.amountPkr <= 0) continue;
    final own = ownCostsOf(invoice, c.lineIndex, link.service, existingTxns,
        before: before);
    if (own.any((b) =>
        b.partyId == link.vendorId && b.amountPkr == link.amountPkr)) {
      continue;
    }
    // One costing per service line, wherever it was entered: a
    // standing bill for this line and service is EDITED (reversed
    // and reposted at the new vendor/amount, in one write), never
    // joined by a second bill. This is the duplicate the owner saw when the
    // same service was costed on the invoice and again elsewhere.
    // Any other bill that stands on the line stays: its vendor would lose
    // it, and nobody was asked. The new one is posted beside it, and the
    // window shows both.
    final standing = own.firstOrNull;
    final title = c.lineIndex < invoice.items.length
        ? invoice.items[c.lineIndex].title
        : '';
    // A line whose removal still waits for an approver: the new cost takes
    // that cost's place, and says so.
    final gone = standing == null
        ? costAwaitingRemovalOn(
            invoice.number, c.lineIndex, link.service, existingTxns,
            invoice: invoice)
        : null;
    final bill = buildCostBill(
      invoice: invoice,
      invoiceId: invoiceId,
      n: next++,
      replacesRef: gone?.refNo ?? '',
      vendorId: link.vendorId,
      vendorName: link.vendorName,
      service: link.service,
      amountPkr: link.amountPkr,
      by: by,
      approved: approved,
      now: now ?? DateTime.now(),
      note: [
        costLineTag(c.lineIndex, title),
        link.working.isNotEmpty
            ? link.working
            : link.perVehicle
            ? perVehicleCostWords(
                currency: link.currency,
                perVehicleFx: link.perPersonFx,
                vehicles: link.persons,
                fxAmount: link.fxAmount,
                fxRate: link.fxRate,
                amountPkr: link.amountPkr)
            : perPersonCostWords(
                currency: link.currency,
                perPersonFx: link.perPersonFx,
                persons: link.persons,
                fxAmount: link.fxAmount,
                fxRate: link.fxRate,
                amountPkr: link.amountPkr),
        if (invoice.bookingNumber.isNotEmpty)
          'Booking ${invoice.bookingNumber}',
        'Customer ${invoice.customerName}',
      ].join(' — '),
      currency: link.currency,
      fxAmount: link.fxAmount,
      fxRate: link.fxRate,
    );
    await writer.post(
        standing == null
            ? bill
            : CorrectedCost(bill,
                replaces: standing,
                reason: 'Costing changed on the invoice',
                now: now),
        logAs: 'Cost ${bill.refNo}: ${moneyPkr(bill.amountPkr)} to '
            '${link.vendorName}');
    posted.add(bill.refNo);
  }
  return posted;
}

/// A cost already worked out elsewhere (Operations' entry on the
/// quotation), offered in the form for Accounts to check and post.
typedef CostPrefill = ({
  String vendorId,
  String service,
  String currency,
  num amount,
  double rate,
  String note,

  /// The quotation line the cost was entered for ('' = none), used to
  /// find the matching line of the invoice.
  String lineTitle,
});

Future<void> showInvoiceCosts(
  BuildContext context,
  InvoiceDoc invoice, {
  CostPrefill? prefill,
  String placing = '',
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => InvoiceCostsDialog(
      invoice: invoice, prefill: prefill, placing: placing),
);

class InvoiceCostsDialog extends ConsumerStatefulWidget {
  const InvoiceCostsDialog(
      {super.key, required this.invoice, this.prefill, this.placing = ''});
  final InvoiceDoc invoice;
  final CostPrefill? prefill;

  /// The reference of a cost of the whole invoice: the window opens on the
  /// question which service it paid for. '' opens it as always.
  final String placing;

  @override
  ConsumerState<InvoiceCostsDialog> createState() => _State();
}

class _State extends ConsumerState<InvoiceCostsDialog> {
  String _vendorId = '';
  // The line's own service first (owner, 22 Dec): a Dubai-visa line
  // on a ticketing-department invoice is a visa cost, never Air
  // Ticket. The department is only the fallback for a line that
  // names no service.
  late String _service = _initialService();

  String _initialService() {
    for (var i = 0; i < widget.invoice.items.length; i++) {
      final choices = costChoicesForLine(widget.invoice.items[i].title,
          fallback: widget.invoice.dept);
      if (choices.services.length == 1) return choices.services.single;
    }
    return kCostServices.containsKey(widget.invoice.dept)
        ? widget.invoice.dept
        : '';
  }
  String _currency = 'PKR';
  final _amount = TextEditingController();
  final _rate = TextEditingController();
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  /// The invoice line the cost in the form is for; null = none.
  int? _line;

  /// True once the operator asked for every vendor, not the service's.
  bool _allVendors = false;

  /// True while entering a cost that belongs to no line of the invoice.
  bool _other = false;

  /// How a hotel cost is entered (owner, 20 Dec): per person
  /// sharing, per room per night, or one total for the stay.
  HotelRateMode _hotelMode = HotelRateMode.perPerson;

  ({List<String> services, bool package}) _choices(int i) => costChoicesForLine(
    widget.invoice.items[i].title,
    fallback: widget.invoice.dept,
  );

  /// Whether the line's own words name its service or a package, rather
  /// than the invoice's department standing in for them.
  bool _namesItself(int i) {
    final own = costChoicesForLine(widget.invoice.items[i].title);
    return own.package || own.services.length == 1;
  }

  /// The form is open: a service was chosen, or the invoice lists none.
  bool get _entering => _line != null || _other || widget.invoice.items.isEmpty;

  /// The posted cost being corrected: saving reverses it and posts
  /// the corrected one in its place.
  InvoiceCostLine? _editing;

  /// The cost in the form, as often as it was sent and no answer came: it
  /// may be in the ledger all the same. Each time it went out under the
  /// next free number of the list, so no more than one of them got in.
  final _sent = <FinTxn>[];

  /// These, and those of a form or a window that was left since.
  List<FinTxn> get _unanswered => ref
      .read(unansweredCostsProvider)
      .putIfAbsent(widget.invoice.number, () => []);

  /// True when [entry] is one of [bills], not merely one like it.
  static bool _isOneOf(List<FinTxn> bills, FinTxn entry,
          {bool orVoided = false}) =>
      bills.any((b) =>
          b.refNo == entry.refNo &&
          sameCostEntry(b, entry, orVoided: orVoided));

  /// The whole bill the box was filled from: the cost entered on the
  /// booking or the quotation, or the posted bill being corrected. It is
  /// dropped once somebody types over it on a line, and once it is
  /// posted. Read as a rate per night, or shared per person and
  /// multiplied back, it would post another sum. Its service is '' for a
  /// cost that names none (insurance): it goes wherever it is put.
  ({String service, String currency, num amount})? _carried;

  /// That bill when it is one for [service] in the currency of the form.
  num? _carriedFor(String service) {
    final c = _carried;
    return c != null &&
            (c.service.isEmpty || c.service == service) &&
            c.currency == _currency &&
            c.amount > 0
        ? c.amount
        : null;
  }

  void _pick(int i, String service) => setState(() {
    // The cost that was open is out of the ledger since. When it was not
    // this form that corrected it, another desk did, and what the form
    // still holds is that old cost: put on this line it was posted twice.
    final was = _editing?.bill;
    final out = was != null && _isOut(was);
    if (out) {
      _editing = null;
      _carried = null;
      _backToNew();
    }
    final gone = out &&
        _standing(_sent, ref.read(finTxnsProvider).value ?? const []) == null;
    if (gone) {
      _vendorId = '';
      _amount.clear();
      _note.clear();
      _sent.clear();
    }
    // How the figure in the box reads so far: with no line chosen it is
    // the whole bill.
    final way = _line == null
        ? HotelRateMode.total
        : _isHotel
        ? _hotelMode
        : HotelRateMode.perPerson;
    // The bills behind the form: the posted one being corrected, and what
    // was sent without an answer. One that stands on no line is put on this
    // line: saving takes it back and posts it here, or there would be two
    // bills for one cost. Any other pick starts a cost of its own.
    final onNoLine =
        [?_editing?.bill, ..._sent].any((b) => _lineOf(b) == null);
    if (!onNoLine || service != _service) {
      // The sum of a posted bill stays with that bill's own line.
      // And so does its day.
      if (_editing != null) _carried = null;
      _editing = null;
      _sent.clear();
      _backToNew();
    }
    _line = i;
    _other = false;
    _service = service;
    _error = gone
        ? '${was.refNo} was changed or cancelled meanwhile, so the form was '
            'emptied. Enter a cost here only if it is another one.'
        : null;
    final bill = _carriedFor(service);
    if (bill != null) return _fill(bill);
    if (_carried != null) _amount.clear();
    // A figure that stays in the box keeps its meaning: a total never
    // turns into a rate per person per night. An empty box opens in the
    // basis the invoice line was sold in (owner, 22 Dec): a hotel sold
    // per room per night is costed per room per night unless Accounts
    // taps another button. A line that does not say its basis opens as
    // it always did.
    _hotelMode = _amount.text.trim().isEmpty
        ? (hotelModeOfInvoiceLine(widget.invoice.items[i]) ??
            HotelRateMode.perPerson)
        : way;
  });

  /// Puts a whole bill in the box: a hotel as the total of the stay,
  /// every other line as the share of one person or one vehicle.
  void _fill(num total) {
    if (_isHotel) {
      _hotelMode = HotelRateMode.total;
      _amount.text = '${money2(total)}';
    } else {
      _amount.text = '${_units > 0 ? money2(total / _units) : money2(total)}';
    }
  }

  /// Somebody typed in the box. On a line that is a rate of its own; with
  /// no line chosen it corrects the whole bill that was carried in.
  void _typed() => setState(() {
    final c = _carried;
    _carried = c == null || _line != null
        ? null
        : (service: c.service, currency: _currency, amount: _whole);
  });

  /// True when the list shows [bill] taken back or voided.
  bool _isOut(FinTxn bill) => invoiceCostLines(widget.invoice.number,
          ref.read(finTxnsProvider).value ?? const [])
      .any((l) => l.reversed && l.bill.refNo == bill.refNo);

  /// Which service each cost of this invoice is for, as [txns] has them or,
  /// without, as the ledger does now.
  CostPlaces _places([List<FinTxn>? txns]) => CostPlaces(
      widget.invoice,
      invoiceCostLines(widget.invoice.number,
          txns ?? ref.read(finTxnsProvider).value ?? const []));

  /// The line of this invoice [bill] stands on, or null.
  int? _lineOf(FinTxn bill) => costLinesOf(
          bill,
          widget.invoice,
          invoiceCostLines(widget.invoice.number,
              ref.read(finTxnsProvider).value ?? const []))
      .firstOrNull;

  /// True when [l] is the one cost of a single-service line, which
  /// carries its own Edit and Remove.
  bool _onLine(CostPlaces places, InvoiceCostLine l) {
    final i = places.linesOf(l.bill.refNo).firstOrNull;
    return i != null &&
        widget.invoice.status != 'cancelled' &&
        _choices(i).services.length == 1 &&
        places.onLine(i).length == 1;
  }

  /// The costs of the whole invoice of which it was said in this window that
  /// they are other costs than the one being added.
  final _otherCosts = <String>{};

  String _vendorNameOf(FinTxn bill) =>
      (ref.read(partiesProvider).value ?? const <Party>[])
          .where((p) => p.id == bill.partyId)
          .firstOrNull
          ?.name ??
      'Vendor removed';

  /// Line [i] in a question, with the part of a package [service] is.
  String _lineWords(int i, String service) => [
        widget.invoice.items[i].title,
        if (_choices(i).services.length > 1)
          costChoiceLabel(service, package: _choices(i).package),
      ].join(' · ');

  /// Asks which service a cost of the whole invoice paid for, and puts it
  /// there.
  Future<void> _sayWhich(InvoiceCostLine l) async {
    final service = costServiceOf(l.bill);
    final options = _places().linesFor(l);
    final line = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('cost-which-service'),
        title: const Text('Which service did it pay for?'),
        content: SizedBox(
          width: dialogWidth(context, 520),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${moneyPkr(l.bill.amountPkr)} to '
                  '${_vendorNameOf(l.bill)}, ${l.bill.refNo}.',
                  style: AppType.body(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: AppSpace.sm),
                for (final (:line, :free) in options)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.xs2),
                    child: OutlinedButton(
                      key: ValueKey('cost-which-$line'),
                      style: OutlinedButton.styleFrom(
                          alignment: Alignment.centerLeft),
                      onPressed:
                          free ? () => Navigator.pop(context, line) : null,
                      child: Text('${_lineWords(line, service)}'
                          '${free ? '' : ' · has its cost'}'),
                    ),
                  ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  'The cost is taken back and posted again for that service: '
                  'the same vendor, amount and day. What the vendor is owed '
                  'stays the same.',
                  style: AppType.bodySmall(color: cc.textSecondary),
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
      ),
    );
    if (line != null && mounted) await _putOn(l, line);
  }

  /// Puts a cost of the whole invoice on line [i], as Edit and a press on
  /// the line do: it is taken back and posted there. Nothing is written
  /// before the question that follows is answered.
  Future<void> _putOn(InvoiceCostLine l, int i) async {
    final txns = ref.read(finTxnsProvider).value;
    if (txns == null) return;
    _edit(l);
    _pick(i, _service);
    await _post(txns, [
      for (final p in ref.read(partiesProvider).value ?? const <Party>[])
        if (p.type == 'vendor' && (p.enabled || p.id == _vendorId)) p,
    ]);
  }

  /// "Add cost" on line [i]. A cost of the same kind that is posted for the
  /// whole invoice may be the cost of this very service: that is asked
  /// first, once for each, or the vendor would be owed it twice.
  Future<void> _addCost(int i, String service) async {
    // A cost on no service that is open in the form is put on this line by
    // the pick itself.
    final placing =
        [?_editing?.bill, ..._sent].any((b) => _lineOf(b) == null);
    final maybe = [
      for (final l in _places().whole)
        if (costServiceOf(l.bill) == service &&
            !_otherCosts.contains(l.bill.refNo))
          l,
    ];
    if (placing || maybe.isEmpty) return _pick(i, service);
    final answer = await showDialog<(InvoiceCostLine?,)>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('cost-is-it-this'),
        title: const Text('Is it a cost that is posted already?'),
        content: SizedBox(
          width: dialogWidth(context, 520),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final l in maybe) ...[
                  Text(
                    '${onNoServiceWords(l.bill)}.',
                    style: AppType.body(color: cc.textPrimary)
                        .copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '${_vendorNameOf(l.bill)} · ${l.bill.refNo}',
                    style: AppType.bodySmall(color: cc.textSecondary),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  FilledButton(
                    key: ValueKey('cost-it-is-${l.bill.refNo}'),
                    onPressed: () => Navigator.pop(context, (l,)),
                    child: const Text('Yes, it paid for this service'),
                  ),
                  const SizedBox(height: AppSpace.md),
                ],
                Text(
                  'Service: ${_lineWords(i, service)}. Entered a second '
                  'time, the vendor would be owed the cost twice.',
                  style: AppType.bodySmall(color: cc.textSecondary),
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
          OutlinedButton(
            key: const ValueKey('cost-is-another'),
            onPressed: () => Navigator.pop(context, (null,)),
            child: const Text('No, add another cost'),
          ),
        ],
      ),
    );
    if (answer == null || !mounted) return;
    if (answer.$1 case final l?) return _putOn(l, i);
    _otherCosts.addAll([for (final l in maybe) l.bill.refNo]);
    _pick(i, service);
  }

  /// Opens the form on a posted cost, filled with what was posted.
  void _edit(InvoiceCostLine l) {
    final service = costServiceOf(l.bill);
    final foreign = l.bill.currency != 'PKR' && l.bill.amountFx > 0;
    setState(() {
      // Another cost than the one sent without an answer.
      if (_editing?.bill.refNo != l.bill.refNo) _sent.clear();
      _line = _lineOf(l.bill);
      _other = _line == null;
      // The bill's own cost account first: an edit re-posts the service
      // the cost was posted as. The line's single choice names it only
      // for a bill whose account says nothing.
      if (kCostServices.containsKey(service)) {
        _service = service;
      } else if (_line != null && _choices(_line!).services.length == 1) {
        _service = _choices(_line!).services.single;
      }
      _vendorId = l.bill.partyId ?? '';
      _currency = foreign ? l.bill.currency : 'PKR';
      // The bill stores its total; the box is per unit (per person,
      // or per vehicle for transport).
      final units = _line == null
          ? 0
          : costUnitsOnInvoiceLine(widget.invoice.items[_line!]);
      final total = foreign ? l.bill.amountFx : l.bill.amountPkr;
      if (_isHotel) {
        // How the hotel cost was entered is read back from the bill
        // (per person per night, per room per night) so the box shows
        // the rate that was typed; a total, or a bill from before the
        // hotel ways, opens as Total with the very sum — never the sum
        // divided by persons × nights (46e73a4f).
        final entered = hotelEntryOf(l.bill);
        final same = entered != null &&
            hotelModeTotal(entered.mode, entered.rate,
                    persons: _hotelPersons,
                    rooms: _hotelRooms,
                    nights: _hotelNights) ==
                total;
        _hotelMode = same ? entered.mode : HotelRateMode.total;
        _amount.text = '${money2(same ? entered.rate : total)}';
      } else {
        _amount.text = '${units > 0 ? money2(total / units) : money2(total)}';
      }
      _rate.text = foreign ? '${l.bill.fxRate}' : '';
      // The corrected cost stays on the day the cost was booked: on
      // today's date last month lost it.
      _dateOfNew ??= _costDate;
      _costDate = l.bill.date.toLocal();
      _note.clear();
      _error = null;
      _editing = l;
      _carried = (service: _service, currency: _currency, amount: total);
    });
  }

  /// Units on the line being costed: persons, or vehicles for
  /// transport — its rate is per vehicle for the route, however
  /// many people ride in it (0 = no line / not stated).
  int get _units => _line == null
      ? 0
      : costUnitsOnInvoiceLine(widget.invoice.items[_line!]);

  bool get _perVehicle =>
      _line != null && isTransportLine(widget.invoice.items[_line!]);

  bool get _isHotel => _line != null && _hotelAt(_line!);

  /// The hotel ways belong to a hotel COST on a hotel line. A visa or a
  /// transfer costed on a line that also carries hotel dates keeps its
  /// own rule (per person, per vehicle): it is never worked out by the
  /// night.
  bool _hotelAt(int i) =>
      _service == 'hotels' && isHotelLine(widget.invoice.items[i]);

  int get _hotelPersons {
    if (_line == null) return 1;
    final n = personsOnInvoiceLine(widget.invoice.items[_line!]);
    return n < 1 ? 1 : n;
  }

  int get _hotelRooms =>
      _line == null ? 1 : roomsOnInvoiceLine(widget.invoice.items[_line!]);

  int get _hotelNights =>
      _line == null ? 1 : nightsOnInvoiceLine(widget.invoice.items[_line!]);

  /// Rooms, nights and persons as the line itself states them (0 when
  /// it does not), for the words; the sums use [_hotelRooms],
  /// [_hotelNights] and [_hotelPersons], which answer at least 1.
  String _stayFactsOf(InvoiceItem item) => hotelStayFacts(
      rooms: roomsStatedOnInvoiceLine(item),
      nights: nightsStatedOnInvoiceLine(item),
      persons: personsOnInvoiceLine(item));

  /// The bill total for one line in the form's own terms: a hotel
  /// by its mode, transport per vehicle, else per person.
  num _billFxFor(int i) {
    // Nobody typed over it: the bill as it was brought in, to the paisa.
    final bill = i == _line ? _carriedFor(_service) : null;
    if (bill != null) return money2(bill);
    final item = widget.invoice.items[i];
    if (_hotelAt(i)) {
      return hotelModeTotal(_hotelMode, _whole,
          persons: personsOnInvoiceLine(item) < 1
              ? 1
              : personsOnInvoiceLine(item),
          rooms: roomsOnInvoiceLine(item),
          nights: nightsOnInvoiceLine(item));
    }
    final units = costUnitsOnInvoiceLine(item);
    return money2(_whole * (units < 1 ? 1 : units));
  }

  String _costWordsFor(int i, num billFx, num amountPkr) {
    final item = widget.invoice.items[i];
    if (_hotelAt(i)) {
      return hotelModeCalculation(_hotelMode, _currency, _whole,
          persons: personsOnInvoiceLine(item) < 1
              ? 1
              : personsOnInvoiceLine(item),
          rooms: roomsOnInvoiceLine(item),
          nights: nightsOnInvoiceLine(item),
          then: _currency == 'PKR'
              ? ''
              : ' at ${costRateWords(_num(_rate))} '
                  '= PKR ${MoneyFormat().format(amountPkr)}');
    }
    final units = costUnitsOnInvoiceLine(item);
    return isTransportLine(item)
        ? perVehicleCostWords(
            currency: _currency,
            perVehicleFx: _whole,
            vehicles: units < 1 ? 1 : units,
            fxAmount: billFx,
            fxRate: _num(_rate),
            amountPkr: amountPkr)
        : perPersonCostWords(
            currency: _currency,
            perPersonFx: _whole,
            persons: units < 1 ? 1 : units,
            fxAmount: billFx,
            fxRate: _num(_rate),
            amountPkr: amountPkr);
  }

  /// How the bill of line [i] is worked out from the figure in the box.
  String _wayOf(int i) => _hotelAt(i)
      ? 'night'
      : isTransportLine(widget.invoice.items[i])
      ? 'vehicle'
      : 'person';

  String get _unitWord => _perVehicle ? 'vehicle' : 'person';

  /// How the figure in the box reads, in the question for [lines] lines.
  String _rateWord(int lines) => !_isHotel
      ? 'per $_unitWord'
      : switch (_hotelMode) {
          HotelRateMode.perPerson => 'per person per night',
          HotelRateMode.perPersonStay => 'per person for the stay',
          HotelRateMode.perRoomNight => 'per room per night',
          HotelRateMode.total =>
            'for the stay${lines == 1 ? '' : ', on each line'}',
        };

  String get _costWords =>
      _line == null ? '' : _costWordsFor(_line!, _billFx, _pkr);

  String get _fullNote => [
    if (_line != null)
      costLineTag(_line!, widget.invoice.items[_line!].title)
    else if (widget.invoice.items.isNotEmpty)
      kWholeInvoiceNote,
    if ((_units > 0 || _isHotel) && _whole > 0) _costWords,
    if (_note.text.trim().isNotEmpty) _note.text.trim(),
  ].join(' — ');

  /// The line of the invoice a cost entered on the quotation is for:
  /// the one line that takes its service, or among several the one
  /// that carries the quotation line's name.
  int? _lineFor(String service, String lineTitle) {
    final items = widget.invoice.items;
    final takes = [
      for (var i = 0; i < items.length; i++)
        if (_choices(i).services.contains(service)) i,
    ];
    if (takes.length == 1) return takes.single;
    final name = lineTitle.split(',').first.trim().toLowerCase();
    if (name.isEmpty) return null;
    final named = [
      for (final i in takes)
        if (items[i].title.toLowerCase().contains(name)) i,
    ];
    return named.length == 1 ? named.single : null;
  }

  @override
  void initState() {
    super.initState();
    if (widget.placing.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final l = !mounted
            ? null
            : _places()
                .whole
                .where((l) => l.bill.refNo == widget.placing)
                .firstOrNull;
        if (l != null) _sayWhich(l);
      });
      return;
    }
    final p = widget.prefill;
    if (p == null) {
      _fromBooking();
      return;
    }
    _apply(p);
  }

  /// '' or the booking the vendor and cost were taken from.
  String _bookingSource = '';
  String _bookingCost = '';

  /// The cost the booking filled in; its service is '' when it names none.
  ({String service, String currency, num amount})? _booked;

  /// The form is on the service the booking's cost is for.
  bool get _onBooking =>
      _bookingSource.isNotEmpty &&
      (_booked!.service.isEmpty || _booked!.service == _service);

  /// The booking's own figure stands in the box: not typed over, not in
  /// another currency, and not the sum of a posted bill.
  bool get _filledIn =>
      _onBooking &&
      _editing == null &&
      _carried == _booked &&
      _carriedFor(_service) != null;

  /// Opened without a prefill on an invoice raised from a booking: the
  /// vendor and purchase cost entered on that booking fill the form, so
  /// they are not typed a second time. Nothing is posted by this.
  void _fromBooking() {
    final number = widget.invoice.bookingNumber;
    if (number.isEmpty) return;
    Future.wait([
      ref.read(bookingCostsProvider.future),
      ref.read(confirmedBookingsProvider.future),
    ]).then((got) {
      if (!mounted || _amount.text.trim().isNotEmpty) return;
      final all = got[0] as Map<String, BookingCosts>;
      final booking = (got[1] as List<ConfirmedBooking>)
          .where((b) => b.number == number)
          .firstOrNull;
      final costs = all[number];
      if (booking == null || costs == null) return;
      final standing = invoiceCostLines(number.isEmpty ? '' : widget.invoice.number,
              ref.read(finTxnsProvider).value ?? const <FinTxn>[])
          .where((l) => !l.reversed)
          .length;
      // The first service of the booking whose cost is not yet a bill.
      final open = [
        for (final c in booking.components)
          // A cost that is already a vendor bill (linked, or posted
          // with the invoice) is never offered for posting again.
          if ((costs.components[c.id] ?? 0) > 0 &&
              !costs.links.containsKey(c.id))
            c,
      ];
      final at = standing -
          costs.links.values.where((l) => l.posted).length;
      if (at < 0 || at >= open.length) return;
      final c = open[at];
      final f = costs.fx[c.id];
      final fx = f != null && (double.tryParse(f.rate) ?? 0) > 0;
      setState(() {
        _apply((
          vendorId: c.supplierId,
          service: vendorServiceOf(c.kind),
          currency: fx ? f.currency : 'PKR',
          amount: fx
              ? num.tryParse(f.amount.replaceAll(',', '')) ?? 0
              : costs.components[c.id]!,
          rate: fx ? double.parse(f.rate) : 0,
          note: 'Booking $number'
              '${c.supplierRef.isEmpty ? '' : ' · ${c.supplierRef}'}',
          lineTitle: '',
        ));
        _bookingSource = number;
        _booked = _carried;
        _bookingCost = fx
            ? '${f.currency} ${f.amount} at ROE ${f.rate} = '
                '${moneyPkr(costs.components[c.id]!)}'
            : moneyPkr(costs.components[c.id]!);
      });
    }).catchError((_) {});
  }

  void _apply(CostPrefill p) {
    _vendorId = p.vendorId;
    // A cost that names no cost service (travel insurance) goes by the
    // category of the invoice, never by whatever its first line is.
    final own = kCostServices.containsKey(p.service) ? p.service : '';
    _service = own.isNotEmpty
        ? own
        : kCostServices.containsKey(widget.invoice.dept)
        ? widget.invoice.dept
        : '';
    _currency = p.currency;
    if (p.currency != 'PKR') _rate.text = '${p.rate}';
    _note.text = p.note;
    _line = _lineFor(_service, p.lineTitle);
    _other = _line == null;
    // A prefill carries the bill total. A hotel opens as "Total" with
    // that very sum; every other service is entered per unit.
    _carried = (service: own, currency: p.currency, amount: p.amount);
    _fill(p.amount);
  }

  @override
  void dispose() {
    _amount.dispose();
    _rate.dispose();
    _note.dispose();
    super.dispose();
  }

  double _num(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '').trim()) ?? 0;

  /// The day the cost belongs to in the vendor ledger.
  DateTime _costDate = DateTime.now();

  /// The day chosen for new costs, kept while an older one is corrected.
  DateTime? _dateOfNew;

  void _backToNew() {
    _costDate = _dateOfNew ?? _costDate;
    _dateOfNew = null;
  }

  /// The chosen vendor's account. Null when it was deleted meanwhile;
  /// the form then says so, where the button did nothing at all.
  Party? _vendorAmong(List<Party> vendors) {
    final vendor = vendors.where((v) => v.id == _vendorId).firstOrNull;
    if (vendor == null) {
      setState(() => _error = 'The vendor of this cost is no longer in the '
          'list. Choose the vendor again.');
    }
    return vendor;
  }

  /// The amount box is the cost PER UNIT (owner rule: costing is
  /// per service, per person, never a lump-sum total; transport is
  /// per vehicle for the route). The bill the ledger posts is
  /// unit cost × units.
  num get _billFx => _line == null
      ? money2(_whole * (_units < 1 ? 1 : _units))
      : _billFxFor(_line!);

  num get _pkr =>
      _currency == 'PKR' ? _billFx : pkrFor(_billFx, _num(_rate));

  /// The per-unit amount box (rupees, or riyals/dollars).
  num get _whole => money2(_num(_amount));

  /// The scrolling form with the error text under it, in front of the
  /// buttons. It used to be the last line of the form, and after a press
  /// on a tall form the window did not move to it: the clerk saw a press
  /// without an answer (release 23 review). The error has room of its own:
  /// the form may take two thirds of the height and the error one third,
  /// each less when it needs less, and the error scrolls inside its share.
  /// Neither can push the other off the screen, and nothing overflows
  /// under the buttons, as a long refusal did on a phone with large text
  /// (release 23, round 3).
  Widget _errorBelow(Widget form) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(flex: 2, child: form),
          if (_error != null) ...[
            const SizedBox(height: AppSpace.sm),
            Flexible(
              child: SingleChildScrollView(
                child: Text(
                  _error!,
                  key: const ValueKey('cost-error'),
                  style: AppType.bodySmall(color: cc.error),
                ),
              ),
            ),
          ],
        ],
      );

  /// Runs [work], the write, and says [done] when it went through. A
  /// refusal is said under the form; [newCost] is true when a cost is
  /// being entered, for the ledger's reasons differ from a correction's.
  Future<void> _guard(Future<void> Function() work, String done,
      {bool newCost = false}) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } on CostPostRefused catch (e) {
      _error = e.message;
    } catch (e) {
      // The ledger's rules refused it, or no answer came back.
      _error = _refused(e)
          ? ledgerRefusedWords(correction: !newCost)
          : _noAnswer;
    }
    if (mounted) setState(() => _busy = false);
  }

  /// From the answer to a question to the end of the write the window is
  /// busy: the buttons take no second press, and the clerk sees it working
  /// while the entries are read afresh, also on a slow line (release 23,
  /// round 3: the buttons stayed live during those reads, and a second
  /// press asked the same question again). Every way out of [work], a
  /// refusal as well as the write's end, leaves the window free again.
  Future<void> _working(Future<void> Function() work) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  /// True when [e] is an answer: the ledger did not take the entry. Any
  /// other error may be the loss of the answer alone.
  static bool _refused(Object e) => isCostPostRefusal(e);

  static const _noAnswer =
      'No answer came back, so this may have gone through already. Check '
      'your connection and try again; nothing is entered twice.';

  /// Why no cost can be dated on the cost date, or null. The ledger takes
  /// nothing dated in a closed month, and does not say why. No answer from
  /// the server is no refusal: the ledger's own rules still stand.
  Future<String?> _closedMonth() async {
    final month = monthKey(_costDate);
    // The month that is running cannot be closed.
    if (month.compareTo(monthKey(DateTime.now())) >= 0) return null;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? closed;
    try {
      final books = await ref
          .read(costBooksProvider)()
          .timeout(const Duration(seconds: 10));
      if (books.isClosed(_costDate)) {
        closed = '${monthName(month)} is closed, so no cost can be dated in '
            'it. Nothing was changed. Choose a later cost date, or ask the '
            'CEO to reopen the month.';
      }
    } catch (_) {}
    if (mounted) setState(() => _busy = false);
    return closed;
  }

  /// The costing standing on line [i] for the service of the form.
  LineCosting? _costingOn(int i, List<FinTxn> txns, List<Party> vendors) =>
      costingForLine(widget.invoice, i, txns,
          service: _service,
          vendorNameOf: (id) =>
              vendors.where((v) => v.id == id).firstOrNull?.name ?? '',
          personsOf: costUnitsOnInvoiceLine);

  /// The cost the form holds now, as bill [n] of the invoice. [replacesRef]
  /// names the cost of the line whose removal still waits, whose place it
  /// takes.
  FinTxn _cost(int n, Party vendor, {String replacesRef = ''}) {
    final perms = ref.read(finPermsProvider);
    return buildCostBill(
      invoice: widget.invoice,
      n: n,
      replacesRef: replacesRef,
      vendorId: vendor.id,
      vendorName: vendor.name,
      service: _service,
      amountPkr: _pkr,
      by: perms.email,
      approved: perms.can('approve'),
      now: _costDate,
      note: _fullNote,
      currency: _currency,
      fxAmount: _billFx,
      fxRate: _num(_rate),
    );
  }

  /// What is said when [bill] is in the ledger. A change or a cost that
  /// waits for an approver is not yet in the vendor's balance.
  static String _done(FinTxn bill, Party vendor) => bill.approved
      ? bill is CorrectedCost
          ? 'Cost changed.'
          : 'Cost posted to ${vendor.name}.'
      : bill is CorrectedCost
          ? 'Change saved. It counts once a finance approver approves it.'
          : 'Cost saved. It counts once a finance approver approves it.';

  /// The cost in the form is posted: the form is closed.
  void _close() {
    _unanswered.removeWhere(_sent.contains);
    // The next cost has a moment of its own: also when it is just like this
    // one, it is not taken for the same one sent again (sameCostEntry).
    _backToNew();
    _costDate = _costDate.add(const Duration(milliseconds: 1));
    _amount.clear();
    _note.clear();
    setState(() {
      // Posted: no longer "not yet posted, filled in below".
      if (_editing == null && _onBooking) _bookingSource = '';
      _line = null;
      _other = false;
      _editing = null;
      _sent.clear();
      _carried = null;
      _error = null;
    });
  }

  /// The one of [bills] that the ledger shows standing.
  FinTxn? _standing(List<FinTxn> bills, List<FinTxn> txns) {
    if (bills.isEmpty) return null;
    final there =
        standingCostBills(txns)[widget.invoice.number] ?? const <FinTxn>[];
    return bills.where((b) => _isOneOf(there, b)).firstOrNull;
  }

  /// Said once, before a new cost is posted beside it: a cost sent without
  /// an answer, from a form left since, is in the ledger after all. What is
  /// in the form now may be that cost, entered again.
  String? _foundSince(List<FinTxn> txns, List<Party> vendors,
      {bool group = false}) {
    final before = [..._unanswered];
    final said = costFoundSince(widget.invoice.number, _unanswered, txns,
        (id) => vendors.where((v) => v.id == id).firstOrNull?.name ?? '',
        quietWhenThere: group);
    // What is known of now is no longer "sent" from this form either.
    _sent.removeWhere((b) => before.contains(b) && !_unanswered.contains(b));
    return said;
  }

  /// The answer that was lost is read from the list: the cost stands in
  /// the ledger, and the form, when it still holds that very cost, closes
  /// as after any other. True when it did. Not while a write is under way,
  /// unless [txns] was read [afresh] after a question, in the window's own
  /// busy time.
  bool _heard(List<FinTxn>? txns, List<Party> vendors, {bool afresh = false}) {
    final there =
        (_busy && !afresh) || txns == null ? null : _standing(_sent, txns);
    final vendor = vendors.where((v) => v.id == _vendorId).firstOrNull;
    if (there == null ||
        vendor == null ||
        !kCostServices.containsKey(_service) ||
        !sameCostEntry(there, _cost(0, vendor))) {
      return false;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(_done(there, vendor))));
    _close();
    return true;
  }

  static const _changedMeanwhile = 'What belongs to this cost changed on '
      'another desk while the question was open. Nothing was changed. Look '
      'at the costs again.';

  /// The cost entries of this invoice as the writer's store has them now,
  /// in [list], the list behind the window, which may lag behind another
  /// desk's write while a question was open; null when the store does not
  /// answer, for the list is then no leave to write (release 23, round 3:
  /// it posted into a double on a lagging list). A writer with no store of
  /// its own has nothing fresher than the list.
  Future<List<FinTxn>?> _current(List<FinTxn> list) {
    final writer = ref.read(invoiceCostWriterProvider);
    if (writer is CostEntriesReader) {
      return (writer as CostEntriesReader)
          .currentCostEntries(widget.invoice.number, list);
    }
    return Future.value(list);
  }

  /// Said when [_current] could not read the entries: nothing is written.
  String get _unread => entriesUnreadWords(widget.invoice.number);

  /// Why nothing can be posted after the question, or null: the invoice
  /// has moved to another department while this window was open, so the
  /// ledger takes no entry with the department it opened with. [old] is
  /// the bill a change or a removal would cancel, and [todo] names what
  /// was wanted of it ('change it'). An invoice this account cannot read
  /// is left to the rules.
  Future<String?> _movedMeanwhile(FinTxn? old, String todo) async {
    final inv = widget.invoice;
    if (inv.id.isEmpty) return null;
    final dept = await invoiceDeptOf(inv.id);
    if (dept == null || dept == inv.dept) return null;
    return old != null
        ? _movedWords(old, todo)
        : 'The invoice has moved to another department while this window '
            'was open, so the ledger takes no cost with the department it '
            'opened with. Close this window and open the invoice again. '
            'Nothing was posted.';
  }

  /// What the writer approves along with [entries], for the question, and
  /// the sentence that says so; or why it will post nothing: an earlier
  /// cost of the service was cancelled, and the entry that did that waits
  /// for an approver but cannot be approved any more. [lock] says which
  /// entries the ledger takes no change of. The writer decides the same
  /// again from the database when it writes.
  ({Set<String> approves, String also, String? refused}) _settling(
      Iterable<FinTxn> entries, List<FinTxn> txns, CostLock lock) {
    if (!ref.read(finPermsProvider).can('approve')) {
      return (approves: const {}, also: '', refused: null);
    }
    final refs = <String>{};
    for (final entry in entries) {
      final s = settlingOf(entry, txns, locked: lock);
      if (s.refused != null) {
        return (approves: const {}, also: '', refused: s.refused);
      }
      refs.addAll(s.approves.map((x) => x.refNo));
    }
    final one = refs.length == 1;
    return (
      approves: refs,
      also: refs.isEmpty
          ? ''
          : ' ${refs.join(' and ')} still ${one ? 'waits' : 'wait'} for '
              'approval and ${one ? 'is' : 'are'} approved with it.',
      refused: null
    );
  }

  /// Named, not approved along: a cost of another service on the same line
  /// whose removal still waits. The vendor is owed it until an approver
  /// acts, while the line shows no cost for it.
  String _stillOwedOn(FinTxn bill, List<FinTxn> txns, Set<String> approving) {
    final lines = costLinesOf(bill, widget.invoice,
        invoiceCostLines(widget.invoice.number, txns));
    if (lines.isEmpty) return '';
    final places = _places(txns);
    final backs = <String, FinTxn>{};
    for (final t in txns) {
      if (t.voucher == VoucherType.journal &&
          !t.voided &&
          t.refNo.endsWith('-REV')) {
        backs[t.refNo] = t;
      }
    }
    final owed = <String>[];
    for (final t in txns) {
      if (t.voucher != VoucherType.bill ||
          t.voided ||
          !t.approved ||
          !t.refNo.startsWith('${widget.invoice.number}-COST-') ||
          !places.linesOf(t.refNo).any(lines.contains)) {
        continue;
      }
      final back = backs[costReversalRef(t.refNo)];
      if (back == null || back.approved || approving.contains(back.refNo)) {
        continue;
      }
      owed.add('${t.refNo}, ${moneyPkr(t.amountPkr)},');
    }
    if (owed.isEmpty) return '';
    final one = owed.length == 1;
    return ' ${owed.join(' and ')} ${one ? 'is' : 'are'} still owed for this '
        'line until ${one ? 'its' : 'their'} removal is approved.';
  }

  /// What becomes of [old] when a change of it is saved: an approver
  /// cancels it at once; another desk leaves it to be cancelled. One that
  /// waits and [locked] says cannot be approved (its month is closed) stays
  /// waiting with the entry that cancels it: the two count nowhere.
  static String _oldGoes(FinTxn old, bool approver, CostLocked? locked) =>
      !approver
          ? 'is to be cancelled and'
          : old.approved
              ? 'is cancelled and'
              : locked != null
                  ? 'waited for approval and cannot be approved now, for '
                      '${locked.because}. It stays waiting with the entry '
                      'that cancels it, and the two count nowhere.'
                  : 'waited for approval. It is approved and cancelled in '
                      'one step, and';

  /// Said of [bill], which carries the department the invoice had when it
  /// was entered: the ledger takes no change of it now.
  static String _movedWords(FinTxn bill, String todo) =>
      '${bill.refNo} carries the department the invoice had when it was '
      'entered, and the invoice has moved to another department since, so '
      'the ledger takes no change of it now. Put the department back, then '
      '$todo. Nothing was changed.';

  /// Said to a desk that cannot approve: the change waits, and [old] stays
  /// owed while it counts.
  static String _bothWait(FinTxn old, bool approver) => approver
      ? ''
      : 'Both wait for a finance approver'
          '${old.approved ? ', and ${old.refNo} stays owed until then' : ''}. ';

  /// What the reversal does to [bill]: an approver cancels it at once;
  /// from another desk the reversal waits for one. A bill that waits and
  /// [locked] says cannot be approved stays waiting with the reversal.
  static String _removalGoes(FinTxn bill, bool approver, CostLocked? locked) {
    if (approver) {
      return bill.approved
          ? 'is cancelled by a reversal entry'
          : locked != null
              ? 'waited for approval and cannot be approved now, for '
                  '${locked.because}. It stays waiting with the reversal '
                  'entry, and the two count nowhere'
              : 'waited for approval. It is approved and cancelled in one step';
    }
    final owed = bill.approved
        ? '; the cost stays owed until then'
        : ', as the cost does';
    return 'is to be cancelled by a reversal entry, which waits for a '
        'finance approver$owed';
  }

  /// Said to a desk that cannot approve once the removal of [bill] is saved.
  static String _removalWaits(FinTxn bill) => bill.approved
      ? 'The cost stays owed until a finance approver approves it.'
      : 'It waits for a finance approver.';

  /// What stands to [vendor] on this invoice for no one service, as [txns]
  /// have it: one of these may be the very cost that is entered now.
  List<FinTxn> _hisForTheWhole(Party vendor, List<FinTxn> txns) => [
        for (final l in _places(txns).whole)
          if (l.bill.partyId == vendor.id) l.bill,
      ];

  static num _sum(List<FinTxn> bills) =>
      bills.fold<num>(0, (s, b) => s + b.amountPkr);

  static String _hasAlready(Party vendor, List<FinTxn> his) =>
      '${vendor.name} has ${moneyPkr(_sum(his))} on this invoice already '
      '(${his.map((b) => b.refNo).join(' and ')}), '
      '${his.every((b) => costTitleOf(b).isEmpty) ? 'posted for the whole '
          'invoice and not for one service' : 'for no service that is on it '
          'now'}.';

  /// Said before one more cost of [vendor], [morePkr], is posted beside
  /// [his], or ''.
  static String _owedAlready(Party vendor, List<FinTxn> his, num morePkr) =>
      his.isEmpty
          ? ''
          : '${_hasAlready(vendor, his)} With this cost it is '
              '${moneyPkr(_sum(his) + morePkr)}. Go on only if this is '
              'another cost.\n\n';

  /// Why the cost is not posted after the question, which named [his]: in
  /// [now], read from the ledger since, there is one more. Null when not.
  String? _oneMoreSince(Party vendor, List<FinTxn> his, List<FinTxn> now) {
    final all = _hisForTheWhole(vendor, now);
    return all.every((b) => his.any((x) => x.refNo == b.refNo))
        ? null
        : '${_hasAlready(vendor, all)} Nothing was posted now. Press again '
            'only if this is another cost.';
  }

  /// Said before [old] is taken back and [bill] posted in its place: what
  /// was paid on it already, or ''. Such money stays on the vendor's account
  /// and pays no other bill by itself (vendor_payables.dart), so the new bill
  /// is offered for payment once more.
  String _paidAlready(FinTxn old, FinTxn bill, List<FinTxn> txns) {
    final paid = old.id.isEmpty
        ? 0
        : txns
            .where((t) =>
                t.voucher == VoucherType.payment &&
                !t.voided &&
                t.billId == old.id)
            .fold<num>(0, (s, t) => s + t.amountPkr);
    if (paid <= 0) return '';
    return ' ${moneyPkr(paid)} is paid on ${old.refNo} already and stays on '
        'the account of ${_vendorNameOf(old)}.'
        '${old.partyId == bill.partyId ? ' Pay a vendor lists '
            '${bill.refNo} as not paid all the same: do not pay it a second '
            'time.' : ''}';
  }

  Future<void> _post(List<FinTxn> txns, List<Party> vendors) async {
    // A press takes the last refusal away: what this press yields stands in
    // its place, and no stale line stands beside the question (release 23,
    // round 3).
    setState(() => _error = null);
    final inv = widget.invoice;
    final problem = costLineProblem(
      invoice: inv,
      vendorId: _vendorId,
      service: _service,
      amountPkr: _pkr,
      currency: _currency,
      fxAmount: _billFx,
      fxRate: _num(_rate),
    );
    if (problem != null) return setState(() => _error = problem);
    if (_heard(txns, vendors)) return;
    // Sent before, posted after all, and changed in the form since: that is
    // a correction of the posted cost, never one more.
    final old = _standing(_sent, txns) ?? _editing?.bill;
    if (old != null && _isOut(old)) {
      return setState(() => _error = '${old.refNo} was changed or cancelled '
          'meanwhile. Nothing was changed.');
    }
    // Duplicate guard: this service already has a costing (entered
    // here, on the invoice, or in Booking CRM) — edit that one.
    if (_line != null && (old == null || _lineOf(old) != _line)) {
      final standing = _costingOn(_line!, txns, vendors);
      if (standing != null) {
        return setState(() => _error =
            'Costing already added for this service: ${standing.summary}. '
            'Edit that costing instead of adding another.');
      }
    }
    final found = old == null ? _foundSince(txns, vendors) : null;
    if (found != null) return setState(() => _error = found);
    final closed = await _closedMonth();
    if (!mounted) return;
    if (closed != null) return setState(() => _error = closed);
    final vendor = _vendorAmong(vendors);
    if (vendor == null) return;
    // A new cost on a line whose removal still waits takes that cost's
    // place, and says so: the two are settled together.
    final gone = old == null && _line != null
        ? costAwaitingRemovalOn(inv.number, _line!, _service, txns,
            invoice: inv)
        : null;
    final cost = _cost(nextCostNumber(inv.number, txns), vendor,
        replacesRef: gone?.refNo ?? '');
    final bill =
        old == null ? cost : CorrectedCost(cost, replaces: old, now: _costDate);
    final foreign = _currency == 'PKR'
        ? ''
        : ' ($_currency ${_amount.text.trim()} at ${_rate.text.trim()})';
    // What is approved along, said only when it will be; else the refusal.
    final lock = await costLockFor(dept: inv.dept);
    if (!mounted) return;
    // The ledger takes no change of a bill that carries another department
    // than the invoice does now, so neither can the entry that cancels it.
    if (old != null && lock(old) == CostLocked.otherDepartment) {
      return setState(() => _error = _movedWords(old, 'change it'));
    }
    final plan = _settling([bill], txns, lock);
    if (plan.refused != null) return setState(() => _error = plan.refused);
    final approver = ref.read(finPermsProvider).can('approve');
    final his = old == null ? _hisForTheWhole(vendor, txns) : const <FinTxn>[];
    final sure = await confirmDialog(
      context,
      title: old != null
          ? 'Change this cost?'
          : his.isNotEmpty
          ? 'Post one more cost to this vendor?'
          : 'Post this cost?',
      message: old == null
          ? '${_owedAlready(vendor, his, bill.amountPkr)}'
              '${moneyPkr(bill.amountPkr)}$foreign will be owed to '
              '${vendor.name} for ${kCostServices[_service]} on invoice '
              '${inv.number}. It goes to the vendor ledger as ${bill.refNo}. '
              'It can be edited or removed afterwards from this screen.'
              '${plan.also}${_stillOwedOn(bill, txns, plan.approves)}'
          : '${old.refNo} (${moneyPkr(old.amountPkr)}) '
              '${_oldGoes(old, approver, lock(old))} '
              '${moneyPkr(bill.amountPkr)}$foreign to ${vendor.name} is '
              'posted in its place as ${bill.refNo}. '
              '${_bothWait(old, approver)}Both entries stay on record.'
              '${plan.also}${_paidAlready(old, bill, txns)}',
      confirmLabel: old == null ? 'Post cost' : 'Save change',
      destructive: false,
    );
    if (!sure || !mounted) return;
    await _working(() async {
      // Another desk may have worked on this service, or moved the
      // invoice, meanwhile: the entries are read from the database, for
      // the list behind this window may lag.
      final moved = await _movedMeanwhile(old, 'change it');
      if (!mounted) return;
      if (moved != null) return setState(() => _error = moved);
      final now = await _current(ref.read(finTxnsProvider).value ?? txns);
      if (!mounted) return;
      if (now == null) return setState(() => _error = _unread);
      // A cost sent before without an answer may stand in the ledger after
      // all, though the list behind the window has not shown it yet.
      if (_heard(now, vendors, afresh: true)) return;
      if (old == null) {
        final found = _foundSince(now, vendors);
        if (found != null) return setState(() => _error = found);
      }
      final again = _settling([bill], now, lock);
      if (again.refused != null) {
        return setState(() => _error = again.refused);
      }
      if (again.also != plan.also) {
        return setState(() => _error = _changedMeanwhile);
      }
      final more = old == null ? _oneMoreSince(vendor, his, now) : null;
      if (more != null) return setState(() => _error = more);
      if (old != null && _isOut(old)) {
        return setState(() => _error = '${old.refNo} was changed or '
            'cancelled meanwhile. Nothing was changed.');
      }
      if (_line != null && (old == null || _lineOf(old) != _line)) {
        final standing = _costingOn(_line!, now, vendors);
        if (standing != null) {
          return setState(() => _error =
              'Costing already added for this service: ${standing.summary}. '
                  'Edit that costing instead of adding another.');
        }
      }
      final unanswered = _unanswered;
      await _guard(
        () async {
          // Noted before it goes out: the window may be closed meanwhile.
          _sent.add(bill);
          unanswered.add(bill);
          try {
            await ref.read(invoiceCostWriterProvider).post(
                  bill,
                  logAs: 'Cost ${bill.refNo}: ${moneyPkr(bill.amountPkr)} '
                      'to ${vendor.name}',
                );
          } catch (e) {
            if (_refused(e)) {
              _sent.remove(bill);
              unanswered.remove(bill);
            }
            rethrow;
          }
        },
        _done(bill, vendor),
        newCost: old == null,
      );
      if (!mounted) return;
      if (_error == null) return _close();
      if (_error == _noAnswer) {
        _heard(ref.read(finTxnsProvider).value, vendors);
      }
    });
  }

  /// The lines of the same service that have no cost yet, other than
  /// the one the form is open on, and worked out the same way: "PKR
  /// 50,000 per person" for a package is no rate for a hotel's nights.
  /// A line that names no service (a guide, insurance) could take any
  /// cost: the cost of a visa line is not for it.
  List<int> _sameUncosted(CostPlaces places) {
    if (_line == null) return const [];
    return [
      for (final i in places.noCost)
        if (i != _line &&
            _choices(i).services.contains(_service) &&
            _namesItself(i) == _namesItself(_line!) &&
            _wayOf(i) == _wayOf(_line!))
          i,
    ];
  }

  /// Those lines and the open one, unless it has got its cost already:
  /// pressed again after a lost connection it was posted a second time.
  List<int> _allUncosted(List<FinTxn> txns, CostPlaces places) => [
        if (_costingOn(_line!, txns, const []) == null) _line!,
        ..._sameUncosted(places),
      ]..sort();

  /// The cost in the form, posted once against this line and every
  /// other line of the same service still without a cost: eight visas
  /// from one vendor at one price are entered once, not eight times.
  Future<void> _postAll(List<FinTxn> txns, List<Party> vendors,
      CostPlaces places) async {
    setState(() => _error = null);
    final inv = widget.invoice;
    final problem = costLineProblem(
      invoice: inv,
      vendorId: _vendorId,
      service: _service,
      amountPkr: _pkr,
      currency: _currency,
      fxAmount: _billFx,
      fxRate: _num(_rate),
    );
    if (problem != null) return setState(() => _error = problem);
    final found = _foundSince(txns, vendors, group: true);
    if (found != null) return setState(() => _error = found);
    final closed = await _closedMonth();
    if (!mounted) return;
    if (closed != null) return setState(() => _error = closed);
    final targets = _allUncosted(txns, places);
    final n = targets.length;
    final one = n == 1;
    final vendor = _vendorAmong(vendors);
    if (vendor == null) return;
    final perms = ref.read(finPermsProvider);
    // Entered per unit: each line's bill is unit cost × its units
    // (persons, or vehicles for a transport line).
    num billPkrOf(int i) {
      final fx = _billFxFor(i);
      return _currency == 'PKR' ? fx : pkrFor(fx, _num(_rate));
    }

    final first = nextCostNumber(inv.number, txns);
    final extra = _note.text.trim();
    final bills = [
      for (final (k, i) in targets.indexed)
        buildCostBill(
          invoice: inv,
          n: first + k,
          vendorId: vendor.id,
          vendorName: vendor.name,
          service: _service,
          amountPkr: billPkrOf(i),
          by: perms.email,
          approved: perms.can('approve'),
          now: _costDate,
          note: [
            costLineTag(i, inv.items[i].title),
            _costWordsFor(i, _billFxFor(i), billPkrOf(i)),
            if (extra.isNotEmpty) extra,
          ].join(' — '),
          currency: _currency,
          fxAmount: _billFxFor(i),
          fxRate: _num(_rate),
          // A line whose removal still waits: the new cost takes its place.
          replacesRef:
              costAwaitingRemovalOn(inv.number, i, _service, txns,
                          invoice: inv)
                      ?.refNo ??
                  '',
        ),
    ];
    final allPkr = bills.fold<num>(0, (a, b) => a + b.amountPkr);
    final lock = await costLockFor(dept: inv.dept);
    if (!mounted) return;
    final plan = _settling(bills, txns, lock);
    if (plan.refused != null) return setState(() => _error = plan.refused);
    final his = _hisForTheWhole(vendor, txns);
    final sure = await confirmDialog(
      context,
      title: 'Post this cost on $n service${one ? '' : 's'}?',
      message: '${_owedAlready(vendor, his, allPkr)}'
          '${moneyPkr(_currency == 'PKR' ? _whole : pkrFor(_whole, _num(_rate)))} '
          '${_rateWord(n)}, ${moneyPkr(allPkr)} '
          'in all, will be owed to ${vendor.name} for '
          '$n ${kCostServices[_service]} line${one ? '' : 's'} on invoice '
          '${inv.number}. ${one ? 'It' : 'Each line'} gets its own entry in '
          'the vendor ledger, so ${one ? 'it' : 'one'} can be reversed '
          'without the others.${plan.also}',
      confirmLabel: 'Post $n cost${one ? '' : 's'}',
      destructive: false,
    );
    if (!sure || !mounted) return;
    await _working(() async {
      final moved = await _movedMeanwhile(null, '');
      if (!mounted) return;
      if (moved != null) return setState(() => _error = moved);
      final now = await _current(ref.read(finTxnsProvider).value ?? txns);
      if (!mounted) return;
      if (now == null) return setState(() => _error = _unread);
      final again = _settling(bills, now, lock);
      if (again.refused != null) {
        return setState(() => _error = again.refused);
      }
      if (again.also != plan.also) {
        return setState(() => _error = _changedMeanwhile);
      }
      final more = _oneMoreSince(vendor, his, now);
      if (more != null) return setState(() => _error = more);
      final unanswered = _unanswered;
      var done = 0;
      await _guard(() async {
        for (final bill in bills) {
          // Noted before it goes out: the answer may be lost, and the next
          // press must know what was sent. Not in [_sent]: one bill of the
          // group that is heard of must not close the form as if all were
          // in.
          unanswered.add(bill);
          try {
            await ref.read(invoiceCostWriterProvider).post(bill,
                logAs: 'Cost ${bill.refNo}: ${moneyPkr(bill.amountPkr)} to '
                    '${vendor.name}');
          } catch (e) {
            if (_refused(e)) unanswered.remove(bill);
            rethrow;
          }
          unanswered.remove(bill);
          done++;
        }
      }, 'Cost posted on $n service${one ? '' : 's'} to ${vendor.name}.',
          newCost: true);
      if (!mounted) return;
      if (_error != null && done > 0) {
        // Some of the group stand: that is said, and never "Nothing was
        // changed" (release 23, round 3).
        final refused = _error == ledgerRefusedWords(correction: false);
        setState(() => _error = refused
            ? groupRefusedWords(done, n)
            : '$done of $n were posted, then: $_error'
                '${_error == _noAnswer ? '' : ' Post the rest again; nothing '
                    'is entered twice.'}');
      }
      if (_error == null) _close();
    });
  }

  Future<void> _reverse(InvoiceCostLine l, String vendorName) async {
    setState(() => _error = null);
    final perms = ref.read(finPermsProvider);
    final approver = perms.can('approve');
    final rev = buildCostReversal(
      l.bill,
      by: perms.email,
      approved: approver,
      now: DateTime.now(),
    );
    final lock = await costLockFor(dept: widget.invoice.dept);
    if (!mounted) return;
    if (lock(l.bill) == CostLocked.otherDepartment) {
      return setState(() => _error = _movedWords(l.bill, 'remove it'));
    }
    final plan =
        _settling([rev], ref.read(finTxnsProvider).value ?? const [], lock);
    if (plan.refused != null) return setState(() => _error = plan.refused);
    final sure = await confirmDialog(
      context,
      title: 'Remove this cost?',
      message: '${l.bill.refNo}, ${moneyPkr(l.bill.amountPkr)} to '
          '$vendorName, ${_removalGoes(l.bill, approver, lock(l.bill))}. '
          'Both entries stay on record.${plan.also}',
      confirmLabel: 'Remove cost',
    );
    if (!sure || !mounted) return;
    await _working(() async {
      final moved = await _movedMeanwhile(l.bill, 'remove it');
      if (!mounted) return;
      if (moved != null) return setState(() => _error = moved);
      final now =
          await _current(ref.read(finTxnsProvider).value ?? const []);
      if (!mounted) return;
      if (now == null) return setState(() => _error = _unread);
      final again = _settling([rev], now, lock);
      if (again.refused != null) {
        return setState(() => _error = again.refused);
      }
      if (again.also != plan.also) {
        return setState(() => _error = _changedMeanwhile);
      }
      await _guard(
        () => ref.read(invoiceCostWriterProvider).post(
              rev,
              logAs: 'Cost ${l.bill.refNo} reversed: '
                  '${moneyPkr(l.bill.amountPkr)} from $vendorName',
            ),
        approver
            ? '${l.bill.refNo} reversed.'
            : 'Removal of ${l.bill.refNo} saved. ${_removalWaits(l.bill)}',
      );
      // It was open in the form: there is nothing left to change.
      if (mounted &&
          _error == null &&
          _editing?.bill.refNo == l.bill.refNo) {
        _close();
      }
    });
  }

  /// A cost that is for no one service, said in words above the services:
  /// they have no cost of their own, and yet the vendor is owed. [canSay]
  /// is true while a service that takes it has no cost.
  Widget _wholeRow(InvoiceCostLine l, bool canSay, String vendorName) {
    final ref = l.bill.refNo;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${onNoServiceWords(l.bill)}.',
          style: AppType.bodySmall(color: cc.textPrimary)
              .copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 2),
        Text(
          '$vendorName · $ref',
          style: AppType.bodySmall(color: cc.textSecondary),
        ),
      ],
    );
    final button = canSay && widget.invoice.status != 'cancelled'
        ? OutlinedButton(
            key: ValueKey('cost-say-which-$ref'),
            onPressed: _busy ? null : () => _sayWhich(l),
            child: const Text('Say which service it paid for'),
          )
        : null;
    return Container(
      key: ValueKey('cost-whole-$ref'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.smd,
        vertical: AppSpace.sm,
      ),
      decoration: BoxDecoration(
        color: cc.mist,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.warning),
      ),
      // Beside the words where there is room; under them on a phone.
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth < 520 || button == null
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  words,
                  if (button != null) ...[
                    const SizedBox(height: AppSpace.xs),
                    button,
                  ],
                ],
              )
            : Row(
                children: [
                  Expanded(child: words),
                  const SizedBox(width: AppSpace.sm),
                  button,
                ],
              ),
      ),
    );
  }

  /// One line of the invoice with what has been entered against it. A
  /// line that names its service has one button; a package has one per
  /// service it is bought in.
  Widget _lineRow(
    InvoiceDoc inv,
    int i,
    CostPlaces places,
    Map<String, String> nameOf,
  ) {
    final item = inv.items[i];
    final c = _choices(i);
    final own = places.onLine(i);
    final open = inv.status != 'cancelled';
    // An old bill without words, read as the cost of the only service.
    final unsaid = [
      for (final l in own)
        if (places.unsaid(l.bill.refNo)) l.bill.refNo,
    ];
    // The costed state, in the same words everywhere: vendor and
    // the per-pax working, never a bare total.
    String said(Iterable<InvoiceCostLine> costs) => [
      for (final l in costs)
        'Costing added · ${LineCosting(l.bill, nameOf[l.bill.partyId] ?? 'Vendor removed', costUnitsOnInvoiceLine(item)).summary}',
    ].join('  ·  ');
    Widget button(String service, bool has) {
      final picked = _line == i && _service == service;
      final existing = own
          .where((l) =>
              c.services.length == 1 || costServiceOf(l.bill) == service)
          .firstOrNull;
      return OutlinedButton(
        key: ValueKey(c.package ? 'cost-line-$i-$service' : 'cost-line-$i'),
        // One costing per service: already costed opens that costing
        // to edit, it never starts a second one.
        onPressed: _busy
            ? null
            : () => existing != null
                ? _edit(existing)
                : _addCost(i, service),
        child: Text(
          picked
              ? 'Entering'
              : has
              ? 'Edit costing'
              : 'Add cost',
        ),
      );
    }

    final single = c.services.length == 1;
    // The row's own buttons: Edit and Remove of its one costing, or the
    // one button that opens the form on it.
    final actions = <Widget>[
      if (single && open && own.length == 1) ...[
        OutlinedButton(
          key: ValueKey('cost-line-edit-$i'),
          onPressed: _busy ? null : () => _edit(own.single),
          child: Text(_editing == own.single ? 'Editing' : 'Edit'),
        ),
        OutlinedButton(
          key: ValueKey('cost-line-remove-$i'),
          style: OutlinedButton.styleFrom(foregroundColor: cc.error),
          onPressed: _busy
              ? null
              : () => _reverse(
                  own.single,
                  nameOf[own.single.bill.partyId] ?? 'the vendor',
                ),
          child: const Text('Remove'),
        ),
      ] else if (single && open)
        button(c.services.single, own.isNotEmpty),
    ];
    return Container(
      key: ValueKey('cost-line-row-$i'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.smd,
        vertical: AppSpace.sm,
      ),
      decoration: BoxDecoration(
        color: _line == i ? cc.gold100 : cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: _line == i ? cc.gold600 : cc.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(builder: (context, box) {
            final words = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: AppType.bodySmall(
                    color: cc.textPrimary,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
                if (travellerNamesOnInvoiceLine(item).isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Travellers: '
                    '${travellerNamesOnInvoiceLine(item).join(', ')}',
                    key: ValueKey('cost-line-travellers-$i'),
                    style: AppType.bodySmall(color: cc.textSecondary),
                  ),
                ],
                // A hotel line's rooms, nights and persons, in sight
                // on the row itself (owner, 22 Dec).
                if (isHotelLine(item)) ...[
                  const SizedBox(height: 2),
                  Text(
                    _stayFactsOf(item),
                    key: ValueKey('cost-line-stay-$i'),
                    style: AppType.bodySmall(color: cc.textSecondary),
                  ),
                ],
                const SizedBox(height: 2),
                Text(
                  [
                    if (single) costChoiceLabel(c.services.single),
                    if (c.package) 'Package',
                    'Sale ${moneyPkr(item.qty * item.unitPkr)}',
                    if (own.isEmpty)
                      places.whole.isEmpty
                          ? 'no cost yet'
                          : 'no cost of its own yet'
                    else if (single)
                      said(own),
                  ].join('  ·  '),
                  style: AppType.bodySmall(
                    color: own.isEmpty ? cc.warning : cc.success,
                  ),
                ),
                if (open && unsaid.isNotEmpty)
                  Text(
                    '${unsaid.join(' and ')} '
                    '${unsaid.length == 1 ? 'does not say which service it '
                        'was for. If it is' : 'do not say which service they '
                        'were for. If one is'} an extra and not the cost of '
                    'this service, press Edit, then “A cost not listed '
                    'above”.',
                    key: ValueKey('cost-line-unsaid-$i'),
                    style: AppType.bodySmall(color: cc.textSecondary),
                  ),
                for (final two in places.twiceOn(i))
                  Text(
                    '${twiceWords([for (final l in two) l.bill])} Remove one '
                    'below if it was entered twice.',
                    key: ValueKey('cost-line-twice-$i-'
                        '${costServiceOf(two.first.bill)}'),
                    style: AppType.bodySmall(color: cc.error)
                        .copyWith(fontWeight: FontWeight.w600),
                  ),
              ],
            );
            // On a phone the words had the width left over from the
            // buttons, a word per line. There the buttons go under
            // the words.
            if (box.maxWidth < 520) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  words,
                  if (actions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpace.xs),
                      child: Wrap(
                          spacing: AppSpace.xs2,
                          runSpacing: AppSpace.xs,
                          children: actions),
                    ),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: words),
                for (final (j, a) in actions.indexed) ...[
                  SizedBox(width: j == 0 ? AppSpace.sm : AppSpace.xs2),
                  a,
                ],
              ],
            );
          }),
          if (!single)
            for (final s in c.services)
              Builder(
                builder: (context) {
                  final part = [
                    for (final l in own)
                      if (costServiceOf(l.bill) == s) l,
                  ];
                  return Padding(
                    key: ValueKey('cost-part-$i-$s'),
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Expanded(
                        flex: 2,
                        child: Text(
                          costChoiceLabel(s, package: c.package),
                          style: AppType.bodySmall(color: cc.textPrimary),
                        ),
                      ),
                      const SizedBox(width: AppSpace.sm),
                        Expanded(
                          flex: 3,
                        child: Text(
                            part.isEmpty ? 'Not entered' : said(part),
                            style: AppType.bodySmall(
                              color: part.isEmpty
                                  ? cc.textTertiary
                                  : cc.success,
                            ),
                          ),
                        ),
                        if (open) button(s, part.isNotEmpty),
                      ],
                    ),
                  );
                },
              ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inv = widget.invoice;
    final txns = ref.watch(finTxnsProvider).value;
    final parties = ref.watch(partiesProvider).value ?? const <Party>[];
    final vendors = [
      for (final p in parties)
        // One switched off stays while the form is on a cost of his.
        if (p.type == 'vendor' && (p.enabled || p.id == _vendorId)) p,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final nameOf = {for (final p in parties) p.id: p.name};
    ref.listen(finTxnsProvider, (_, now) => _heard(now.value, vendors));
    // Only the vendors that supply the service being costed.
    final shown = vendorsForService(vendors, _service,
        servicesOf: (v) => v.services,
        all: _allVendors,
        keep: (v) => v.id == _vendorId);
    final narrowed = shown.length < vendors.length;
    final lines = invoiceCostLines(inv.number, txns ?? const []);
    final places = CostPlaces(inv, lines);
    final t = InvoiceCostTotals(inv, lines);
    final salePosted = (txns ?? const <FinTxn>[]).any(
      (x) => x.voucher == VoucherType.sale && x.refNo == inv.number,
    );
    final rates = ref.watch(rateTableProvider).value;
    Widget fact(String label, String value, {Color? colour, Key? key}) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: AppType.bodySmall(color: cc.textSecondary)),
            Text(
              value,
              key: key,
              style: AppType.body(
                color: colour ?? cc.textPrimary,
              ).copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        );
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Costs and vendors', style: AppType.h2Page()),
          const SizedBox(height: AppSpace.xs),
          Text(
            'Invoice ${inv.number} · ${inv.customerName}',
            style: AppType.bodySmall(color: cc.textSecondary),
          ),
          // The days this invoice was for, in front of the operator
          // while the cost is entered (owner, 22 Dec).
          if (invoiceDaysTags(inv).isNotEmpty) ...[
            const SizedBox(height: AppSpace.xs),
            InvoiceDaysTags(inv),
          ],
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 760),
        child: _errorBelow(SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: AppSpace.xl,
                runSpacing: AppSpace.sm,
                children: [
                  fact('Sale (without tax)', moneyPkr(t.salePkr)),
                  fact(
                    'Actual cost',
                    t.hasCost ? moneyPkr(t.costPkr) : 'Not entered',
                    key: const ValueKey('cost-total'),
                    colour: t.hasCost ? null : cc.warning,
                  ),
                  ProfitOnly(
                    child: fact(
                      'Profit',
                      t.hasCost ? moneyPkr(t.profitPkr) : 'Not known yet',
                      key: const ValueKey('cost-profit'),
                      colour: !t.hasCost
                          ? cc.warning
                          : t.profitPkr < 0
                          ? cc.error
                          : cc.success,
                    ),
                  ),
                  if (inv.items.isNotEmpty)
                    Builder(builder: (context) {
                      final p = places.progress;
                      return fact(
                        'Services costed',
                        '${p.done} of ${p.of}',
                        key: const ValueKey('cost-progress'),
                        colour: p.done >= p.of ? cc.success : cc.warning,
                      );
                    }),
                  if (t.awaitingPkr > 0)
                    fact(
                      'Waiting for approval',
                      moneyPkr(t.awaitingPkr),
                      colour: cc.warning,
                    ),
                ],
              ),
              if (txns != null && !salePosted)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.sm),
                  child: Text(
                    'This invoice is not in the ledger yet. Post it from '
                    '"Waiting for Accounts" so the sale and its cost are '
                    'both in the books.',
                    key: const ValueKey('cost-sale-missing'),
                    style: AppType.bodySmall(color: cc.warning),
                  ),
                ),
              const SizedBox(height: AppSpace.md),
              // First thing on the screen: one vendor and one cost for
              // every service, or one supplier bill shared out, in one go.
              if (inv.items.length > 1 &&
                  inv.status != 'cancelled' &&
                  places.noCost.isNotEmpty)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: AppSpace.md),
                  padding: const EdgeInsets.all(AppSpace.sm2),
                  decoration: BoxDecoration(
                      color: cc.mist,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: cc.line)),
                  // The sentence and the button side by side where
                  // there is room; stacked on a phone, where beside the
                  // button the sentence was a syllable a line.
                  child: LayoutBuilder(builder: (context, box) {
                    final words = Text(
                        'Cost every service on this invoice in one go: the '
                        'same vendor and cost for all, or one supplier bill '
                        'shared out.',
                        style: AppType.bodySmall(color: cc.textSecondary));
                    final button = FilledButton.icon(
                      key: const ValueKey('cost-steps'),
                      onPressed: _busy
                          ? null
                          : () => showCostEntrySteps(context, inv),
                      icon: const Icon(Icons.playlist_add_check, size: 18),
                      label: const Text('Enter all costs at once'),
                    );
                    if (box.maxWidth < 480) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          words,
                          const SizedBox(height: AppSpace.sm),
                          button,
                        ],
                      );
                    }
                    return Row(children: [
                      Expanded(child: words),
                      const SizedBox(width: AppSpace.sm),
                      button,
                    ]);
                  }),
                ),
              if (inv.items.isNotEmpty) ...[
                if (_bookingSource.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                        'Entered on booking $_bookingSource: $_bookingCost. '
                        'Not yet posted to the vendor.'
                        '${_filledIn ? ' It is filled in below: check it and '
                            'post, nothing is typed again.' : ''}',
                        key: const ValueKey('cost-entered-on-booking'),
                        style: AppType.bodySmall(color: cc.success)
                            .copyWith(fontWeight: FontWeight.w700)),
                  ),
                Text(
                  'SERVICES ON THIS INVOICE',
                  style: AppType.eyebrow(color: cc.textTertiary),
                ),
                const SizedBox(height: 2),
                Text(
                  'A cost is entered against the service it paid for, '
                  'each with its own vendor. A package is costed '
                  'service by service.',
                  style: AppType.bodySmall(color: cc.textSecondary),
                ),
                const SizedBox(height: AppSpace.sm),
                for (final l in places.whole)
                  _wholeRow(l, places.linesFor(l).any((x) => x.free),
                      nameOf[l.bill.partyId] ?? 'Vendor removed'),
                for (var i = 0; i < inv.items.length; i++)
                  _lineRow(inv, i, places, nameOf),
                const SizedBox(height: AppSpace.sm),
              ],
              if (lines.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.xs),
                  child: Text(
                    'COST ENTRIES IN THE VENDOR LEDGER',
                    style: AppType.eyebrow(color: cc.textTertiary),
                  ),
                ),
              for (final l in lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.sm),
                  child: Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        [
                          l.bill.refNo,
                          nameOf[l.bill.partyId] ?? 'Vendor removed',
                          moneyPkr(l.bill.amountPkr),
                          if (l.bill.currency != 'PKR')
                            '${l.bill.currency} '
                                '${MoneyFormat().format(l.bill.amountFx)} at '
                                '${costRateWords(l.bill.fxRate)}',
                        ].join(' · '),
                        style: AppType.bodySmall(color: cc.textPrimary)
                            .copyWith(
                              decoration: l.reversed
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                      ),
                      if (l.reversed)
                        const StatusChip.draft('Reversed')
                      else if (l.awaitingApproval)
                        const StatusChip.followUp('Waiting for approval')
                      else
                        const StatusChip.confirmed('Posted'),
                      if (!l.reversed && !_onLine(places, l))
                        TextButton(
                          key: ValueKey('cost-reverse-${l.bill.refNo}'),
                          onPressed: _busy
                              ? null
                              : () => _reverse(
                                  l,
                                  nameOf[l.bill.partyId] ?? 'the vendor',
                                ),
                          child: const Text('Remove'),
                        ),
                      if (!l.reversed &&
                          inv.status != 'cancelled' &&
                          !_onLine(places, l))
                        TextButton(
                          key: ValueKey('cost-edit-${l.bill.refNo}'),
                          onPressed: _busy ? null : () => _edit(l),
                          child: const Text('Edit'),
                        ),
                    ],
                  ),
                ),
              if (inv.status == 'cancelled')
                Text(
                  'This invoice is cancelled. No cost can be added.',
                  style: AppType.bodySmall(color: cc.textSecondary),
                )
              else ...[
                Text(
                  'ADD A COST',
                  style: AppType.eyebrow(color: cc.textTertiary),
                ),
                const SizedBox(height: 2),
                LayoutBuilder(builder: (context, box) {
                  final forLine = Text(
                    _line != null
                        ? 'For: ${inv.items[_line!].title}'
                        : inv.items.isEmpty
                        ? 'For this invoice.'
                        : _other
                        ? 'A cost that belongs to no service '
                              'listed on the invoice.'
                        : 'Choose a service above to enter '
                              'what its vendor charged.',
                    key: const ValueKey('cost-for'),
                    style:
                        AppType.bodySmall(
                          color: _line == null
                              ? cc.textSecondary
                              : cc.textPrimary,
                        ).copyWith(
                          fontWeight: _line == null
                              ? FontWeight.w400
                              : FontWeight.w700,
                        ),
                  );
                  final other = inv.items.isNotEmpty && !_other
                      ? TextButton(
                          key: const ValueKey('cost-other'),
                          onPressed: _busy
                              ? null
                              : () => setState(() {
                                  // Left for another cost, as with another
                                  // line: what was sent is told once.
                                  if (_editing == null) _sent.clear();
                                  _line = null;
                                  _other = true;
                                  // The whole bill, not one person's share.
                                  final bill = _carriedFor(_service);
                                  if (bill != null) _fill(bill);
                                }),
                          child: const Text('A cost not listed above'),
                        )
                      : null;
                  // On a phone the title had the width left over from
                  // the button, a word per line. There the button goes
                  // under the words.
                  if (box.maxWidth < 520) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [forLine, ?other],
                    );
                  }
                  return Row(
                    children: [Expanded(child: forLine), ?other],
                  );
                }),
                if (_entering) ...[
                  const SizedBox(height: AppSpace.sm),
                  if (_line != null &&
                      travellerNamesOnInvoiceLine(inv.items[_line!])
                          .isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpace.sm),
                      child: Text(
                        'Cost against: '
                        '${travellerNamesOnInvoiceLine(inv.items[_line!]).join(', ')}'
                        '${_perVehicle || _isHotel ? '' : ' — the rate below is for each traveller'}',
                        key: const ValueKey('cost-travellers'),
                        style: AppType.bodySmall(color: cc.textPrimary)
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                  if (_isHotel) ...[
                    // Four bases, the same words as the invoice form:
                    // one segmented control where it fits, chips that
                    // wrap on a phone so all four stay in sight.
                    HotelBasisButtons(
                      controlKey: const ValueKey('cost-hotel-mode'),
                      selected: _hotelMode,
                      onChanged: _busy
                          ? null
                          : (m) => setState(() {
                              _hotelMode = m;
                              _carried = null;
                            }),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(
                          top: 4, bottom: AppSpace.sm),
                      // The rooms, nights and persons are the invoice
                      // line's own: the bill mirrors the line, and a
                      // box here would let the two disagree.
                      child: Text(
                        '${_stayFactsOf(inv.items[_line!])} (from the '
                        'invoice line; change them on the line, not here)',
                        key: const ValueKey('cost-hotel-facts'),
                        style:
                            AppType.bodySmall(color: cc.textSecondary),
                      ),
                    ),
                  ],
                  Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: AppSpace.sm,
                    children: [
                      SizedBox(
                        width: 280,
                        child: SearchPickerField(
                          key: ValueKey(
                            'cost-vendor-${shown.length}-$_vendorId',
                          ),
                          label: 'Vendor *',
                          hint: 'Search and choose the vendor',
                          icon: Icons.storefront_outlined,
                          value: _vendorId,
                          options: [
                            for (final v in shown)
                              PickOption(v.id, v.name,
                                  subtitle: v.phone, tag: v.code),
                          ],
                          onChanged: _busy
                              ? null
                              : (v) => setState(() => _vendorId = v),
                        ),
                      ),
                      TextButton.icon(
                        key: const ValueKey('cost-new-vendor'),
                        icon: const Icon(Icons.person_add_alt, size: 16),
                        label: const Text('New vendor'),
                        onPressed: _busy
                            ? null
                            : () async {
                                final id = await showPartyDialog(
                                  context,
                                  ref,
                                  null,
                                  forceType: 'vendor',
                                  prefillServices: [
                                    if (_service.isNotEmpty) _service,
                                  ],
                                );
                                if (id != null && mounted) {
                                  setState(() => _vendorId = id);
                                }
                              },
                      ),
                      if (_line != null)
                        // The service is the line's own: shown, not chosen.
                        SizedBox(
                          width: 220,
                          child: InputDecorator(
                            key: const ValueKey('cost-service-fixed'),
                            decoration: const InputDecoration(
                              labelText: 'Service',
                              isDense: true,
                            ),
                            child: Text(
                              costChoiceLabel(
                                _service,
                                package: _choices(_line!).package,
                              ),
                              style: AppType.body(color: cc.textPrimary),
                            ),
                          ),
                        )
                      else
                        SizedBox(
                          width: 220,
                          child: DropdownButtonFormField<String>(
                            key: const ValueKey('cost-service'),
                            initialValue: _service.isEmpty ? null : _service,
                            isDense: true,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Service *',
                              isDense: true,
                            ),
                            items: [
                              for (final e in kCostServices.entries)
                                DropdownMenuItem(
                                  value: e.key,
                                  child: Text(e.value),
                                ),
                            ],
                            onChanged: _busy
                                ? null
                                : (v) => setState(() => _service = v ?? ''),
                          ),
                        ),
                      SizedBox(
                        width: 150,
                        child: KeyedSubtree(
                          key: ValueKey('cost-currency-of-$_bookingSource'),
                          child: DropdownButtonFormField<String>(
                          key: const ValueKey('cost-currency'),
                          initialValue: _currency,
                          isDense: true,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Billed in',
                            isDense: true,
                          ),
                          items: const [
                            DropdownMenuItem(value: 'PKR', child: Text('PKR')),
                            DropdownMenuItem(value: 'SAR', child: Text('SAR')),
                            DropdownMenuItem(value: 'USD', child: Text('USD')),
                            DropdownMenuItem(value: 'AED', child: Text('AED')),
                          ],
                          onChanged: _busy
                              ? null
                              : (v) => setState(() {
                                  _currency = v ?? 'PKR';
                                  // Today's rate from the rates screen;
                                  // Accounts can overwrite it.
                                  final r = rates?.rows[_currency]?.market ?? 0;
                                  _rate.text = _currency == 'PKR' || r <= 0
                                      ? ''
                                      : '$r';
                                }),
                        ),
                        ),
                      ),
                      EntryDateButton(
                        key: const ValueKey('cost-date'),
                        label: 'Cost date',
                        value: _costDate,
                        onPicked: (d) => setState(() => _costDate = d),
                      ),
                      if (_filledIn)
                        SizedBox(
                          width: double.infinity,
                          child: Text(
                              'Vendor and cost are filled from booking '
                              '$_bookingSource, as entered there. Check and '
                              'post: nothing needs typing again.',
                              key: const ValueKey('cost-from-booking'),
                              style: AppType.bodySmall(color: cc.success)),
                        ),
                      SizedBox(
                        width: _isHotel ? 260 : 200,
                        child: TextField(
                          key: const ValueKey('cost-amount'),
                          controller: _amount,
                          enabled: !_busy,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9,.]'),
                            ),
                          ],
                          decoration: InputDecoration(
                            labelText: _isHotel
                                ? switch (_hotelMode) {
                                    HotelRateMode.perPerson =>
                                      'Per person per night ($_currency) *',
                                    HotelRateMode.perPersonStay =>
                                      'Per person for the stay ($_currency) *',
                                    HotelRateMode.perRoomNight =>
                                      'Per room per night ($_currency) *',
                                    HotelRateMode.total =>
                                      'Total for the stay ($_currency) *',
                                  }
                                : 'Actual cost per $_unitWord ($_currency) *',
                            isDense: true,
                          ),
                          onChanged: (_) => _typed(),
                        ),
                      ),
                      if (_currency != 'PKR')
                        SizedBox(
                          width: 200,
                          child: TextField(
                            key: const ValueKey('cost-rate'),
                            controller: _rate,
                            enabled: !_busy,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9.]'),
                              ),
                            ],
                            decoration: InputDecoration(
                              labelText: 'Rupees for 1 $_currency *',
                              isDense: true,
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      SizedBox(
                        width: 430,
                        child: TextField(
                          key: const ValueKey('cost-note'),
                          controller: _note,
                          enabled: !_busy,
                          decoration: const InputDecoration(
                            labelText:
                                'Note (vendor invoice number, traveller)',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (narrowed)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      key: const ValueKey('cost-all-vendors'),
                      onPressed: () => setState(() => _allVendors = true),
                      child: Text(
                        'Only ${kCostServices[_service]} vendors are shown. '
                        'Show all vendors',
                      ),
                    ),
                  ),
                if (_pkr > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpace.sm),
                      child: Text(
                        '${_units > 0 || _isHotel ? '$_costWords. ' : ''}'
                        'Posts ${moneyPkr(_pkr)} to the vendor.'
                        '${ref.watch(profitVisibleProvider) ? ' Profit on this invoice becomes ${moneyPkr(t.salePkr - t.costPkr - _pkr)}.' : ''}',
                        key: const ValueKey('cost-preview'),
                        style: AppType.bodySmall(
                          color: cc.textPrimary,
                        ).copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                ],
              ],
            ],
          ),
        )),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        if (inv.status != 'cancelled' && _entering)
          FilledButton(
            key: const ValueKey('cost-post'),
            onPressed: _busy || txns == null
                ? null
                : () => _post(txns, vendors),
            child: Text(_busy
                ? 'Posting…'
                : _editing != null || _standing(_sent, txns ?? const []) != null
                    ? 'Save change'
                    : 'Post cost'),
          ),
        if (inv.status != 'cancelled' &&
            _line != null &&
            _editing == null &&
            txns != null &&
            _sameUncosted(places).isNotEmpty)
          FilledButton.tonal(
            key: const ValueKey('cost-post-all'),
            onPressed: _busy ? null : () => _postAll(txns, vendors, places),
            child: Text(switch (_allUncosted(txns, places).length) {
              1 => 'Post same cost on the 1 uncosted line',
              final n => 'Post same cost on all $n uncosted',
            }),
          ),
      ],
    );
  }
}
