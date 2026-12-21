// Plan step 4 (owner, 21 Dec; decision D18): when a PDF job fails,
// staff read "Could not build the PDF." and a plain reason, never the
// raw error. On 20 Dec the owner asked to "show the real reason", so a
// short reason stays, in brackets, when no plain cause fits. The whole
// technical error goes to the console log; the 30-minute wait
// (pdfJobLimit) and the iPhone "Your file is ready" sheet are unchanged.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/pdf_deliver.dart';
import 'package:pdf/pdf.dart';

const _head = 'Could not build the PDF.';

class _Silent {}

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
