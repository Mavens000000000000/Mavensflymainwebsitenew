import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_wiring.dart';

void main() {
  test('the hotel confirmation number prints on voucher and quotation', () {
    final h = HotelLine(
        city: 'Makkah', hotel: 'Swissotel', roomType: 'Double', rooms: 1,
        pax: 2, checkIn: DateTime(2027, 1, 10), checkOut: DateTime(2027, 1, 15),
        rateSar: 600, confirmationNo: 'HCN-778899');
    final v = buildVoucherSections(
        hotels: [h], visas: const [], transport: const [],
        services: const [], roe: 75);
    expect(v.first.lines.first.detail, contains('HCN HCN-778899'));
    final q = buildQuotationSections(
        hotels: [h], visas: const [], transport: const [],
        services: const [], roe: 75);
    expect(q.first.lines.first.facts.any((f) => f.$2 == 'HCN-778899'), isTrue);
    expect(h.copyWith(rooms: 2).confirmationNo, 'HCN-778899');
  });
}
