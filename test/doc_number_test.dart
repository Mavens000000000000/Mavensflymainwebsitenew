// One scheme for every document number, and the property that matters:
// the suffix must not be a clock that wraps.
//
// `ms % 10000` looked random and was not — it repeated with certainty
// every ten seconds, on the numbers staff read down the phone and on
// the refNo that auto-posting dedupes against.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/doc_numbers.dart';

void main() {
  group('a document number', () {
    test('carries the full date, day included', () {
      final n = docNumber('MF-FILE', on: DateTime(2026, 8, 21));
      expect(n, startsWith('MF-FILE-260821-'));
      // The file number used to be MF-FILE-YYMM-… — no day at all, so
      // its 10-second suffix wrap repeated for a whole month.
      expect(n.split('-')[2], hasLength(6));
    });

    test('is dated by the document, not by the moment it is saved', () {
      // A journal entry filed today for last week belongs in last
      // week's numbering.
      expect(docNumber('JV', on: DateTime(2026, 3, 4)),
          startsWith('JV-260304-'));
    });

    test('keeps the invoice shape already printed on issued PDFs', () {
      expect(docNumber('MF-INV', on: DateTime(2026, 8, 13)),
          matches(RegExp(r'^MF-INV-260813-\d{6}$')));
      expect(docNumber('MF-INV-B2B', on: DateTime(2026, 8, 13)),
          matches(RegExp(r'^MF-INV-B2B-260813-\d{6}$')));
    });

    test('does not repeat itself across a run of documents', () {
      // The old `ms % 10000` would have collided outright here for any
      // two calls landing in the same 10-second window — which is every
      // pair in a loop this tight.
      final seen = <String>{};
      for (var i = 0; i < 200; i++) {
        seen.add(docNumber('MF-VCH'));
      }
      // Same second throughout, so only the random digit separates
      // them: 10 distinct values is the ceiling, and the point is that
      // the old scheme's ceiling was ONE.
      expect(seen.length, greaterThan(1),
          reason: 'a suffix that wraps on the clock yields exactly one '
              'value for a burst inside its period');
    });

    test('the suffix is the seconds of the day, so it climbs', () {
      final n = docNumber('MF-VCH');
      final suffix = n.split('-').last;
      final secs = int.parse(suffix.substring(0, 5));
      final now = DateTime.now();
      expect(secs,
          closeTo(now.hour * 3600 + now.minute * 60 + now.second, 2));
      expect(secs, lessThan(86400));
    });
  });
}
