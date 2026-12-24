// Each service's quotation PDF: cards for hotels, flights and tours,
// highlight chips, and nothing lost when there are too many lines.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_samples.dart';
import 'package:mavensfly/features/admin/quotation/document/document_wiring.dart';
import 'package:mavensfly/features/admin/quotation/document/document_pdf.dart';

QuotationDocument _with(QuotationDocument d, List<DocumentSection> sections,
        String title) =>
    QuotationDocument(
      theme: d.theme,
      language: d.language,
      company: d.company,
      isSample: d.isSample,
      quotationNo: d.quotationNo,
      clientType: d.clientType,
      status: d.status,
      documentTitle: title,
      customer: d.customer,
      contact: d.contact,
      whatsapp: d.whatsapp,
      email: d.email,
      nationality: d.nationality,
      city: d.city,
      adults: d.adults,
      children: d.children,
      infants: d.infants,
      takeOff: d.takeOff,
      returnDate: d.returnDate,
      preparedBy: d.preparedBy,
      generatedDate: d.generatedDate,
      validUntil: d.validUntil,
      remarks: d.remarks,
      agentOrAgency: d.agentOrAgency,
      agentCode: d.agentCode,
      quotationType: d.quotationType,
      sections: sections,
      pricing: d.pricing,
      terms: d.terms,
      included: d.included,
      excluded: d.excluded,
      journeyTitle: d.journeyTitle,
      journeyRoute: d.journeyRoute,
    );

HotelLine _hotel(String city, String name, int day, int nights) => HotelLine(
    city: city,
    hotel: name,
    stars: '5 Star',
    metersFromHaram: '300m',
    roomType: 'Quad',
    rooms: 1,
    checkIn: DateTime(2027, 2, day),
    checkOut: DateTime(2027, 2, day + nights),
    rateSar: 450);

ServiceLine _svc(String name, String route, {int qty = 20}) => ServiceLine(
    service: name,
    route: route,
    travelClass: 'Economy',
    date: DateTime(2027, 2, 10),
    qty: qty,
    rate: 185000,
    currency: 'PKR');

List<DocumentSection> _sections(QuotationType t,
        {List<HotelLine> hotels = const [], List<ServiceLine> services = const []}) =>
    buildQuotationSections(
        hotels: hotels,
        visas: const [],
        transport: const [],
        services: services,
        roe: 75,
        type: t);

void main() {
  test('hotels are cards with the nights of each city on top', () {
    final s = _sections(QuotationType.umrahFullPackage, hotels: [
      _hotel('Makkah', 'Swissotel', 10, 5),
      _hotel('Madinah', 'Pullman Zamzam', 15, 4),
    ]).single;
    expect(s.layout, 'cards');
    expect(s.highlights,
        ['MAKKAH · 5 NIGHTS', 'MADINAH · 4 NIGHTS', '9 NIGHTS TOTAL']);
    expect(s.lines.first.facts.map((f) => f.$1),
        ['CHECK-IN', 'CHECK-OUT', 'NIGHTS', 'ROOM']);
    expect(s.lines.first.facts[2].$2, '5');
    // One city: no total chip.
    expect(
        _sections(QuotationType.hotel, hotels: [_hotel('Makkah', 'X', 10, 3)])
            .single
            .highlights,
        ['MAKKAH · 3 NIGHTS']);
  });

  test('a night counts once, however many rooms the group sleeps in', () {
    // A double, a triple and a quad for the same five nights in Makkah and
    // the same four in Madinah said "15 NIGHTS", "12 NIGHTS", "27 TOTAL".
    final s = _sections(QuotationType.umrahFullPackage, hotels: [
      for (var room = 0; room < 3; room++) ...[
        _hotel('Makkah', 'Swissotel', 10, 5),
        _hotel('Madinah', 'Pullman Zamzam', 15, 4),
      ],
    ]).single;
    expect(s.highlights,
        ['MAKKAH · 5 NIGHTS', 'MADINAH · 4 NIGHTS', '9 NIGHTS TOTAL']);
    expect(s.lines, hasLength(6));
    // Two hotels one after the other in one city add up; a night they share
    // does not.
    expect(
        _sections(QuotationType.hotel, hotels: [
          _hotel('Makkah', 'X', 10, 3),
          _hotel('makkah ', 'Y', 12, 4),
        ]).single.highlights,
        ['MAKKAH · 6 NIGHTS']);
  });

  test('flights lead with the sector; a group says so; tours are cards', () {
    final g = _sections(QuotationType.groupTicket,
        services: [_svc('PIA group', 'LHE-JED-LHE')]).single;
    expect(g.layout, 'flightCards');
    expect(g.highlights, ['20 SEATS', 'GROUP FARE']);
    expect(g.footnotes.single, contains('tickets are issued'));
    expect(g.lines.single.facts.map((f) => f.$1),
        ['DEPARTURE', 'CLASS', 'SEATS', 'FARE / SEAT']);
    expect(g.lines.single.facts.last.$2, 'PKR 185000');
    final a = _sections(QuotationType.airTicket,
        services: [_svc('Saudia', 'LHE-JED', qty: 2)]).single;
    expect(a.highlights, ['2 SEATS']);
    final t = _sections(QuotationType.tourPackage,
        services: [_svc('Istanbul 5 days', 'Istanbul', qty: 4)]).single;
    expect(t.layout, 'cards');
    expect(t.lines.single.facts.first.$1, 'START DATE');
    // Other services keep the table.
    expect(
        _sections(QuotationType.umrahFullPackage,
            services: [_svc('Ziyarat', '')]).single.layout,
        'table');
  });

  test('every service renders, in English and Urdu, with all its lines',
      () async {
    final out = Directory('build/service_pdfs')..createSync(recursive: true);
    final cases = <String, List<DocumentSection>>{
      'umrah': _sections(QuotationType.umrahFullPackage, hotels: [
        _hotel('Makkah', 'Swissotel', 10, 5),
        _hotel('Madinah', 'Pullman Zamzam', 15, 4),
      ], services: [_svc('Ziyarat', 'Makkah', qty: 4)]),
      'hajj': _sections(QuotationType.hajjPackage, hotels: [
        _hotel('Makkah', 'Hilton Suites', 10, 12),
        _hotel('Madinah', 'Anwar Al Madinah', 22, 8),
      ], services: [_svc('Hajj package', 'LHE-JED', qty: 2)]),
      'ticket': _sections(QuotationType.airTicket,
          services: [_svc('Saudia', 'LHE-JED-LHE', qty: 2)]),
      'group': _sections(QuotationType.groupTicket, services: [
        _svc('PIA group', 'LHE-JED-LHE'),
        _svc('Saudia group', 'ISB-MED-ISB', qty: 15),
      ]),
      'tour': _sections(QuotationType.tourPackage,
          services: [_svc('Istanbul 5 days', 'Istanbul', qty: 4)]),
      // More than three lines: the table, so nothing is pushed off the page.
      'many': _sections(QuotationType.groupTicket, services: [
        for (var i = 1; i <= 6; i++) _svc('Group $i', 'LHE-JED-LHE'),
      ]),
    };
    for (final lang in [DocumentLanguage.english, DocumentLanguage.urdu]) {
      for (final c in cases.entries) {
        final doc = _with(samplePremiumQuotation(language: lang), c.value,
            '${c.key.toUpperCase()} QUOTATION');
        final bytes = await renderQuotationPdf(doc);
        expect(bytes.length, greaterThan(8000), reason: c.key);
        File('${out.path}/${c.key}-${lang.name}.pdf').writeAsBytesSync(bytes);
      }
    }
  });
}
