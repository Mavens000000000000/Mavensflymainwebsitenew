// The hotel papers a customer is handed: the invoice made from a
// booking carries the whole stay and the sum, for a rate per room per
// night and for adults, children and infants priced apart.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/invoice_pdf.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/traveller_invoice.dart';

const _stay = {
  'hotelName': 'Swissotel Makkah',
  'city': 'Makkah',
  'country': 'Saudi Arabia',
  'roomType': 'Quad, Haram view',
  'rooms': '2',
  'adults': '3',
  'children': '1',
  'infants': '1',
  'mealPlan': 'Breakfast',
  'cancellationPolicy': 'Free cancellation until 15 Dec 2026.',
  'travellers': 'Tariq Mahmood\nAyesha Tariq\nBilal Tariq\nSara Tariq\nHamza Tariq',
  'specialRequests': 'High floor, adjoining rooms',
};

BookingComponent _hotel(String id, num sell, Map<String, String> price) =>
    BookingComponent(
        id: id,
        kind: 'hotel',
        supplierRef: 'HCN-778899',
        startAt: DateTime(2026, 12, 20, 16),
        endAt: DateTime(2026, 12, 25, 12),
        sellPkr: sell,
        fields: {..._stay, ...price});

void main() {
  final roomNight = _hotel('h1', 562500, const {
    'sellCurrency': 'SAR', 'sellFx': '7500', 'sellRate': '75',
    'sellBasis_basis': 'roomNight', 'sellBasis_rate': '750',
    'sellBasis_rooms': '2', 'sellBasis_nights': '5', 'sellBasis_qty': '10',
    'sellBasis_calc': 'SAR 750 × 2 rooms × 5 nights = SAR 7,500',
  });
  final byAge = _hotel('h2', 290000, const {
    'sellBasis_basis': 'paxType',
    'sellBasis_adults': '3', 'sellBasis_rateAdult': '80000',
    'sellBasis_children': '1', 'sellBasis_rateChild': '50000',
    'sellBasis_infants': '1', 'sellBasis_rateInfant': '0',
  });
  final lump = _hotel('h3', 400000, const {});

  String facts(InvoiceItem i) =>
      i.details.map((d) => '${d.label}: ${d.value}').join('\n');

  test('per room per night: the stay, the guests and the sum', () {
    final l = bookingInvoiceLines(ConfirmedBooking(
        number: 'BK-1', customerName: 'Tariq', components: [roomNight]));
    expect(l, hasLength(1));
    expect(l.single.qty, 10);
    expect(l.single.unitPkr, 56250);
    final f = facts(l.single);
    for (final want in [
      'Hotel: Swissotel Makkah', 'City: Makkah', 'Room type: Quad, Haram view',
      'Rooms: 2', 'Meal plan: Breakfast', 'Check-in: 20 Dec 2026',
      'Check-out: 25 Dec 2026', 'Nights: 5',
      '3 adults, 1 child, 1 infant (5 in all)',
      'Hotel confirmation number: HCN-778899', 'Tariq Mahmood',
      'Calculation: SAR 750 × 2 rooms × 5 nights = SAR 7,500',
      'Rate of exchange: SAR 1 = PKR 75',
    ]) {
      expect(f, contains(want));
    }
  });

  test('by age: adults, children and infants on their own lines', () {
    final l = bookingInvoiceLines(ConfirmedBooking(
        number: 'BK-1', customerName: 'Tariq', components: [byAge]));
    expect([for (final i in l) (i.qty, i.unitPkr)],
        [(3, 80000), (1, 50000), (1, 0)]);
    expect(facts(l.first), contains('Nights: 5'));
    expect(facts(l.first), contains(
        'Calculation: 3 adults × PKR 80,000 + 1 child × PKR 50,000 + '
        '1 infant × PKR 0 = PKR 290,000'));
  });

  test('one amount for the stay says what it covers, and divides nothing',
      () {
    final l = bookingInvoiceLines(ConfirmedBooking(
        number: 'BK-1', customerName: 'Tariq', components: [lump]));
    expect(l.single.qty, 1);
    expect(l.single.unitPkr, 400000);
    expect(facts(l.single), contains(
        'Calculation: PKR 400,000 for the whole stay: 2 rooms × 5 nights'));
  });

  test('the invoice PDF prints', () async {
    final inv = InvoiceDoc(
        number: 'MF-INV-2026-0099',
        customerName: 'Tariq Mahmood',
        phone: '+92 300 1234567',
        dept: 'hotels',
        bookingNumber: 'BK-1',
        items: bookingInvoiceLines(ConfirmedBooking(
            number: 'BK-1',
            customerName: 'Tariq',
            components: [roomNight, byAge, lump])));
    final bytes = await buildInvoicePdfBytes(inv,
        bankDetails: const {}, docSettings: const {});
    expect(bytes.length, greaterThan(1000));
    final out = Platform.environment['PDF_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
  });
}
