/// Billing a booking's travellers by name: one invoice line per
/// traveller, saved through the ordinary invoice editor so the ledger
/// is posted by the one path that already posts invoices.
library;

import '../../data/pricing_basis.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/booking_spec.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/permissions.dart';
import '../../data/models/pilgrims.dart';
import '../../data/admin_api.dart' show syncPostingInvoice;
import 'admin_invoices.dart' show showInvoiceEditor;
import 'admin_providers.dart';
import 'booking_providers.dart';
import 'booking_repo.dart';
import 'widgets/admin_ui.dart';

/// Where the names to bill come from: one service, or the booking's
/// whole traveller list ([componentId] empty).
class BillSource {
  const BillSource(this.componentId, this.label, this.travellers);
  final String componentId;

  /// What the invoice line starts with: "Air ticket", "Hotel", "Travel".
  final String label;
  final List<Pilgrim> travellers;
}

/// Every place on [b] that has names: each live service with names
/// (their passports looked up on the traveller list), then the list.
List<BillSource> billSources(ConfirmedBooking b) {
  Pilgrim known(String name) => b.pilgrims.firstWhere(
      (p) => p.name.toLowerCase() == name.toLowerCase(),
      orElse: () => Pilgrim(name: name));
  return [
    for (final c in b.components)
      if (c.status != ComponentStatus.cancelled)
        if (namesFromTravellersText([c.fields['travellers']])
            case final names when names.isNotEmpty)
          BillSource(c.id, bookingSpecFor(c.kind).label,
              [for (final n in names) known(n)]),
    if (b.pilgrims.isNotEmpty) BillSource('', 'Travel', b.pilgrims),
  ];
}

String _lineStart(String label, String name) => '$label · $name';

/// The invoice line for one traveller.
String travellerLineTitle(String label, Pilgrim p) => [
      _lineStart(label, p.name),
      if (p.passportNumber.isNotEmpty) 'Passport ${p.passportNumber}',
    ].join(' · ');

/// True when [invoice] already bills [p] for [label].
bool travellerOnInvoice(InvoiceDoc? invoice, String label, Pilgrim p) {
  if (invoice == null) return false;
  final start = _lineStart(label, p.name).toLowerCase();
  return invoice.items.any((i) {
    final t = i.title.toLowerCase();
    return t == start || t.startsWith('$start · ');
  });
}

/// One line per traveller. A price of 0 means "not typed yet": the
/// invoice editor leaves it blank and will not save without one.
List<InvoiceItem> travellerInvoiceLines(String label, List<Pilgrim> travellers,
        {num unitPkr = 0}) =>
    [
      for (final p in travellers)
        InvoiceItem(
            title: travellerLineTitle(label, p),
            unitPkr: unitPkr,
            details: [
              ItemDetail('Traveller', p.name),
              if (p.passportNumber.isNotEmpty)
                ItemDetail('Passport no.', p.passportNumber),
              if (p.passportExpiry.isNotEmpty)
                ItemDetail('Passport expiry', p.passportExpiry),
              if (p.gender.isNotEmpty) ItemDetail('Gender', p.gender),
              if (p.ageGroup.isNotEmpty)
                ItemDetail('Age group', p.ageGroup),
              ItemDetail('Visa', p.visa.label),
              if (p.room.isNotEmpty) ItemDetail('Room', p.room),
            ]),
    ];

/// The invoice a booking is billed on: null when it has none, or its
/// invoice was cancelled.
InvoiceDoc? liveInvoiceOf(ConfirmedBooking b, List<InvoiceDoc> invoices) {
  if (b.invoiceNumber.isEmpty) return null;
  for (final i in invoices) {
    if (i.number == b.invoiceNumber && i.kind == 'invoice') {
      return i.status == 'cancelled' ? null : i;
    }
  }
  return null;
}

/// Links [number] to the FRESH booking. Refused when another invoice
/// was linked meanwhile, unless that one is [replacing] (a cancelled
/// invoice being replaced).
FreshChange withInvoiceLinked(ConfirmedBooking fresh, String number,
    {String replacing = ''}) {
  if (fresh.invoiceNumber == number) return FreshNext(fresh);
  if (fresh.invoiceNumber.isNotEmpty && fresh.invoiceNumber != replacing) {
    return FreshRefused('Invoice $number is saved, but this booking was '
        'linked to invoice ${fresh.invoiceNumber} meanwhile. Tell Accounts: '
        'one of the two must be cancelled.');
  }
  return FreshNext(fresh.copyWith(invoiceNumber: number));
}

typedef BillPick = ({BillSource source, List<InvoiceItem> lines});

/// The currency a price for [invoice] is typed in: an invoice priced in
/// SAR or USD opens in that currency, so its new lines are priced in it;
/// a new invoice, or one kept in rupees, in PKR.
String billCurrency(InvoiceDoc? invoice) => invoice != null &&
        invoice.isForeign &&
        invoice.items.any((i) => i.unitFx > 0)
    ? invoice.currency
    : 'PKR';

/// Chooses the service, the names and the price for each.
class BillTravellersDialog extends StatefulWidget {
  const BillTravellersDialog(
      {super.key, required this.booking, required this.invoice});
  final ConfirmedBooking booking;

  /// The booking's live invoice, when it has one.
  final InvoiceDoc? invoice;

  @override
  State<BillTravellersDialog> createState() => _BillState();
}

class _BillState extends State<BillTravellersDialog> {
  late final _sources = billSources(widget.booking);
  late BillSource _source = _sources.first;
  late Set<String> _ticked = _fresh();
  final _price = TextEditingController();

  bool _billed(Pilgrim p) =>
      travellerOnInvoice(widget.invoice, _source.label, p);

  Set<String> _fresh() => {
        for (final p in _source.travellers)
          if (!_billed(p)) p.name,
      };

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unit = parseAmount(_price.text) ?? 0;
    final n = _ticked.length;
    final inv = widget.invoice;
    // On a SAR invoice the price is typed in SAR, as every price on it.
    final cur = billCurrency(inv);
    String amount(num v) =>
        cur == 'PKR' ? moneyPkr(v) : '$cur ${MoneyFormat().format(v)}';
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Add travellers to the invoice', style: AppType.h2Page()),
          const SizedBox(height: AppSpace.xs),
          Text(
              inv == null
                  ? 'This booking has no invoice yet. A new invoice opens '
                      'with one line for each ticked traveller.'
                  : 'One line for each ticked traveller is added to invoice '
                      '${inv.number}. It opens for you to check before '
                      'anything is saved.',
              key: const ValueKey('bill-intro'),
              style: AppType.bodySmall(color: cc.textSecondary)),
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 560),
        height: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
              SizedBox(
                width: 280,
                child: DropdownButtonFormField<BillSource>(
                  key: const ValueKey('bill-source'),
                  initialValue: _source,
                  isDense: true,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: 'Bill for', isDense: true),
                  items: [
                    for (final s in _sources)
                      DropdownMenuItem(
                          value: s,
                          child: Text(
                              s.componentId.isEmpty
                                  ? 'Whole booking (${s.travellers.length} '
                                      'on the traveller list)'
                                  : '${s.label} (${s.travellers.length})',
                              overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (s) => setState(() {
                    _source = s ?? _source;
                    _ticked = _fresh();
                  }),
                ),
              ),
              SizedBox(
                width: 230,
                child: TextField(
                  key: const ValueKey('bill-price'),
                  controller: _price,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]')),
                  ],
                  decoration: InputDecoration(
                      labelText: 'Price for each traveller ($cur)',
                      helperText: 'Leave empty to type each price on the '
                          'invoice',
                      isDense: true),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ]),
            const SizedBox(height: AppSpace.sm),
            Expanded(
              child: ListView(children: [
                for (final p in _source.travellers)
                  CheckboxListTile(
                    key: ValueKey('bill-tick-${p.name}'),
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    value: _ticked.contains(p.name),
                    onChanged: (v) => setState(() => v == true
                        ? _ticked.add(p.name)
                        : _ticked.remove(p.name)),
                    title: Text(p.name,
                        style: AppType.bodySmall(color: cc.textPrimary)),
                    subtitle: Text(
                        [
                          p.passportNumber.isEmpty
                              ? 'No passport number'
                              : 'Passport ${p.passportNumber}',
                          if (_billed(p))
                            'already on invoice ${inv!.number} for '
                                '${_source.label}',
                        ].join(' · '),
                        style: AppType.bodySmall(
                            color: _billed(p) ? cc.warning : cc.textSecondary)),
                  ),
              ]),
            ),
            Text(
                n == 0
                    ? 'Tick at least one traveller.'
                    : unit > 0
                        ? '$n line${n == 1 ? '' : 's'} of ${amount(unit)} '
                            '= ${amount(n * unit)} added to the invoice.'
                        : '$n line${n == 1 ? '' : 's'}. You type each price '
                            'on the invoice.',
                key: const ValueKey('bill-summary'),
                style: AppType.bodySmall(color: cc.textPrimary)
                    .copyWith(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Go back'),
        ),
        FilledButton(
          key: const ValueKey('bill-continue'),
          onPressed: n == 0
              ? null
              : () => Navigator.pop<BillPick>(context, (
                    source: _source,
                    lines: travellerInvoiceLines(
                        _source.label,
                        [
                          for (final p in _source.travellers)
                            if (_ticked.contains(p.name)) p,
                        ],
                        unitPkr: unit),
                  )),
          child: Text(inv == null ? 'Open new invoice' : 'Open the invoice'),
        ),
      ],
    );
  }
}

/// Why [me] cannot bill [b]'s travellers, or null.
String? billTravellersBlock(ConfirmedBooking b, List<InvoiceDoc> invoices,
    {required bool canCreate, required bool canEdit}) {
  if (b.stage == BookingStage.cancelled) {
    return 'This booking was cancelled. Nothing can be billed on it.';
  }
  if (billSources(b).isEmpty) {
    return 'This booking has no traveller names yet. Add travellers '
        'first.';
  }
  final linked = b.invoiceNumber.isNotEmpty;
  final known = invoices.any((i) => i.number == b.invoiceNumber);
  if (linked && !known) {
    return 'Invoice ${b.invoiceNumber} is older than the invoices loaded '
        'here. Open Invoices, load it, then try again.';
  }
  final live = liveInvoiceOf(b, invoices);
  if (live != null && !canEdit) {
    return 'Your account cannot change invoice ${live.number}. Ask '
        'Accounts to add the travellers, or ask the CEO office for the '
        'permission to edit invoices.';
  }
  if (live == null && !canCreate) {
    return 'Your account cannot raise invoices. Ask Accounts, or ask the '
        'CEO office for the permission.';
  }
  return null;
}

/// The invoice lines of a booking: one for each live service, with its
/// dates, travellers and selling price, ready to save.
List<InvoiceItem> bookingInvoiceLines(ConfirmedBooking b) {
  String day(DateTime d) => DateFormat('d MMM yyyy')
      .format(d.toUtc().add(const Duration(hours: 5)));
  return [
    for (final c in b.components)
      if (c.status != ComponentStatus.cancelled) ..._linesOf(c, day),
  ];
}

/// The guests [BookingComponent.pax] holds. The older copy of an invoice
/// has the QUANTITY of its line there (persons × nights, rooms × nights),
/// until a sync or the booking form, which asks for the hotel's name,
/// takes it off: nobody gave it as guests, so no paper says it.
int _guestsGiven(BookingComponent c) {
  final quantity = c.kind == 'hotel' &&
      RegExp(r'^inv\d+$').hasMatch(c.id) &&
      '${c.fields['hotelName'] ?? ''}'.trim().isEmpty;
  return quantity ? 0 : c.pax;
}

/// What the customer is told about a service on a document: every
/// detail the booking holds (hotel, city, room, dates, nights, who is
/// travelling, the supplier's confirmation number), in the order of
/// the booking form. Notes for the desk stay off it.
List<ItemDetail> bookingServiceFacts(
    BookingComponent c, String Function(DateTime) day) {
  final spec = bookingSpecFor(c.kind);
  String f(String k) => '${c.fields[k] ?? ''}'.trim();
  const people = {'adults', 'children', 'infants', 'pax'};
  const deskOnly = {'travellers', 'missingDocs'};
  int n(String k) => int.tryParse(f(k)) ?? 0;
  final nights = nightsOf(c.startAt?.toLocal(), c.endAt?.toLocal());
  final byAge = [
    for (final (k, _, one, many) in kPaxTypes)
      if (n(k) > 0) '${n(k)} ${n(k) == 1 ? one : many}',
  ];
  final total = n('adults') + n('children') + n('infants');
  final who = c.kind == 'hotel' ? 'Guests' : 'Travellers';
  final out = [
    for (final field in spec.fields)
      if (!people.contains(field.key) &&
          !deskOnly.contains(field.key) &&
          f(field.key).isNotEmpty)
        ItemDetail(field.label, f(field.key)),
    if (c.startAt != null) ItemDetail(spec.startLabel, day(c.startAt!)),
    if (c.endAt != null && c.endAt != c.startAt)
      ItemDetail(spec.endLabel, day(c.endAt!)),
    if (c.kind == 'hotel' && nights > 0) ItemDetail('Nights', '$nights'),
    if (byAge.isNotEmpty)
      ItemDetail(who, '${byAge.join(', ')} ($total in all)')
    else if (n('pax') > 0 || _guestsGiven(c) > 0)
      ItemDetail(who, '${n('pax') > 0 ? n('pax') : _guestsGiven(c)}'),
    if (c.supplierRef.trim().isNotEmpty)
      ItemDetail(spec.refLabel, c.supplierRef.trim()),
    // Every traveller whole — name, passport, gender as entered —
    // never names alone (owner, 19 Dec).
    for (final (i, row) in '${c.fields['travellers'] ?? ''}'
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .indexed)
      ItemDetail('Traveller ${i + 1}', row),
  ];
  if (c.kind != 'hotel') return out;
  // A stay reads in the order a guest checks it: where, which room,
  // when, who, then the references and the conditions.
  const order = [
    'Hotel', 'City', 'Country', 'Room type', 'Rooms', 'Meal plan',
    'Check-in', 'Check-out', 'Nights', 'Guests', 'Names',
    'Hotel confirmation number', 'Nusuk Masar reference',
    'Cancellation policy', 'Special requests',
  ];
  int at(ItemDetail d) {
    final i = order.indexOf(d.label);
    return i < 0 ? order.length : i;
  }
  return [
    for (var i = 0; i <= order.length; i++)
      for (final d in out)
        if (at(d) == i) d,
  ];
}

/// One service as its invoice lines. A price charged per room per night
/// (or per person, per vehicle…) keeps its rate as the unit price and
/// its quantities as the quantity, so the invoice shows the same sum
/// the booking worked out. A price charged by age is one line for the
/// adults, one for the children and one for the infants.
List<InvoiceItem> _linesOf(BookingComponent c, String Function(DateTime) day) {
  String f(String k) => '${c.fields[k] ?? ''}'.trim();
  final spec = bookingSpecFor(c.kind);
  final basis = pricingBasis(f('sellBasis_basis'));
  final foreign = f('sellCurrency').isNotEmpty;
  final roe = num.tryParse(f('sellRate')) ?? 0;
  final typedFx = num.tryParse(f('sellFx')) ?? 0;
  // A rupee figure agreed by hand stands: the riyals follow it.
  final totalFx = foreign &&
          roe > 0 &&
          c.sellPkr > 0 &&
          (typedFx * roe - c.sellPkr).abs() >= 1
      ? money2(c.sellPkr / roe)
      : typedFx;
  final facts = bookingServiceFacts(c, day);
  // The name of the thing sold leads: "Hotel · Swissotel Makkah, Makkah".
  final named = [
    for (final field in spec.fields)
      if (field.summary && f(field.key).isNotEmpty) f(field.key),
  ].join(', ');
  final dates = c.startAt == null
      ? ''
      : c.endAt != null && c.endAt != c.startAt
          ? '${day(c.startAt!)} to ${day(c.endAt!)}'
          : day(c.startAt!);
  // A service made from an invoice line carries the entered line in
  // fields['title'] (kind may be 'other' when the invoice department
  // named no service). That entered wording IS the detail: never
  // replace it with the spec label ("Other service").
  final enteredTitle = f('title');
  // Whatever the entered wording says that the spec facts do not —
  // hotel name, airline, visa type — is stored as a printed fact,
  // however many facts there are (owner, 19 Dec).
  final uncovered = enteredTitle.isEmpty
      ? const <String>[]
      : InvoiceItem(title: enteredTitle, unitPkr: 0, details: facts)
          .enteredDetailSegments;
  final enteredFacts = uncovered.isEmpty
      ? const <ItemDetail>[]
      : [ItemDetail('Details', uncovered.join(' · '))];
  String title(String last) => enteredTitle.isNotEmpty
      ? [
          enteredTitle,
          if (last.isNotEmpty &&
              last.contains('(per') &&
              !enteredTitle.contains(last))
            last,
        ].join(' · ')
      : [
          spec.label,
          if (named.isNotEmpty) named,
          if (dates.isNotEmpty) dates,
          if (last.isNotEmpty) last,
        ].join(' · ');
  num unit(num rate) => foreign ? money2(rate * roe) : rate;
  final cur = foreign ? f('sellCurrency') : 'PKR';
  final money = MoneyFormat();
  // The sum the customer can check, and the rate a foreign price was
  // turned into rupees at.
  List<ItemDetail> working(String calc) => [
        if (calc.isNotEmpty) ItemDetail('Calculation', calc),
        if (foreign && roe > 0)
          ItemDetail('Rate of exchange',
              '$cur 1 = PKR ${money.format(roe)}'
              '${totalFx > 0 ? ' ($cur ${money.format(totalFx)} = PKR ${money.format(c.sellPkr)})' : ''}'),
      ];

  if (basis.id == kPaxTypeBasis.id) {
    final lines = <InvoiceItem>[];
    final parts = <String>[];
    for (final (k, r, one, many) in kPaxTypes) {
      final n = int.tryParse(f('sellBasis_$k')) ?? 0;
      final rate = num.tryParse(f('sellBasis_$r').replaceAll(',', '')) ?? 0;
      if (n > 0) {
        parts.add('$n ${n == 1 ? one : many} × $cur ${money.format(rate)}');
      }
    }
    final byAge = parts.isEmpty
        ? ''
        : '${parts.join(' + ')} = $cur '
            '${money.format(foreign && totalFx > 0 ? totalFx : c.sellPkr)}';
    for (final (k, r, one, many) in kPaxTypes) {
      final n = int.tryParse(f('sellBasis_$k')) ?? 0;
      final rate = num.tryParse(f('sellBasis_$r').replaceAll(',', '')) ?? 0;
      if (n <= 0) continue;
      lines.add(InvoiceItem(
          title: title('$n ${n == 1 ? one : many} (per $one)'),
          qty: n,
          unitPkr: unit(rate),
          unitFx: foreign ? rate : 0,
          // The facts are printed once, under the first line.
          details: [
            if (lines.isEmpty) ...enteredFacts,
            if (lines.isEmpty) ...facts,
            if (lines.isEmpty)
              ItemDetail('This line', '$n ${n == 1 ? one : many}, per $one'),
            if (lines.isEmpty)
              ...working(f('sellBasis_calc').isNotEmpty
                  ? f('sellBasis_calc')
                  : byAge),
          ]));
    }
    // Rounding or a hand-changed total: the lines must add up to what
    // the booking sells for, so fall through when they do not.
    final sum = lines.fold<num>(0, (s, l) => s + l.qty * l.unitPkr);
    if (lines.isNotEmpty && (sum - c.sellPkr).abs() < 1) return lines;
  }

  final qty = int.tryParse(f('sellBasis_qty')) ?? 0;
  final rate = num.tryParse(f('sellBasis_rate').replaceAll(',', '')) ?? 0;
  // A price agreed by hand is the price: the working only stands as
  // units when it comes to the figure the booking sells for.
  final worked = basis.id != kPaxTypeBasis.id &&
      basis.factors.isNotEmpty &&
      qty > 0 &&
      rate > 0 &&
      (qty * unit(rate) - c.sellPkr).abs() < 1;
  final counts = {
    for (final k in basis.factors) k: int.tryParse(f('sellBasis_$k')) ?? 0,
  };
  // One amount for a hotel stay: say what it covers. Nothing is
  // divided by rooms, nights or guests.
  final rooms = int.tryParse(f('rooms')) ?? 0;
  final nights = nightsOf(c.startAt?.toLocal(), c.endAt?.toLocal());
  final stay = c.kind != 'hotel' || worked || c.sellPkr <= 0 || nights <= 0
      ? ''
      : '$cur ${money.format(foreign && totalFx > 0 ? totalFx : c.sellPkr)} '
          'for the whole stay: '
          '${rooms > 0 ? '$rooms room${rooms == 1 ? '' : 's'} × ' : ''}'
          '$nights night${nights == 1 ? '' : 's'}';
  // The rooms are said in every hotel title (owner, 22 Dec): a stay
  // priced per room per night says them in its working; one priced
  // per person has them in front; a total says rooms × nights and the
  // guests instead of "4 travellers" (which stays when the booking has
  // neither rooms nor dates).
  String roomsWord(int n) => '$n room${n == 1 ? '' : 's'}';
  int count(String k) => int.tryParse(f(k)) ?? 0;
  final guests = count('adults') + count('children') + count('infants');
  final given = _guestsGiven(c);
  String hotelTotalWords() {
    final size = [
      if (rooms > 0) roomsWord(rooms),
      if (nights > 0) '$nights night${nights == 1 ? '' : 's'}',
    ].join(' × ');
    if (size.isEmpty) {
      return given > 0 ? '$given traveller${given == 1 ? '' : 's'}' : '';
    }
    final who = guests > 0 ? guests : given;
    return who > 0 ? '$size · $who guest${who == 1 ? '' : 's'}' : size;
  }

  final last = worked
      ? '${c.kind == 'hotel' && rooms > 0 && !basis.factors.contains('rooms') ? '${roomsWord(rooms)} · ' : ''}'
          '${factorsWords(basis, counts)} (${basis.label.toLowerCase()})'
      : c.kind == 'hotel'
          ? hotelTotalWords()
          : c.pax > 0
              ? '${c.pax} traveller${c.pax == 1 ? '' : 's'}'
              : '';
  // The basis the line's unit price really is the rate of, so the
  // invoice PDF's per-person row and the costing windows read it
  // right: a total line's unit IS the stay total; a worked line's unit
  // is its rate. A line priced "per room" (qty = rooms at the room's
  // stay rate) or "per night" has no basis the hotel ways know.
  final rateBasis = c.kind != 'hotel'
      ? ''
      : !worked
          ? 'Total'
          : switch (basis.id) {
              'roomNight' => 'Per room per night',
              'personNight' => 'Per person per night',
              'person' => 'Per person for the stay',
              _ => '',
            };
  return [
    InvoiceItem(
        title: title(last),
        qty: worked ? qty : 1,
        unitPkr: !worked ? c.sellPkr : unit(rate),
        unitFx: !worked ? totalFx : (foreign ? rate : 0),
        details: [
          ...enteredFacts,
          ...facts,
          if (worked)
            ItemDetail('Priced',
                '${factorsWords(basis, counts)}, ${basis.label.toLowerCase()}'),
          if (rateBasis.isNotEmpty) ItemDetail('Rate basis', rateBasis),
          ...working(f('sellBasis_calc').isNotEmpty
              ? f('sellBasis_calc')
              : stay),
        ]),
  ];
}

/// The booking's services as they print today, to replace the lines of
/// an invoice raised before the papers carried the whole service. The
/// money must not move: refused unless the lines come to the invoice's
/// own total.
({List<InvoiceItem> lines, String? problem}) refreshedInvoiceLines(
    ConfirmedBooking b, InvoiceDoc inv) {
  final lines = bookingInvoiceLines(b);
  num sum(List<InvoiceItem> l) => l.fold<num>(0, (s, i) => s + i.totalPkr);
  if (lines.isEmpty) {
    return (lines: const [], problem: 'This booking has no live service.');
  }
  if ((sum(lines) - sum(inv.items)).abs() >= 1) {
    return (
      lines: const [],
      problem: 'Invoice ${inv.number} adds up to PKR '
          '${MoneyFormat().format(sum(inv.items))}, and the booking\'s '
          'services to PKR ${MoneyFormat().format(sum(lines))}. They must '
          'match for the details to be refreshed without changing the '
          'amount. Open the invoice in Invoices and edit it there.'
    );
  }
  return (lines: lines, problem: null);
}

/// Rewrites the invoice's lines from the booking, after a yes.
Future<void> refreshInvoiceFromBooking(
    BuildContext context, ConfirmedBooking b, InvoiceDoc inv) async {
  final messenger = ScaffoldMessenger.of(context);
  final r = refreshedInvoiceLines(b, inv);
  if (r.problem != null) {
    await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Details not refreshed'),
              content: SizedBox(width: 420, child: Text(r.problem!)),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Close')),
              ],
            ));
    return;
  }
  final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
            title: Text('Refresh invoice ${inv.number}?'),
            content: SizedBox(
                width: 460,
                child: Text(
                    'The invoice lines are rewritten from this booking, so '
                    'the invoice prints the full details of each service '
                    '(for a hotel: name, city, room, dates, nights, '
                    'travellers). The total stays PKR '
                    '${MoneyFormat().format(inv.items.fold<num>(0, (s, i) => s + i.totalPkr))}; '
                    'payments and the ledger are not touched.')),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel')),
              FilledButton(
                  key: const ValueKey('booking-invoice-refresh-confirm'),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Refresh details')),
            ],
          ));
  if (yes != true) return;
  try {
    await FirebaseFirestore.instance
        .collection('invoices')
        .doc(inv.id)
        .update({'items': [for (final i in r.lines) i.toMap()]});
    // A traveller taken off the booking leaves the invoice here;
    // their Posting Center row comes back Unposted automatically.
    await syncPostingInvoice(inv.number);
    messenger.showSnackBar(SnackBar(
        content: Text('Invoice ${inv.number} now prints the full details '
            'of this booking.')));
  } catch (_) {
    messenger.showSnackBar(SnackBar(
        backgroundColor: cc.error,
        content: Text('Invoice ${inv.number} was not changed. Your account '
            'may not be allowed to edit invoices; ask Accounts.')));
  }
}

/// Every booking invoice whose lines would change, what is already as
/// the booking has it, and what is left alone because its total would
/// move (number and why).
typedef InvoiceRefreshPlan = ({
  List<({InvoiceDoc invoice, List<InvoiceItem> lines})> change,
  int same,
  List<String> skipped,
});

InvoiceRefreshPlan planInvoiceRefresh(
    List<ConfirmedBooking> bookings, List<InvoiceDoc> invoices) {
  final byNumber = {
    for (final i in invoices)
      if (i.kind == 'invoice') i.number: i,
  };
  final change = <({InvoiceDoc invoice, List<InvoiceItem> lines})>[];
  final skipped = <String>[];
  var same = 0;
  String sig(List<InvoiceItem> l) => [for (final i in l) i.toMap()].toString();
  for (final b in bookings) {
    if (b.invoiceNumber.isEmpty || b.stage == BookingStage.cancelled) continue;
    final inv = byNumber[b.invoiceNumber];
    if (inv == null || inv.status == 'cancelled') continue;
    final r = refreshedInvoiceLines(b, inv);
    if (r.problem != null) {
      skipped.add('${inv.number} (booking ${b.number}): its total differs '
          'from the booking');
    } else if (sig(r.lines) == sig(inv.items)) {
      same++;
    } else {
      change.add((invoice: inv, lines: r.lines));
    }
  }
  return (change: change, same: same, skipped: skipped);
}

/// One click for Accounts: every old booking invoice takes the full
/// details of its booking. Totals never move; the ones that would are
/// listed and left alone.
Future<void> showBulkInvoiceRefresh(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final plan = planInvoiceRefresh(
      ref.read(confirmedBookingsProvider).value ?? const [],
      ref.read(invoicesProvider).value ?? const []);
  final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
            title: const Text('Refresh invoice details from bookings'),
            content: SizedBox(
                width: 520,
                child: SingleChildScrollView(
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(
                          plan.change.isEmpty
                              ? 'No invoice needs refreshing.'
                              : '${plan.change.length} invoice'
                                  '${plan.change.length == 1 ? '' : 's'} '
                                  'will be rewritten from the booking, so '
                                  'each prints the full details of its '
                                  'services. No total changes; payments '
                                  'and the ledger are not touched.',
                          key: const ValueKey('bulk-refresh-summary')),
                      if (plan.same > 0)
                        Padding(
                            padding: const EdgeInsets.only(top: AppSpace.sm),
                            child: Text('${plan.same} already carry the '
                                'full details.')),
                      if (plan.skipped.isNotEmpty) ...[
                        Padding(
                            padding: const EdgeInsets.only(top: AppSpace.sm),
                            child: Text(
                                '${plan.skipped.length} left alone, because '
                                'the amount would change. Edit these by '
                                'hand in Invoices:',
                                style: AppType.body(color: cc.warning))),
                        for (final s in plan.skipped)
                          Text('• $s',
                              style:
                                  AppType.bodySmall(color: cc.textSecondary)),
                      ],
                      Padding(
                          padding: const EdgeInsets.only(top: AppSpace.sm),
                          child: Text(
                              'Only the invoices loaded on this screen are '
                              'checked. Load older ones first to include '
                              'them.',
                              style:
                                  AppType.bodySmall(color: cc.textTertiary))),
                    ]))),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(plan.change.isEmpty ? 'Close' : 'Cancel')),
              if (plan.change.isNotEmpty)
                FilledButton(
                    key: const ValueKey('bulk-refresh-confirm'),
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text('Refresh ${plan.change.length}')),
            ],
          ));
  if (yes != true) return;
  var done = 0;
  try {
    final db = FirebaseFirestore.instance;
    // 400 a batch: under the 500-write limit.
    for (var i = 0; i < plan.change.length; i += 400) {
      final batch = db.batch();
      final part = plan.change.skip(i).take(400).toList();
      for (final c in part) {
        batch.update(db.collection('invoices').doc(c.invoice.id),
            {'items': [for (final l in c.lines) l.toMap()]});
      }
      await batch.commit();
      done += part.length;
    }
    for (final c in plan.change) {
      await syncPostingInvoice(c.invoice.number);
    }
    messenger.showSnackBar(SnackBar(
        content: Text('$done invoice${done == 1 ? '' : 's'} now print the '
            'full booking details.')));
  } catch (_) {
    messenger.showSnackBar(SnackBar(
        backgroundColor: cc.error,
        duration: const Duration(seconds: 10),
        content: Text('$done of ${plan.change.length} invoices were '
            'refreshed, then it stopped. Check your connection and that '
            'your account may edit invoices, then press it again.')));
  }
}

/// One step from a booking to its invoice: the editor opens with the
/// agent or customer, every service and its price already filled.
Future<void> raiseBookingInvoice(BuildContext context,
    ProviderContainer container, ConfirmedBooking b,
    {required Future<void> Function(InvoiceDoc saved) onSaved}) {
  final lines = bookingInvoiceLines(b);
  // Sold in one foreign currency throughout: the invoice is issued in it.
  final live = [
    for (final c in b.components)
      if (c.status != ComponentStatus.cancelled) c,
  ];
  final currencies = {
    for (final c in live) '${c.fields['sellCurrency'] ?? 'PKR'}',
  };
  return showInvoiceEditor(context, container,
      partyType: b.isB2b ? 'b2b' : 'b2c',
      bookingNumber: b.number,
      prefillCurrency: currencies.length == 1 ? currencies.first : 'PKR',
      prefillAgentId: b.agentId,
      prefillName: b.customerName,
      prefillPhone: b.phone,
      prefillEmail: b.email,
      prefillDept: b.dept,
      prefillNotes: 'Booking ${b.number}',
      prefillItems: lines.isEmpty ? null : lines,
      onSaved: onSaved);
}

/// Links a just-saved invoice to its booking and says what happened.
Future<void> linkInvoiceToBooking(BuildContext context, WidgetRef ref,
    ConfirmedBooking b, String number) async {
  final messenger = ScaffoldMessenger.of(context);
  final me = ref.read(staffSelfProvider).value;
  try {
    await BookingRepo(FirebaseFirestore.instance, me?.email ?? '',
        me?.department.id ?? '').saveFresh(
        b.number,
        (fresh) =>
            withInvoiceLinked(fresh, number, replacing: b.invoiceNumber),
        what: 'Invoice raised',
        detail: 'Invoice $number');
  } on BookingSaveRefused catch (e) {
    messenger.showSnackBar(SnackBar(
        backgroundColor: cc.error,
        duration: const Duration(seconds: 12),
        content: Text(e.message)));
  } catch (_) {
    messenger.showSnackBar(SnackBar(
        backgroundColor: cc.error,
        duration: const Duration(seconds: 12),
        content: Text('Invoice $number is saved, but the booking was not '
            'linked to it. Tell Accounts the booking number.')));
  }
}

/// The whole flow from the booking page.
Future<void> billTravellers(
    BuildContext context, WidgetRef ref, ConfirmedBooking b) async {
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context);
  final me = ref.read(staffSelfProvider).value;
  final invoices = ref.read(invoicesProvider).value ?? const <InvoiceDoc>[];
  final block = billTravellersBlock(b, invoices,
      canCreate: staffCan(me, 'invoices.create'),
      canEdit: staffCan(me, 'invoices.edit'));
  if (block != null) {
    messenger.showSnackBar(
        SnackBar(backgroundColor: cc.error, content: Text(block)));
    return;
  }
  final invoice = liveInvoiceOf(b, invoices);
  final pick = await showDialog<BillPick>(
    context: context,
    builder: (_) => BillTravellersDialog(booking: b, invoice: invoice),
  );
  if (pick == null || !context.mounted) return;
  final repo = BookingRepo(FirebaseFirestore.instance, me?.email ?? '',
        me?.department.id ?? '');
  final replacing = invoice == null ? b.invoiceNumber : '';
  Future<void> onSaved(InvoiceDoc saved) async {
    final n = pick.lines.length;
    final what = '$n traveller${n == 1 ? '' : 's'} billed on invoice '
        '${saved.number}';
    try {
      await repo.saveFresh(
          b.number,
          (fresh) =>
              withInvoiceLinked(fresh, saved.number, replacing: replacing),
          what: 'Travellers billed by name',
          detail: '$n for ${pick.source.label} on invoice ${saved.number}');
      messenger.showSnackBar(SnackBar(content: Text('$what.')));
    } on BookingSaveRefused catch (e) {
      messenger.showSnackBar(SnackBar(
          backgroundColor: cc.error,
          duration: const Duration(seconds: 12),
          content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(SnackBar(
          backgroundColor: cc.error,
          duration: const Duration(seconds: 12),
          content: Text('$what, but the booking was not linked to it. '
              'Press "Add to invoice" again to link it.')));
    }
  }

  if (invoice != null) {
    await showInvoiceEditor(context, container,
        existing: invoice,
        partyType: invoice.partyType,
        appendItems: pick.lines,
        onSaved: onSaved);
  } else {
    await showInvoiceEditor(context, container,
        partyType: b.isB2b ? 'b2b' : 'b2c',
        prefillAgentId: b.agentId,
        bookingNumber: b.number,
        prefillName: b.customerName,
        prefillPhone: b.phone,
        prefillEmail: b.email,
        prefillDept: b.dept,
        prefillNotes: 'Booking ${b.number}',
        prefillItems: pick.lines,
        onSaved: onSaved);
  }
}
