/// The service forms of the invoice editor: a short form per service
/// that writes the invoice line (or one line per passenger for
/// tickets) instead of the desk typing it.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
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
}) =>
    showDialog<List<InvoiceItem>>(
      context: context,
      builder: (_) => _ServiceForm(
          service: service, packages: packages, airports: airports),
    );

class _ServiceForm extends StatefulWidget {
  const _ServiceForm(
      {required this.service, required this.packages, this.airports});
  final InvoiceService service;
  final List<TravelPackage> packages;
  final List<Airport>? airports;

  @override
  State<_ServiceForm> createState() => _ServiceFormState();
}

class _Passenger {
  final name = TextEditingController();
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

  @override
  void initState() {
    super.initState();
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
      p.ticket.dispose();
      p.fare.dispose();
    }
    super.dispose();
  }

  int? _money(TextEditingController c) {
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
        hintText: 'e.g. 45,000',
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
              labelText: label, hintText: 'Type a city or code, e.g. Lahore'),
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

  Widget _row(List<Widget> children) => Padding(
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, c) in children.indexed) ...[
                      if (i > 0) const SizedBox(width: AppSpace.sm),
                      Expanded(child: c),
                    ],
                  ],
                ),
        ),
      );

  List<Widget> _fields() => switch (widget.service) {
        InvoiceService.airTicket => [
            _row([_text('airline', 'Airline', hint: 'Saudia, PIA…'),
              _text('pnr', 'PNR')]),
            _row([_airport('from', 'From'), _airport('to', 'To')]),
            _row([_date('depart', 'Departure'), _date('return', 'Return')]),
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
                    key: ValueKey('svc-ticket-$i'),
                    controller: p.ticket,
                    decoration:
                        const InputDecoration(labelText: 'Ticket number')),
                MoneyField(
                    key: ValueKey('svc-fare-$i'),
                    label: 'Fare PKR',
                    controller: p.fare,
                    onChanged: (_) => setState(() {})),
              ]),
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
          ],
        InvoiceService.hotel => [
            _row([_text('hotel', 'Hotel name'),
              _text('city', 'City', hint: 'Makkah, Madinah…')]),
            _row([_date('checkIn', 'Check-in'), _date('checkOut', 'Check-out')]),
            _row([
              _text('roomType', 'Room type', hint: 'Double, Quad…'),
              _text('rooms', 'Rooms', initial: '1', number: true),
              _moneyBox('rate', 'Rate per night PKR'),
            ]),
          ],
        InvoiceService.visa => [
            _row([_text('visaType', 'Visa type', hint: 'Umrah, Visit, Work…'),
              _text('country', 'Country', hint: 'Saudi Arabia')]),
            _row([_text('travellers', 'Travellers', initial: '1', number: true),
              _moneyBox('fee', 'Fee per traveller PKR')]),
          ],
        InvoiceService.transport => [
            _row([_text('route', 'Route', hint: 'Jeddah Airport › Makkah hotel'),
              _text('vehicle', 'Vehicle', hint: 'HiAce, GMC, Bus…')]),
            _row([
              _date('date', 'Service date'),
              _text('vehicles', 'Vehicles', initial: '1', number: true),
              _moneyBox('rate', 'Rate per vehicle PKR'),
            ]),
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
                              '${p.title} · ${p.nights} nights · PKR ${p.pricePkr}',
                              overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (p) => setState(() {
                    _package = p;
                    if (p == null) return;
                    _ctrl('title').text = p.title;
                    _ctrl('price').text = '${p.pricePkr}';
                  }),
                ),
              ),
            _row([_text('title', 'Package name'),
              _text('travellers', 'Travellers', initial: '1', number: true)]),
            _row([_moneyBox('price', 'Price per person PKR')]),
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
              farePkr: fare));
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
                ratePerNightPkr: rate)
          ],
          problem: null
        );
      case InvoiceService.visa:
        final fee = _money(_ctrl('fee'));
        if (t('visaType').isEmpty && t('country').isEmpty) {
          return no('Write the visa type or the country.');
        }
        if (_count('travellers') < 1) return no('Write how many travellers.');
        if (fee == null) return no('Write the fee per traveller.');
        return (
          lines: [
            visaLine(
                visaType: t('visaType'),
                country: t('country'),
                travellers: _count('travellers'),
                feePkr: fee)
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
                ratePkr: rate)
          ],
          problem: null
        );
      case InvoiceService.umrahPackage:
        final price = _money(_ctrl('price'));
        if (t('title').isEmpty) return no('Choose or write the package.');
        if (_count('travellers') < 1) return no('Write how many travellers.');
        if (price == null) return no('Write the price per person.');
        final p = _package?.title == t('title') ? _package : null;
        return (
          lines: [
            packageLine(
                title: t('title'),
                nights: p?.nights ?? 0,
                makkahHotel: p?.makkahHotel ?? '',
                madinahHotel: p?.madinahHotel ?? '',
                travellers: _count('travellers'),
                pricePerPersonPkr: price)
          ],
          problem: null
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final built = _build();
    final total = built.lines.fold<int>(0, (s, l) => s + l.totalPkr);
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
                        '${l.title} — ${l.qty} × PKR ${l.unitPkr}',
                        style: AppType.bodySmall(color: cc.textSecondary)),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Total PKR $total',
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
