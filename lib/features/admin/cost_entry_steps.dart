/// Cost entry in three steps for one invoice: enter what each service
/// cost (line by line, the same for all, or one bill shared out),
/// check the total and profit, post everything at once. Accounts and
/// the CEO only; each line still gets its own vendor-ledger entry.
library;

import 'dart:math' show max;

import 'widgets/profit_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/cost_steps.dart' show costAwaitingRemovalOn;
import '../../data/finance_providers.dart';
import '../../data/fx_api.dart';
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
import '../../data/booking_costs.dart';
import '../../data/models/booking_crm.dart';
import 'admin_providers.dart';
import 'booking_cost_providers.dart';
import 'booking_providers.dart';
import 'cost_register.dart' show groupRefusedWords, ledgerRefusedWords;
import 'invoice_costs_dialog.dart';
import 'widgets/admin_ui.dart';
import 'widgets/fx_convert.dart';
import 'widgets/search_picker.dart';
import 'widgets/vendor_field.dart' show vendorServiceOf;

Future<void> showCostEntrySteps(BuildContext context, InvoiceDoc invoice) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CostEntrySteps(invoice: invoice),
    );

class _Row {
  _Row(
    this.line,
    this.service,
    this.title,
    this.salePkr,
    this.units,
    this.perVehicle,
    this.travellers, {
    this.hotelMode,
    this.rooms = 1,
    this.roomsStated = 0,
    this.nights = 1,
    this.nightsStated = 0,
    this.persons = 1,
    this.personsStated = 0,
  });
  final int line;
  final String service;
  final String title;
  final num salePkr;

  /// Persons (vehicles for transport) the cost covers. The amount
  /// box is per unit everywhere (owner rule); the bill is unit ×
  /// units.
  final int units;
  final bool perVehicle;
  final List<String> travellers;

  /// A hotel row takes its figure in a rate basis of its own: the
  /// basis the invoice line was sold in, changed on the row when the
  /// vendor charges another way. Its rooms, nights and persons are the
  /// invoice line's (never typed here): [rooms], [nights] and
  /// [persons] are what the sums use (at least 1), [roomsStated],
  /// [nightsStated] and [personsStated] what the line itself says (0 =
  /// not stated). Null for every other row.
  HotelRateMode? hotelMode;
  final int rooms, roomsStated, nights, nightsStated, persons, personsStated;
  bool get hotel => hotelMode != null;
  String get stayFacts => hotelStayFacts(
    rooms: roomsStated,
    nights: nightsStated,
    persons: personsStated,
  );
  String get unitWord => perVehicle ? 'vehicle' : 'person';
  bool on = true;
  String vendorId = '';
  final amount = TextEditingController();

  /// The rupee side of this row's cost, kept in step both ways
  /// (owner rule, 25 Dec): PKR typed + ROE fills the foreign cost
  /// automatic, foreign typed fills the rupees.
  final pkr = TextEditingController();
  String lastEdited = 'fx';
  num get whole => parseAmount(amount.text) ?? 0;
}

/// The four hotel bases as the row's dropdown and its amount box say
/// them: the same words as the invoice form's buttons.
String _hotelBasisWord(HotelRateMode m) => switch (m) {
  HotelRateMode.perPerson => 'Per person / night',
  HotelRateMode.perPersonStay => 'Per person / stay',
  HotelRateMode.perRoomNight => 'Per room / night',
  HotelRateMode.total => 'Total for the stay',
};

class CostEntrySteps extends ConsumerStatefulWidget {
  const CostEntrySteps({super.key, required this.invoice});
  final InvoiceDoc invoice;

  @override
  ConsumerState<CostEntrySteps> createState() => _StepsState();
}

class _StepsState extends ConsumerState<CostEntrySteps> {
  final _rows = <_Row>[];
  int _step = 0;
  String _currency = 'PKR';
  final _rate = TextEditingController();
  String _allVendor = '';
  final _allAmount = TextEditingController();
  final _allPkr = TextEditingController();
  String _allLastEdited = 'fx';
  final _billTotal = TextEditingController();
  final _billPkr = TextEditingController();
  String _billLastEdited = 'fx';
  bool _everyVendor = false;
  DateTime _costDate = DateTime.now();
  bool _busy = false;
  String? _error;
  int _posted = 0;

  /// Set when the vendor and cost came from the booking: nothing is
  /// typed a second time, Accounts checks and posts.
  String _fromBooking = '';

  /// Set instead when the booking has one cost for several lines (one
  /// visa service, a line for each traveller): the figure is their
  /// total, so it goes to "One bill total" and is shared out by hand.
  String _oneCostNote = '';

  /// The vendor and purchase cost entered on the booking, put on the
  /// rows so Accounts posts what was entered instead of typing it
  /// again. Nothing is posted here.
  void _prefill(ConfirmedBooking booking, BookingCosts costs) {
    final inv = widget.invoice;
    final vendors = {
      for (final p in ref.read(partiesProvider).value ?? const <Party>[])
        if (p.type == 'vendor' && p.enabled) p.id,
    };
    // A cancelled service was not sold: it has no line on the invoice.
    final comps = [
      for (final c in booking.components)
        if (c.status != ComponentStatus.cancelled) c,
    ];
    if (comps.length == 1 && inv.items.length > 1) {
      return _offerOneCost(booking, comps.first, costs, vendors);
    }
    // A service of the booking for each invoice line, in order, when
    // they are the same count.
    BookingComponent? of(int line) =>
        comps.length == inv.items.length ? comps[line] : null;
    // The line at the same place must be for that service. Billed by
    // name for the visa, an invoice has two lines when the booking has
    // a visa and a hotel: the hotel's cost is not the second
    // traveller's visa. A package line is costed part by part and
    // keeps its vendor as before.
    bool fits(_Row r, BookingComponent c) =>
        _rows.where((x) => x.line == r.line).length > 1 ||
        r.service == vendorServiceOf(c.kind);
    BookingComponent? match(_Row r) {
      final c = of(r.line);
      return c != null && fits(r, c) ? c : null;
    }

    final skipped = _rows.any((r) => of(r.line) != null && match(r) == null);
    final fx = {
      for (final r in _rows)
        if (match(r) != null && costs.fx[match(r)!.id] != null)
          costs.fx[match(r)!.id]!.currency,
    };
    final priced = [
      for (final r in _rows)
        if (match(r) != null && (costs.components[match(r)!.id] ?? 0) > 0) r,
    ];
    // One bill is in one currency: the foreign amounts are used only
    // when every cost on the booking was entered in the same one.
    final cur =
        fx.length == 1 && priced.every((r) => costs.fx[match(r)!.id] != null)
        ? fx.first
        : 'PKR';
    var filled = 0;
    for (final r in _rows) {
      final c = match(r);
      if (c == null) continue;
      if (r.vendorId.isEmpty && vendors.contains(c.supplierId)) {
        r.vendorId = c.supplierId;
      }
      final pkr = costs.components[c.id] ?? 0;
      if (pkr <= 0 || r.amount.text.trim().isNotEmpty) continue;
      // Already a vendor bill: not offered for posting again.
      if (costs.links.containsKey(c.id)) continue;
      // A package line is costed in parts: the booking's one figure is
      // not split by guesswork.
      if (_rows.where((x) => x.line == r.line).length > 1) continue;
      final f = costs.fx[c.id];
      // The booking figure is a total; the box is per unit. A hotel
      // row takes the figure as the Total it is (the rule the window
      // Costs and vendors follows since 22 Dec): shared over persons
      // and multiplied back by persons × nights, PKR 240,000 once
      // posted as PKR 2,400,000.
      final total = cur != 'PKR' && f != null
          ? (num.tryParse(f.amount) ?? 0)
          : pkr;
      if (r.hotel) r.hotelMode = HotelRateMode.total;
      final perUnit = r.hotel ? total : total / r.units;
      r.amount.text = perUnit == perUnit.roundToDouble()
          ? perUnit.toStringAsFixed(0)
          : perUnit.toStringAsFixed(2);
      if (cur != 'PKR' && f != null && _rate.text.trim().isEmpty) {
        _rate.text = f.rate;
      }
      filled++;
    }
    if (filled == 0 || !mounted) return;
    setState(() {
      _currency = cur;
      // A line left out still needs typing: nothing says it does not.
      _fromBooking = skipped ? '' : booking.number;
    });
  }

  /// One service on the booking, several lines on the invoice. Its cost
  /// is for all of them together. Written on every line it was posted
  /// once for each: 30,000 for three travellers became 90,000.
  void _offerOneCost(
    ConfirmedBooking booking,
    BookingComponent c,
    BookingCosts costs,
    Set<String> vendors,
  ) {
    final pkr = costs.components[c.id] ?? 0;
    // Nothing entered, or it is a vendor bill already.
    if (pkr <= 0 || costs.links.containsKey(c.id) || !mounted) return;
    // Some lines are costed, or a package line is costed in parts: what
    // is left of the figure for the others is not known.
    if (_rows.length != widget.invoice.items.length ||
        {for (final r in _rows) r.line}.length != _rows.length ||
        _rows.any((r) => r.amount.text.trim().isNotEmpty)) {
      return;
    }
    // The figure is this service's: it is shared over its own lines
    // only. A line of another service (a hotel cancelled after the
    // invoice was raised, which keeps its line until a credit note; a
    // transport line typed by hand) takes none of it.
    final service = vendorServiceOf(c.kind);
    if (service.isEmpty || _rows.any((r) => r.service != service)) return;
    final f = costs.fx[c.id];
    final foreign = f == null ? 0 : (num.tryParse(f.amount) ?? 0);
    final total = foreign > 0 ? foreign : pkr;
    setState(() {
      _currency = foreign > 0 ? f!.currency : 'PKR';
      if (foreign > 0 && _rate.text.trim().isEmpty) _rate.text = f!.rate;
      if (vendors.contains(c.supplierId)) _allVendor = c.supplierId;
      _billTotal.text = total == total.roundToDouble()
          ? total.toStringAsFixed(0)
          : total.toStringAsFixed(2);
      _oneCostNote =
          'Booking ${booking.number} has one '
          '${kCostServices[service]} cost for all these lines together: '
          '$_currency ${MoneyFormat().format(total)}. It stands in "One '
          'bill total". Press "Share it out", check each line, then post.';
    });
  }

  @override
  void initState() {
    super.initState();
    final number = widget.invoice.bookingNumber;
    if (number.isNotEmpty) {
      Future.wait([
            ref.read(bookingCostsProvider.future),
            ref.read(confirmedBookingsProvider.future),
          ])
          .then((got) {
            final all = got[0] as Map<String, BookingCosts>;
            final booking = (got[1] as List<ConfirmedBooking>)
                .where((b) => b.number == number)
                .firstOrNull;
            final costs = all[number];
            if (mounted && booking != null && costs != null) {
              _prefill(booking, costs);
            }
          })
          .catchError((_) {});
    }
    final inv = widget.invoice;
    final lines = invoiceCostLines(
      inv.number,
      ref.read(finTxnsProvider).value ?? const <FinTxn>[],
    );
    for (var i = 0; i < inv.items.length; i++) {
      final c = costChoicesForLine(inv.items[i].title, fallback: inv.dept);
      final own = [
        for (final l in lines)
          if (!l.reversed && costLineIndexOf(l.bill.description) == i) l,
      ];
      for (final s in c.services) {
        final has = c.services.length == 1
            ? own.isNotEmpty
            : own.any((l) => costServiceOf(l.bill) == s);
        if (has) continue;
        final item = inv.items[i];
        // A hotel stay is costed in the basis its line was sold in,
        // with the line's own rooms, nights and persons (owner, 22
        // Dec). A transfer to a hotel, or a package with a hotel in
        // its name, keeps its own rule.
        final hotel = s == 'hotels' && isHotelLine(item);
        final persons = personsOnInvoiceLine(item);
        _rows.add(
          _Row(
            i,
            s,
            c.services.length == 1
                ? item.title
                : '${item.title} · '
                      '${costChoiceLabel(s, package: c.package)}',
            item.totalPkr ~/ c.services.length,
            costUnitsOnInvoiceLine(item) < 1 ? 1 : costUnitsOnInvoiceLine(item),
            isTransportLine(item),
            travellerNamesOnInvoiceLine(item),
            hotelMode: hotel
                ? hotelModeOfInvoiceLine(item) ?? HotelRateMode.perPerson
                : null,
            rooms: hotel ? roomsOnInvoiceLine(item) : 1,
            roomsStated: hotel ? roomsStatedOnInvoiceLine(item) : 0,
            nights: hotel ? nightsOnInvoiceLine(item) : 1,
            nightsStated: hotel ? nightsStatedOnInvoiceLine(item) : 0,
            persons: hotel ? (persons < 1 ? 1 : persons) : 1,
            personsStated: hotel ? persons : 0,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.amount.dispose();
      r.pkr.dispose();
    }
    _rate.dispose();
    _allAmount.dispose();
    _allPkr.dispose();
    _billTotal.dispose();
    _billPkr.dispose();
    super.dispose();
  }

  double get _fx => double.tryParse(_rate.text.trim()) ?? 0;

  void _syncRow(_Row r) {
    if (_currency == 'PKR') return;
    if (r.lastEdited == 'pkr') {
      final fx = fxFromPkr(parseAmount(r.pkr.text), _fx);
      if (fx != null) r.amount.text = fxAmountText(fx);
    } else {
      final pkr = fxToPkr(r.whole, _fx);
      if (pkr != null) r.pkr.text = '$pkr';
    }
  }

  void _syncPair(
    TextEditingController fxBox,
    TextEditingController pkrBox,
    String lastEdited,
  ) {
    if (_currency == 'PKR') return;
    if (lastEdited == 'pkr') {
      final fx = fxFromPkr(parseAmount(pkrBox.text), _fx);
      if (fx != null) fxBox.text = fxAmountText(fx);
    } else {
      final pkr = fxToPkr(parseAmount(fxBox.text), _fx);
      if (pkr != null) pkrBox.text = '$pkr';
    }
  }

  /// The ROE changed (typed, or Daily ROE landed): every box moves
  /// its other side, never the side typed last.
  void _syncAllFx() {
    for (final r in _rows) {
      _syncRow(r);
    }
    _syncPair(_allAmount, _allPkr, _allLastEdited);
    _syncPair(_billTotal, _billPkr, _billLastEdited);
  }

  /// The bill for one row: a hotel by its basis (the line's rooms,
  /// nights and persons), every other row unit cost × units.
  num _billFx(_Row r) => r.hotel
      ? hotelModeTotal(
          r.hotelMode!,
          r.whole,
          persons: r.persons,
          rooms: r.rooms,
          nights: r.nights,
        )
      : money2(r.whole * r.units);
  num _pkr(_Row r) => _currency == 'PKR' ? _billFx(r) : pkrFor(_billFx(r), _fx);

  /// The working written on the row's bill, the same words Costs and
  /// vendors writes: a hotel in its basis, transport per vehicle,
  /// everything else per person.
  String _words(_Row r) {
    if (r.hotel) {
      return hotelModeCalculation(
        r.hotelMode!,
        _currency,
        r.whole,
        persons: r.persons,
        rooms: r.rooms,
        nights: r.nights,
        then: _currency == 'PKR'
            ? ''
            : ' at ${costRateWords(_fx)} '
                  '= PKR ${MoneyFormat().format(_pkr(r))}',
      );
    }
    return r.perVehicle
        ? perVehicleCostWords(
            currency: _currency,
            perVehicleFx: r.whole,
            vehicles: r.units,
            fxAmount: _billFx(r),
            fxRate: _fx,
            amountPkr: _pkr(r),
          )
        : perPersonCostWords(
            currency: _currency,
            perPersonFx: r.whole,
            persons: r.units,
            fxAmount: _billFx(r),
            fxRate: _fx,
            amountPkr: _pkr(r),
          );
  }

  List<_Row> get _ticked => [
    for (final r in _rows)
      if (r.on) r,
  ];
  num get _totalPkr => _ticked.fold<num>(0, (a, r) => a + _pkr(r));

  Future<void> _pickCurrency(String c) async {
    setState(() {
      _currency = c;
      _rate.text = '';
      _error = null;
      // The booking's figure was in its own currency: in another one
      // it is not that cost, so it leaves the box with its note.
      if (_oneCostNote.isNotEmpty) {
        _oneCostNote = '';
        _billTotal.clear();
        _billPkr.clear();
      }
      // Rupees already typed lead into the new currency.
      for (final r in _rows) {
        if (r.whole <= 0 && (parseAmount(r.pkr.text) ?? 0) > 0) {
          r.lastEdited = 'pkr';
        }
      }
    });
    if (c == 'PKR') return;
    try {
      final s = await ref.read(fxApiProvider).rate(c);
      if (!mounted || _currency != c || _rate.text.isNotEmpty) return;
      if (!s.missing && s.value > 0) {
        setState(() {
          _rate.text = s.rate;
          _syncAllFx();
        });
      }
    } catch (_) {
      // No daily rate: the operator types one.
    }
  }

  void _applyAll() => setState(() {
    final amount = _allAmount.text.trim();
    for (final r in _ticked) {
      if (_allVendor.isNotEmpty) r.vendorId = _allVendor;
      if (amount.isNotEmpty) {
        r.amount.text = amount;
        r.lastEdited = 'fx';
        _syncRow(r);
      }
    }
    _error = null;
  });

  void _split() {
    final total = parseAmount(_billTotal.text) ?? 0;
    final rows = _ticked;
    if (total <= 0 || rows.isEmpty) {
      return setState(
        () => _error = 'Write the bill total and tick the services it covers.',
      );
    }
    final shares = splitCostTotal(total, <num>[
      for (final r in rows) r.salePkr,
    ]);
    setState(() {
      for (var i = 0; i < rows.length; i++) {
        // A hotel row's share is the Total it is; every other box is
        // per unit.
        if (rows[i].hotel) {
          rows[i].hotelMode = HotelRateMode.total;
          rows[i].amount.text = '${money2(shares[i])}';
        } else {
          rows[i].amount.text = '${money2(shares[i] / rows[i].units)}';
        }
        if (_allVendor.isNotEmpty) rows[i].vendorId = _allVendor;
      }
      // The box is per person, so a share over two persons is rounded
      // to the paisa and the bills can miss the total by one. A line
      // for one person takes the difference: what was typed is posted.
      // A hotel Total box is also exact (box = bill), so it can take
      // it too, but only when no other line can.
      final drift = money2(total - rows.fold<num>(0, (a, r) => a + _billFx(r)));
      int unitsOf(_Row r) =>
          r.hotel && r.hotelMode == HotelRateMode.total ? 1 : r.units;
      final exact = rows.where((r) => unitsOf(r) == 1 && r.whole > 0);
      final one = exact.where((r) => !r.hotel).lastOrNull ?? exact.lastOrNull;
      if (drift != 0 && one != null) {
        one.amount.text = '${money2(one.whole + drift)}';
      }
      for (final r in rows) {
        r.lastEdited = 'fx';
        _syncRow(r);
      }
      _error = null;
    });
  }

  String? _problem() {
    final rows = _ticked;
    if (rows.isEmpty) return 'Tick at least one service.';
    for (final r in rows) {
      final p = costLineProblem(
        invoice: widget.invoice,
        vendorId: r.vendorId,
        service: r.service,
        amountPkr: _pkr(r),
        currency: _currency,
        fxAmount: _billFx(r),
        fxRate: _fx,
      );
      if (p != null) return '${r.title}: $p';
    }
    return null;
  }

  static const _noAnswer =
      'No answer came back, so this may have gone through already. Check '
      'your connection and try again; nothing is entered twice.';

  Future<void> _postAll(List<Party> vendors) async {
    final inv = widget.invoice;
    final rows = _ticked;
    final perms = ref.read(finPermsProvider);
    final writer = ref.read(invoiceCostWriterProvider);
    final txns = ref.read(finTxnsProvider).value ?? const <FinTxn>[];
    String nameOf(String id) =>
        vendors.where((v) => v.id == id).firstOrNull?.name ?? '';
    // A cost sent from here, or from the costs window, without an answer
    // may be in the ledger after all: that is said first, and nothing is
    // posted again.
    final unanswered = ref
        .read(unansweredCostsProvider)
        .putIfAbsent(inv.number, () => []);
    final found = costFoundSince(
      inv.number,
      unanswered,
      txns,
      nameOf,
      quietWhenThere: true,
    );
    if (found != null) return setState(() => _error = found);
    final first = nextCostNumber(inv.number, txns);
    setState(() {
      _busy = true;
      _error = null;
    });
    var done = 0;
    try {
      for (final r in rows) {
        // Re-check at post time: costed in another tab meanwhile is
        // not duplicated under the next COST number.
        final now = ref.read(finTxnsProvider).value ?? const <FinTxn>[];
        final standing = costingForLine(
          inv,
          r.line,
          now,
          service: r.service,
          vendorNameOf: nameOf,
          personsOf: costUnitsOnInvoiceLine,
        );
        if (standing != null) {
          throw CostPostRefused(
            'Costing already added for ${r.title}: '
            '${standing.summary}. Edit that costing instead.',
          );
        }
        final vendor = vendors.where((v) => v.id == r.vendorId).firstOrNull;
        if (vendor == null) {
          throw CostPostRefused(
            'The vendor chosen for ${r.title} is no longer in the list. '
            'Choose the vendor again.',
          );
        }
        final bill = buildCostBill(
          invoice: inv,
          n: first + done,
          vendorId: vendor.id,
          vendorName: vendor.name,
          service: r.service,
          amountPkr: _pkr(r),
          by: perms.email,
          approved: perms.can('approve'),
          now: _costDate,
          note:
              '${costLineTag(r.line, inv.items[r.line].title)} — ${_words(r)}',
          currency: _currency,
          fxAmount: _billFx(r),
          fxRate: _fx,
          // A line whose removal still waits: the new cost takes its place.
          replacesRef:
              costAwaitingRemovalOn(
                inv.number,
                r.line,
                r.service,
                now,
              )?.refNo ??
              '',
        );
        // Noted before it goes out: the answer may be lost.
        unanswered.add(bill);
        try {
          await writer.post(
            bill,
            logAs:
                'Cost ${bill.refNo}: ${moneyPkr(bill.amountPkr)} to '
                '${vendor.name}',
          );
        } catch (e) {
          if (isCostPostRefusal(e)) unanswered.remove(bill);
          rethrow;
        }
        unanswered.remove(bill);
        done++;
        r.on = false;
      }
    } on CostPostRefused catch (e) {
      _error = e.message;
    } catch (e) {
      // The ledger's rules refused it, or no answer came back.
      _error = isCostPostRefusal(e)
          ? ledgerRefusedWords(correction: false)
          : _noAnswer;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _posted += done;
      if (_error != null) {
        // Some of the group stand: that is said, and never "Nothing was
        // changed" (release 23, round 3).
        _error = done > 0 && _error == ledgerRefusedWords(correction: false)
            ? groupRefusedWords(done, rows.length)
            : '$done of ${rows.length} costs were posted, then: $_error'
                  '${_error == _noAnswer ? '' : ' Post the rest again; nothing '
                            'is entered twice.'}';
        _step = 1;
      } else {
        _step = 2;
      }
    });
  }

  // The three step chips wrap on a phone (390 px) instead of running
  // off the right of the title.
  Widget _head() => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final (i, label) in const [
        (0, '1 · Enter costs'),
        (1, '2 · Check'),
        (2, '3 · Posted'),
      ])
        Container(
          key: ValueKey('cost-step-$i'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: _step == i ? cc.gold100 : cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: _step == i ? cc.gold600 : cc.line),
          ),
          child: Text(
            label,
            style: AppType.bodySmall(color: cc.textPrimary).copyWith(
              fontWeight: _step == i ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
    ],
  );

  Widget _enter(List<Party> vendors) {
    final digits = [FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]'))];
    List<PickOption> options(String service, String keep) => [
      for (final v in vendorsForService(
        vendors,
        service,
        servicesOf: (v) => v.services,
        all: _everyVendor,
        keep: (v) => v.id == keep,
      ))
        PickOption(v.id, v.name, subtitle: v.phone, tag: v.code),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 130,
              child: DropdownButtonFormField<String>(
                key: const ValueKey('steps-currency'),
                initialValue: _currency,
                decoration: const InputDecoration(
                  labelText: 'Costs are in',
                  isDense: true,
                ),
                items: const [
                  DropdownMenuItem(value: 'PKR', child: Text('PKR')),
                  DropdownMenuItem(value: 'SAR', child: Text('SAR')),
                  DropdownMenuItem(value: 'USD', child: Text('USD')),
                  DropdownMenuItem(value: 'AED', child: Text('AED')),
                ],
                onChanged: (v) => _pickCurrency(v ?? 'PKR'),
              ),
            ),
            if (_currency != 'PKR')
              SizedBox(
                width: 190,
                child: TextField(
                  key: const ValueKey('steps-rate'),
                  controller: _rate,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(_syncAllFx),
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: 'ROE (PKR per 1 $_currency)',
                  ),
                ),
              ),
            EntryDateButton(
              key: const ValueKey('steps-date'),
              label: 'Cost date',
              value: _costDate,
              onPicked: (d) => setState(() => _costDate = d),
            ),
            FilterChip(
              key: const ValueKey('steps-every-vendor'),
              label: const Text('Show every vendor'),
              selected: _everyVendor,
              onSelected: (v) => setState(() => _everyVendor = v),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        Container(
          padding: const EdgeInsets.all(AppSpace.smd),
          decoration: BoxDecoration(
            color: cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: cc.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'FILL THE TICKED SERVICES AT ONCE',
                style: AppType.eyebrow(color: cc.textTertiary),
              ),
              const SizedBox(height: AppSpace.sm),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 240,
                    child: SearchPickerField(
                      key: ValueKey('steps-all-vendor-$_allVendor'),
                      label: 'Vendor for all',
                      hint: 'Search and choose',
                      icon: Icons.storefront_outlined,
                      value: _allVendor,
                      options: [
                        for (final v in vendors)
                          PickOption(
                            v.id,
                            v.name,
                            subtitle: v.phone,
                            tag: v.code,
                          ),
                      ],
                      onChanged: (v) => setState(() => _allVendor = v),
                    ),
                  ),
                  SizedBox(
                    width: 150,
                    child: TextField(
                      key: const ValueKey('steps-all-amount'),
                      controller: _allAmount,
                      inputFormatters: digits,
                      onChanged: (_) => setState(() {
                        _allLastEdited = 'fx';
                        _syncPair(_allAmount, _allPkr, _allLastEdited);
                      }),
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: 'Cost per person ($_currency)',
                      ),
                    ),
                  ),
                  if (_currency != 'PKR')
                    SizedBox(
                      width: 160,
                      child: TextField(
                        key: const ValueKey('steps-all-pkr'),
                        controller: _allPkr,
                        inputFormatters: digits,
                        onChanged: (_) => setState(() {
                          _allLastEdited = 'pkr';
                          _syncPair(_allAmount, _allPkr, _allLastEdited);
                        }),
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Cost per person (PKR)',
                          helperText:
                              'Type rupees — the foreign '
                              'cost fills in automatic.',
                        ),
                      ),
                    ),
                  OutlinedButton(
                    key: const ValueKey('steps-apply-all'),
                    onPressed: _applyAll,
                    child: const Text('Same for all'),
                  ),
                  SizedBox(
                    width: 170,
                    child: TextField(
                      key: const ValueKey('steps-bill-total'),
                      controller: _billTotal,
                      inputFormatters: digits,
                      onChanged: (_) => setState(() {
                        _billLastEdited = 'fx';
                        _syncPair(_billTotal, _billPkr, _billLastEdited);
                      }),
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: 'One bill total ($_currency)',
                      ),
                    ),
                  ),
                  if (_currency != 'PKR')
                    SizedBox(
                      width: 170,
                      child: TextField(
                        key: const ValueKey('steps-bill-pkr'),
                        controller: _billPkr,
                        inputFormatters: digits,
                        onChanged: (_) => setState(() {
                          _billLastEdited = 'pkr';
                          _syncPair(_billTotal, _billPkr, _billLastEdited);
                        }),
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'One bill total (PKR)',
                          helperText:
                              'Type rupees — the foreign '
                              'total fills in automatic.',
                        ),
                      ),
                    ),
                  OutlinedButton(
                    key: const ValueKey('steps-split'),
                    onPressed: _split,
                    child: const Text('Share it out'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '"Share it out" divides one supplier bill over the '
                'ticked services by their sale price. Every figure can '
                'still be changed below. A hotel line reads a figure in '
                'the basis shown on its row.',
                style: AppType.bodySmall(color: cc.textSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        for (final (n, r) in _rows.indexed)
          Padding(
            key: ValueKey('steps-row-$n'),
            padding: const EdgeInsets.only(bottom: 6),
            child: LayoutBuilder(
              builder: (context, box) {
                // The rate basis is read whole at any letter size ("Per
                // person / night" and "/ stay" both read "Per person /"),
                // and on a phone a finger finds all 48 px of its box.
                final phone = MediaQuery.sizeOf(context).width < 600;
                final basisWidth = max(
                  190.0,
                  MediaQuery.textScalerOf(context).scale(190),
                );
                final words = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // A hotel title carries the dates, the nights and the
                    // rooms: it may take three lines where two cut it short.
                    Text(
                      r.title,
                      key: ValueKey('steps-row-title-$n'),
                      maxLines: r.hotel ? 3 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(
                        color: cc.textPrimary,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                    if (r.travellers.isNotEmpty)
                      Text(
                        'Travellers: ${r.travellers.join(', ')}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall(color: cc.textSecondary),
                      ),
                    // A hotel row says the rooms, nights and persons it
                    // reads from the invoice line; every other row its
                    // units.
                    Text(
                      '${kCostServices[r.service]} · sold '
                      '${moneyPkr(r.salePkr)} · '
                      '${r.hotel ? r.stayFacts : '${r.units} ${r.unitWord}${r.units == 1 ? '' : 's'}'}'
                      '${r.whole > 0 ? ' · ${_words(r)}' : ''}',
                      key: ValueKey('steps-row-words-$n'),
                      style: AppType.bodySmall(color: cc.textSecondary),
                    ),
                  ],
                );
                final controls = [
                  SizedBox(
                    width: 230,
                    child: SearchPickerField(
                      key: ValueKey('steps-vendor-$n-${r.vendorId}'),
                      label: 'Vendor *',
                      hint: 'Choose',
                      icon: Icons.storefront_outlined,
                      value: r.vendorId,
                      options: options(r.service, r.vendorId),
                      onChanged: (v) => setState(() => r.vendorId = v),
                    ),
                  ),
                  // The one control this window adds (22 Dec): the
                  // basis a hotel figure is read in, so a vendor's room
                  // rate can be entered here at all. Rooms, nights and
                  // persons stay the invoice line's.
                  if (r.hotel)
                    SizedBox(
                      width: basisWidth,
                      // Labelled like the boxes beside it, so the row says
                      // what the choice is.
                      child: InputDecorator(
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: 'Rate basis',
                          contentPadding: phone
                              ? const EdgeInsets.symmetric(
                                  horizontal: AppSpace.smd,
                                )
                              : null,
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<HotelRateMode>(
                            key: ValueKey('steps-hotel-mode-$n'),
                            isDense: !phone,
                            isExpanded: true,
                            value: r.hotelMode,
                            style: AppType.bodySmall(color: cc.textPrimary),
                            selectedItemBuilder: (context) => [
                              for (final m in HotelRateMode.values)
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(_hotelBasisWord(m)),
                                  ),
                                ),
                            ],
                            items: [
                              for (final m in HotelRateMode.values)
                                DropdownMenuItem(
                                  value: m,
                                  child: Text(_hotelBasisWord(m)),
                                ),
                            ],
                            onChanged: r.on
                                ? (m) => setState(
                                    () => r.hotelMode = m ?? r.hotelMode,
                                  )
                                : null,
                          ),
                        ),
                      ),
                    ),
                  SizedBox(
                    width: r.hotel ? 170 : 130,
                    child: TextField(
                      key: ValueKey('steps-amount-$n'),
                      controller: r.amount,
                      enabled: r.on,
                      inputFormatters: digits,
                      onChanged: (_) => setState(() {
                        r.lastEdited = 'fx';
                        _syncRow(r);
                      }),
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: r.hotel
                            ? '${_hotelBasisWord(r.hotelMode!)} ($_currency)'
                            : 'Cost per ${r.unitWord} ($_currency)',
                      ),
                    ),
                  ),
                  if (_currency != 'PKR')
                    SizedBox(
                      width: 150,
                      child: TextField(
                        key: ValueKey('steps-pkr-$n'),
                        controller: r.pkr,
                        enabled: r.on,
                        inputFormatters: digits,
                        onChanged: (_) => setState(() {
                          r.lastEdited = 'pkr';
                          _syncRow(r);
                        }),
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: r.hotel
                              ? '${_hotelBasisWord(r.hotelMode!)} (PKR)'
                              : 'Cost per ${r.unitWord} (PKR)',
                        ),
                      ),
                    ),
                ];
                final tick = Checkbox(
                  value: r.on,
                  onChanged: (v) => setState(() => r.on = v ?? false),
                );
                // A phone has no room for the words and the boxes side by
                // side: the boxes go under the words and wrap. So does a
                // row whose boxes would leave the words less than 360 px:
                // on a laptop a hotel row's three boxes left them about
                // 200, and the title was cut before its dates.
                final boxes =
                    48.0 +
                    230 +
                    (r.hotel ? basisWidth + 170 : 130) +
                    (_currency == 'PKR' ? 0 : 150 + AppSpace.sm) +
                    AppSpace.sm * (r.hotel ? 3 : 2);
                if (box.maxWidth < 720 || box.maxWidth - boxes < 360) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      tick,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            words,
                            const SizedBox(height: AppSpace.xs),
                            Wrap(
                              spacing: AppSpace.sm,
                              runSpacing: AppSpace.sm,
                              crossAxisAlignment: WrapCrossAlignment.end,
                              children: controls,
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }
                return Row(
                  children: [
                    tick,
                    Expanded(child: words),
                    for (final c in controls) ...[
                      const SizedBox(width: AppSpace.sm),
                      c,
                    ],
                  ],
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _check(Map<String, String> nameOf) {
    final byVendor = <String, num>{};
    for (final r in _ticked) {
      byVendor[r.vendorId] = (byVendor[r.vendorId] ?? 0) + _pkr(r);
    }
    final sale = _ticked.fold<num>(0, (a, r) => a + r.salePkr);
    Widget fact(String label, String value, {Color? colour, Key? key}) =>
        Padding(
          padding: const EdgeInsets.only(right: AppSpace.xl),
          child: Column(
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
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          runSpacing: AppSpace.sm,
          children: [
            fact('Services', '${_ticked.length}'),
            fact('Sold for', moneyPkr(sale)),
            fact(
              'Cost to post',
              moneyPkr(_totalPkr),
              key: const ValueKey('steps-total'),
            ),
            ProfitOnly(
              child: fact(
                'Profit on these',
                moneyPkr(sale - _totalPkr),
                colour: sale - _totalPkr < 0 ? cc.error : cc.success,
                key: const ValueKey('steps-profit'),
              ),
            ),
          ],
        ),
        if (_currency != 'PKR')
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Entered in $_currency at Rs ${_rate.text.trim()} per '
              '$_currency 1. Both amounts are kept on each entry.',
              style: AppType.bodySmall(color: cc.textSecondary),
            ),
          ),
        const SizedBox(height: AppSpace.md),
        Text(
          'OWED TO EACH VENDOR',
          style: AppType.eyebrow(color: cc.textTertiary),
        ),
        const SizedBox(height: 4),
        for (final e in byVendor.entries)
          Text(
            '${nameOf[e.key] ?? 'Vendor'}  ·  ${moneyPkr(e.value)}',
            style: AppType.body(color: cc.textPrimary),
          ),
        const SizedBox(height: AppSpace.md),
        Text('LINES', style: AppType.eyebrow(color: cc.textTertiary)),
        const SizedBox(height: 4),
        for (final r in _ticked)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(
              '${r.title}  ·  ${nameOf[r.vendorId] ?? ''}  ·  '
              '${_words(r)} = '
              '${moneyPkr(_pkr(r))}',
              style: AppType.bodySmall(color: cc.textPrimary),
            ),
          ),
        const SizedBox(height: AppSpace.sm),
        Text(
          'Each line gets its own entry in the vendor ledger, so one '
          'can be reversed without the others. A posted cost is not '
          'edited: a mistake is reversed and entered again.',
          style: AppType.bodySmall(color: cc.textSecondary),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final inv = widget.invoice;
    final parties = ref.watch(partiesProvider).value ?? const <Party>[];
    final vendors = [
      for (final p in parties)
        if (p.type == 'vendor' && p.enabled) p,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final nameOf = {for (final p in parties) p.id: p.name};
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Enter costs', style: AppType.h2Page()),
          const SizedBox(height: AppSpace.xs),
          Text(
            'Invoice ${inv.number} · ${inv.customerName}',
            style: AppType.bodySmall(color: cc.textSecondary),
          ),
          const SizedBox(height: AppSpace.sm),
          _head(),
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 860),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_rows.isEmpty && _step != 2)
                Text(
                  'Every service on this invoice already has a cost.',
                  key: const ValueKey('steps-none'),
                  style: AppType.body(color: cc.textSecondary),
                )
              else if (_step == 0)
                _enter(vendors)
              else if (_step == 1)
                _check(nameOf)
              else
                Text(
                  '$_posted ${_posted == 1 ? 'cost was' : 'costs were'} '
                  'posted to the vendor ledger.',
                  key: const ValueKey('steps-done'),
                  style: AppType.body(
                    color: cc.textPrimary,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
              if (_fromBooking.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Vendor and cost are filled from booking '
                    '$_fromBooking, as entered there. Check them and '
                    'post: nothing needs typing again.',
                    key: const ValueKey('steps-from-booking'),
                    style: AppType.bodySmall(color: cc.success),
                  ),
                ),
              if (_oneCostNote.isNotEmpty && _step == 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    _oneCostNote,
                    key: const ValueKey('steps-one-cost'),
                    style: AppType.bodySmall(
                      color: cc.textPrimary,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.sm),
                  child: Text(
                    _error!,
                    key: const ValueKey('steps-error'),
                    style: AppType.bodySmall(
                      color: cc.error,
                    ).copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(_step == 2 ? 'Close' : 'Cancel'),
        ),
        if (_step == 1)
          OutlinedButton(
            onPressed: _busy ? null : () => setState(() => _step = 0),
            child: const Text('Back'),
          ),
        if (_step == 0 && _rows.isNotEmpty)
          FilledButton(
            key: const ValueKey('steps-next'),
            onPressed: () {
              final p = _problem();
              setState(() {
                _error = p;
                if (p == null) _step = 1;
              });
            },
            child: const Text('Next: check'),
          ),
        if (_step == 1)
          FilledButton(
            key: const ValueKey('steps-post'),
            onPressed: _busy || _ticked.isEmpty
                ? null
                : () => _postAll(vendors),
            child: Text(
              _busy
                  ? 'Posting…'
                  : 'Post ${_ticked.length} '
                        '${_ticked.length == 1 ? 'cost' : 'costs'}',
            ),
          ),
      ],
    );
  }
}
