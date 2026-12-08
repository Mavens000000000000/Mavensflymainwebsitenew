// The two bell events of the operations boards, console side.
//
// The server raises them (functions/board-alerts.js); the console's copy
// of the catalogue is what the admin matrix and a person's own
// preferences are drawn from. Both are in-app only: the boards ring the
// bell and nothing else, unless the owner widens them one day. They sit
// directly after `booking.voucher`, in the same place as in
// functions/notify-events.js (tool/rules/notifyevents.test.mjs pins the
// order of the two lists against each other).
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/notify_events.dart';

void main() {
  final ids = [for (final e in kNotifyEvents) e.id];

  test('both events sit right after booking.voucher', () {
    final at = ids.indexOf('booking.voucher');
    expect(at, isNonNegative);
    expect(ids.sublist(at + 1, at + 3),
        ['transfer.noDriver', 'stay.unmarked']);
    expect(ids.where((id) => id == 'transfer.noDriver').length, 1);
    expect(ids.where((id) => id == 'stay.unmarked').length, 1);
  });

  test('a trip starting soon with no driver: high, in-app only', () {
    final e = notifyEventById('transfer.noDriver')!;
    expect(e.label, 'Trip starting soon with no driver');
    expect(e.group, 'Bookings');
    expect(e.priority, 'high');
    expect(e.audience, 'department');
    expect(e.channels, ['inApp']);
    expect(e.about.trim(), isNotEmpty);
    expect(notifyPriority('transfer.noDriver'), 'high');
  });

  test('a stay not marked on its day: normal, in-app only', () {
    final e = notifyEventById('stay.unmarked')!;
    expect(e.label, 'Stay not marked on its day');
    expect(e.group, 'Bookings');
    expect(e.priority, 'normal');
    expect(e.audience, 'department');
    expect(e.channels, ['inApp']);
    expect(e.about.trim(), isNotEmpty);
    expect(notifyPriority('stay.unmarked'), 'normal');
  });

  test('by default only the bell rings for either', () {
    for (final id in ['transfer.noDriver', 'stay.unmarked']) {
      expect(notifyChannelLive(id, 'inApp'), isTrue, reason: id);
      for (final channel in ['whatsapp', 'push', 'email']) {
        expect(notifyChannelLive(id, channel), isFalse,
            reason: '$id: $channel');
      }
    }
  });

  test('they are listed under Bookings on the admin screen', () {
    final bookings = notifyEventGroups()
        .firstWhere((g) => g.group == 'Bookings')
        .events
        .map((e) => e.id)
        .toList();
    final at = bookings.indexOf('booking.voucher');
    expect(bookings.sublist(at + 1, at + 3),
        ['transfer.noDriver', 'stay.unmarked']);
  });
}
