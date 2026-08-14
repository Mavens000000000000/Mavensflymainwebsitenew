/// One line describing what the AI read off a vendor's booking document.
///
/// Mirrors `summariseDocument` in functions/document-extract.js — the
/// server writes the extracted map onto the request, and the desk has to
/// render it without re-deriving what each service means. Shaped by
/// service on purpose: a flight summary that leads with a check-in date,
/// or a hotel one that leads with a PNR, is worse than no summary,
/// because it reads as if the wrong document was filed.
library;

String summariseBookingDocument(String service, Map<String, dynamic> f) {
  if (f.isEmpty) return '';
  final bits = <String>[];
  void add(Object? v) {
    final s = '${v ?? ''}'.trim();
    if (s.isNotEmpty && s != 'null') bits.add(s);
  }

  String? str(String k) {
    final v = f[k];
    if (v == null) return null;
    final s = '$v'.trim();
    return s.isEmpty || s == 'null' ? null : s;
  }

  switch (service) {
    case 'flight':
    case 'groupTicket':
      add(str('airline'));
      add(str('flightNumber'));
      final from = str('fromAirport');
      final to = str('toAirport');
      if (from != null && to != null) add('$from → $to');
      add(str('departDate'));
      final pnr = str('pnr');
      if (pnr != null) add('PNR $pnr');
      add(str('cabin'));
    case 'hotel':
      add(str('hotelName'));
      add(str('city'));
      final ci = str('checkIn');
      final co = str('checkOut');
      if (ci != null && co != null) add('$ci → $co');
      final n = f['nights'];
      if (n != null) add('$n nights');
      add(str('roomType'));
    case 'transport':
      add(str('vehicle'));
      add(str('route'));
      add(str('serviceDate'));
      add(str('pickupTime'));
    case 'visa':
      add(str('country'));
      add(str('visaType'));
      add(str('entryType'));
      final until = str('validUntil');
      if (until != null) add('valid to $until');
    case 'umrah':
    case 'hajj':
      add(str('packageName'));
      add(str('makkahHotel'));
      add(str('madinahHotel'));
      final pax = f['pax'];
      if (pax != null) add('$pax pax');
    case 'tour':
      add(str('packageName'));
      add(str('destinations'));
      add(str('startDate'));
    default:
      add(str('serviceDescription'));
      add(str('serviceDate'));
  }
  final conf = str('confirmationNumber');
  if (conf != null) add('#$conf');
  return bits.join(' · ');
}
