// The peek beside the Booking CRM list says when a booking travels in
// words. It used to print the bare count: "1 days", "0 days", "-3 days".
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/admin_booking_crm.dart';

void main() {
  test('no travel date is a dash', () {
    expect(travelsLabel(null), '—');
  });

  test('the three days around today have their own words', () {
    expect(travelsLabel(0), 'today');
    expect(travelsLabel(1), 'tomorrow');
    expect(travelsLabel(-1), 'yesterday');
  });

  test('further days are counted, ahead and behind', () {
    expect(travelsLabel(2), 'in 2 days');
    expect(travelsLabel(40), 'in 40 days');
    expect(travelsLabel(-2), '2 days ago');
    expect(travelsLabel(-365), '365 days ago');
  });

  test('nothing ever reads "1 days" or shows a minus sign', () {
    for (var d = -400; d <= 400; d++) {
      final said = travelsLabel(d);
      expect(RegExp(r'(^|\D)1 days').hasMatch(said), isFalse, reason: said);
      expect(said.contains('-'), isFalse, reason: said);
    }
  });
}
