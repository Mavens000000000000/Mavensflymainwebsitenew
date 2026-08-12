// The PII invariant on the one MANUAL path into a vendor sheet.
//
// The automated fan-out is triple-guarded (builder test, server gate,
// Gateway refusal). "Copy for vendor sheets" bypasses all three — an
// operator pastes its output straight into a supplier's sheet — so it
// carries the same rule under its own test: a request drenched in
// customer identity must produce a copy text containing none of it.
import 'package:flutter_test/flutter_test.dart';

import 'package:mavensfly/data/models/hotel_procurement.dart';
import 'package:mavensfly/features/procurement/vendor_copy.dart';

void main() {
  test('vendor copy text can never carry customer identity', () {
    final r = HotelRequest(
      number: 'MF-REQ-20260812-9999',
      customerName: 'POISON NAME',
      phone: '03174398143',
      email: 'poison@example.com',
      city: 'Makkah',
      hotelName: 'Swissotel',
      checkIn: DateTime(2026, 9, 1),
      checkOut: DateTime(2026, 9, 5),
      rooms: 2,
      adults: 4,
      mealPlan: 'BB',
      notes: 'Near Haram please',
    );
    final text = vendorCopyText(r);
    expect(text.contains('POISON'), isFalse,
        reason: 'customer name reached the vendor copy text');
    expect(text.contains('03174398143'), isFalse,
        reason: 'customer phone reached the vendor copy text');
    expect(text.contains('poison@example.com'), isFalse,
        reason: 'customer email reached the vendor copy text');
    // And the operational payload is intact — the guard must not have
    // been satisfied by emptiness.
    expect(text.contains('MF-REQ-20260812-9999'), isTrue);
    expect(text.contains('Swissotel'), isTrue);
    expect(text.contains('2026-09-01'), isTrue);
  });
}
