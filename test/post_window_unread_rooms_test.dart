// The sheet says "2 rooms" where a number belongs: nobody knows how many
// rooms the stay has, so it waits in the Post window like one without a
// rate, a total price included, until somebody types them (review of
// 22 December; the server keeps the words and says so in the row's reasons).
//
// Every guest, hotel and account is made up.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/service_posting.dart';

import 'support/fake_posting_server.dart';
import 'support/post_window.dart';

/// The row as the server lists it: 4 nights, [rooms] rooms, 4 guests.
PostingRow _stay(String id, {int rooms = 2, String said = ''}) =>
    PostingRow.fromJson({
      'id': id,
      'line': int.parse(id),
      'state': 'imported',
      'source': 'hotel-group.xlsx',
      'agentId': 'AG1',
      'agentName': kTestAccounts['AG1'],
      'fields': {
        'name': 'Test Guest $id',
        'hotel': 'Sample Tower Makkah',
        'checkIn': '2027-01-10',
        'checkOut': '2027-01-14',
        'rooms': rooms,
        'guests': 4,
      },
      'reasons': [
        if (said.isNotEmpty) 'Rooms "$said" is not a whole number',
        'Rate required',
      ],
    });

void main() {
  const said = 'Rooms "2 rooms" is not a whole number (use the pencil)';

  for (final basis in ['Total for the stay', 'Per room per night']) {
    testWidgets('held at a price ${basis.toLowerCase()}, and said once',
        (t) async {
      final w = await PostWindow.open(
          t, [_stay('1', rooms: 0, said: '2 rooms'), _stay('2')],
          asGiven: true, correct: (_) async => null);
      await w.header(rate: 470, basis: basis);
      await w.tap('post-apply-all');
      expect(w.say('post-why-1'), said);
      expect(w.has('post-as-total-1'), isFalse,
          reason: 'a total does not say how many rooms there are');
      expect(w.has('post-why-2'), isFalse);
      expect(w.button, 'Post the 1 ready');
      await w.tap('post-confirm');
      expect(w.server.posts.single.ids, ['2']);
    });
  }

  testWidgets('typed with the pencil, it is ready', (t) async {
    final w = await PostWindow.open(t, [_stay('1', rooms: 0, said: '2 rooms')],
        asGiven: true, correct: (_) async => _stay('1', rooms: 2));
    await w.header(rate: 470, basis: 'Per room per night');
    await w.tap('post-apply-all');
    expect(w.say('post-why-1'), said);
    await w.tap('post-correct-1');
    expect(w.has('post-why-1'), isFalse);
    // SAR 470 × 2 rooms × 4 nights = SAR 3,760, at 77 = PKR 289,520.
    expect(w.say('post-total'), 'PKR 289,520');
  });

  testWidgets('a stay without any word about rooms posts as before, at a total',
      (t) async {
    final w = await PostWindow.open(t, [_stay('1', rooms: 0)], asGiven: true);
    await w.header(rate: 470, basis: 'Total for the stay');
    await w.tap('post-apply-all');
    expect(w.has('post-why-1'), isFalse);
    expect(w.locked, isFalse);
    expect(find.textContaining('not a whole number'), findsNothing);
  });
}
