/// Ready-made invoice lines per service: the desk fills a short form
/// (ticket, hotel, visa, transport, Umrah package) and the line's
/// description, quantity and price are written for it.
library;

import 'package:intl/intl.dart';

import 'models/cms_models.dart';

enum InvoiceService {
  airTicket('Air ticket', 'Air ticket'),
  hotel('Hotel', 'Hotel'),
  visa('Visa', 'Visa'),
  transport('Transport', 'Transport'),
  umrahPackage('Umrah / Hajj package', 'Umrah package');

  const InvoiceService(this.label, this.category);
  final String label;

  /// What the invoice's "Service / category" box is filled with.
  final String category;
}

class Airport {
  const Airport(this.code, this.city, this.name, this.country);
  final String code;
  final String city;
  final String name;
  final String country;

  /// As written on the invoice: `LHE Lahore`.
  String get short => '$code $city';
}

/// The bundled list: one `CODE|City|Airport name|CC` per line.
List<Airport> parseAirports(String text) => [
      for (final line in text.split('\n'))
        if (line.split('|') case [final c, final city, final name, final cc]
            when c.length == 3)
          Airport(c, city, name, cc.trim()),
    ];

/// Airports for what was typed: the exact code first, then codes and
/// cities that start with it, then anything containing it.
List<Airport> matchingAirports(List<Airport> all, String typed, {int max = 8}) {
  final q = typed.trim().toLowerCase();
  if (q.isEmpty) return const [];
  int rank(Airport a) {
    final code = a.code.toLowerCase();
    final city = a.city.toLowerCase();
    if (code == q) return 0;
    if (city.startsWith(q)) return 1;
    if (code.startsWith(q)) return 2;
    if (city.contains(q) || a.name.toLowerCase().contains(q)) return 3;
    return 9;
  }

  final hits = [
    for (final a in all)
      if (rank(a) < 9) a,
  ]..sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : a.city.compareTo(b.city);
    });
  return hits.take(max).toList();
}

final _day = DateFormat('d MMM yyyy');
String serviceDate(DateTime d) => _day.format(d);

String _join(List<String> parts) =>
    [for (final p in parts) if (p.trim().isNotEmpty) p.trim()].join(' · ');

/// One passenger's ticket: one line, quantity 1.
InvoiceItem airTicketLine({
  required String passenger,
  required String airline,
  required String from,
  required String to,
  DateTime? depart,
  DateTime? returnOn,
  String pnr = '',
  String ticketNo = '',
  required int farePkr,
}) =>
    InvoiceItem(
      title: _join([
        'Air ticket',
        passenger,
        airline,
        if (from.trim().isNotEmpty || to.trim().isNotEmpty)
          '${from.trim()} › ${to.trim()}',
        if (depart != null) serviceDate(depart),
        if (returnOn != null) 'return ${serviceDate(returnOn)}',
        if (pnr.trim().isNotEmpty) 'PNR ${pnr.trim().toUpperCase()}',
        if (ticketNo.trim().isNotEmpty) 'Ticket ${ticketNo.trim()}',
      ]),
      unitPkr: farePkr,
    );

/// Nights between two dates, never less than one.
int hotelNights(DateTime checkIn, DateTime checkOut) {
  final n = DateTime.utc(checkOut.year, checkOut.month, checkOut.day)
      .difference(DateTime.utc(checkIn.year, checkIn.month, checkIn.day))
      .inDays;
  return n < 1 ? 1 : n;
}

/// Rooms × nights at the nightly rate.
InvoiceItem hotelLine({
  required String hotel,
  String city = '',
  String roomType = '',
  required DateTime checkIn,
  required DateTime checkOut,
  int rooms = 1,
  required int ratePerNightPkr,
}) {
  final nights = hotelNights(checkIn, checkOut);
  final r = rooms < 1 ? 1 : rooms;
  return InvoiceItem(
    title: _join([
      'Hotel',
      [hotel.trim(), city.trim()].where((s) => s.isNotEmpty).join(', '),
      roomType,
      '${serviceDate(checkIn)} › ${serviceDate(checkOut)}',
      '$nights night${nights == 1 ? '' : 's'} × $r room${r == 1 ? '' : 's'}',
    ]),
    qty: nights * r,
    unitPkr: ratePerNightPkr,
  );
}

InvoiceItem visaLine({
  required String visaType,
  required String country,
  int travellers = 1,
  required int feePkr,
}) =>
    InvoiceItem(
      title: _join(['Visa', visaType, country]),
      qty: travellers < 1 ? 1 : travellers,
      unitPkr: feePkr,
    );

InvoiceItem transportLine({
  required String route,
  String vehicle = '',
  DateTime? date,
  int vehicles = 1,
  required int ratePkr,
}) =>
    InvoiceItem(
      title: _join([
        'Transport',
        route,
        vehicle,
        if (date != null) serviceDate(date),
      ]),
      qty: vehicles < 1 ? 1 : vehicles,
      unitPkr: ratePkr,
    );

/// A package from the system's own list, per traveller.
InvoiceItem packageLine({
  required String title,
  int nights = 0,
  String makkahHotel = '',
  String madinahHotel = '',
  int travellers = 1,
  required int pricePerPersonPkr,
}) =>
    InvoiceItem(
      title: _join([
        'Umrah package',
        title,
        if (nights > 0) '$nights nights',
        if (makkahHotel.trim().isNotEmpty) 'Makkah: ${makkahHotel.trim()}',
        if (madinahHotel.trim().isNotEmpty) 'Madinah: ${madinahHotel.trim()}',
      ]),
      qty: travellers < 1 ? 1 : travellers,
      unitPkr: pricePerPersonPkr,
    );
