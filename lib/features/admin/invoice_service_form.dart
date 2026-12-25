/// The service forms of the invoice editor: a short form per service
/// that writes the invoice line (or one line per passenger for
/// tickets) instead of the desk typing it.
library;

import 'traveller_register.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/fx_api.dart' show fxAmountText, fxFromPkr, fxToPkr;
import '../../data/invoice_costs.dart' show ServiceCostLink, costRateWords;
import '../../data/invoice_service_lines.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/travel_package.dart';
import '../../data/traveller_lists.dart';
import 'widgets/admin_ui.dart' show dialogWidth;
import 'widgets/console_components.dart';
import 'widgets/hotel_basis_buttons.dart';
import 'widgets/vendor_field.dart';

List<Airport>? _airports;

/// The bundled worldwide airport list, read once.
Future<List<Airport>> loadAirports() async => _airports ??= parseAirports(
  await rootBundle.loadString('assets/data/airports.txt'),
);

/// Opens the form of [service]. Returns the lines to add, or null.
Future<List<InvoiceItem>?> showInvoiceServiceForm(
  BuildContext context,
  InvoiceService service, {
  List<TravelPackage> packages = const [],
  List<Airport>? airports,
  String customerName = '',
  bool costing = false,
  String currency = 'PKR',
  double rate = 0,
}) async => (await showInvoiceServiceFormWithCost(
  context,
  service,
  packages: packages,
  airports: airports,
  customerName: customerName,
  costing: costing,
  currency: currency,
  rate: rate,
))?.lines;

/// The same form, also returning the vendor cost entered in the
/// COST AND MARGIN box when a vendor was chosen: on invoice save it
/// posts as that vendor's bill, linked to the invoice line. No
/// vendor chosen, no cost — the form behaves as it always has.
/// [vendorLink] is only for a login that may post costs.
Future<
  ({
    List<InvoiceItem> lines,
    ServiceCostLink? cost,
    List<ListedTraveller> travellers,
  })?
>
showInvoiceServiceFormWithCost(
  BuildContext context,
  InvoiceService service, {
  List<TravelPackage> packages = const [],
  List<Airport>? airports,
  String customerName = '',

  /// The cost-and-margin calculator: a login that may enter costs AND
  /// see profit. Everyone else types the selling price.
  bool costing = false,
  bool vendorLink = false,

  /// The invoice's currency: every price in the form is typed in it and
  /// the lines come back in it. [rate] is the invoice's rate of
  /// exchange (rupees per one unit), 0 when not known yet; it is only
  /// used to turn a rupee cost or a rupee package price into [currency].
  String currency = 'PKR',
  double rate = 0,
}) =>
    showDialog<
      ({
        List<InvoiceItem> lines,
        ServiceCostLink? cost,
        List<ListedTraveller> travellers,
      })
    >(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ServiceForm(
        service: service,
        packages: packages,
        airports: airports,
        customerName: customerName,
        costing: costing,
        vendorLink: vendorLink,
        currency: currency,
        rate: rate,
      ),
    );

class _ServiceForm extends StatefulWidget {
  const _ServiceForm({
    required this.service,
    required this.packages,
    this.airports,
    this.customerName = '',
    this.costing = false,
    this.vendorLink = false,
    this.currency = 'PKR',
    this.rate = 0,
  });

  final bool costing;
  final bool vendorLink;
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
  static int _nextId = 0;

  /// Row identity: keys follow the passenger, not the position, so
  /// picking, editing or removing a row never hands one passenger's
  /// field state to another.
  final id = _nextId++;
  final name = TextEditingController();
  final nameFocus = FocusNode();
  final passport = TextEditingController();

  /// The register record behind this row, when chosen from it: its
  /// gender, birth date and nationality print on the line, and the
  /// traveller posts to the account when the invoice saves.
  ListedTraveller? register;
  final ticket = TextEditingController();
  final fare = TextEditingController();

  /// The rupee side of the fare on a foreign invoice, kept in step
  /// both ways (owner rule, 25 Dec).
  final farePkr = TextEditingController();
}

class _ServiceFormState extends State<_ServiceForm> {
  final _c = <String, TextEditingController>{};
  final _dates = <String, DateTime?>{};
  final _passengers = [_Passenger()];
  List<Airport> _airports = const [];
  String _airportBox = '';
  TravelPackage? _package;
  String? _error;

  /// Hotel rate modes (owner, 20 and 22 Dec): per person per night
  /// (sharing), per person for the stay, per room per night, or total
  /// — for the selling price and, separately, for the vendor cost.
  /// The cost follows the selling basis while nobody has said anything
  /// about it: a hotel sold per room per night is costed per room per
  /// night. A press on a cost button settles it, and so does a figure
  /// typed per that unit: it stays what it was typed for, whatever is
  /// chosen for the sale afterwards.
  HotelRateMode _hotelMode = HotelRateMode.perRoomNight;
  HotelRateMode? _hotelCostModePicked;

  /// The basis the figures in the cost box were typed in; null while
  /// they are empty.
  HotelRateMode? _hotelCostModeTyped;

  /// Which side of the vendor cost was typed last ('fx' / 'pkr').
  String _costLastEdited = 'fx';
  HotelRateMode get _hotelCostMode =>
      _hotelCostModePicked ?? _hotelCostModeTyped ?? _hotelMode;

  /// The boxes of the cost that are filled in per unit.
  static const _perUnitCosts = ['pCost', 'pCharges', 'pMargin'];

  void _costTyped() => _hotelCostModeTyped =
      _perUnitCosts.every((k) => _ctrl(k).text.trim().isEmpty)
      ? null
      : _hotelCostMode;

  int get _hotelNights {
    final inD = _dates['checkIn'], outD = _dates['checkOut'];
    return inD != null && outD != null ? hotelNights(inD, outD) : 1;
  }

  int get _hotelRooms => _count('rooms') < 1 ? 1 : _count('rooms');

  /// What a hotel rate entered in [mode] multiplies by.
  int _hotelMultiplier(HotelRateMode mode) => switch (mode) {
    HotelRateMode.perPerson => (_persons < 1 ? 1 : _persons) * _hotelNights,
    HotelRateMode.perPersonStay => _persons < 1 ? 1 : _persons,
    HotelRateMode.perRoomNight => _hotelRooms * _hotelNights,
    HotelRateMode.total => 1,
  };

  /// What the entered hotel selling rate multiplies by.
  int get _hotelSellMultiplier => _hotelMultiplier(_hotelMode);

  /// What the entered hotel cost multiplies by.
  int get _hotelCostMultiplier => _hotelMultiplier(_hotelCostMode);

  String get _hotelCostUnitWord => switch (_hotelCostMode) {
    HotelRateMode.perPerson => 'person per night',
    HotelRateMode.perPersonStay => 'person for the stay',
    HotelRateMode.perRoomNight => 'room per night',
    HotelRateMode.total => 'stay (total)',
  };

  /// The four rate bases, the same words on the selling row and the
  /// cost row (and in Costs and vendors): one segmented control where
  /// it fits, chips that wrap on a phone so all four stay in sight.
  Widget _hotelModeButtons({
    required Key key,
    required HotelRateMode selected,
    required ValueChanged<HotelRateMode> onChanged,
  }) => HotelBasisButtons(
    controlKey: key,
    selected: selected,
    onChanged: onChanged,
  );

  /// Whose price the buttons under it are for: the two rows look alike.
  Widget _hotelModeHeading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpace.xs),
    child: Text(
      text,
      style: AppType.bodySmall(
        color: cc.textPrimary,
      ).copyWith(fontWeight: FontWeight.w700),
    ),
  );

  /// Under the Rooms box: how many rooms the guests need in the room
  /// type typed, offered with one button and never written by itself.
  /// A type that says nothing about sharing (Suite, Deluxe) asks
  /// instead, once the party is more than a couple and Rooms still
  /// reads 1.
  List<Widget> _roomsHelper() {
    final type = _ctrl(
      'roomType',
    ).text.trim().replaceAll(RegExp(r'\s+rooms?$', caseSensitive: false), '');
    final needed = roomsNeeded(_persons, type);
    final rooms = _count('rooms');
    if (needed != null && rooms < needed) {
      return [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.sm),
          child: Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '$_persons guest${_persons == 1 ? '' : 's'} in '
                '${needed == 1 ? 'a $type room' : '$type rooms'} '
                '${_persons == 1 ? 'needs' : 'need'} $needed '
                'room${needed == 1 ? '' : 's'}',
                key: const ValueKey('svc-rooms-needed'),
                style: AppType.bodySmall(color: cc.textSecondary),
              ),
              OutlinedButton(
                key: const ValueKey('svc-rooms-use'),
                onPressed: () => setState(() {
                  _ctrl('rooms').text = '$needed';
                  _error = null;
                }),
                child: Text('Use $needed'),
              ),
            ],
          ),
        ),
      ];
    }
    if (needed == null && _persons > 2 && rooms == 1) {
      return [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.sm),
          child: Text(
            'How many rooms? (Room type is not Single, Double, Triple, '
            'Quad or Quint, so nothing is suggested)',
            key: const ValueKey('svc-rooms-question'),
            style: AppType.bodySmall(color: cc.textSecondary),
          ),
        ),
      ];
    }
    return const [];
  }

  /// The vendor chosen in the COST AND MARGIN box, if any.
  final _vendorName = TextEditingController();
  String _vendorId = '';

  /// Every traveller chosen from the register in this form.
  final _pickedTravellers = <ListedTraveller>[];

  TextEditingController _ctrl(String key, [String initial = '']) =>
      _c.putIfAbsent(key, () => TextEditingController(text: initial));

  /// A price box filled by turning rupees into the invoice's currency
  /// (a rupee package, a rupee cost): where it came from, and the text
  /// it was filled with. A box typed over afterwards has no source.
  final _src = <TextEditingController, (RupeeSource, String)>{};

  RupeeSource? _sourceOf(TextEditingController c) {
    final s = _src[c];
    return s != null && s.$2 == c.text ? s.$1 : null;
  }

  void _fill(TextEditingController c, String text, RupeeSource? s) {
    c.text = text;
    if (s == null) {
      _src.remove(c);
    } else {
      _src[c] = (s, text);
    }
    // The rupee box beside a price follows what was filled in. A
    // price filled FROM rupees keeps the rupees as typed (250,000,
    // not 249,999.75 worked back from the rounded SAR).
    if (_foreign && widget.rate > 0) {
      final pkr = s != null
          ? s.pkr + s.fx * widget.rate
          : fxToPkr(parseAmount(text), widget.rate);
      final pkrText = pkr == null ? '' : fxAmountText(money2(pkr));
      for (final e in _c.entries) {
        if (e.value == c && !e.key.endsWith('Pkr')) {
          _ctrl('${e.key}Pkr').text = pkrText;
        }
      }
      for (final p in _passengers) {
        if (p.fare == c) p.farePkr.text = pkrText;
      }
    }
  }

  /// Rupees typed beside a foreign price: the price fills in
  /// automatic at the invoice's ROE, and the line keeps where it
  /// came from so it can be turned again if the rate changes.
  void _pkrTyped(TextEditingController price, String pkrText) {
    final pkr = parseAmount(pkrText) ?? 0;
    final fx = fxFromPkr(pkr, widget.rate);
    if (fx != null) {
      _fill(price, fxAmountText(fx), (pkr: pkr, fx: 0));
    }
  }

  void _fxTyped(TextEditingController price, TextEditingController pkrBox) {
    if (!_foreign) return;
    final pkr = fxToPkr(parseAmount(price.text), widget.rate);
    if (pkr != null) pkrBox.text = '$pkr';
  }

  /// [line] with the source of the price in [box], when it has one.
  InvoiceItem _sourced(InvoiceItem line, TextEditingController box) {
    final s = _sourceOf(box);
    return s == null ? line : withRupeeSource(line, s);
  }

  /// A rate as people write it: 77, 75.5 (never 77.00).
  static String _rateText(double r) {
    final t = r.toStringAsFixed(6).replaceFirst(RegExp(r'0+$'), '');
    return t.endsWith('.') ? t.substring(0, t.length - 1) : t;
  }

  /// The invoice's currency: every price box is in it.
  String get _cur => widget.currency;
  bool get _foreign => _cur != 'PKR';

  @override
  void initState() {
    super.initState();
    if (widget.service == InvoiceService.airTicket) {
      if (widget.airports != null) {
        _airports = widget.airports!;
      } else {
        loadAirports()
            .then((a) {
              if (mounted) setState(() => _airports = a);
            })
            .catchError((_) {});
      }
    }
  }

  @override
  void dispose() {
    _vendorName.dispose();
    for (final c in _c.values) {
      c.dispose();
    }
    for (final p in _passengers) {
      p.nameFocus.dispose();
      p.name.dispose();
      p.passport.dispose();
      p.ticket.dispose();
      p.fare.dispose();
      p.farePkr.dispose();
    }
    super.dispose();
  }

  num? _money(TextEditingController c) {
    final v = parseMoneyInput(c.text).value;
    return v == null || v <= 0 ? null : v;
  }

  int _count(String key) => int.tryParse(_ctrl(key, '1').text.trim()) ?? 0;

  Widget _text(
    String key,
    String label, {
    String hint = '',
    String initial = '',
    bool number = false,
  }) => TextField(
    key: ValueKey('svc-$key'),
    controller: _ctrl(key, initial),
    keyboardType: number ? TextInputType.number : null,
    onChanged: (_) => setState(() {
      _error = null;
      _headsTyped(key);
      if (_perUnitCosts.contains(key)) _costTyped();
      // Two-way currency (owner rule, 25 Dec) on the costing
      // boxes: PKR typed + rate fills the foreign amount, and
      // the other way. Charges/margin are in the invoice
      // currency at the invoice ROE; the vendor cost is in its
      // own currency at its own rate (or the invoice ROE when
      // they are the same currency).
      double costRate() => _costCurrency == 'PKR'
          ? 0
          : _costCurrency == _cur
          ? widget.rate
          : (parseAmount(_ctrl('pRate').text) ?? 0).toDouble();
      void pair(String fxKey, double rate, bool pkrLead) {
        if (rate <= 0) return;
        if (pkrLead) {
          final fx = fxFromPkr(parseAmount(_ctrl('${fxKey}Pkr').text), rate);
          if (fx != null) _ctrl(fxKey).text = fxAmountText(fx);
        } else {
          final pkr = fxToPkr(parseAmount(_ctrl(fxKey).text), rate);
          if (pkr != null) _ctrl('${fxKey}Pkr').text = '$pkr';
        }
      }

      switch (key) {
        case 'pCost':
          _costLastEdited = 'fx';
          pair('pCost', costRate(), false);
        case 'pCostPkr':
          _costLastEdited = 'pkr';
          pair('pCost', costRate(), true);
          _costTyped();
        case 'pRate':
          pair('pCost', costRate(), _costLastEdited == 'pkr');
        case 'pCharges':
          pair('pCharges', widget.rate, false);
        case 'pChargesPkr':
          pair('pCharges', widget.rate, true);
          _costTyped();
        case 'pMargin':
          pair('pMargin', widget.rate, false);
        case 'pMarginPkr':
          pair('pMargin', widget.rate, true);
          _costTyped();
      }
    }),
    decoration: InputDecoration(
      labelText: label,
      hintText: hint.isEmpty ? null : hint,
    ),
  );

  Widget _moneyBox(String key, String label) {
    final price = MoneyField(
      key: ValueKey('svc-$key'),
      label: label,
      controller: _ctrl(key),
      currency: _cur,
      hintText: _foreign ? 'e.g. 450' : 'e.g. 45,000',
      onChanged: (_) => setState(() {
        _error = null;
        _fxTyped(_ctrl(key), _ctrl('${key}Pkr'));
      }),
    );
    if (!_foreign) return price;
    // Owner rule (25 Dec): type the rupees and the foreign price
    // fills in automatic at the invoice's ROE — and the other way.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: price),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: MoneyField(
            key: ValueKey('svc-$key-pkr'),
            label: label.contains(_cur)
                ? label.replaceAll(_cur, 'PKR')
                : '$label (PKR)',
            controller: _ctrl('${key}Pkr'),
            currency: 'PKR',
            hintText: 'e.g. 250,000',
            below: widget.rate > 0
                ? 'Type rupees — $_cur fills in at ROE '
                      '${_rateText(widget.rate)}.'
                : 'No ROE on this invoice yet.',
            onChanged: (_) => setState(() {
              _error = null;
              _pkrTyped(_ctrl(key), _ctrl('${key}Pkr').text);
            }),
          ),
        ),
      ],
    );
  }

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
          lastDate: DateTime(now.year + 3),
        );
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
            errorText: airportProblem(_airports, typed),
          ),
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
              child: Row(
                children: [
                  SizedBox(
                    width: 44,
                    child: Text(
                      a.code,
                      style: AppType.body(
                        color: cc.textPrimary,
                      ).copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '${a.city}, ${a.country} · ${a.name}',
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(color: cc.textSecondary),
                    ),
                  ),
                ],
              ),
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
            labelText: 'Airline',
            hintText: 'Type a name or code, e.g. SV',
          ),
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
              child: Text(
                '${a.$1}  ${a.$2}',
                style: AppType.bodySmall(color: cc.textPrimary),
              ),
            ),
          ),
      ],
    );
  }

  /// The saved traveller lists, to tick names from. Null when closed
  /// without choosing.
  Future<List<ListedTraveller>?> _pickTravellers() async {
    // The whole register: saved lists and imported sheets together.
    final picked = await showTravellerRegister(
      context,
      pickFor: 'this ${widget.service.label.toLowerCase()}',
      account: widget.customerName,
    );
    if (picked == null || picked.isEmpty) return null;
    _pickedTravellers.addAll(picked);
    return picked;
  }

  Widget _pickButton(VoidCallback onPressed) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      key: const ValueKey('svc-pick-travellers'),
      icon: const Icon(Icons.groups_outlined, size: 16),
      label: const Text('Choose from traveller list'),
      onPressed: onPressed,
    ),
  );

  /// Ticked travellers become passengers, name and passport filled.
  Future<void> _pickPassengers() async {
    final list = await _pickTravellers();
    if (list == null || !mounted) return;
    setState(() {
      final fare = _passengers.last.fare.text;
      final source = _sourceOf(_passengers.last.fare);
      // Rows left empty give way to the chosen names.
      _passengers.removeWhere((p) => p.name.text.trim().isEmpty);
      for (final t in list) {
        final p = _Passenger()
          ..name.text = t.name
          ..passport.text = t.passportNumber
          ..register = t;
        _fill(p.fare, fare, source);
        _passengers.add(p);
      }
    });
  }

  /// Take one passenger row out. The rest keep their own names and
  /// fares; totals are worked out from the rows that remain. A
  /// ticket always keeps at least one passenger.
  void _removePassenger(_Passenger passenger) {
    if (_passengers.length <= 1) return;
    setState(() {
      _passengers.remove(passenger);
      _error = null;
      final register = passenger.register;
      if (register != null && !_passengers.any((p) => p.register == register)) {
        _pickedTravellers.remove(register);
      }
    });
    // After the row has left the tree, not while it is unmounting.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      passenger.nameFocus.dispose();
      passenger.name.dispose();
      passenger.passport.dispose();
      passenger.ticket.dispose();
      passenger.fare.dispose();
      passenger.farePkr.dispose();
    });
  }

  /// Ticked travellers are added to the names box, one per line, and
  /// the head count follows when it was lower.
  Future<void> _pickNames(String key, {String? countKey}) async {
    final list = await _pickTravellers();
    if (list == null || !mounted) return;
    setState(() {
      final box = _ctrl(key);
      final lines = [
        ...box.text.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty),
        for (final t in list) t.detailLine,
      ];
      box.text = lines.join('\n');
      _countNames(countKey, lines.length);
    });
  }

  /// A head count that the names have raised: as it stood, and as it is.
  ({String key, String from, String to})? _raised;

  /// The head count follows the names when fewer people were counted: ten
  /// names pasted for one traveller were billed as one. Whoever is counted
  /// in a box of their own (the children of a hotel) counts here too, and
  /// only who is missing is added. What the names have raised falls again
  /// with them; a number typed by hand stays.
  void _countNames(String? countKey, int names) {
    // By age, the clerk says who is what: _namesOver asks for it.
    if (countKey == null || _byAge) return;
    final count = _ctrl(countKey);
    if (_raised case final was?
        when was.key == countKey && was.to == count.text) {
      count.text = was.from;
    }
    _raised = null;
    final missing = names - _persons;
    if (missing <= 0) return;
    final from = count.text;
    count.text = '${(int.tryParse(from.trim()) ?? 0) + missing}';
    _raised = (key: countKey, from: from, to: count.text);
  }

  /// Something was typed in the box [key]. The head count itself is now the
  /// clerk's; children counted after the names take the place of adults
  /// whom the names had added.
  void _headsTyped(String key) {
    final raised = _raised;
    if (raised == null) return;
    if (key == raised.key) {
      _raised = null;
    } else if (key == 'children' || key == 'infants') {
      _countNames(raised.key, _namesIn('names'));
    }
  }

  int _namesIn(String key) =>
      _ctrl(key).text.split('\n').where((s) => s.trim().isNotEmpty).length;

  /// Why a visa or package cannot be added with more names than people.
  String? _namesOver() {
    final names = _namesIn('names');
    return names <= _persons
        ? null
        : '$names names are written, but only $_persons '
              '${_persons == 1 ? 'traveller is' : 'travellers are'} counted. '
              'Correct the number or the names.';
  }

  /// Names with passport numbers, one traveller per line. The box
  /// itself is edited in place; every traveller line also carries a
  /// clear remove button, so a picked traveller can be taken out
  /// without hunting through the text. The head count follows when
  /// it was counting these lines.
  Widget _names(String key, String label, {String? countKey}) {
    final lines = _ctrl(
      key,
    ).text.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: ValueKey('svc-$key'),
            controller: _ctrl(key),
            minLines: 2,
            maxLines: 6,
            onChanged: (_) => setState(() {
              _error = null;
              _countNames(countKey, _namesIn(key));
            }),
            decoration: InputDecoration(
              labelText: label,
              alignLabelWithHint: true,
              hintText: 'One per line, e.g.  Ayesha Khan · AB1234567',
            ),
          ),
          if (lines.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.xs),
              child: Wrap(
                spacing: AppSpace.xs,
                runSpacing: AppSpace.xs,
                children: [
                  for (final (i, line) in lines.indexed)
                    Container(
                      padding: const EdgeInsets.only(left: 10, right: 2),
                      decoration: BoxDecoration(
                        color: cc.paper,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: cc.line),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 320),
                            child: Text(
                              line,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.bodySmall(color: cc.textPrimary),
                            ),
                          ),
                          IconButton(
                            key: ValueKey('svc-remove-name-$i'),
                            tooltip: 'Remove traveller ${i + 1}',
                            iconSize: 16,
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() {
                              final kept = [...lines]..removeAt(i);
                              _ctrl(key).text = kept.join('\n');
                              _error = null;
                              // It was counting these very lines, and
                              // nobody besides.
                              if (countKey != null &&
                                  kept.isNotEmpty &&
                                  _persons == lines.length &&
                                  _ctrl(countKey).text.trim() ==
                                      '${lines.length}') {
                                _ctrl(countKey).text = '${kept.length}';
                                _raised = null;
                              } else {
                                _countNames(countKey, kept.length);
                              }
                            }),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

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

  static String _packageCurrency(TravelPackage p) =>
      p.currency.trim().isEmpty ? 'PKR' : p.currency.trim().toUpperCase();

  /// A package as the list shows it: its own price, and on an invoice
  /// in another currency what that comes to at the invoice's rate.
  String _packageWords(TravelPackage p) {
    final pc = _packageCurrency(p);
    final money = MoneyFormat();
    final turned = _foreign && pc == 'PKR' && widget.rate > 0
        ? ' (about $_cur ${money.format(priceFromRupees((pkr: p.pricePkr, fx: 0), widget.rate))}'
              ' at 1 $_cur = PKR ${_rateText(widget.rate)})'
        : '';
    return '${p.title} · ${p.nights} nights · $pc '
        '${money.format(p.pricePkr)}$turned';
  }

  late String _costCurrency = widget.currency == 'PKR'
      ? 'SAR'
      : widget.currency;

  /// Works the selling price out of the cost: cost in the vendor's
  /// currency, the rate, extra charges and the margin. Internal only:
  /// nothing here is printed on the invoice except the price it gives,
  /// which goes into each of [boxes]. With a vendor chosen, the
  /// actual cost also posts to that vendor's ledger on invoice save. A cost turned through rupees into
  /// the invoice's currency keeps where it came from, so the invoice
  /// turns it again when its rate changes.
  /// The Vendor Master's service word for this form's service, so
  /// its vendors are offered first.
  String get _vendorService => switch (widget.service) {
    InvoiceService.airTicket => 'flight',
    InvoiceService.hotel => 'hotel',
    InvoiceService.visa => 'visa',
    InvoiceService.transport => 'transport',
    InvoiceService.umrahPackage => 'umrah',
  };

  /// The cost service the vendor bill posts under.
  String get _costService => switch (widget.service) {
    InvoiceService.airTicket => 'ticketing',
    InvoiceService.hotel => 'hotels',
    InvoiceService.visa => 'visas',
    InvoiceService.transport => 'transport',
    InvoiceService.umrahPackage => 'umrah',
  };

  /// Persons this service is for: costing and invoicing are per
  /// service, per person — never a lump-sum total (owner rule).
  /// Transport is the exception: its rate is per vehicle for the
  /// route, persons are information only and never multiply it.
  bool get _isTransport => widget.service == InvoiceService.transport;

  int get _persons {
    int n(String k) => int.tryParse(_ctrl(k).text.trim()) ?? 0;
    return switch (widget.service) {
      InvoiceService.airTicket => _passengers.length,
      InvoiceService.hotel => n('guests') + n('children') + n('infants'),
      InvoiceService.visa || InvoiceService.umrahPackage =>
        _byAge ? n('adults') + n('children') + n('infants') : n('travellers'),
      InvoiceService.transport => n('persons'),
    };
  }

  /// The units the cost is entered by: vehicles for transport,
  /// persons for every other service.
  bool get _isHotel => widget.service == InvoiceService.hotel;

  int get _units => _isTransport
      ? (int.tryParse(_ctrl('vehicles').text.trim()) ?? 0)
      : _isHotel
      ? _hotelCostMultiplier
      : _persons;

  String get _unitWord => _isTransport
      ? 'vehicle'
      : _isHotel
      ? _hotelCostUnitWord
      : 'person';

  /// The unit as the three cost-box labels say it: "person (stay)" in
  /// place of "person for the stay", which was too long to stay whole
  /// in a floating label. The sentences around the boxes say it in
  /// full.
  String get _unitLabelWord =>
      _isHotel && _hotelCostMode == HotelRateMode.perPersonStay
      ? 'person (stay)'
      : _unitWord;

  /// [n] units in words: "60 persons for the stay", "15 rooms per
  /// night", "3 vehicles" (the first word takes the plural).
  String _unitsWords(int n) {
    if (n == 1) return _unitWord;
    final parts = _unitWord.split(' ');
    return ['${parts.first}s', ...parts.skip(1)].join(' ');
  }

  /// The vendor cost entered in the box, or why it cannot post yet.
  /// No vendor chosen is not a problem: price only, as before.
  ({ServiceCostLink? cost, String? problem}) _vendorCost() {
    if (!widget.vendorLink || _vendorName.text.trim().isEmpty) {
      return (cost: null, problem: null);
    }
    if (_vendorId.isEmpty) {
      return (
        cost: null,
        problem:
            'Choose the vendor from the list, or add them as a '
            'new vendor, so the bill reaches their account.',
      );
    }
    double? num(String k) =>
        double.tryParse(_ctrl(k).text.replaceAll(',', '').trim());
    final cost = num('pCost');
    if (cost == null || cost <= 0) {
      return (
        cost: null,
        problem:
            'Write the actual cost per $_unitWord for '
            '${_vendorName.text.trim()}, or clear the vendor.',
      );
    }
    if (_units < 1) {
      return (
        cost: null,
        problem: _isTransport
            ? 'Write how many vehicles, so the per-vehicle cost can '
                  'post to ${_vendorName.text.trim()}.'
            : 'Write how many persons this service is for, so the '
                  'per-person cost can post to '
                  '${_vendorName.text.trim()}.',
      );
    }
    final ownRate = _costCurrency != 'PKR' && _costCurrency != _cur;
    final rate = _costCurrency == 'PKR'
        ? 1.0
        : ownRate
        ? (num('pRate') ?? 0)
        : widget.rate;
    if (_costCurrency != 'PKR' && rate <= 0) {
      return (
        cost: null,
        problem:
            'Write the rate (PKR per 1 $_costCurrency) so the '
            'vendor bill can post.',
      );
    }
    return (
      cost: (
        vendorId: _vendorId,
        vendorName: _vendorName.text.trim(),
        service: _costService,
        currency: _costCurrency,
        // Entered per unit (per person, or per vehicle for
        // transport); the bill the ledger posts is the unit cost
        // times the units, worked out here.
        fxAmount: _costCurrency == 'PKR' ? 0 : money2(cost * _units),
        fxRate: _costCurrency == 'PKR' ? 1 : rate,
        amountPkr: money2(cost * _units * rate),
        persons: _isHotel ? _persons : _units,
        perPersonFx: money2(cost),
        perPersonPkr: money2(cost * rate),
        perVehicle: _isTransport,
        working: _isHotel
            ? hotelModeCalculation(
                _hotelCostMode,
                _costCurrency,
                money2(cost),
                persons: _persons,
                rooms: _hotelRooms,
                nights: _hotelNights,
                then: _costCurrency == 'PKR'
                    ? ''
                    : ' at ${costRateWords(rate)} = PKR '
                          '${MoneyFormat().format(money2(cost * _units * rate))}',
              ).replaceFirst('Total for the stay:', 'Total cost for the stay:')
            : '',
      ),
      problem: null,
    );
  }

  Widget _pricing(
    String target,
    List<TextEditingController> Function() boxes, {
    double Function()? applyFactor,
  }) {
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
            margin: money2(num('pMargin') ?? 0),
          );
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
          Text(
            'COST AND MARGIN  ·  INTERNAL, NOT PRINTED',
            style: AppType.eyebrow(color: cc.textTertiary),
          ),
          const SizedBox(height: AppSpace.sm),
          if (widget.vendorLink) ...[
            VendorField(
              controller: _vendorName,
              service: _vendorService,
              label: 'Vendor (bill posts to their account)',
              onPicked: (id) => setState(() => _vendorId = id),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: AppSpace.sm),
              child: Text(
                _vendorId.isEmpty
                    ? 'Choose the vendor and the actual cost per $_unitWord below: '
                          'when the invoice saves, the cost posts to '
                          'that vendor\'s ledger with this service\'s '
                          'detail. Leave empty for price only.'
                    : 'On invoice save, this cost posts to '
                          '${_vendorName.text.trim()}\u2019s ledger, '
                          'linked to this invoice line.',
                key: const ValueKey('svc-vendor-note'),
                style: AppType.bodySmall(color: cc.textSecondary),
              ),
            ),
          ],
          if (_isHotel) ...[
            _hotelModeHeading('The vendor charges'),
            _hotelModeButtons(
              key: const ValueKey('svc-hotel-cost-mode'),
              selected: _hotelCostMode,
              onChanged: (m) => setState(() => _hotelCostModePicked = m),
            ),
            const SizedBox(height: AppSpace.sm),
          ],
          _row([
            DropdownButtonFormField<String>(
              key: const ValueKey('svc-pCurrency'),
              initialValue: _costCurrency,
              isDense: true,
              decoration: const InputDecoration(labelText: 'Cost currency'),
              items: [
                for (final c in const [
                  'SAR',
                  'PKR',
                  'USD',
                  'AED',
                  'GBP',
                  'EUR',
                ])
                  DropdownMenuItem(value: c, child: Text(c)),
              ],
              onChanged: (v) => setState(() => _costCurrency = v ?? 'SAR'),
            ),
            _text(
              'pCost',
              'Actual cost per $_unitLabelWord ($_costCurrency)',
              hint: '470',
              number: true,
            ),
            if (_costCurrency != 'PKR')
              _text(
                'pCostPkr',
                'Actual cost per $_unitLabelWord (PKR)',
                hint: '36,190',
                number: true,
              ),
            if (ownRate)
              _text(
                'pRate',
                'Rate (PKR per 1 $_costCurrency)',
                hint: '77',
                number: true,
              ),
          ]),
          _row([
            _text(
              'pCharges',
              'Other charges per $_unitLabelWord $_cur',
              hint: _foreign ? '20' : '1,400',
              number: true,
            ),
            if (_foreign)
              _text(
                'pChargesPkr',
                'Other charges per $_unitLabelWord PKR',
                hint: '1,540',
                number: true,
              ),
            _text(
              'pMargin',
              'Sales margin per $_unitLabelWord $_cur',
              hint: _foreign ? '40' : '3,000',
              number: true,
            ),
            if (_foreign)
              _text(
                'pMarginPkr',
                'Sales margin per $_unitLabelWord PKR',
                hint: '3,080',
                number: true,
              ),
          ]),
          LayoutBuilder(
            builder: (context, box) {
              final result = Text(
                p == null
                    ? needsInvoiceRate && widget.rate <= 0 && (cost ?? 0) > 0
                          ? 'The invoice has no rate of exchange yet: set '
                                'it on the invoice, or give the cost in $_cur.'
                          : 'Enter the cost per $_unitWord'
                                '${ownRate ? ' and the rate' : ''} '
                                'to work out the selling price per $_unitWord.'
                    : 'Cost $_cur ${MoneyFormat().format(p.totalCost)} '
                          'per $_unitWord  ·  Selling $_cur '
                          '${MoneyFormat().format(p.selling)} per $_unitWord'
                          '${_units > 0 ? ' × $_units ${_unitsWords(_units)} = $_cur ${MoneyFormat().format(money2(p.selling * _units))}' : ''}',
                key: const ValueKey('svc-pricing-result'),
                style:
                    AppType.bodySmall(
                      color: p == null ? cc.textSecondary : cc.textPrimary,
                    ).copyWith(
                      fontWeight: p == null ? FontWeight.w400 : FontWeight.w700,
                    ),
              );
              final apply = p == null
                  ? null
                  : OutlinedButton(
                      key: const ValueKey('svc-pricing-apply'),
                      onPressed: () => setState(() {
                        // The rupees behind the cost, when it was turned
                        // into the invoice's currency at the invoice's
                        // rate. The selling price worked out is per
                        // person. A hotel line is priced per room per
                        // night, so its box takes the per-person price
                        // shared over the rooms and nights (applyFactor);
                        // every other service takes the per-person price
                        // as it is.
                        final factor = applyFactor?.call() ?? 1;
                        final RupeeSource? source =
                            _foreign && _costCurrency != _cur && cost != null
                            ? (
                                pkr:
                                    (_costCurrency == 'PKR'
                                        ? cost
                                        : cost * (costRate ?? 0)) *
                                    factor,
                                fx: money2(
                                  (money2(num('pCharges') ?? 0) +
                                          money2(num('pMargin') ?? 0)) *
                                      factor,
                                ),
                              )
                            : null;
                        for (final c in boxes()) {
                          _fill(c, '${money2(p.selling * factor)}', source);
                        }
                      }),
                      child: Text('Use as $target'),
                    );
              // On a phone the sentence has no room beside the button:
              // it wrapped one word per line. There the button goes
              // under it.
              if (box.maxWidth < 520) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    result,
                    if (apply != null)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpace.xs),
                        child: apply,
                      ),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: result),
                  if (apply != null) ...[
                    const SizedBox(width: AppSpace.md),
                    apply,
                  ],
                ],
              );
            },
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
      title: const Text('Separate prices for adults, children and infants'),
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
    InvoiceItem base,
    String key,
  ) {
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
    final lines = byAgeLines(
      base,
      adults: a,
      children: c,
      infants: i,
      adultPkr: pa ?? 0,
      childPkr: pc ?? 0,
      infantPkr: pi ?? 0,
    );
    // byAgeLines gives the adults, the children, then the infants, each
    // only when counted: each keeps the source of its own price box.
    final boxes = [
      if (a > 0) _ctrl(key),
      if (c > 0) _ctrl('${key}Child'),
      if (i > 0) _ctrl('${key}Infant'),
    ];
    return (
      lines: [
        for (final (k, l) in lines.indexed)
          k < boxes.length ? _sourced(l, boxes[k]) : l,
      ],
      problem: null,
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
        Text('FLIGHT ${i + 1}', style: AppType.eyebrow(color: cc.textTertiary)),
        const SizedBox(height: AppSpace.xs),
        _row([_airport('from$i', 'From'), _airport('to$i', 'To')]),
        _row([
          _date('depart$i', 'Departure'),
          _text('flightNo$i', 'Flight number'),
        ]),
      ],
      Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: AppSpace.sm,
          children: [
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
          ],
        ),
      ),
      _pricing(
        'fare for each passenger',
        () => [for (final p in _passengers) p.fare],
      ),
      Text('PASSENGERS', style: AppType.eyebrow(color: cc.textTertiary)),
      const SizedBox(height: AppSpace.xs),
      for (final (i, p) in _passengers.indexed)
        Padding(
          key: ValueKey('svc-passenger-row-${p.id}'),
          padding: const EdgeInsets.only(bottom: AppSpace.sm),
          child: LayoutBuilder(
            builder: (context, box) {
              Widget labelled(String label, Widget field) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: AppType.bodySmall(
                      color: cc.textPrimary,
                    ).copyWith(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  field,
                ],
              );
              InputDecoration dense(String hint) => InputDecoration(
                isDense: true,
                hintText: hint,
                constraints: const BoxConstraints(minHeight: 48),
              );
              final name = labelled(
                'Passenger ${i + 1} name',
                TextField(
                  key: ValueKey('svc-passenger-$i'),
                  controller: p.name,
                  focusNode: p.nameFocus,
                  onChanged: (_) => setState(() => _error = null),
                  decoration: dense('Full name'),
                ),
              );
              final passport = labelled(
                'Passport number',
                TextField(
                  key: ValueKey('svc-passport-$i'),
                  controller: p.passport,
                  decoration: dense('AB1234567'),
                ),
              );
              final ticket = labelled(
                'Ticket number',
                TextField(
                  key: ValueKey('svc-ticket-$i'),
                  controller: p.ticket,
                  decoration: dense('Ticket no.'),
                ),
              );
              final fareBox = MoneyField(
                key: ValueKey('svc-fare-$i'),
                label: 'Fare $_cur',
                currency: _cur,
                controller: p.fare,
                onChanged: (_) => setState(() {
                  _error = null;
                  _fxTyped(p.fare, p.farePkr);
                }),
              );
              final fare = !_foreign
                  ? fareBox
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: fareBox),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: MoneyField(
                            key: ValueKey('svc-fare-pkr-$i'),
                            label: 'Fare PKR',
                            currency: 'PKR',
                            controller: p.farePkr,
                            hintText: 'e.g. 250,000',
                            below: widget.rate > 0
                                ? 'Type rupees — $_cur fills in '
                                      'at ROE ${_rateText(widget.rate)}.'
                                : 'No ROE on this invoice yet.',
                            onChanged: (_) => setState(() {
                              _error = null;
                              _pkrTyped(p.fare, p.farePkr.text);
                            }),
                          ),
                        ),
                      ],
                    );
              // Edit in place, or take this passenger out.
              // Fields are always editable; the pencil puts
              // the cursor in the name. Remove is clear on
              // every row and disabled on the last passenger.
              final actions = Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: ValueKey('svc-edit-passenger-$i'),
                    tooltip: 'Edit passenger ${i + 1}',
                    iconSize: 18,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => p.nameFocus.requestFocus(),
                  ),
                  IconButton(
                    key: ValueKey('svc-remove-passenger-$i'),
                    tooltip: _passengers.length <= 1
                        ? 'A ticket keeps at least one passenger'
                        : 'Remove passenger ${i + 1}',
                    iconSize: 18,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: _passengers.length <= 1
                        ? null
                        : () => _removePassenger(p),
                  ),
                ],
              );
              if (box.maxWidth < 560) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: name),
                        actions,
                      ],
                    ),
                    const SizedBox(height: AppSpace.sm),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: passport),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(child: ticket),
                      ],
                    ),
                    const SizedBox(height: AppSpace.sm),
                    fare,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: name),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(flex: 2, child: passport),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(flex: 2, child: ticket),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(flex: 2, child: fare),
                  actions,
                ],
              );
            },
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const ValueKey('svc-add-passenger'),
          icon: const Icon(Icons.person_add_alt, size: 16),
          label: const Text('Add passenger'),
          onPressed: () => setState(() {
            final p = _Passenger();
            _fill(
              p.fare,
              _passengers.last.fare.text,
              _sourceOf(_passengers.last.fare),
            );
            _passengers.add(p);
          }),
        ),
      ),
      _pickButton(_pickPassengers),
    ],
    InvoiceService.hotel => [
      _row([
        _text('hotel', 'Hotel name'),
        _text('city', 'City', hint: 'Makkah, Madinah…'),
      ]),
      _row([_date('checkIn', 'Check-in'), _date('checkOut', 'Check-out')]),
      _row([
        _text('roomType', 'Room type', hint: 'Double, Quad…'),
        _text('rooms', 'Rooms', initial: '1', number: true),
      ]),
      ..._roomsHelper(),
      _row([
        _pick('mealPlan', 'Meal plan', kMealPlans),
        _text('guests', 'Adults', number: true),
      ]),
      _row([
        _text('children', 'Children', number: true),
        _text('infants', 'Infants', number: true),
      ]),
      _row([
        _text(
          'hcn',
          'Hotel confirmation no. (HCN)',
          hint: 'Add when the hotel allots it',
        ),
      ]),
      _names(
        'names',
        'Guest names and passport numbers (printed)',
        countKey: 'guests',
      ),
      _pickButton(() => _pickNames('names', countKey: 'guests')),
      _pricing(
        'hotel rate',
        () => [_ctrl('rate')],
        applyFactor: () => _hotelCostMultiplier / _hotelSellMultiplier,
      ),
      _hotelModeHeading('We sell'),
      _hotelModeButtons(
        key: const ValueKey('svc-hotel-mode'),
        selected: _hotelMode,
        onChanged: (m) => setState(() => _hotelMode = m),
      ),
      const SizedBox(height: AppSpace.sm),
      _row([
        _moneyBox('rate', switch (_hotelMode) {
          HotelRateMode.perPerson => 'Price per person per night $_cur',
          HotelRateMode.perPersonStay => 'Price per person for the stay $_cur',
          HotelRateMode.perRoomNight => 'Rate per room per night $_cur',
          HotelRateMode.total => 'Total price for the stay $_cur',
        }),
      ]),
      Builder(
        builder: (context) {
          final rate = _money(_ctrl('rate'));
          return Text(
            rate == null
                ? 'Per person / night: rate × persons × nights. '
                      'Per person / stay: rate × persons. '
                      'Per room / night: rate × rooms × nights. '
                      'Total: as entered.'
                : hotelModeCalculation(
                    _hotelMode,
                    _cur,
                    rate,
                    persons: _persons,
                    rooms: _hotelRooms,
                    nights: _hotelNights,
                  ),
            key: const ValueKey('svc-hotel-calculation'),
            style: AppType.bodySmall(color: cc.textSecondary),
          );
        },
      ),
      Text(
        'More than one hotel? Add this one, then press Add line › '
        'Hotel again for the next.',
        style: AppType.bodySmall(color: cc.textSecondary),
      ),
    ],
    InvoiceService.visa => [
      _row([
        _text('visaType', 'Visa type', hint: 'Umrah, Visit, Work…'),
        _text('country', 'Country', hint: 'Saudi Arabia'),
      ]),
      _row([
        _text('duration', 'Duration', hint: '28 days'),
        _text('travellers', 'Travellers', initial: '1', number: true),
      ]),
      _names(
        'names',
        'Traveller names and passport numbers (printed)',
        countKey: 'travellers',
      ),
      _pickButton(() => _pickNames('names', countKey: 'travellers')),
      _pricing('fee per traveller', () => [_ctrl('fee')]),
      ..._priceByAge('fee', 'Fee per traveller $_cur', 'travellers'),
    ],
    InvoiceService.transport => [
      _row([
        _text('route', 'Route', hint: 'Jeddah Airport › Makkah hotel'),
        _text('vehicle', 'Vehicle', hint: 'HiAce, GMC, Bus…'),
      ]),
      _row([
        _date('date', 'Service date'),
        _text('vehicles', 'Vehicles', initial: '1', number: true),
      ]),
      _row([
        _text('persons', 'Persons travelling (for information)', number: true),
      ]),
      _names('passengers', 'Passenger names (optional)', countKey: 'persons'),
      _pickButton(() => _pickNames('passengers', countKey: 'persons')),
      _pricing('rate per vehicle', () => [_ctrl('rate')]),
      _row([_moneyBox('rate', 'Rate per vehicle $_cur')]),
      Text(
        'One rate for the vehicle and route, however many '
        'people ride in it. A bigger vehicle is a different '
        'rate.',
        style: AppType.bodySmall(color: cc.textSecondary),
      ),
    ],
    InvoiceService.umrahPackage => [
      if (widget.packages.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.sm),
          child: Text(
            'No package is uploaded in the system yet. Type the '
            'package below.',
            style: AppType.bodySmall(color: cc.textSecondary),
          ),
        )
      else
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.sm),
          child: DropdownButtonFormField<TravelPackage>(
            key: const ValueKey('svc-package'),
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Choose an uploaded package',
            ),
            items: [
              for (final p in widget.packages)
                DropdownMenuItem(
                  value: p,
                  child: Text(
                    _packageWords(p),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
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
              // A rupee package keeps its rupee price, so the
              // invoice turns it again if its rate changes.
              final pc = _packageCurrency(p);
              if (pc == _cur) {
                _fill(_ctrl('price'), '${p.pricePkr}', null);
              } else if (pc == 'PKR' && widget.rate > 0) {
                final RupeeSource s = (pkr: p.pricePkr, fx: 0);
                _fill(_ctrl('price'), '${priceFromRupees(s, widget.rate)}', s);
              } else {
                _fill(_ctrl('price'), '', null);
              }
            }),
          ),
        ),
      _row([
        _text('title', 'Package name'),
        _text('travellers', 'Travellers', initial: '1', number: true),
      ]),
      _names(
        'names',
        'Traveller names and passport numbers (printed)',
        countKey: 'travellers',
      ),
      _pickButton(() => _pickNames('names', countKey: 'travellers')),
      _pricing('price per person', () => [_ctrl('price')]),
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
          onward.add(
            FlightLeg(
              from: t('from$i'),
              to: t('to$i'),
              depart: _dates['depart$i'],
              flightNo: t('flightNo$i'),
            ),
          );
        }
        final lines = <InvoiceItem>[];
        for (final (i, p) in _passengers.indexed) {
          if (p.name.text.trim().isEmpty) {
            return no('Write the name of passenger ${i + 1}.');
          }
          final fare = _money(p.fare);
          if (fare == null) return no('Write the fare of passenger ${i + 1}.');
          lines.add(
            _sourced(
              airTicketLine(
                passenger: p.name.text,
                airline: t('airline'),
                from: t('from'),
                to: t('to'),
                depart: _dates['depart'],
                returnOn: _dates['return'],
                pnr: t('pnr'),
                ticketNo: p.ticket.text,
                passport: p.passport.text,
                gender: p.register?.gender ?? '',
                dateOfBirth: p.register?.dateOfBirth ?? '',
                nationality: p.register?.nationality ?? '',
                passportExpiry: p.register?.passportExpiry ?? '',
                flightNo: t('flightNo'),
                bookingClass: t('class'),
                baggage: t('baggage'),
                onward: onward,
                farePkr: fare,
              ),
              p.fare,
            ),
          );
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
        if ((_hotelMode == HotelRateMode.perPerson ||
                _hotelMode == HotelRateMode.perPersonStay) &&
            _persons < 1) {
          return no(
            'Write how many guests: a per-person price '
            'multiplies by persons.',
          );
        }
        if (rate == null) {
          return no(switch (_hotelMode) {
            HotelRateMode.perPerson => 'Write the price per person.',
            HotelRateMode.perPersonStay =>
              'Write the price per person for the stay.',
            HotelRateMode.perRoomNight => 'Write the rate per night.',
            HotelRateMode.total => 'Write the total price.',
          });
        }
        return (
          lines: [
            _sourced(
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
                mode: _hotelMode,
                currency: _cur,
              ),
              _ctrl('rate'),
            ),
          ],
          problem: null,
        );
      case InvoiceService.visa:
        final fee = _money(_ctrl('fee'));
        if (t('visaType').isEmpty && t('country').isEmpty) {
          return no('Write the visa type or the country.');
        }
        if (_namesOver() case final why?) return no(why);
        if (_byAge) {
          return _byAgeBuild(
            visaLine(
              visaType: t('visaType'),
              country: t('country'),
              duration: t('duration'),
              travellerNames: t('names'),
              feePkr: 0,
            ),
            'fee',
          );
        }
        if (_count('travellers') < 1) return no('Write how many travellers.');
        if (fee == null) return no('Write the fee per traveller.');
        return (
          lines: [
            _sourced(
              visaLine(
                visaType: t('visaType'),
                country: t('country'),
                duration: t('duration'),
                travellers: _count('travellers'),
                travellerNames: t('names'),
                feePkr: fee,
              ),
              _ctrl('fee'),
            ),
          ],
          problem: null,
        );
      case InvoiceService.transport:
        final rate = _money(_ctrl('rate'));
        if (t('route').isEmpty) return no('Write the route.');
        if (_count('vehicles') < 1) return no('Write how many vehicles.');
        if (rate == null) return no('Write the rate per vehicle.');
        return (
          lines: [
            _sourced(
              transportLine(
                route: t('route'),
                vehicle: t('vehicle'),
                date: _dates['date'],
                vehicles: _count('vehicles'),
                passengers: t('passengers'),
                persons: _count('persons'),
                ratePkr: rate,
              ),
              _ctrl('rate'),
            ),
          ],
          problem: null,
        );
      case InvoiceService.umrahPackage:
        final price = _money(_ctrl('price'));
        if (t('title').isEmpty) return no('Choose or write the package.');
        final p = _package?.title == t('title') ? _package : null;
        if (_namesOver() case final why?) return no(why);
        if (_byAge) {
          return _byAgeBuild(
            packageLine(
              title: t('title'),
              nights: p?.nights ?? 0,
              makkahHotel: p?.makkahHotel ?? '',
              madinahHotel: p?.madinahHotel ?? '',
              travellerNames: t('names'),
              pricePerPersonPkr: 0,
            ),
            'price',
          );
        }
        if (_count('travellers') < 1) return no('Write how many travellers.');
        if (price == null) return no('Write the price per person.');
        return (
          lines: [
            _sourced(
              packageLine(
                title: t('title'),
                nights: p?.nights ?? 0,
                makkahHotel: p?.makkahHotel ?? '',
                madinahHotel: p?.madinahHotel ?? '',
                travellers: _count('travellers'),
                travellerNames: t('names'),
                pricePerPersonPkr: price,
              ),
              _ctrl('price'),
            ),
          ],
          problem: null,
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
                Text(
                  'ON THE INVOICE',
                  style: AppType.eyebrow(color: cc.textTertiary),
                ),
                for (final l in built.lines)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '${l.title}\n'
                      '${perPersonCalculation(l, currency: _cur)}',
                      style: AppType.bodySmall(color: cc.textSecondary),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Total $_cur ${MoneyFormat().format(money2(total))}',
                    key: const ValueKey('svc-total'),
                    style: AppType.body(
                      color: cc.textPrimary,
                    ).copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.sm),
                  child: Text(
                    _error!,
                    key: const ValueKey('svc-error'),
                    style: AppType.bodySmall(color: cc.error),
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
        FilledButton(
          key: const ValueKey('svc-add'),
          onPressed: () {
            final b = _build();
            if (b.problem != null) {
              setState(() => _error = b.problem);
              return;
            }
            final vc = _vendorCost();
            if (vc.problem != null) {
              setState(() => _error = vc.problem);
              return;
            }
            Navigator.pop(context, (
              lines: b.lines,
              cost: vc.cost,
              travellers: _pickedTravellers,
            ));
          },
          child: const Text('Add to invoice'),
        ),
      ],
    );
  }
}
