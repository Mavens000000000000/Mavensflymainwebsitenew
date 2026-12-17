import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/invoice_travel_details.dart';
import 'package:mavensfly/features/admin/service_rate_picker.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/pricing_basis.dart';
import 'package:mavensfly/features/admin/traveller_invoice.dart';

void main() {
  num? t(String basis, num rate, Map<String, int> q) =>
      priceTotal(rate, pricingBasis(basis), q);

  test('per room per night: rate x rooms x nights', () {
    expect(t('roomNight', 100, {'rooms': 1, 'nights': 6}), 600);
    expect(t('roomNight', 100, {'rooms': 2, 'nights': 6}), 1200);
    expect(t('roomNight', 100, {'rooms': 3, 'nights': 10}), 3000);
  });
  test('the other bases', () {
    expect(t('personNight', 55.5, {'persons': 4, 'nights': 3}), 666);
    expect(t('person', 185000, {'persons': 7}), 1295000);
    expect(t('vehicle', 450, {'vehicles': 3}), 1350);
    expect(t('day', 300, {'days': 5}), 1500);
    expect(t('vehicleDay', 300, {'vehicles': 2, 'days': 5}), 3000);
    expect(t('room', 900, {'rooms': 2}), 1800);
    expect(t('night', 250, {'nights': 4}), 1000);
    expect(t('total', 318, const {}), 318);
  });
  test('no binary fraction survives', () {
    expect(t('roomNight', 0.1, {'rooms': 3, 'nights': 1}), 0.3);
    expect(t('person', 33.33, {'persons': 3}), 99.99);
  });
  test('a missing quantity is refused, never taken as 1', () {
    expect(t('roomNight', 100, {'rooms': 2}), isNull);
    expect(t('roomNight', 100, {'rooms': 0, 'nights': 6}), isNull);
  });
  test('nights are check-out minus check-in', () {
    expect(nightsOf(DateTime(2026, 12, 6, 14), DateTime(2026, 12, 11, 11)), 5);
    expect(nightsOf(DateTime(2026, 12, 6), DateTime(2026, 12, 12)), 6);
    expect(nightsOf(DateTime(2026, 12, 6), DateTime(2026, 12, 6)), 0);
    expect(nightsOf(DateTime(2026, 12, 6), DateTime(2026, 12, 5)), 0);
  });
  test('the form quantities: nights, people, inclusive days', () {
    final c = pricingCounts(
        start: DateTime(2026, 12, 6),
        end: DateTime(2026, 12, 12),
        fields: {'rooms': '2', 'adults': '3', 'children': '1'});
    expect(c['rooms'], 2);
    expect(c['nights'], 6);
    expect(c['persons'], 4);
    expect(c['days'], 7);
  });
  test('the breakdown reads as the sum', () {
    expect(
        priceBreakdown(100, pricingBasis('roomNight'),
            {'rooms': 2, 'nights': 6}, 'SAR'),
        '100 × 2 rooms × 6 nights = SAR 1200');
  });

  ConfirmedBooking booking(Map<String, dynamic> fields, num sellPkr) =>
      ConfirmedBooking(
          number: 'MF-BKG-1',
          customerName: 'Gill Travel',
          components: [
            BookingComponent(
                id: 'c1',
                kind: 'hotel',
                startAt: DateTime.utc(2026, 12, 6),
                endAt: DateTime.utc(2026, 12, 12),
                sellPkr: sellPkr,
                fields: fields),
          ]);

  test('booking to invoice in SAR: rate and quantity, same total', () {
    final line = bookingInvoiceLines(booking({
      'sellCurrency': 'SAR', 'sellFx': '1200', 'sellRate': '77',
      'sellBasis_basis': 'roomNight', 'sellBasis_rate': '100',
      'sellBasis_rooms': '2', 'sellBasis_nights': '6', 'sellBasis_qty': '12',
      'sellBasis_calc': '100 × 2 rooms × 6 nights = SAR 1200',
    }, 92400)).single;
    expect(line.qty, 12);
    expect(line.unitFx, 100);
    expect(line.unitPkr, 7700);
    expect(line.qty * line.unitFx, 1200);
    expect(line.qty * line.unitPkr, 92400);
    expect(line.title, contains('2 rooms × 6 nights'));
  });
  test('booking to invoice in PKR, and a plain total stays one line of 1',
      () {
    final worked = bookingInvoiceLines(booking({
      'sellBasis_basis': 'roomNight', 'sellBasis_rate': '8500',
      'sellBasis_rooms': '3', 'sellBasis_nights': '10', 'sellBasis_qty': '30',
    }, 255000)).single;
    expect(worked.qty * worked.unitPkr, 255000);
    final plain = bookingInvoiceLines(booking(const {}, 318)).single;
    expect(plain.qty, 1);
    expect(plain.unitPkr, 318);
  });

  test('a picked service rate is multiplied the way its basis says', () {
    // The owner's case: SAR 100 per room per night, 2 rooms, 6 nights.
    const r = PickedRate(
        title: 'Kiswa Towers · Makkah · Quad',
        tab: 'hotel',
        basisText: 'Per Room Per Night',
        rate: 100,
        currency: 'SAR');
    expect(r.basis.id, 'roomNight');
    expect(priceTotal(r.rate, r.basis, {'rooms': 2, 'nights': 6}), 1200);
    expect(priceQuantity(r.basis, {'rooms': 2, 'nights': 6}), 12);
    // A hotel "Per Person" rate is per person per night, as the
    // quotation works it out.
    expect(rateBasisId('hotel', 'Per Person'), 'personNight');
    expect(rateBasisId('hotel', 'Per Room'), 'roomNight');
    expect(rateBasisId('transport', 'Per Vehicle'), 'vehicle');
    expect(rateBasisId('transport', 'Per Person'), 'person');
    expect(rateBasisId('ziyarat', 'Per vehicle per day'), 'vehicleDay');
    expect(rateBasisId('visa', ''), 'person');
    expect(rateBasisId('umrah', 'Per Group'), 'group');
  });

  test('invoice travel details keep only what was typed', () {
    final t = travelDraft(const {});
    t['hotels']!.add({'city': 'Makkah', 'hotel': ' Kiswa ', 'rooms': ''});
    t['hotels']!.add({});
    t['flights']!.add({'flightNo': 'PK741'});
    final saved = cleanTravel(t);
    expect(saved.keys, ['hotels', 'flights']);
    expect(saved['hotels'], [
      {'city': 'Makkah', 'hotel': 'Kiswa'}
    ]);
    expect(travelDraft(saved)['hotels']!.single['hotel'], 'Kiswa');
    expect(travelDraft(saved)['transport'], isEmpty);
  });
}
