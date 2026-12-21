// Owner, 20 Dec evening: agent statement still would not download on
// mobile or laptop, screen stuck / "Page Unresponsive", documents
// had to go to clients. No limit was hit (maxPages already 10000):
// one giant table spanning many pages made the pdf layout
// re-measure every row on every page — 200 detailed entries took
// 60 seconds of frozen screen. Rows now render in small tables of
// 10 and long detail chunks at 4 lines, so build time is linear.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/models/finance_models.dart';

String _detail(int i) => [
      'Invoice MF-INV-$i',
      for (var s = 0; s < 10; s++)
        'Umrah Visa · Traveller $s Muhammad Ahmad · Passport AB${100000 + s} · '
            'Gender Male · DOB 01 Jan 1990 · Calculation SAR 470 per person '
            'x 3 persons = SAR 1,410 at 77 = PKR 108,570',
      'Hotel · Badar Al Maasa Makkah · Double sharing · 4 nights · '
          'Calculation PKR 2,500 per person x 4 persons x 4 nights = PKR 40,000',
    ].join('\n');

Future<(int, int)> _build(int n, {String? saveTo}) async {
  final lines = [
    for (var i = 0; i < n; i++)
      StatementLine(
        date: DateTime(2026, 1, 1).add(Duration(days: i % 350)),
        voucherLabel: 'Invoice',
        ref: 'MF-INV-$i',
        details: _detail(i),
        debit: 656040,
        credit: 0,
        balance: 656040.0 * (i + 1),
      ),
  ];
  final sw = Stopwatch()..start();
  final b = await buildPartyStatementPdfBytes(
    party: const Party(id: 'a1', name: 'Gill Travel', type: 'agent'),
    from: DateTime(2026, 1, 1),
    to: DateTime(2026, 12, 20),
    scopeLabel: 'All services',
    opening: 0,
    aging: const [0, 0, 0, 0],
    lines: lines,
  );
  sw.stop();
  if (saveTo != null) await File(saveTo).writeAsBytes(b);
  return (sw.elapsedMilliseconds, b.length);
}

void main() {
  test('200 detailed entries build fast, real file', () async {
    final (ms, bytes) = await _build(200);
    // ignore: avoid_print
    print('statement 200 detailed: ${ms}ms, $bytes bytes');
    expect(bytes, greaterThan(100000)); // compact layout, 21 Dec
    // Was 60,082ms before the fix on this machine; generous bound so
    // a slow CI box does not flake, tight enough to catch the
    // quadratic table coming back.
    expect(ms, lessThan(25000));
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('sample statement file for the owner', () async {
    final dir = Directory(
        '../statement-download-fix-2026-12-20/samples')
      ..createSync(recursive: true);
    final (ms, bytes) =
        await _build(30, saveTo: '${dir.path}/sample-agent-statement.pdf');
    // ignore: avoid_print
    print('sample 30 detailed: ${ms}ms, $bytes bytes');
    expect(bytes, greaterThan(50000));
  }, timeout: const Timeout(Duration(minutes: 2)));
}
