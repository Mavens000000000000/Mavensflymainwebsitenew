/// The service forms of the invoice editor: a short form per service
/// that writes the invoice line (or one line per passenger for
/// tickets) instead of the desk typing it.
library;

import 'invoice_travellers.dart';
import 'traveller_register.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/invoice_service_lines.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/travel_package.dart';
import 'widgets/admin_ui.dart' show dialogWidth;
import 'widgets/console_components.dart';

List<Airport>? _airports;

/// The bundled worldwide airport list, read once.
Future<List<Airport>> loadAirports() async =>
    _airports ??= parseAirports(
        await rootBundle.loadString('assets/data/airports.txt'));

/// Opens the form of [service]. Returns the lines to add, or null.
Future<List<InvoiceItem>?> showInvoiceServiceForm(
  BuildContext context,
  InvoiceService service, {
  List<TravelPackage> packages = const [],
  List<Airport>? airports,
  String customerName = '',

  /// The cost-and-margin calculator: a login that may enter costs AND
  /// see profit. Everyone else types the selling price.
  bool costing = false,

  /// The invoice's currency: every price in the form is typed in it and
  /// the lines come back in it. [rate] is the invoice's rate of
  /// exchange (rupees per one unit), 0 when not known yet; it is only
  /// used to turn a rupee cost or a rupee package price into [currency].
  String currency = 'PKR',
  double rate = 0,

  /// The invoice's travellers: offered first, with nothing loaded. Those
  /// not on a line of this service yet ([billed] holds the others) start
  /// in the form. Null when the form is opened outside an invoice.
  InvoiceTravellerSet? travellers,
  Set<String> billed = const {},

  /// Opens the register for a traveller who is not chosen yet; answers
  /// who joined the invoice.
  Future<List<InvoicePerson>?> Function()? pickMore,
}) =>
    showDialog<List<InvoiceItem>>(
      context: context,
      builder: (_) => _ServiceForm(
          service: service,
          packages: packages,
          airports: airports,
          customerName: customerName,
          costing: costing,
          currency: currency,
          rate: rate,
          travellers: travellers,
          billed: billed,
          pickMore: pickMore),
    );

class _ServiceForm extends StatefulWidget {
  const _ServiceForm(
      {required this.service,
      required this.packages,
      this.airports,
      this.customerName = '',
      this.costing = false,
      this.currency = 'PKR',
      this.rate = 0,
      this.travellers,
      this.billed = const {},
      this.pickMore});

  final InvoiceTravellerSet? travellers;
  final Set<String> billed;
  final Future<List<InvoicePerson>?> Function()? pickMore;
  final bool costing;
  final String currency;
  final double rate;

  /// The invoice's customer: the traveller list opens on their account.
  final String customerName;
  final InvoiceService service;
  final List<TravelPackage> packages;
  final List<Airport>? airports;

  @override
  State<_ServiceForm> createState() => _ServiceFormState();
}

class _Passenger {
  /// The register key of the passenger, when chosen from it.
  String key = '';
  final name = TextEditingController();
  final passport = TextEditingController();
  final ticket = TextEditingController();
  final fare = TextEditingController();
}

class _ServiceFormState extends State<_ServiceForm> {
  final _c = <String, TextEditingController>{};
  final _dates = <String, DateTime?>{};
  final _passengers = [_Passenger()];
  List<Airport> _airports = const [];
  String _airportBox = '';
  TravelPackage? _package;
  String? _error;

  TextEditingController _ctrl(String key, [String initial = '']) =>
      _c.putIfAbsent(key, () => TextEditingController(text: initial));

  /// The invoice's currency: every price box is in it.
  String get _cur => widget.currency;
  bool get _foreign => _cur != 'PKR';

  /// The invoice's travellers put in this form, by register key.
  final _chosen = <String, InvoicePerson>{};

  /// The box the travellers' names go in, and its head count.
  (String, String?)? get _namesBox => switch (widget.service) {
        InvoiceService.visa => ('names', 'travellers'),
        InvoiceService.umrahPackage => ('names', 'travellers'),
        InvoiceService.hotel => ('names', 'guests'),
        _ => null,
      };

  @override
  void initState() {
    super.initState();
    // The invoice's travellers start here, unless already billed for
    // this service: nothing is asked of the register.
    final set = widget.travellers;
    if (set != null && !set.isEmpty) {
      final start = [
        for (final p in set.people)
          if (!widget.billed.contains(p.key)) p,
      ];
      if (widget.service == InvoiceService.airTicket && start.isNotEmpty) {
        for (final p in _passengers) {
          p.name.dispose();
          p.passport.dispose();
          p.ticket.dispose();
          p.fare.dispose();
        }
        _passengers.clear();
        _putPassengers(start);
      } else if (_namesBox != null) {
        _putNames(start, _namesBox!.$1, countKey: _namesBox!.$2);
      }
    }
    if (widget.service == InvoiceService.airTicket) {
      if (widget.airports != null) {
        _airports = widget.airports!;
      } else {
        loadAirports().then((a) {
          if (mounted) setState(() => _airports = a);
        }).catchError((_) {});
      }
    }
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    for (final p in _passengers) {
      p.name.dispose();
      p.passport.dispose();
      p.ticket.dispose();
      p.fare.dispose();
    }
    super.dispose();
  }

  num? _money(TextEditingController c) {
    final v = parseMoneyInput(c.text).value;
    return v == null || v <= 0 ? null : v;
  }

  int _count(String key) => int.tryParse(_ctrl(key, '1').text.trim()) ?? 0;

  Widget _text(String key, String label,
          {String hint = '', String initial = '', bool number = false}) =>
      TextField(
        key: ValueKey('svc-$key'),
        controller: _ctrl(key, initial),
        keyboardType: number ? TextInputType.number : null,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
            labelText: label, hintText: hint.isEmpty ? null : hint),
      );

  Widget _moneyBox(String key, String label) => MoneyField(
        key: ValueKey('svc-$key'),
        label: label,
        controller: _ctrl(key),
        currency: _cur,
        hintText: _foreign ? 'e.g. 450' : 'e.g. 45,000',
        onChanged: (_) => setState(() {}),
      );

  Widget _date(String key, String label) {
    final d = _dates[key];
    return OutlinedButton.icon(
      key: ValueKey('svc-$key'),
      icon: const Icon(Icons.event_outlined, size: 16),
      label: Text(d == null ? label : '$label: ${serviceDate(d)}'),
      onPressed: () async {
        final now = DateTime.now();
        final picked = await showDatePicker(
            context: context,
            initialDate: d ?? now,
            firstDate: DateTime(now.year - 1),
            lastDate: DateTime(now.year + 3));
        if (picked != null) setState(() => _dates[key] = picked);
      },
    );
  }

  /// A city or code box with the matching airports under it.
  Widget _airport(String key, String label) {
    final typed = _ctrl(key).text;
    final matches = _airportBox == key
        ? matchingAirports(_airports, typed)
        : const <Airport>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: ValueKey('svc-$key'),
          controller: _ctrl(key),
          onChanged: (_) => setState(() => _airportBox = key),
          decoration: InputDecoration(
              labelText: label,
              hintText: 'Type a city or code, e.g. Lahore',
              errorText: airportProblem(_airports, typed)),
        ),
        for (final a in matches)
          InkWell(
            key: ValueKey('svc-$key-${a.code}'),
            onTap: () => setState(() {
              _ctrl(key).text = a.short;
              _airportBox = '';
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Row(children: [
                SizedBox(
                    width: 44,
                    child: Text(a.code,
                        style: AppType.body(color: cc.textPrimary)
                            .copyWith(fontWeight: FontWeight.w700))),
                Expanded(
                  child: Text('${a.city}, ${a.country} · ${a.name}',
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(color: cc.textSecondary)),
                ),
              ]),
            ),
          ),
      ],
    );
  }

  /// The airline box, with the known airlines under it while typing.
  Widget _airline() {
    final typed = _ctrl('airline').text;
    final matches = _airportBox == 'airline'
        ? matchingAirlines(typed)
        : const <(String, String)>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const ValueKey('svc-airline'),
          controller: _ctrl('airline'),
          onChanged: (_) => setState(() => _airportBox = 'airline'),
          decoration: const InputDecoration(
              labelText: 'Airline', hintText: 'Type a name or code, e.g. SV'),
        ),
        for (final a in matches)
          InkWell(
            key: ValueKey('svc-airline-${a.$1}'),
            onTap: () => setState(() {
              _ctrl('airline').text = '${a.$2} (${a.$1})';
              _airportBox = '';
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Text('${a.$1}  ${a.$2}',
                  style: AppType.bodySmall(color: cc.textPrimary)),
            ),
          ),
      ],
    );
  }

  /// The travellers to put in the form. On an invoice: its own
  /// travellers, ticked here with nothing loaded, and "Another
  /// traveller…" for one not chosen yet. Outside an invoice: the whole
  /// register. Null when closed without choosing.
  Future<List<InvoicePerson>?> _pickTravellers() async {
    final set = widget.travellers;
    if (set == null || (set.isEmpty && widget.pickMore == null)) {
      // The whole register: saved lists and imported sheets together.
      final picked = await showTravellerRegister(context,
          pickFor: 'this ${widget.service.label.toLowerCase()}',
          account: widget.customerName);
      if (picked == null || picked.isEmpty) return null;
      return [
        for (final t in picked)
          InvoicePerson(
              key: '', name: t.name, passport: t.passportNumber),
      ];
    }
    if (set.isEmpty) {
      // None chosen yet: the register opens, and those ticked join the
      // invoice as well as this form.
      final more = await widget.pickMore!();
      return more == null || more.isEmpty ? null : more;
    }
    final ticked = <String>{
      for (final p in set.people)
        if (!_chosen.containsKey(p.key) && !widget.billed.contains(p.key))
          p.key,
    };
    final got = await showDialog<List<InvoicePerson>>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setD) => AlertDialog(
          key: const ValueKey('svc-invoice-travellers'),
          title: const Text('Travellers on this invoice'),
          content: SizedBox(
            width: 440,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final p in set.people)
                CheckboxListTile(
                  key: ValueKey('svc-traveller-${p.key}'),
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _chosen.containsKey(p.key) || ticked.contains(p.key),
                  onChanged: _chosen.containsKey(p.key)
                      ? null
                      : (v) => setD(() =>
                          v == true ? ticked.add(p.key) : ticked.remove(p.key)),
                  title: Text(p.passport.isEmpty
                      ? p.name
                      : '${p.name} · ${p.passport}'),
                  subtitle: _chosen.containsKey(p.key)
                      ? const Text('Already in this form')
                      : widget.billed.contains(p.key)
                          ? Text('Already on a '
                              '${widget.service.label.toLowerCase()} line')
                          : null,
                ),
              if (widget.pickMore != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const ValueKey('svc-another-traveller'),
                    icon: const Icon(Icons.person_search_outlined, size: 16),
                    label: const Text('Another traveller…'),
                    onPressed: () async {
                      final more = await widget.pickMore!();
                      if (more == null || more.isEmpty) return;
                      setD(() => ticked.addAll([for (final p in more) p.key]));
                    },
                  ),
                ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(d),
                child: const Text('Cancel')),
            FilledButton(
              key: const ValueKey('svc-travellers-use'),
              onPressed: () => Navigator.pop(d, [
                for (final p in set.people)
                  if (ticked.contains(p.key)) p,
              ]),
              child: const Text('Add to the form'),
            ),
          ],
        ),
      ),
    );
    if (got == null || got.isEmpty) return null;
    return got;
  }

  /// [people] as passengers, name and passport filled.
  void _putPassengers(List<InvoicePerson> people, {String fare = ''}) {
    for (final p in people) {
      if (p.key.isNotEmpty) _chosen[p.key] = p;
      _passengers.add(_Passenger()
        ..key = p.key
        ..name.text = p.name
        ..passport.text = p.passport
        ..fare.text = fare);
    }
  }

  /// [people] added to the names box, one per line; the head count
  /// follows when it was lower.
  void _putNames(List<InvoicePerson> people, String key, {String? countKey}) {
    final box = _ctrl(key);
    final lines = [
      ...box.text.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty),
      for (final p in people)
        if (!_chosen.containsKey(p.key) || p.key.isEmpty)
          p.passport.isEmpty ? p.name : '${p.name} · ${p.passport}',
    ];
    for (final p in people) {
      if (p.key.isNotEmpty) _chosen[p.key] = p;
    }
    box.text = lines.join('\n');
    if (countKey != null &&
        (int.tryParse(_ctrl(countKey).text.trim()) ?? 0) < lines.length) {
      _ctrl(countKey).text = '${lines.length}';
    }
  }

  /// The invoice's travellers still named in box [key]: a name taken
  /// out of the box takes the traveller off the line.
  List<LineTraveller> _namedIn(String key) {
    final lines = [
      for (final l in _ctrl(key).text.split('\n'))
        if (l.trim().isNotEmpty) l.trim().toLowerCase(),
    ];
    return [
      for (final p in _chosen.values)
        if (lines.any((l) =>
            l.startsWith(p.name.toLowerCase()) ||
            (p.passport.isNotEmpty && l.contains(p.passport.toLowerCase()))))
          p.line(),
    ];
  }

  /// The passenger's traveller, while the name is still theirs.
  LineTraveller? _passengerOf(_Passenger p) {
    final who = _chosen[p.key];
    if (who == null) return null;
    return p.name.text.trim().toLowerCase() == who.name.toLowerCase()
        ? who.line()
        : null;
  }

  Widget _pickButton(VoidCallback onPressed) => Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const ValueKey('svc-pick-travellers'),
          icon: const Icon(Icons.groups_outlined, size: 16),
          label: Text(widget.travellers == null || widget.travellers!.isEmpty
              ? 'Choose from traveller list'
              : 'Travellers on this invoice'),
          onPressed: onPressed,
        ),
      );

  /// Ticked travellers become passengers, name and passport filled.
  Future<void> _pickPassengers() async {
    final list = await _pickTravellers();
    if (list == null || !mounted) return;
    setState(() {
      final fare = _passengers.isEmpty ? '' : _passengers.last.fare.text;
      // Rows left empty give way to the chosen names.
      _passengers.removeWhere((p) => p.name.text.trim().isEmpty);
      _putPassengers(list, fare: fare);
      if (_passengers.isEmpty) _passengers.add(_Passenger());
    });
  }

  /// Ticked travellers are added to the names box, one per line, and
  /// the head count follows when it was lower.
  Future<void> _pickNames(String key, {String? countKey}) async {
    final list = await _pickTravellers();
    if (list == null || !mounted) return;
    setState(() => _putNames(list, key, countKey: countKey));
  }

  /// Names with passport numbers, one traveller per line.
  Widget _names(String key, String label) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.sm),
        child: TextField(
          key: ValueKey('svc-$key'),
          controller: _ctrl(key),
          minLines: 2,
          maxLines: 6,
          decoration: InputDecoration(
              labelText: label,
              alignLabelWithHint: true,
              hintText: 'One per line, e.g.  Ayesha Khan · AB1234567'),
        ),
      );

  /// A box with a list of usual answers; the desk may type its own.
  Widget _pick(String key, String label, List<String> options) => TextField(
        key: ValueKey('svc-$key'),
        controller: _ctrl(key),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: PopupMenuButton<String>(
            key: ValueKey('svc-$key-list'),
            tooltip: 'Choose $label',
            icon: const Icon(Icons.arrow_drop_down),
            onSelected: (v) => setState(() => _ctrl(key).text = v),
            itemBuilder: (_) => [
              for (final o in options) PopupMenuItem(value: o, child: Text(o)),
            ],
          ),
        ),
      );

  int _legs = 0;

  late String _costCurrency = widget.currency == 'PKR' ? 'SAR' : widget.currency;

  /// Works the selling price out of the cost: cost in the vendor's
  /// currency, the rate, extra charges and the margin. Internal only:
  /// nothing here is written on the invoice except the price it gives.
  Widget _pricing(String target, void Function(num sellingPkr) apply) {
    if (!widget.costing) return const SizedBox.shrink();
    double? num(String k) =>
        double.tryParse(_ctrl(k).text.replaceAll(',', '').trim());
    final cost = num('pCost');
    // A cost in rupees or in the invoice's own currency needs no rate of
    // its own; any other currency does.
    final ownRate = _costCurrency != 'PKR' && _costCurrency != _cur;
    final costRate = _costCurrency == 'PKR' ? 1.0 : num('pRate');
    final p = cost == null || cost <= 0
        ? null
        : priceInCurrency(
            cost: cost,
            costCurrency: _costCurrency,
            costRate: costRate ?? 0,
            currency: _cur,
            rate: widget.rate,
            charges: money2(num('pCharges') ?? 0),
            margin: money2(num('pMargin') ?? 0));
    final needsInvoiceRate = _foreign && _costCurrency != _cur;
    return Container(
      key: const ValueKey('svc-pricing'),
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      padding: const EdgeInsets.all(AppSpace.smd),
      decoration: BoxDecoration(
        color: cc.paper,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('COST AND MARGIN  ·  INTERNAL, NOT PRINTED',
              style: AppType.eyebrow(color: cc.textTertiary)),
          const SizedBox(height: AppSpace.sm),
          _row([
            DropdownButtonFormField<String>(
              key: const ValueKey('svc-pCurrency'),
              initialValue: _costCurrency,
              isDense: true,
              decoration: const InputDecoration(labelText: 'Cost currency'),
              items: [
                for (final c in const ['SAR', 'PKR', 'USD', 'AED', 'GBP', 'EUR'])
                  DropdownMenuItem(value: c, child: Text(c)),
              ],
              onChanged: (v) => setState(() => _costCurrency = v ?? 'SAR'),
            ),
            _text('pCost', 'Actual cost', hint: '800', number: true),
            if (ownRate)
              _text('pRate', 'Rate (PKR per 1 $_costCurrency)',
                  hint: '77', number: true),
          ]),
          _row([
            _text('pCharges', 'Other charges $_cur',
                hint: _foreign ? '20' : '1,400', number: true),
            _text('pMargin', 'Sales margin $_cur',
                hint: _foreign ? '40' : '3,000', number: true),
          ]),
          Wrap(
            spacing: AppSpace.md,
            runSpacing: AppSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                  p == null
                      ? needsInvoiceRate && widget.rate <= 0 &&
                              (cost ?? 0) > 0
                          ? 'The invoice has no rate of exchange yet: set '
                              'it on the invoice, or give the cost in $_cur.'
                          : 'Enter the cost${ownRate ? ' and the rate' : ''} '
                              'to work out the selling price.'
                      : 'Cost $_cur ${MoneyFormat().format(p.totalCost)}  ·  '
                          'Selling $_cur ${MoneyFormat().format(p.selling)}',
                  key: const ValueKey('svc-pricing-result'),
                  style: AppType.bodySmall(
                          color: p == null ? cc.textSecondary : cc.textPrimary)
                      .copyWith(
                          fontWeight:
                              p == null ? FontWeight.w400 : FontWeight.w700)),
              if (p != null)
                OutlinedButton(
                  key: const ValueKey('svc-pricing-apply'),
                  onPressed: () => setState(() => apply(p.selling)),
                  child: Text('Use as $target'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _row(List<Widget> children, {bool alignBottom = false}) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.sm),
        child: LayoutBuilder(
          builder: (context, box) => box.maxWidth < 460
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, c) in children.indexed) ...[
                      if (i > 0) const SizedBox(height: AppSpace.sm),
                      c,
                    ],
                  ],
                )
              : Row(
                  // A money box has its label above it: boxes line up
                  // along the bottom instead.
                  crossAxisAlignment: alignBottom
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start,
                  children: [
                    for (final (i, c) in children.indexed) ...[
                      if (i > 0) const SizedBox(width: AppSpace.sm),
                      Expanded(child: c),
                    ],
                  ],
                ),
        ),
      );

  /// Adults, children and infants priced separately, when ticked.
  bool _byAge = false;

  /// The one price box, or a count and a price for each age.
  List<Widget> _priceByAge(String key, String label, String countKey) => [
        CheckboxListTile(
          key: const ValueKey('svc-by-age'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          value: _byAge,
          onChanged: (v) => setState(() {
            _byAge = v ?? false;
            // The travellers typed so far start as the adults.
            if (_byAge && _ctrl('adults').text.trim().isEmpty) {
              _ctrl('adults').text = _ctrl(countKey).text.trim();
            }
          }),
          title: const Text(
              'Separate prices for adults, children and infants'),
        ),
        if (!_byAge)
          _row([_moneyBox(key, label)])
        else ...[
          _row([
            _text('adults', 'Adults', number: true),
            _moneyBox(key, 'Per adult $_cur'),
          ]),
          _row([
            _text('children', 'Children', number: true),
            _moneyBox('${key}Child', 'Per child $_cur'),
          ]),
          _row([
            _text('infants', 'Infants', number: true),
            _moneyBox('${key}Infant', 'Per infant $_cur (0 if free)'),
          ]),
        ],
      ];

  /// The by-age lines of [base], or why they cannot be made yet.
  ({List<InvoiceItem> lines, String? problem}) _byAgeBuild(
      InvoiceItem base, String key) {
    int n(String k) => int.tryParse(_ctrl(k).text.trim()) ?? 0;
    final a = n('adults'), c = n('children'), i = n('infants');
    final pa = _money(_ctrl(key)),
        pc = _money(_ctrl('${key}Child')),
        pi = _money(_ctrl('${key}Infant'));
    ({List<InvoiceItem> lines, String? problem}) no(String why) =>
        (lines: const [], problem: why);
    if (a + c + i < 1) {
      return no('Write how many adults, children and infants.');
    }
    if (a > 0 && pa == null) return no('Write the price per adult.');
    if (c > 0 && pc == null) return no('Write the price per child.');
    return (
      lines: byAgeLines(base,
          adults: a,
          children: c,
          infants: i,
          adultPkr: pa ?? 0,
          childPkr: pc ?? 0,
          infantPkr: pi ?? 0),
      problem: null
    );
  }

  List<Widget> _fields() => switch (widget.service) {
        InvoiceService.airTicket => [
            _row([_airline(), _text('pnr', 'PNR')]),
            _row([_airport('from', 'From'), _airport('to', 'To')]),
            _row([_date('depart', 'Departure'), _date('return', 'Return')]),
            _row([
              _text('flightNo', 'Flight number', hint: 'SV 739'),
              _pick('class', 'Class', kBookingClasses),
              _pick('baggage', 'Baggage', kBaggagePresets),
            ]),
            for (var i = 1; i <= _legs; i++) ...[
              Text('FLIGHT ${i + 1}',
                  style: AppType.eyebrow(color: cc.textTertiary)),
              const SizedBox(height: AppSpace.xs),
              _row([_airport('from$i', 'From'), _airport('to$i', 'To')]),
              _row([
                _date('depart$i', 'Departure'),
                _text('flightNo$i', 'Flight number'),
              ]),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(spacing: AppSpace.sm, children: [
                TextButton.icon(
                  key: const ValueKey('svc-add-leg'),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add connecting or onward flight'),
                  onPressed: _legs >= 5
                      ? null
                      : () => setState(() {
                            _legs++;
                            // A connection starts where the last one landed.
                            final last = _legs == 1 ? 'to' : 'to${_legs - 1}';
                            _ctrl('from$_legs').text = _ctrl(last).text;
                          }),
                ),
                if (_legs > 0)
                  TextButton(
                    key: const ValueKey('svc-remove-leg'),
                    onPressed: () => setState(() {
                      for (final k in ['from', 'to', 'flightNo']) {
                        _ctrl('$k$_legs').clear();
                      }
                      _dates.remove('depart$_legs');
                      _legs--;
                    }),
                    child: const Text('Remove last flight'),
                  ),
              ]),
            ),
            _pricing('fare for each passenger', (v) {
              for (final p in _passengers) {
                p.fare.text = '$v';
              }
            }),
            Text('PASSENGERS', style: AppType.eyebrow(color: cc.textTertiary)),
            const SizedBox(height: AppSpace.xs),
            for (final (i, p) in _passengers.indexed)
              _row([
                TextField(
                    key: ValueKey('svc-passenger-$i'),
                    controller: p.name,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                        labelText: 'Passenger ${i + 1} name')),
                TextField(
                    key: ValueKey('svc-passport-$i'),
                    controller: p.passport,
                    decoration:
                        const InputDecoration(labelText: 'Passport number')),
                TextField(
                    key: ValueKey('svc-ticket-$i'),
                    controller: p.ticket,
                    decoration:
                        const InputDecoration(labelText: 'Ticket number')),
                MoneyField(
                    key: ValueKey('svc-fare-$i'),
                    label: 'Fare $_cur',
                    currency: _cur,
                    controller: p.fare,
                    onChanged: (_) => setState(() {})),
              ], alignBottom: true),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('svc-add-passenger'),
                icon: const Icon(Icons.person_add_alt, size: 16),
                label: const Text('Add passenger'),
                onPressed: () => setState(() {
                  final p = _Passenger()..fare.text = _passengers.last.fare.text;
                  _passengers.add(p);
                }),
              ),
            ),
            _pickButton(_pickPassengers),
          ],
        InvoiceService.hotel => [
            _row([_text('hotel', 'Hotel name'),
              _text('city', 'City', hint: 'Makkah, Madinah…')]),
            _row([_date('checkIn', 'Check-in'), _date('checkOut', 'Check-out')]),
            _row([
              _text('roomType', 'Room type', hint: 'Double, Quad…'),
              _text('rooms', 'Rooms', initial: '1', number: true),
            ]),
            _row([
              _pick('mealPlan', 'Meal plan', kMealPlans),
              _text('guests', 'Adults', number: true),
            ]),
            _row([
              _text('children', 'Children', number: true),
              _text('infants', 'Infants', number: true),
            ]),
            _row([
              _text('hcn', 'Hotel confirmation no. (HCN)',
                  hint: 'Add when the hotel allots it'),
            ]),
            _names('names', 'Guest names and passport numbers (printed)'),
            _pickButton(() => _pickNames('names', countKey: 'guests')),
            _pricing('rate per night', (v) => _ctrl('rate').text = '$v'),
            _row([_moneyBox('rate', 'Rate per night $_cur')]),
            Text(
                'More than one hotel? Add this one, then press Add line › '
                'Hotel again for the next.',
                style: AppType.bodySmall(color: cc.textSecondary)),
          ],
        InvoiceService.visa => [
            _row([_text('visaType', 'Visa type', hint: 'Umrah, Visit, Work…'),
              _text('country', 'Country', hint: 'Saudi Arabia')]),
            _row([_text('duration', 'Duration', hint: '28 days'),
              _text('travellers', 'Travellers', initial: '1', number: true)]),
            _names('names', 'Traveller names and passport numbers (printed)'),
            _pickButton(() => _pickNames('names', countKey: 'travellers')),
            _pricing('fee per traveller', (v) => _ctrl('fee').text = '$v'),
            ..._priceByAge('fee', 'Fee per traveller $_cur', 'travellers'),
          ],
        InvoiceService.transport => [
            _row([_text('route', 'Route', hint: 'Jeddah Airport › Makkah hotel'),
              _text('vehicle', 'Vehicle', hint: 'HiAce, GMC, Bus…')]),
            _row([
              _date('date', 'Service date'),
              _text('vehicles', 'Vehicles', initial: '1', number: true),
            ]),
            _row([_text('passengers', 'Passengers', hint: 'Names or how many')]),
            _pricing('rate per vehicle', (v) => _ctrl('rate').text = '$v'),
            _row([_moneyBox('rate', 'Rate per vehicle $_cur')]),
          ],
        InvoiceService.umrahPackage => [
            if (widget.packages.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm),
                child: Text(
                    'No package is uploaded in the system yet. Type the '
                    'package below.',
                    style: AppType.bodySmall(color: cc.textSecondary)),
              )
            else
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm),
                child: DropdownButtonFormField<TravelPackage>(
                  key: const ValueKey('svc-package'),
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: 'Choose an uploaded package'),
                  items: [
                    for (final p in widget.packages)
                      DropdownMenuItem(
                          value: p,
                          child: Text(
                              '${p.title} · ${p.nights} nights · '
                              '${p.currency.toUpperCase()} '
                              '${MoneyFormat().format(p.pricePkr)}',
                              overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (p) => setState(() {
                    _package = p;
                    if (p == null) return;
                    _ctrl('title').text = p.title;
                    // Packages are priced in rupees: on a foreign
                    // invoice the price is turned at the invoice's rate,
                    // or left for the desk to type when it has none.
                    // A package in the invoice's currency goes in as
                    // it is; a rupee one on a SAR invoice turns at the
                    // invoice's rate; any other is left to type.
                    final pc = p.currency.trim().isEmpty
                        ? 'PKR'
                        : p.currency.trim().toUpperCase();
                    _ctrl('price').text = pc == _cur
                        ? '${p.pricePkr}'
                        : pc == 'PKR' && widget.rate > 0
                            ? '${money2(p.pricePkr / widget.rate)}'
                            : '';
                  }),
                ),
              ),
            _row([_text('title', 'Package name'),
              _text('travellers', 'Travellers', initial: '1', number: true)]),
            _names('names', 'Traveller names and passport numbers (printed)'),
            _pickButton(() => _pickNames('names', countKey: 'travellers')),
            _pricing('price per person', (v) => _ctrl('price').text = '$v'),
            ..._priceByAge('price', 'Price per person $_cur', 'travellers'),
          ],
      };

  /// The lines the form makes, or the reason it cannot yet.
  ({List<InvoiceItem> lines, String? problem}) _build() {
    String t(String k) => _ctrl(k).text.trim();
    ({List<InvoiceItem> lines, String? problem}) no(String why) =>
        (lines: const [], problem: why);
    switch (widget.service) {
      case InvoiceService.airTicket:
        if (t('from').isEmpty || t('to').isEmpty) {
          return no('Choose where the flight is from and to.');
        }
        final onward = <FlightLeg>[];
        for (var i = 1; i <= _legs; i++) {
          if (t('from$i').isEmpty || t('to$i').isEmpty) {
            return no('Choose where flight ${i + 1} is from and to.');
          }
          onward.add(FlightLeg(
              from: t('from$i'),
              to: t('to$i'),
              depart: _dates['depart$i'],
              flightNo: t('flightNo$i')));
        }
        final lines = <InvoiceItem>[];
        for (final (i, p) in _passengers.indexed) {
          if (p.name.text.trim().isEmpty) {
            return no('Write the name of passenger ${i + 1}.');
          }
          final fare = _money(p.fare);
          if (fare == null) return no('Write the fare of passenger ${i + 1}.');
          lines.add(airTicketLine(
              passenger: p.name.text,
              airline: t('airline'),
              from: t('from'),
              to: t('to'),
              depart: _dates['depart'],
              returnOn: _dates['return'],
              pnr: t('pnr'),
              ticketNo: p.ticket.text,
              passport: p.passport.text,
              flightNo: t('flightNo'),
              bookingClass: t('class'),
              baggage: t('baggage'),
              onward: onward,
              farePkr: fare,
              traveller: _passengerOf(p)));
        }
        return (lines: lines, problem: null);
      case InvoiceService.hotel:
        final inD = _dates['checkIn'], outD = _dates['checkOut'];
        final rate = _money(_ctrl('rate'));
        if (t('hotel').isEmpty) return no('Write the hotel name.');
        if (inD == null || outD == null) {
          return no('Choose the check-in and check-out dates.');
        }
        if (!outD.isAfter(inD)) return no('Check-out must be after check-in.');
        if (_count('rooms') < 1) return no('Write how many rooms.');
        if (rate == null) return no('Write the rate per night.');
        return (
          lines: [
            hotelLine(
                hotel: t('hotel'),
                city: t('city'),
                roomType: t('roomType'),
                checkIn: inD,
                checkOut: outD,
                rooms: _count('rooms'),
                mealPlan: t('mealPlan'),
                guests: int.tryParse(t('guests')) ?? 0,
                children: int.tryParse(t('children')) ?? 0,
                infants: int.tryParse(t('infants')) ?? 0,
                guestNames: t('names'),
                confirmationNo: t('hcn'),
                ratePerNightPkr: rate,
                currency: _cur,
                lineTravellers: _namedIn('names'))
          ],
          problem: null
        );
      case InvoiceService.visa:
        final fee = _money(_ctrl('fee'));
        if (t('visaType').isEmpty && t('country').isEmpty) {
          return no('Write the visa type or the country.');
        }
        if (_byAge) {
          return _byAgeBuild(
              visaLine(
                  visaType: t('visaType'),
                  country: t('country'),
                  duration: t('duration'),
                  travellerNames: t('names'),
                  feePkr: 0,
                  lineTravellers: _namedIn('names')),
              'fee');
        }
        if (_count('travellers') < 1) return no('Write how many travellers.');
        if (fee == null) return no('Write the fee per traveller.');
        return (
          lines: [
            visaLine(
                visaType: t('visaType'),
                country: t('country'),
                duration: t('duration'),
                travellers: _count('travellers'),
                travellerNames: t('names'),
                feePkr: fee,
                lineTravellers: _namedIn('names'))
          ],
          problem: null
        );
      case InvoiceService.transport:
        final rate = _money(_ctrl('rate'));
        if (t('route').isEmpty) return no('Write the route.');
        if (_count('vehicles') < 1) return no('Write how many vehicles.');
        if (rate == null) return no('Write the rate per vehicle.');
        return (
          lines: [
            transportLine(
                route: t('route'),
                vehicle: t('vehicle'),
                date: _dates['date'],
                vehicles: _count('vehicles'),
                passengers: t('passengers'),
                ratePkr: rate,
                // No names are asked for: the line bills everyone on
                // the invoice, like any new line.
                lineTravellers:
                    widget.travellers?.defaultTravellers() ?? const [])
          ],
          problem: null
        );
      case InvoiceService.umrahPackage:
        final price = _money(_ctrl('price'));
        if (t('title').isEmpty) return no('Choose or write the package.');
        final p = _package?.title == t('title') ? _package : null;
        if (_byAge) {
          return _byAgeBuild(
              packageLine(
                  title: t('title'),
                  nights: p?.nights ?? 0,
                  makkahHotel: p?.makkahHotel ?? '',
                  madinahHotel: p?.madinahHotel ?? '',
                  travellerNames: t('names'),
                  pricePerPersonPkr: 0,
                  lineTravellers: _namedIn('names')),
              'price');
        }
        if (_count('travellers') < 1) return no('Write how many travellers.');
        if (price == null) return no('Write the price per person.');
        return (
          lines: [
            packageLine(
                title: t('title'),
                nights: p?.nights ?? 0,
                makkahHotel: p?.makkahHotel ?? '',
                madinahHotel: p?.madinahHotel ?? '',
                travellers: _count('travellers'),
                travellerNames: t('names'),
                pricePerPersonPkr: price,
                lineTravellers: _namedIn('names'))
          ],
          problem: null
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final built = _build();
    final total = built.lines.fold<num>(0, (s, l) => s + l.totalPkr);
    return AlertDialog(
      title: Text('Add ${widget.service.label.toLowerCase()}'),
      content: SizedBox(
        width: dialogWidth(context, 620),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ..._fields(),
              if (built.lines.isNotEmpty) ...[
                const Divider(height: AppSpace.lg),
                Text('ON THE INVOICE',
                    style: AppType.eyebrow(color: cc.textTertiary)),
                for (final l in built.lines)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                        '${l.title} — ${l.qty} × $_cur '
                        '${MoneyFormat().format(l.unitPkr)}',
                        style: AppType.bodySmall(color: cc.textSecondary)),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Total $_cur ${MoneyFormat().format(money2(total))}',
                      key: const ValueKey('svc-total'),
                      style: AppType.body(color: cc.textPrimary)
                          .copyWith(fontWeight: FontWeight.w700)),
                ),
              ],
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.sm),
                  child: Text(_error!,
                      key: const ValueKey('svc-error'),
                      style: AppType.bodySmall(color: cc.error)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          key: const ValueKey('svc-add'),
          onPressed: () {
            final b = _build();
            if (b.problem != null) {
              setState(() => _error = b.problem);
              return;
            }
            Navigator.pop(context, b.lines);
          },
          child: const Text('Add to invoice'),
        ),
      ],
    );
  }
}
