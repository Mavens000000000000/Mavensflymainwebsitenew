// Plan step 4 (owner, 21 Dec; decision D18): when a PDF job fails,
// staff read "Could not build the PDF." and a plain reason, never the
// raw error. On 20 Dec the owner asked to "show the real reason", so a
// short reason stays, in brackets, when no plain cause fits. The whole
// technical error goes to the console log; the 30-minute wait
// (pdfJobLimit) and the iPhone "Your file is ready" sheet are unchanged.
// A fault in the program itself (a null value, a wrong type, a list
// index) is no reason staff can act on: its words stay in the log and
// the message ends "Please try again." (review R1-PDF-01, 21 Dec).
import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/pdf_deliver.dart';
import 'package:pdf/pdf.dart';

const _head = 'Could not build the PDF.';

class _Silent {}

class _Late {
  late final String field;
}

/// A browser error that reaches Dart as itself, not as a Dart Error.
class _BrowserError {
  const _BrowserError(this.text);
  final String text;
  @override
  String toString() => text;
}

/// What [fault] throws, caught the way runPdfGuarded catches it.
Object _thrown(Object? Function() fault) {
  try {
    fault();
  } catch (e) {
    return e;
  }
  throw StateError('nothing was thrown');
}

String? _none() => null;

void main() {
  test('too many pages: a shorter date range', () {
    expect(
        pdfFailureMessage(const PdfTooBigPageException(
            'This widget created more than 10000 pages. This may be an '
            'issue in the widget or the document. See https://pub.dev/'
            'documentation/pdf/latest/widgets/MultiPage-class.html')),
        '$_head It is too long for one file: choose a shorter date range '
        'and try again.');
  });

  test('one row taller than a page: shorten its details', () {
    expect(
        pdfFailureMessage(const PdfException(
            "Widget won't fit into the page as its height (1204.5) exceed "
            'a page height (760.0). You probably need a SpanningWidget or '
            'use a single page layout')),
        '$_head One entry is too long for a page: shorten its details and '
        'try again.');
  });

  test('the job limit: press the button again', () {
    expect(
        pdfFailureMessage(
            TimeoutException('Future not completed', pdfJobLimit)),
        '$_head It took too long: press the button again.');
  });

  test('a font or picture that did not load', () {
    const fontOrPicture = '$_head A font or picture could not be loaded: '
        'check the connection and try again.';
    expect(
        pdfFailureMessage(FlutterError(
            'Unable to load asset: "assets/google_fonts/Nunito-Regular.ttf".\n'
            'The asset does not exist or has empty data.')),
        fontOrPicture);
    expect(pdfFailureMessage(Exception('Invalid image data')), fontOrPicture);
    expect(pdfFailureMessage(StateError('no fonts')), fontOrPicture);
  });

  test('no connection', () {
    expect(
        pdfFailureMessage(Exception('ClientException: Failed to fetch, '
            'uri=https://api.example.test/admin/statement')),
        '$_head The server could not be reached: check the connection and '
        'try again.');
  });

  test('anything else: "Please try again." and the short reason', () {
    expect(pdfFailureMessage(Exception('boom')),
        '$_head Please try again. (boom)');
    expect(pdfFailureMessage(StateError('The document came out empty.')),
        '$_head Please try again. (The document came out empty)');
    expect(
        pdfFailureMessage(PlatformException(
            code: 'no-printer', message: 'Printing is not available')),
        '$_head Please try again. (Printing is not available)');
    expect(pdfFailureMessage(PlatformException(code: 'no-printer')),
        '$_head Please try again. (no-printer)');
    expect(pdfFailureMessage(const FormatException('Unexpected character', 'ab', 1)),
        '$_head Please try again. (Unexpected character (at character 2))');
    expect(
        pdfFailureMessage(FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
            message: 'The caller does not have permission to execute the '
                'specified operation.')),
        '$_head Please try again. (The caller does not have permission to '
        'execute the specified operation)');
  });

  test('a fault in the program: "Please try again." and no brackets', () {
    final faults = <String, Object>{
      'null check': _thrown(() => _none()!),
      'bad cast': _thrown(() => _none() as String),
      'list index': _thrown(() => const [1, 2][5]),
      'no such method': _thrown(() => (_none() as dynamic).foo()),
      'late field': _thrown(() => _Late().field),
      'json': _thrown(() => jsonEncode(Object())),
      'argument': ArgumentError.value(-1, 'count', 'must be positive'),
      'unsupported': UnsupportedError('Platform._operatingSystem'),
      'unimplemented': UnimplementedError('not yet'),
      'changed while listed': ConcurrentModificationError(const <int>[]),
      'assertion': AssertionError('rows must be sorted'),
      // The same faults as text: a browser's own TypeError, or a fault
      // passed on inside an Exception.
      'browser': const _BrowserError(
          "TypeError: Cannot read properties of null (reading 'length')"),
      'null check, passed on':
          Exception('Null check operator used on a null value'),
      'cast, passed on': Exception(
          "type 'Null' is not a subtype of type 'String' in type cast"),
      'method, passed on':
          Exception("NoSuchMethodError: The method 'foo' was called on null."),
      'late field, passed on': Exception(
          "LateInitializationError: Field 'field' has not been initialized."),
    };
    for (final MapEntry(key: name, value: fault) in faults.entries) {
      final message = pdfFailureMessage(fault);
      expect(message, '$_head Please try again.', reason: name);
      expect(message, isNot(contains('(')), reason: name);
    }
  });

  test('a 50,000-character line is read in well under a second', () {
    // A dump on one line once took seconds (21 s for 20,000 characters
    // of "x."), and the console froze meanwhile.
    for (final line in ['x.' * 25000, 'a/' * 25000, 'a${',' * 49999}']) {
      final clock = Stopwatch()..start();
      final message = pdfFailureMessage(Exception(line));
      clock.stop();
      expect(line.length, 50000);
      expect(clock.elapsed, lessThan(const Duration(seconds: 1)),
          reason: line.substring(0, 6));
      expect(message, startsWith('$_head '));
      expect(message.length, lessThan(140));
    }
  });

  test('no type name, stack line, path or web address; 80 characters at most',
      () {
    final raw = Exception(
        'Could not read /home/runner/work/app/lib/core/utils/export/'
        'statement_pdf.dart from https://example.test/x?y=1 or '
        'C:\\Users\\a\\b.txt or dart:core/list.dart because the row '
        '${'is very long ' * 20}\n'
        '#0      main (file:///home/runner/work/app/test/x.dart:1:1)');
    final why = pdfFailureReason(raw);
    expect(why.length, lessThanOrEqualTo(80));
    expect(why, endsWith('…'));
    expect(why, startsWith('Could not read'));
    for (final bad in ['Exception', '/', '\\', 'http', 'dart:', '#0', '.dart']) {
      expect(why, isNot(contains(bad)), reason: bad);
    }
    expect(pdfFailureMessage(raw), '$_head Please try again. ($why)');
  });

  test('a thrown object with nothing to say: only "Please try again."', () {
    expect(pdfFailureMessage(Exception()), '$_head Please try again.');
    expect(pdfFailureMessage(_Silent()), '$_head Please try again.');
    expect(pdfFailureMessage(StateError('')), '$_head Please try again.');
  });

  test('every message starts with the plain sentence', () {
    for (final e in <Object>[
      Exception('boom'),
      StateError('no fonts'),
      TimeoutException('t'),
      const PdfTooBigPageException('more than 20 pages'),
      _Silent(),
    ]) {
      expect(pdfFailureMessage(e), startsWith('$_head '));
    }
  });

  test('the owner\'s 30-minute wait is kept', () {
    expect(pdfJobLimit, const Duration(minutes: 30));
  });
}
