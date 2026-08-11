import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/vendor_urls.dart';

/// The two vendor URLs look alike and do different jobs; a swap breaks
/// sync silently. These pin the validators to the failure modes people
/// actually produce: swapping, /dev, pasted query strings, whitespace.
void main() {
  const sheet =
      'https://docs.google.com/spreadsheets/d/1AbC-xyz_123/edit#gid=0';
  const exec =
      'https://script.google.com/macros/s/AKfycb-Xyz_123/exec';
  const dev = 'https://script.google.com/macros/s/AKfycb-Xyz_123/dev';

  group('the sheet field', () {
    test('accepts a real sheet link', () {
      expect(sheetUrlError(sheet), isNull);
    });
    test('accepts empty — the field is optional', () {
      expect(sheetUrlError(''), isNull);
    });
    test('REJECTS the exec URL, and says where it belongs', () {
      expect(sheetUrlError(exec), contains('endpoint'));
    });
    test('rejects a /dev URL too', () {
      expect(sheetUrlError(dev), isNotNull);
    });
    test('rejects something that is neither', () {
      expect(sheetUrlError('https://example.com/sheet'), isNotNull);
    });
    test('tolerates surrounding whitespace', () {
      expect(sheetUrlError('  $sheet  '), isNull);
    });
  });

  group('the endpoint field', () {
    test('accepts a real /exec URL', () {
      expect(endpointUrlError(exec), isNull);
    });
    test('REJECTS the sheet link, and says where it belongs', () {
      expect(endpointUrlError(sheet), contains('field above'));
    });
    test('/dev is called out as the test deployment', () {
      expect(endpointUrlError(dev), contains('/dev'));
    });
    test('a pasted ?query is normalised away, not rejected', () {
      expect(endpointUrlError('$exec?usp=sharing'), isNull);
      expect(normalizeVendorUrl('$exec?usp=sharing'), exec);
    });
    test('tolerates surrounding whitespace', () {
      expect(endpointUrlError('  $exec '), isNull);
    });
    test('rejects a bare script.google.com link with no /exec', () {
      expect(
          endpointUrlError('https://script.google.com/macros/s/AKf'),
          isNotNull);
    });
  });

  group('the per-service column hint', () {
    test('no services → neutral line, matching the hears-everything rule',
        () {
      expect(columnsHintFor({}), contains('every request'));
    });
    test('hotels get room type and meal plan', () {
      expect(columnsHintFor({'hotel'}), contains('Meal plan'));
    });
    test('air tickets never mention meal plans', () {
      final hint = columnsHintFor({'flight'});
      expect(hint, contains('Fare'));
      expect(hint.contains('Meal'), isFalse);
    });
    test('multiple services → the neutral line, not a guess', () {
      expect(columnsHintFor({'hotel', 'flight'}), contains('vary'));
    });
  });
}
