/// The Umrah voucher: one page a pilgrim group carries, with the
/// pilgrims, every hotel stay, the transport and both flights of a
/// booking. No price is on it. Made from the booking's own records;
/// a box the booking does not hold is left empty, never invented.
library;

import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../data/models/booking_crm.dart';
import '../../../data/models/pilgrims.dart';
import 'pdf_branding.dart';
import 'pdf_deliver.dart';

const _gold = PdfColor.fromInt(0xFFC9A961);
const _band = PdfColor.fromInt(0xFFE8F2FC);
final _day = DateFormat('dd MMM yyyy');
final _clock = DateFormat('dd MMM HH:mm');

class UmrahPilgrimRow {
  const UmrahPilgrimRow(
      {required this.name,
      this.passport = '',
      this.passportExpiry = '',
      this.visa = '',
      this.room = '',
      this.pnr = '',
      this.gender = '',
      this.ageGroup = '',
      this.bed = ''});
  final String name;
  final String passport;
  final String passportExpiry;
  final String visa;
  final String room;
  final String pnr;
  final String gender;
  final String ageGroup;
  final String bed;
}

class UmrahStayRow {
  const UmrahStayRow(
      {required this.hotel,
      this.city = '',
      this.roomType = '',
      this.mealPlan = '',
      this.confirmNo = '',
      this.checkIn,
      this.checkOut,
      this.nights = 0,
      this.rooms = 0});
  final String hotel;
  final String city;
  final String roomType;
  final String mealPlan;
  final String confirmNo;
  final DateTime? checkIn;
  final DateTime? checkOut;
  final int nights;

  /// Rooms booked, from the hotel service's Rooms box; 0 when the
  /// booking does not say (a package's stays never do).
  final int rooms;
}

class UmrahTransportRow {
  const UmrahTransportRow({required this.name, this.type = '', this.ref = ''});
  final String name;
  final String type;
  final String ref;
}

class UmrahFlightRow {
  const UmrahFlightRow(
      {this.flight = '', this.sector = '', this.departs = '', this.arrives = ''});
  final String flight;
  final String sector;
  final String departs;
  final String arrives;
}

/// What the desk may add by hand before the voucher is made.
class UmrahVoucherExtras {
  const UmrahVoucherExtras(
      {this.saudiCompany = '',
      this.hcnNo = '',
      this.branch = '',
      this.group = '',
      this.remarks = ''});
  final String saudiCompany;
  final String hcnNo;
  final String branch;
  final String group;
  final String remarks;
}

class UmrahVoucherData {
  const UmrahVoucherData(
      {required this.bookingNumber,
      required this.customer,
      this.phone = '',
      this.package = '',
      this.adults = 0,
      this.children = 0,
      this.infants = 0,
      this.pilgrims = const [],
      this.stays = const [],
      this.transport = const [],
      this.outbound = const [],
      this.inbound = const [],
      this.extras = const UmrahVoucherExtras()});
  final String bookingNumber;
  final String customer;
  final String phone;
  final String package;
  final int adults;
  final int children;
  final int infants;
  final List<UmrahPilgrimRow> pilgrims;
  final List<UmrahStayRow> stays;
  final List<UmrahTransportRow> transport;
  final List<UmrahFlightRow> outbound;
  final List<UmrahFlightRow> inbound;
  final UmrahVoucherExtras extras;

  int get totalPax {
    final counted = adults + children + infants;
    return counted > 0 ? counted : pilgrims.length;
  }

  num get totalNights => stays.fold(0, (s, r) => s + r.nights);
}

String _f(BookingComponent c, String key) => '${c.fields[key] ?? ''}'.trim();
int _n(BookingComponent c, String key) => int.tryParse(_f(c, key)) ?? 0;

bool _saudi(String place) => RegExp(
        r'\b(JED|MED|RUH|TIF|DMM|YNB|Jeddah|Madinah|Medina|Makkah|Riyadh|Taif)\b',
        caseSensitive: false)
    .hasMatch(place);

/// The voucher of [b], from every service on it that is not cancelled.
///
/// With [onlyComponentId] it is the voucher of that one service: an
/// Umrah hotel voucher, a transport voucher, a ticket intimation.
UmrahVoucherData umrahVoucherFrom(ConfirmedBooking b,
    {UmrahVoucherExtras extras = const UmrahVoucherExtras(),
    String onlyComponentId = ''}) {
  final live = [
    for (final c in b.components)
      if (c.status != ComponentStatus.cancelled &&
          (onlyComponentId.isEmpty || c.id == onlyComponentId))
        c,
  ];
  final flights = [
    for (final c in live)
      if (c.kind == 'flight' || c.kind == 'groupTicket') c,
  ];
  final pnr = flights.isEmpty ? '' : flights.first.supplierRef.trim();

  final pilgrims = <UmrahPilgrimRow>[
    for (final p in b.pilgrims)
      UmrahPilgrimRow(
          name: p.name,
          passport: p.passportNumber,
          passportExpiry: p.passportExpiry,
          // Only an issued visa is worth printing for the traveller.
          visa: p.visa == PilgrimVisa.issued ? 'Issued' : '',
          room: p.room,
          pnr: pnr,
          gender: p.gender,
          ageGroup: p.ageGroup,
          bed: p.bed),
  ];
  if (pilgrims.isEmpty) {
    // No traveller list yet: the names typed on a service, once each.
    final seen = <String>{};
    for (final c in live) {
      for (final line in _f(c, 'travellers').split(RegExp(r'[\n;]'))) {
        final name = line.trim();
        if (name.isNotEmpty && seen.add(name.toLowerCase())) {
          pilgrims.add(UmrahPilgrimRow(name: name, pnr: pnr));
        }
      }
    }
  }

  if (pilgrims.isEmpty) {
    // A booking made from an invoice: each line names its traveller
    // ("Visa · Name · Passport AB123"), once each.
    final seen = <String>{};
    for (final c in b.components) {
      if (c.status == ComponentStatus.cancelled) continue;
      final parts = [
        for (final p in _f(c, 'title').split(' · ')) p.trim(),
      ];
      final at = parts.indexWhere((p) => p.startsWith('Passport '));
      if (at < 1) continue;
      final passport = parts[at].substring('Passport '.length).trim();
      if (parts[at - 1].isNotEmpty && seen.add(passport.toLowerCase())) {
        pilgrims.add(UmrahPilgrimRow(
            name: parts[at - 1], passport: passport, pnr: pnr));
      }
    }
  }

  final stays = <UmrahStayRow>[];
  final transport = <UmrahTransportRow>[];
  var package = '';
  var adults = 0, children = 0, infants = 0;
  for (final c in live) {
    adults = adults > 0 ? adults : _n(c, 'adults');
    children = children > 0 ? children : _n(c, 'children');
    infants = infants > 0 ? infants : _n(c, 'infants');
    switch (c.kind) {
      case 'hotel':
        final nights = c.startAt != null && c.endAt != null
            ? DateTime(c.endAt!.year, c.endAt!.month, c.endAt!.day)
                .difference(
                    DateTime(c.startAt!.year, c.startAt!.month, c.startAt!.day))
                .inDays
            : 0;
        stays.add(UmrahStayRow(
            hotel: _f(c, 'hotelName').isNotEmpty
                ? _f(c, 'hotelName')
                : c.supplierName,
            city: _f(c, 'city'),
            roomType: _f(c, 'roomType'),
            mealPlan: _f(c, 'mealPlan'),
            confirmNo: c.supplierRef,
            checkIn: c.startAt,
            checkOut: c.endAt,
            nights: nights < 0 ? 0 : nights,
            rooms: _n(c, 'rooms')));
      case 'umrah' || 'hajj':
        package = _f(c, 'packageName');
        var from = c.startAt;
        for (final (city, hotelKey, nightsKey) in const [
          ('Makkah', 'makkahHotel', 'makkahNights'),
          ('Madinah', 'madinahHotel', 'madinahNights'),
        ]) {
          if (_f(c, hotelKey).isEmpty) continue;
          final n = _n(c, nightsKey);
          final out = from == null || n == 0
              ? null
              : from.add(Duration(days: n));
          stays.add(UmrahStayRow(
              hotel: _f(c, hotelKey),
              city: city,
              roomType: _f(c, 'roomCategory'),
              mealPlan: _f(c, 'mealPlan'),
              confirmNo: c.supplierRef,
              checkIn: n == 0 ? null : from,
              checkOut: out,
              nights: n));
          from = out;
        }
        if (_f(c, 'transportIncluded').isNotEmpty &&
            _f(c, 'transportIncluded').toLowerCase() != 'no') {
          transport.add(UmrahTransportRow(
              name: 'Transport included in the package',
              type: _f(c, 'transportIncluded')));
        }
      case 'transport':
        transport.add(UmrahTransportRow(
            name: _f(c, 'route').isNotEmpty ? _f(c, 'route') : 'Transport',
            type: _f(c, 'vehicle'),
            ref: c.supplierRef));
    }
  }

  final outbound = <UmrahFlightRow>[];
  final inbound = <UmrahFlightRow>[];
  for (final c in flights) {
    final from = _f(c, 'from'), to = _f(c, 'to');
    final leg = UmrahFlightRow(
        flight: _f(c, 'flightNo'),
        sector: '$from - $to',
        departs: c.startAt == null ? '' : _clock.format(c.startAt!.toLocal()),
        arrives: _f(c, 'arriveAt'));
    final hasReturn = _f(c, 'returnFlightNo').isNotEmpty || c.endAt != null;
    if (!hasReturn && _saudi(from) && !_saudi(to)) {
      inbound.add(leg);
    } else {
      outbound.add(leg);
    }
    if (hasReturn) {
      inbound.add(UmrahFlightRow(
          flight: _f(c, 'returnFlightNo'),
          sector: '$to - $from',
          departs: c.endAt == null ? '' : _clock.format(c.endAt!.toLocal())));
    }
  }

  // No head count on a service: count the list by what each row says.
  if (adults + children + infants == 0) {
    int of(String g) => b.pilgrims.where((p) => p.ageGroup == g).length;
    adults = of('Adult');
    children = of('Child');
    infants = of('Infant');
    // Names with no age group are counted as adults.
    if (adults + children + infants == 0) adults = pilgrims.length;
  }
  return UmrahVoucherData(
      bookingNumber: b.number,
      customer: b.customerName,
      phone: b.phone,
      package: package,
      adults: adults,
      children: children,
      infants: infants,
      pilgrims: pilgrims,
      stays: stays,
      transport: transport,
      outbound: outbound,
      inbound: inbound,
      extras: extras);
}

pw.Widget _bar(String title) => pw.Container(
      width: double.infinity,
      margin: const pw.EdgeInsets.only(top: 12),
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: const pw.BoxDecoration(
        color: mfNavy,
        border: pw.Border(left: pw.BorderSide(color: _gold, width: 3)),
      ),
      child: pw.Text(title.toUpperCase(),
          style: pw.TextStyle(
              color: PdfColors.white,
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 1.2)),
    );

pw.Widget _table(List<String> headers, List<List<String>> rows,
        {Map<int, pw.TableColumnWidth>? widths, String empty = ''}) =>
    rows.isEmpty
        ? pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
                border: pw.Border.all(color: mfLine, width: 0.5)),
            child: pw.Text(empty,
                style: const pw.TextStyle(fontSize: 8.5, color: mfMuted)))
        : pw.TableHelper.fromTextArray(
            headers: headers,
            data: rows,
            columnWidths: widths,
            headerStyle: pw.TextStyle(
                color: mfNavy, fontSize: 8, fontWeight: pw.FontWeight.bold),
            headerDecoration: const pw.BoxDecoration(
              color: _band,
              border:
                  pw.Border(bottom: pw.BorderSide(color: mfAccent, width: 0.8)),
            ),
            cellStyle: const pw.TextStyle(fontSize: 8.5, color: mfInk),
            oddRowDecoration: const pw.BoxDecoration(color: mfPaper),
            border: pw.TableBorder.all(color: mfLine, width: 0.4),
            cellPadding:
                const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          );

pw.Widget _fact(String label, String value) => pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration:
            pw.BoxDecoration(border: pw.Border.all(color: mfLine, width: 0.4)),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(label.toUpperCase(),
                style: pw.TextStyle(
                    fontSize: 6.5,
                    color: mfBlue,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 0.8)),
            pw.SizedBox(height: 1.5),
            pw.Text(value.isEmpty ? '-' : value,
                style: pw.TextStyle(
                    fontSize: 9.5,
                    color: mfInk,
                    fontWeight: pw.FontWeight.bold)),
          ],
        ),
      ),
    );

pw.Widget _flights(String title, List<UmrahFlightRow> rows) => pw.Expanded(
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _bar(title),
          _table(
            const ['Flight', 'Sector', 'Departure', 'Arrival'],
            [
              for (final r in rows) [r.flight, r.sector, r.departs, r.arrives],
            ],
            empty: 'No flight on this booking.',
          ),
        ],
      ),
    );

Future<pw.MemoryImage?> _urduNotes() async {
  try {
    final data =
        await rootBundle.load('assets/images/umrah_voucher_notes_ur.png');
    return pw.MemoryImage(data.buffer.asUint8List());
  } catch (_) {
    return null;
  }
}

String _date(DateTime? d) => d == null ? '' : _day.format(d.toLocal());

/// The voucher as PDF bytes. [issued] is the date printed on it.
Future<Uint8List> buildUmrahVoucherPdfBytes(UmrahVoucherData v,
    {DateTime? issued, Map<String, dynamic>? docSettings}) async {
  final logo = await mfLogoImage();
  final notes = await _urduNotes();
  final x = v.extras;
  final pdf = pw.Document(theme: await mfDocTheme());
  pdf.addPage(
    pw.MultiPage(
      maxPages: 10000, // owner: unlimited — a long statement/ledger must never die at page 20
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(30),
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      footer: (context) => pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          mfDocFooter(
              note: 'This voucher carries no price. Booking '
                  '${v.bookingNumber}.',
              docSettings: docSettings),
          if (context.pagesCount > 1)
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Text(
                  'Page ${context.pageNumber} of ${context.pagesCount}',
                  style: const pw.TextStyle(fontSize: 7, color: mfMuted)),
            ),
        ],
      ),
      build: (context) => [
        mfDocHeader(
            docType: 'UMRAH VOUCHER',
            number: x.hcnNo.isNotEmpty ? x.hcnNo : v.bookingNumber,
            date: _day.format(issued ?? DateTime.now()),
            logo: logo),
        pw.Container(height: 2, color: _gold),
        pw.SizedBox(height: 10),
        pw.Row(children: [
          _fact('Agent / customer', v.customer),
          _fact('Booking no.', v.bookingNumber),
          _fact('HCN / voucher no.', x.hcnNo),
          _fact('Branch', x.branch),
        ]),
        pw.Row(children: [
          _fact('Saudi company', x.saudiCompany),
          _fact(
              'Package',
              [
                if (v.package.isNotEmpty) v.package,
                if (v.totalPax > 0) '${v.totalPax} pax',
              ].join(' · ')),
          _fact('Group', x.group),
          _fact('Contact', v.phone),
        ]),
        _bar('Pilgrim details'),
        _table(
          const [
            '#', 'Passport no.', 'Mutamer name', 'G', 'Pax', 'Bed', 'Visa',
            'Room', 'PNR' //
          ],
          [
            for (final (i, p) in v.pilgrims.indexed)
              [
                '${i + 1}', p.passport, p.name.toUpperCase(),
                p.gender.isEmpty ? '' : p.gender[0], p.ageGroup, p.bed,
                p.visa, p.room, p.pnr //
              ],
          ],
          widths: const {
            0: pw.FixedColumnWidth(22),
            1: pw.FlexColumnWidth(1.5),
            2: pw.FlexColumnWidth(3.2),
            3: pw.FixedColumnWidth(22),
            4: pw.FlexColumnWidth(0.9),
            5: pw.FixedColumnWidth(30),
            6: pw.FlexColumnWidth(0.9),
            7: pw.FlexColumnWidth(0.8),
            8: pw.FlexColumnWidth(1.2),
          },
          empty: 'No traveller list on this booking yet.',
        ),
        pw.Container(
          width: double.infinity,
          color: _band,
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              for (final (label, n) in [
                ('Adults', v.adults),
                ('Children', v.children),
                ('Infants', v.infants),
                ('Total pax', v.totalPax),
                ('Names listed', v.pilgrims.length),
              ])
                pw.Text('$label: $n',
                    style: pw.TextStyle(
                        fontSize: 8.5,
                        color: mfNavy,
                        fontWeight: pw.FontWeight.bold)),
            ],
          ),
        ),
        _bar('Accommodation details'),
        _table(
          const [
            'Hotel', 'City', 'Room type', 'Rooms', 'Meal plan',
            'Confirm no.', 'Check-in', 'Check-out', 'Nights' //
          ],
          [
            for (final s in v.stays)
              [
                s.hotel, s.city, s.roomType,
                s.rooms > 0 ? '${s.rooms}' : '',
                s.mealPlan, s.confirmNo,
                _date(s.checkIn), _date(s.checkOut),
                s.nights > 0 ? '${s.nights}' : '' //
              ],
          ],
          widths: const {
            0: pw.FlexColumnWidth(2.3),
            1: pw.FlexColumnWidth(1.1),
            2: pw.FlexColumnWidth(1.2),
            3: pw.FixedColumnWidth(34),
            4: pw.FlexColumnWidth(1.1),
            5: pw.FlexColumnWidth(1.3),
            6: pw.FlexColumnWidth(1.4),
            7: pw.FlexColumnWidth(1.4),
            8: pw.FixedColumnWidth(36),
          },
          empty: 'No hotel on this booking.',
        ),
        if (v.totalNights > 0)
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Container(
              margin: const pw.EdgeInsets.only(top: 3),
              padding:
                  const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              color: mfNavy,
              child: pw.Text('Total nights: ${v.totalNights}',
                  style: pw.TextStyle(
                      fontSize: 9,
                      color: PdfColors.white,
                      fontWeight: pw.FontWeight.bold)),
            ),
          ),
        _bar('Transport and services'),
        _table(
          const ['Name', 'Type', 'Reference'],
          [
            for (final t in v.transport) [t.name, t.type, t.ref],
          ],
          empty: 'No transport on this booking.',
        ),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            _flights('Departure to KSA', v.outbound),
            pw.SizedBox(width: 10),
            _flights('Return from KSA', v.inbound),
          ],
        ),
        if (x.remarks.isNotEmpty) ...[
          pw.SizedBox(height: 8),
          pw.Text('Remarks: ${x.remarks}',
              style: const pw.TextStyle(fontSize: 9, color: mfInk)),
        ],
        pw.SizedBox(height: 10),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: pw.BoxDecoration(
            color: _band,
            border: pw.Border.all(color: mfAccent, width: 0.6),
            borderRadius: pw.BorderRadius.circular(4),
          ),
          child: pw.Text(
              'HELP LINE:  0325 7359610    ·    0311 5166057',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                  fontSize: 10,
                  color: mfNavy,
                  fontWeight: pw.FontWeight.bold)),
        ),
        if (notes != null) ...[
          pw.SizedBox(height: 8),
          pw.Inseparable(
            child: pw.Container(
              width: double.infinity,
              height: 150,
              padding: const pw.EdgeInsets.all(6),
              decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: mfLine, width: 0.5)),
              child: pw.Image(notes, fit: pw.BoxFit.contain),
            ),
          ),
        ],
      ],
    ),
  );
  return pdf.save();
}

String umrahVoucherTitle(UmrahVoucherData v) =>
    'Umrah-Voucher-${v.bookingNumber}';

Future<void> downloadUmrahVoucherPdf(UmrahVoucherData v) async =>
    deliverPdf(
        await buildUmrahVoucherPdfBytes(v, docSettings: await mfDocSettings()),
        umrahVoucherTitle(v));

Future<void> previewUmrahVoucherPdf(UmrahVoucherData v) async =>
    previewPdf(
        await buildUmrahVoucherPdfBytes(v, docSettings: await mfDocSettings()),
        umrahVoucherTitle(v));
