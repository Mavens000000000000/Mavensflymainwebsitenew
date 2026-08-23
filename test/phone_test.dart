/// The two numbers that were live on production, and everything around
/// them.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/phone.dart';

void main() {
  group('the two numbers found on production', () {
    test('03174398143 is fixed, not refused and not stored raw', () {
      // Sohaib's mobile. Pakistani local format — looks completely
      // normal, and Twilio cannot deliver to it.
      final c = checkPhone('03174398143');
      expect(c.isValid, isTrue);
      expect(c.e164, '+923174398143');
      expect(c.wasNormalised, isTrue,
          reason: 'the UI has to be able to say "saved as +92…" rather '
              'than silently rewriting what somebody typed');
    });

    test('6546546545 is refused, and never given a country', () {
      // Typed into a booking. The server\'s own normalizePhone would
      // have made this "+6546546545" — long enough to pass its length
      // check, and a number in no country on earth.
      final c = checkPhone('6546546545');
      expect(c.isValid, isFalse);
      expect(c.e164, isEmpty);
      expect(c.problem, contains('country code'));
      expect(phoneToStore('6546546545'), isEmpty,
          reason: 'storing it raw is what made it look valid for weeks');
    });
  });

  group('Pakistani numbers, however they are written', () {
    test('the four shapes this office actually types', () {
      for (final raw in [
        '03001234567',
        '0300 1234567',
        '0300-123-4567',
        '+92 300 1234567',
      ]) {
        expect(checkPhone(raw).e164, '+923001234567', reason: raw);
      }
    });

    test('a leading zero dropped by a spreadsheet still works', () {
      expect(checkPhone('3001234567').e164, '+923001234567');
    });

    test('0092 is the same as +92', () {
      expect(checkPhone('00923001234567').e164, '+923001234567');
    });

    test('a landline in local format is not guessed at', () {
      // 042 is Lahore, but 042XXXXXXX is not a mobile shape and this
      // function will not invent a country for it.
      expect(checkPhone('0421234567').isValid, isFalse);
    });
  });

  group('international numbers must carry their own country', () {
    test('a full international number passes untouched', () {
      final c = checkPhone('+442071234567');
      expect(c.e164, '+442071234567');
      expect(c.wasNormalised, isFalse);
    });

    test('punctuation and spaces are not the number', () {
      expect(checkPhone('+1 (415) 555-2671').e164, '+14155552671');
    });

    test('too short and too long are both refused', () {
      expect(checkPhone('+1234567').isValid, isFalse);
      expect(checkPhone('+1234567890123456').isValid, isFalse);
    });

    test('a country code cannot begin with zero', () {
      final c = checkPhone('+0123456789');
      expect(c.isValid, isFalse);
      expect(c.problem, contains('0'));
    });
  });

  group('empty is not an error, and not a number either', () {
    test('blank is neither valid nor a complaint', () {
      for (final raw in ['', '   ']) {
        final c = checkPhone(raw);
        expect(c.isEmpty, isTrue, reason: '"$raw"');
        expect(c.isValid, isFalse);
        expect(c.problem, isEmpty);
      }
      expect(phoneFieldError(''), isNull);
    });

    test('but a required field says so', () {
      expect(phoneFieldError('', required: true), isNotNull);
    });

    test('letters are a complaint, not silence', () {
      expect(checkPhone('call me').problem, isNotEmpty);
    });
  });

  test('whatever comes out can be fed back in unchanged', () {
    // The property that matters: storing then re-checking must be a
    // no-op, or an edit-and-save cycle would keep rewriting the field.
    for (final raw in [
      '03174398143',
      '+92 300 1234567',
      '00923001234567',
      '+442071234567',
    ]) {
      final once = phoneToStore(raw);
      expect(phoneToStore(once), once, reason: raw);
      expect(checkPhone(once).wasNormalised, isFalse, reason: raw);
    }
  });
}
