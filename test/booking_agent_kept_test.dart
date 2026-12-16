import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';

void main() {
  test('a copy of an agent booking is still the agent\'s', () {
    const b = ConfirmedBooking(
        number: 'MF-BKG-1', partyType: 'b2b', agentId: 'AG1');
    final c = b.copyWith(notes: 'changed');
    expect(c.partyType, 'b2b');
    expect(c.agentId, 'AG1');
    expect(c.toMap()['agentId'], 'AG1');
  });
}
