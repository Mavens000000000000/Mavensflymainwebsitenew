// The owner, 22 Dec: "no PDF, no Excel sheet, nothing downloads from the
// console. It goes into the downloads tab but at the end it stops." The
// console's part of a download is the hand-over: a blob: address and a
// link clicked for the browser. These guards pin the one recipe every
// file now uses (pdf_open_web.dart): the address is kept for minutes, the
// link is in the document when it is clicked, no other file makes or
// frees an address of its own, and no screen claims a file was saved
// before the browser took it (a page cannot know that).
//
// A widget test cannot run the browser half, so the recipe is read from
// the source, the way test/booking_lens_test.dart reads the CRM wiring.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final web =
      File('lib/core/utils/export/pdf_open_web.dart').readAsStringSync();
  final csvWeb =
      File('lib/core/utils/export/csv_download_web.dart').readAsStringSync();
  final csvStub =
      File('lib/core/utils/export/csv_download_stub.dart').readAsStringSync();
  final deliver =
      File('lib/core/utils/export/pdf_deliver.dart').readAsStringSync();

  test('one place makes and frees a file address, kept at least 5 minutes',
      () {
    expect('createObjectURL'.allMatches(web).length, 1);
    expect('revokeObjectURL'.allMatches(web).length, 1);
    expect(
        RegExp(r'Future\.delayed\(\s*kBlobKeepAlive\s*,[^;]*revokeObjectURL')
            .hasMatch(web),
        isTrue);
    final m = RegExp(r'kBlobKeepAlive\s*=\s*Duration\(minutes:\s*(\d+)\)')
        .firstMatch(web);
    expect(m, isNotNull);
    expect(int.parse(m!.group(1)!), greaterThanOrEqualTo(5));
  });

  test('the download link is in the document when it is clicked', () {
    expect('.click()'.allMatches(web).length, 1);
    final append = web.indexOf('document.body?.append(');
    expect(append, greaterThan(0));
    expect(append, lessThan(web.indexOf('.click()')));
  });

  test('the CSV/XLSX helpers hold no browser code of their own', () {
    for (final src in [csvWeb, csvStub]) {
      expect(src.contains('revokeObjectURL'), isFalse);
      expect(src.contains('createObjectURL'), isFalse);
      expect(src.contains('HTMLAnchorElement'), isFalse);
      expect(src.contains('package:web'), isFalse);
      expect(src.contains('UnsupportedError'), isFalse);
      expect(src.contains('fileHandOver.download('), isTrue);
    }
    expect(deliver.contains('fileHandOver.download(bytes, name, _pdf)'),
        isTrue);
  });

  test('the browser and VM spreadsheet helpers share one body', () {
    // The VM tests run the stub; the browser runs the web file. Only the
    // header comment (which names the other file) may differ, so what
    // the tests prove is what the browser gets.
    String body(String src) => src.substring(src.indexOf('library;'));
    expect(body(csvWeb), body(csvStub));
    expect(body(csvWeb).length, greaterThan(200));
  });

  test('nowhere else in lib/ hands a file to the browser by itself', () {
    for (final f
        in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.endsWith('pdf_open_web.dart')) {
        continue;
      }
      final s = f.readAsStringSync();
      for (final word in [
        'createObjectURL',
        'revokeObjectURL',
        'HTMLAnchorElement'
      ]) {
        expect(s.contains(word), isFalse, reason: '$word in ${f.path}');
      }
    }
  });

  test('no screen claims a file was saved before the browser took it', () {
    // "is downloaded" is not in the list: file_viewer.dart describes, in a
    // comment, a picture that is downloaded instead of shown.
    final claim = RegExp(
        r'''Saved [^']*to your downloads|saved to your downloads'''
        r'''|(is|are) in your downloads|["']Exported |been downloaded'''
        r'''|saved to [Dd]ownloads''');
    for (final f
        in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final s = f.readAsStringSync();
      expect(claim.hasMatch(s), isFalse, reason: 'false claim in ${f.path}');
    }
  });
}
