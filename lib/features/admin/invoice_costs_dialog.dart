/// Accounts' "Costs and vendors" for one invoice: pick the vendor,
/// enter the actual cost, post it to the vendor's ledger; reverse a
/// wrong line. Accounts and the CEO only.
library;

import '../../data/booking_costs.dart';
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
        hotelModeTotal,
        isHotelLine,
        isTransportLine,
        nightsOnInvoiceLine,
        personsOnInvoiceLine,
        roomsOnInvoiceLine,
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
import 'widgets/fx_convert.dart';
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
}

abstract interface class InvoiceCostWriter {
  /// Posts [txn] once. Refused when its reference is already in the
  /// ledger.
  Future<void> post(FinTxn txn, {required String logAs});
}

class FirestoreInvoiceCostWriter implements InvoiceCostWriter {
  FirestoreInvoiceCostWriter(this._db, this._me);
  final FirebaseFirestore _db;
  final StaffMember? _me;

  @override
  Future<void> post(FinTxn txn, {required String logAs}) async {
    await seedDefaultAccounts();
    final ref = _db.collection('finTxns').doc(costDocId(txn.refNo));
    final refused = await _db.runTransaction<String?>((tx) async {
      if ((await tx.get(ref)).exists) {
        return '${txn.refNo} is already in the ledger. Nothing was posted '
            'again.';
      }
      tx.set(ref, {
        ...txn.toMap()..['attachmentData'] = null,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      });
      tx.set(
        _db.collection('activity').doc(),
        ActivityEntry(
          byEmail: _me?.email ?? '',
          dept: _me?.department.id ?? '',
          action: 'finance',
          summary: logAs,
        ).toMap(),
      );
      return null;
    });
    if (refused != null) throw CostPostRefused(refused);
  }
}

final invoiceCostWriterProvider = Provider<InvoiceCostWriter>(
  (ref) => FirestoreInvoiceCostWriter(
    FirebaseFirestore.instance,
    ref.watch(staffSelfProvider).value,
  ),
);

/// Which months are closed, asked of the server before a cost is dated
/// in an earlier month.
final costBooksProvider =
    Provider<Future<Books> Function()>((ref) => fetchBooks);

/// Posts the vendor costs entered with the service lines while the
/// invoice was being made (the COST AND MARGIN box's vendor), one
/// Vendor Bill each, tagged for its line so the invoice detail, the
/// vendor ledger and the voucher all show the whole story. A bill
/// already standing for the same line, vendor and amount is left
/// alone, so saving again never posts twice. Returns the references
/// posted.
Future<List<String>> postServiceCostLinks({
  required InvoiceCostWriter writer,
  required InvoiceDoc invoice,
  required String invoiceId,
  required List<({ServiceCostLink link, int lineIndex})> costs,
  required List<FinTxn> existingTxns,
  required String by,
  required bool approved,
  DateTime? now,
}) async {
  final posted = <String>[];
  var next = nextCostNumber(invoice.number, existingTxns);
  for (final c in costs) {
    final link = c.link;
    if (link.vendorId.isEmpty || link.amountPkr <= 0) continue;
    if (serviceCostAlreadyPosted(
        invoice.number, link, c.lineIndex, existingTxns)) {
      continue;
    }
    // One costing per service line, wherever it was entered: a
    // standing bill for this line and service is EDITED (reversed
    // and reposted at the new vendor/amount), never joined by a
    // second bill. This is the duplicate the owner saw when the
    // same service was costed on the invoice and again elsewhere.
    final standing = costingForLine(
      invoice,
      c.lineIndex,
      existingTxns,
      service: link.service,
      vendorNameOf: (_) => '',
      personsOf: (_) => 0,
    );
    if (standing != null) {
      await writer.post(
        buildCostReversal(standing.bill,
            by: by, approved: approved, now: now ?? DateTime.now(),
            reason: 'Costing changed on the invoice'),
        logAs: 'Cost ${standing.bill.refNo} reversed: costing changed',
      );
    }
    final title = c.lineIndex < invoice.items.length
        ? invoice.items[c.lineIndex].title
        : '';
    final bill = buildCostBill(
      invoice: invoice,
      invoiceId: invoiceId,
      n: next++,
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
    await writer.post(bill,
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
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => InvoiceCostsDialog(invoice: invoice, prefill: prefill),
);

class InvoiceCostsDialog extends ConsumerStatefulWidget {
  const InvoiceCostsDialog({super.key, required this.invoice, this.prefill});
  final InvoiceDoc invoice;
  final CostPrefill? prefill;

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

  /// The bill this form asked to take back and got no answer: its
  /// reversal may be in the ledger all the same.
  String _askedBack = '';

  /// The bill a correction took back while the new one did not get
  /// through: it is out of the ledger, whatever the list still shows.
  String _takenBack = '';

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
    // How the figure in the box reads so far: with no line chosen it is
    // the whole bill.
    final way = _line == null
        ? HotelRateMode.total
        : _isHotel
        ? _hotelMode
        : HotelRateMode.perPerson;
    // The sum of a posted bill stays with that bill's own line, and so
    // does its day.
    if (_editing != null) _carried = null;
    _backToNew();
    _line = i;
    _other = false;
    _service = service;
    _error = null;
    _editing = null;
    _takenBack = '';
    final bill = _carriedFor(service);
    if (bill != null) return _fill(bill);
    if (_carried != null) _amount.clear();
    // A figure that stays in the box keeps its meaning: a total never
    // turns into a rate per person per night.
    _hotelMode = _amount.text.trim().isEmpty ? HotelRateMode.perPerson : way;
  });

  /// Puts a whole bill in the box: a hotel as the total of the stay,
  /// every other line as the share of one person or one vehicle.
  void _fill(num total) {
    if (_isHotel) {
      _hotelMode = HotelRateMode.total;
      _amount.text = '$total';
    } else {
      _amount.text = '${_units > 0 ? money2(total / _units) : total}';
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

  /// True when [l] is the one cost of a single-service line, which
  /// carries its own Edit and Remove.
  bool _onLine(List<InvoiceCostLine> lines, InvoiceCostLine l) {
    final i = costLineIndexOf(l.bill.description);
    if (i == null ||
        i >= widget.invoice.items.length ||
        widget.invoice.status == 'cancelled' ||
        _choices(i).services.length != 1) {
      return false;
    }
    return lines
            .where((x) =>
                !x.reversed && costLineIndexOf(x.bill.description) == i)
            .length ==
        1;
  }

  /// Opens the form on a posted cost, filled with what was posted.
  void _edit(InvoiceCostLine l) {
    final i = costLineIndexOf(l.bill.description);
    final service = costServiceOf(l.bill);
    final foreign = l.bill.currency != 'PKR' && l.bill.amountFx > 0;
    setState(() {
      _line = i != null && i < widget.invoice.items.length ? i : null;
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
        _amount.text = '${same ? entered.rate : total}';
      } else {
        _amount.text = '${units > 0 ? money2(total / units) : total}';
      }
      _rate.text = foreign ? '${l.bill.fxRate}' : '';
      // The corrected cost stays on the day the cost was booked: on
      // today's date last month lost it.
      _dateOfNew ??= _costDate;
      _costDate = l.bill.date.toLocal();
      _note.clear();
      _error = null;
      _editing = l;
      _askedBack = '';
      _takenBack = '';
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
      final working = hotelModeCalculation(_hotelMode, _currency, _whole,
          persons: personsOnInvoiceLine(item) < 1
              ? 1
              : personsOnInvoiceLine(item),
          rooms: roomsOnInvoiceLine(item),
          nights: nightsOnInvoiceLine(item));
      return _currency == 'PKR'
          ? working
          : '$working at ${costRateWords(_num(_rate))} '
              '= PKR ${MoneyFormat().format(amountPkr)}';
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

  /// How the figure in the box reads, in the question and the label.
  String get _rateWord => !_isHotel
      ? 'per $_unitWord'
      : switch (_hotelMode) {
          HotelRateMode.perPerson => 'per person per night',
          HotelRateMode.perRoomNight => 'per room per night',
          HotelRateMode.total => 'for the stay, on each line',
        };

  String get _costWords =>
      _line == null ? '' : _costWordsFor(_line!, _billFx, _pkr);

  String get _fullNote => [
    if (_line != null) costLineTag(_line!, widget.invoice.items[_line!].title),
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

  /// The service that cost is for, '' when it names none.
  String _bookingService = '';

  /// The form is on the service the booking's cost is for.
  bool get _onBooking =>
      _bookingSource.isNotEmpty &&
      (_bookingService.isEmpty || _bookingService == _service);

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
        _bookingService = _carried!.service;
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

  Future<void> _guard(Future<void> Function() work, String done) async {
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
    } catch (_) {
      _error = _nothingPosted;
    }
    if (mounted) setState(() => _busy = false);
  }

  static const _nothingPosted =
      'Nothing was posted. Check your connection and try again.';

  /// Why no cost can be dated on the cost date, or null. The ledger takes
  /// nothing dated in a closed month, and a correction would have taken
  /// the old bill out before the new one is refused. No answer from the
  /// server is no refusal: the ledger's own rules still stand.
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
            'it. ${_takenBack.isEmpty ? 'Nothing was changed.' : '$_takenBack '
                'is still taken back.'} Choose a later cost date, or ask the '
            'CEO to reopen the month.';
      }
    } catch (_) {}
    if (mounted) setState(() => _busy = false);
    return closed;
  }

  /// The costing standing on line [i] for the service of the form. The
  /// bill this form has just taken back is none, whatever the list still
  /// shows.
  LineCosting? _costingOn(int i, List<FinTxn> txns, List<Party> vendors) =>
      costingForLine(widget.invoice, i,
          [for (final t in txns) if (t.refNo != _takenBack) t],
          service: _service,
          vendorNameOf: (id) =>
              vendors.where((v) => v.id == id).firstOrNull?.name ?? '',
          personsOf: costUnitsOnInvoiceLine);

  Future<void> _post(List<FinTxn> txns, List<Party> vendors) async {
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
    // This form's own reversal arrived and only the answer was lost: the
    // bill is not taken back again, what is left is to post the new one.
    final open = _editing;
    final old = open != null &&
            open.bill.refNo == _askedBack &&
            txns.any((t) =>
                !t.voided && t.refNo == costReversalRef(open.bill.refNo))
        ? null
        : open;
    // Duplicate guard: this service already has a costing (entered
    // here, on the invoice, or in Booking CRM) — edit that one.
    if (old == null && _line != null) {
      final standing = _costingOn(_line!, txns, vendors);
      if (standing != null) {
        return setState(() => _error =
            'Costing already added for this service: ${standing.summary}. '
            'Edit that costing instead of adding another.');
      }
    }
    final closed = await _closedMonth();
    if (!mounted) return;
    if (closed != null) return setState(() => _error = closed);
    final vendor = _vendorAmong(vendors);
    if (vendor == null) return;
    final perms = ref.read(finPermsProvider);
    final bill = buildCostBill(
      invoice: inv,
      n: nextCostNumber(inv.number, txns),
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
    final foreign = _currency == 'PKR'
        ? ''
        : ' ($_currency ${_amount.text.trim()} at ${_rate.text.trim()})';
    final sure = await confirmDialog(
      context,
      title: old == null ? 'Post this cost?' : 'Change this cost?',
      message: old == null
          ? '${moneyPkr(bill.amountPkr)}$foreign will be owed to '
              '${vendor.name} for ${kCostServices[_service]} on invoice '
              '${inv.number}. It goes to the vendor ledger as ${bill.refNo}. '
              'It can be edited or removed afterwards from this screen.'
          : '${old.bill.refNo} (${moneyPkr(old.bill.amountPkr)}) is taken '
              'back out of the vendor ledger and ${moneyPkr(bill.amountPkr)}'
              '$foreign to ${vendor.name} is posted in its place as '
              '${bill.refNo}. Both entries stay on record.',
      confirmLabel: old == null ? 'Post cost' : 'Save change',
      destructive: false,
    );
    if (!sure || !mounted) return;
    final writer = ref.read(invoiceCostWriterProvider);
    await _guard(
      () async {
        if (old != null) {
          try {
            await writer.post(
              buildCostReversal(old.bill,
                  by: perms.email,
                  approved: perms.can('approve'),
                  now: _costDate),
              logAs: 'Cost ${old.bill.refNo} reversed to correct it',
            );
          } on CostPostRefused {
            rethrow;
          } catch (_) {
            _askedBack = old.bill.refNo;
            rethrow;
          }
          _takenBack = old.bill.refNo;
        }
        await writer.post(
          bill,
          logAs: 'Cost ${bill.refNo}: ${moneyPkr(bill.amountPkr)} to '
              '${vendor.name}',
        );
      },
      old != null
          ? 'Cost changed.'
          : bill.approved
              ? 'Cost posted to ${vendor.name}.'
              : 'Cost saved. It counts once a finance approver approves it.',
    );
    // The old cost is out and the new one is not in: say so, and let the
    // next press post it.
    if (mounted &&
        _takenBack.isNotEmpty &&
        (_error == _nothingPosted || (_error != null && old != null))) {
      setState(() {
        _editing = null;
        _error = '$_takenBack was taken back, but the new cost was not '
            'posted. Press "Post cost" to post it.';
      });
    }
    if (_error == null && mounted) {
      _amount.clear();
      _note.clear();
      setState(() {
        _line = null;
        _other = false;
        _editing = null;
        _backToNew();
        _takenBack = '';
        _carried = null;
        // Posted: no longer "not yet posted, filled in below".
        if (old == null && _onBooking) _bookingSource = '';
      });
    }
  }

  /// The lines of the same service that have no cost yet, other than
  /// the one the form is open on, and worked out the same way: "PKR
  /// 50,000 per person" for a package is no rate for a hotel's nights.
  /// A line that names no service (a guide, insurance) could take any
  /// cost: the cost of a visa line is not for it.
  List<int> _sameUncosted(List<InvoiceCostLine> lines) {
    if (_line == null) return const [];
    final costed = {
      for (final l in lines)
        if (!l.reversed) costLineIndexOf(l.bill.description),
    };
    return [
      for (var i = 0; i < widget.invoice.items.length; i++)
        if (i != _line &&
            !costed.contains(i) &&
            _choices(i).services.contains(_service) &&
            _namesItself(i) == _namesItself(_line!) &&
            _wayOf(i) == _wayOf(_line!))
          i,
    ];
  }

  /// Those lines and the open one, unless it has got its cost already:
  /// pressed again after a lost connection it was posted a second time.
  List<int> _allUncosted(List<FinTxn> txns, List<InvoiceCostLine> lines) => [
        if (_costingOn(_line!, txns, const []) == null) _line!,
        ..._sameUncosted(lines),
      ]..sort();

  /// The cost in the form, posted once against this line and every
  /// other line of the same service still without a cost: eight visas
  /// from one vendor at one price are entered once, not eight times.
  Future<void> _postAll(List<FinTxn> txns, List<Party> vendors,
      List<InvoiceCostLine> lines) async {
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
    final closed = await _closedMonth();
    if (!mounted) return;
    if (closed != null) return setState(() => _error = closed);
    final targets = _allUncosted(txns, lines);
    final vendor = _vendorAmong(vendors);
    if (vendor == null) return;
    final perms = ref.read(finPermsProvider);
    // Entered per unit: each line's bill is unit cost × its units
    // (persons, or vehicles for a transport line).
    num billPkrOf(int i) {
      final fx = _billFxFor(i);
      return _currency == 'PKR' ? fx : pkrFor(fx, _num(_rate));
    }

    final allPkr =
        targets.fold<num>(0, (a, i) => a + billPkrOf(i));
    final sure = await confirmDialog(
      context,
      title: 'Post this cost on ${targets.length} services?',
      message: '${moneyPkr(_currency == 'PKR' ? _whole : pkrFor(_whole, _num(_rate)))} '
          '$_rateWord, ${moneyPkr(allPkr)} '
          'in all, will be owed to ${vendor.name} for '
          '${targets.length} ${kCostServices[_service]} lines on invoice '
          '${inv.number}. Each line gets its own entry in the vendor '
          'ledger, so one can be reversed without the others.',
      confirmLabel: 'Post ${targets.length} costs',
      destructive: false,
    );
    if (!sure || !mounted) return;
    final first = nextCostNumber(inv.number, txns);
    final extra = _note.text.trim();
    var done = 0;
    await _guard(() async {
      for (final i in targets) {
        final bill = buildCostBill(
          invoice: inv,
          n: first + done,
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
        );
        await ref.read(invoiceCostWriterProvider).post(bill,
            logAs: 'Cost ${bill.refNo}: ${moneyPkr(bill.amountPkr)} to '
                '${vendor.name}');
        done++;
      }
    }, 'Cost posted on ${targets.length} services to ${vendor.name}.');
    if (!mounted) return;
    if (_error != null && done > 0) {
      setState(() => _error = '$done of ${targets.length} were posted, then: '
          '$_error Post the rest again; nothing is entered twice.');
    }
    if (_error == null) {
      _amount.clear();
      _note.clear();
      setState(() {
        _line = null;
        _other = false;
        _takenBack = '';
        _carried = null;
        if (_onBooking) _bookingSource = '';
      });
    }
  }

  Future<void> _reverse(InvoiceCostLine l, String vendorName) async {
    final perms = ref.read(finPermsProvider);
    final sure = await confirmDialog(
      context,
      title: 'Remove this cost?',
      message:
          '${l.bill.refNo}, ${moneyPkr(l.bill.amountPkr)} to '
          '$vendorName, will be taken back out of the vendor ledger by a '
          'reversal entry. Both entries stay on record.',
      confirmLabel: 'Remove cost',
    );
    if (!sure || !mounted) return;
    final rev = buildCostReversal(
      l.bill,
      by: perms.email,
      approved: perms.can('approve'),
      now: DateTime.now(),
    );
    await _guard(
      () => ref
          .read(invoiceCostWriterProvider)
          .post(
            rev,
            logAs:
                'Cost ${l.bill.refNo} reversed: '
                '${moneyPkr(l.bill.amountPkr)} from $vendorName',
          ),
      '${l.bill.refNo} reversed.',
    );
  }

  /// One line of the invoice with what has been entered against it. A
  /// line that names its service has one button; a package has one per
  /// service it is bought in.
  Widget _lineRow(
    InvoiceDoc inv,
    int i,
    List<InvoiceCostLine> lines,
    Map<String, String> nameOf,
  ) {
    final item = inv.items[i];
    final c = _choices(i);
    final own = [
      for (final l in lines)
        if (!l.reversed && costLineIndexOf(l.bill.description) == i) l,
    ];
    final open = inv.status != 'cancelled';
    // The costed state, in the same words everywhere: vendor and
    // the per-pax working, never a bare total.
    String said(Iterable<InvoiceCostLine> costs) => [
      for (final l in costs)
        'Costing added · ${LineCosting(l.bill, nameOf[l.bill.partyId] ?? 'Vendor removed', costUnitsOnInvoiceLine(item)).summary}',
    ].join('  ·  ');
    Widget button(String service, bool has) {
      final picked = _line == i && _service == service;
      final existing = own
          .where((l) => costServiceOf(l.bill) == service)
          .firstOrNull;
      return OutlinedButton(
        key: ValueKey(c.package ? 'cost-line-$i-$service' : 'cost-line-$i'),
        // One costing per service: already costed opens that costing
        // to edit, it never starts a second one.
        onPressed: _busy
            ? null
            : () => existing != null ? _edit(existing) : _pick(i, service),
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
          // The buttons beside the words on a desktop; under them on a
          // phone, where beside them the title was a word a line.
          Builder(builder: (context) {
            final phone = MediaQuery.sizeOf(context).width < 560;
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
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (single) costChoiceLabel(c.services.single),
                        if (c.package) 'Package',
                        'Sale ${moneyPkr(item.qty * item.unitPkr)}',
                        if (single)
                          own.isEmpty ? 'no cost yet' : said(own)
                        else if (own.isEmpty)
                          'no cost yet',
                      ].join('  ·  '),
                      style: AppType.bodySmall(
                        color: own.isEmpty ? cc.warning : cc.success,
                      ),
                    ),
                  ],
                );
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
            if (phone) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  words,
                  if (actions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(
                          spacing: 6, runSpacing: 6, children: actions),
                    ),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: words),
                if (actions.isNotEmpty) const SizedBox(width: AppSpace.sm),
                for (var k = 0; k < actions.length; k++) ...[
                  if (k > 0) const SizedBox(width: 6),
                  actions[k],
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
    // Only the vendors that supply the service being costed.
    final shown = vendorsForService(vendors, _service,
        servicesOf: (v) => v.services,
        all: _allVendors,
        keep: (v) => v.id == _vendorId);
    final narrowed = shown.length < vendors.length;
    final lines = invoiceCostLines(inv.number, txns ?? const []);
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
        child: SingleChildScrollView(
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
                      final p = costProgress(inv, [
                        for (final l in lines)
                          if (!l.reversed) l.bill,
                      ]);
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
                  {
                        for (final l in lines)
                          if (!l.reversed) costLineIndexOf(l.bill.description),
                      }.length <
                      inv.items.length)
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
                        'Not yet posted to the vendor. It is filled in '
                        'below: check it and post, nothing is typed again.',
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
                for (var i = 0; i < inv.items.length; i++)
                  _lineRow(inv, i, lines, nameOf),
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
                            '${l.bill.currency} ${l.bill.amountFx} at '
                                '${l.bill.fxRate}',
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
                      if (!l.reversed && !_onLine(lines, l))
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
                          !_onLine(lines, l))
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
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
                      ),
                    ),
                    if (inv.items.isNotEmpty && !_other)
                      TextButton(
                        key: const ValueKey('cost-other'),
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                _line = null;
                                _other = true;
                                // The whole bill, not one person's share.
                                final bill = _carriedFor(_service);
                                if (bill != null) _fill(bill);
                              }),
                        child: const Text('A cost not listed above'),
                      ),
                  ],
                ),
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
                    SegmentedButton<HotelRateMode>(
                      key: const ValueKey('cost-hotel-mode'),
                      segments: const [
                        ButtonSegment(
                            value: HotelRateMode.perPerson,
                            label: Text('Per person / night')),
                        ButtonSegment(
                            value: HotelRateMode.perRoomNight,
                            label: Text('Per room / night')),
                        ButtonSegment(
                            value: HotelRateMode.total,
                            label: Text('Total')),
                      ],
                      selected: {_hotelMode},
                      onSelectionChanged: _busy
                          ? null
                          : (v) => setState(() {
                              _hotelMode = v.single;
                              _carried = null;
                            }),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(
                          top: 4, bottom: AppSpace.sm),
                      child: Text(
                        '$_hotelPersons person${_hotelPersons == 1 ? '' : 's'}'
                        ' · $_hotelRooms room${_hotelRooms == 1 ? '' : 's'}'
                        ' · $_hotelNights night${_hotelNights == 1 ? '' : 's'}'
                        ' on this line',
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
                      if (_onBooking)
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
              if (_error != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text(
                  _error!,
                  key: const ValueKey('cost-error'),
                  style: AppType.bodySmall(color: cc.error),
                ),
              ],
            ],
          ),
        ),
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
                : _editing != null
                    ? 'Save change'
                    : 'Post cost'),
          ),
        if (inv.status != 'cancelled' &&
            _line != null &&
            _editing == null &&
            txns != null &&
            _sameUncosted(lines).isNotEmpty)
          FilledButton.tonal(
            key: const ValueKey('cost-post-all'),
            onPressed: _busy ? null : () => _postAll(txns, vendors, lines),
            child: Text('Post same cost on all '
                '${_allUncosted(txns, lines).length} uncosted'),
          ),
      ],
    );
  }
}
