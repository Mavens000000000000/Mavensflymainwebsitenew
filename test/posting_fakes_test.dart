// The made-up servers behind the console's tests answer as the real one does.
//
// Most tests of the Posting Center speak to a server written for them. Here
// each of the three is given what the real one was given (the requests of
// tool/rules/fixtures/posting-wire.json, which the server's own routes
// answered), and has to say the same, in the same words, but for what only a
// real one can know: its ids, its invoice numbers, the word a check is known
// by, and the minute it was asked.
//
// Every guest, hotel, account and price is made up.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'support/fake_full_import_server.dart';
import 'support/fake_import_server.dart' show hotelCheckAnswer, hotelScreenRows;
import 'support/posting_wire.dart';

/// Where [made] and [real] differ, one line a place; the lists of a file's
/// rows are gone through row by row.
List<String> _apart(Object? made, Object? real, [String at = '']) {
  if (made is Map && real is Map) {
    return [
      for (final k in {...made.keys, ...real.keys})
        if (!_own.contains(k))
          if (!made.containsKey(k))
            '$at/$k: only the real one says it: ${jsonEncode(real[k])}'
          else if (!real.containsKey(k))
            '$at/$k: only the made-up one says it: ${jsonEncode(made[k])}'
          else
            ..._apart(made[k], real[k], '$at/$k'),
    ];
  }
  if (made is List && real is List && made.length == real.length) {
    return [
      for (final (i, x) in made.indexed) ..._apart(x, real[i], '$at/$i'),
    ];
  }
  return jsonEncode(made) == jsonEncode(real)
      ? const []
      : ['$at: made up ${jsonEncode(made)}, real ${jsonEncode(real)}'];
}

/// What only the real server can know.
const _own = {'digest', 'id', 'invoice', 'ref', 'batch', 'at'};

void main() {
  group("the CEO's import", () {
    final steps = [
      for (final s in PostingWire.stepsOf('ceo'))
        if (s['post'] == '/admin/posting/full-import') s,
    ];
    final server = FakeFullImportServer()
      ..stored['Traveller Six'] = (state: 'imported', invoice: '',
          by: 'Hotel Desk', account: 'Test Travels Two', day: '22 Dec')
      ..stored['Traveller Seven'] = (state: 'posted',
          invoice: 'MF-INV-20261222-0001', by: 'Hotel Desk',
          account: 'Test Tours One', day: '22 Dec')
      ..stored['Guest Aside'] = (state: 'rejected', invoice: '',
          by: 'Hotel Desk', account: '', day: '22 Dec');

    test('the file has a check, a refusal, a posting and an import', () {
      expect([for (final s in steps) '${(s['body'] as Json)['mode']} ${s['status']}'].toSet(),
          {'check 200', 'post 409', 'post 200', 'import 200'});
    });

    for (final (i, s) in steps.indexed) {
      final body = s['body'] as Json, answer = s['answer'] as Json;
      test('$i. ${body['mode']} of ${body['source']}: ${s['status']}', () {
        // The rate of the day moved before the first press.
        if (body['mode'] != 'check') server.daily = {'SAR': 78};
        final made = jsonDecode(jsonEncode(s['status'] == 200 &&
                body['mode'] != 'check'
            ? server.store(server.answer(body), post: body['mode'] == 'post')
            : server.answer(body)));
        expect(_apart(made, answer['check'] ?? answer), isEmpty);
      });
    }
  });
}
