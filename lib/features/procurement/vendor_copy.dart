/// The "Copy for vendor sheets" text, as a FUNCTION so the PII rule on
/// it is testable: this string goes straight into a supplier's sheet by
/// hand, so it must obey exactly the invariant the automated fan-out
/// obeys — no customer name, phone, or email, ever. The unit test
/// poisons a request with identity values and asserts none of them can
/// reach the output; a future edit that adds one breaks the build.
library;

import 'package:intl/intl.dart';

import '../../data/models/hotel_procurement.dart';

final _d = DateFormat('yyyy-MM-dd');

String vendorCopyText(HotelRequest r) {
  // Operational fields only. r.customerName / r.phone / r.email are
  // deliberately not referenced anywhere in this function — that
  // absence IS the security property, and the test enforces it.
  return '${r.number}\t${r.hotelName.isEmpty ? r.city : r.hotelName}'
      '\t${_d.format(r.checkIn)}'
      '\t${_d.format(r.checkOut)}'
      '\t${r.rooms}\t${r.adults + r.children}'
      '\t${r.mealPlan}\t${r.notes}';
}
