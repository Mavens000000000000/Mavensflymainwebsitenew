// Travellers Ticket print layout (owner, 26 Dec): 123 rows and 25
// ticked columns squeezed onto one landscape page broke every cell
// word by word over 32 pages. A wide table now prints in readable
// column panels, first columns repeated, nothing dropped.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/exporter.dart';
import 'package:mavensfly/core/utils/export/pdf_columns.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

const _headers = [
  'Row', 'Entry status', 'Passenger name', 'Ticket number', 'Sectors',
  'Travel date', 'PNR', 'Airline', 'Passport number', 'Return date',
  'Agent', 'Refund reason', 'Note', 'Agent / customer',
  'Fare (PKR)', 'Taxes (PKR)', 'Cost (PKR)', 'Selling (PKR)',
  'Margin (PKR)', 'Refund from airline (PKR)',
  'Refund to customer (PKR)', 'Vendor', 'Reason for not posting',
  'Posting status', 'Invoice', 'Posting reference', 'Manual notes',
];

List<List<String>> _rows(int n) => [
      for (var i = 1; i <= n; i++)
        [
          '$i', 'Issued', 'SAMPLE TRAVELLER $i MR', '6734004226${590 + i}',
          'LHE-JED-LHE', '2026-01-05', '', '', '', '', '',
          '',
          'Vendor statement invoice 001-278089; statement date used as '
              'travel date',
          '', '97985', '62131', '160116', '', '', '', '',
          'Sample Aviation Services (Pvt) Ltd',
          'Agent not selected. Not Posted to Agent. Selling pending. '
              'Account missing',
          'Not Allocated', '', '', '',
        ],
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('27 columns split into readable panels, none dropped', () {
    final wide = paperLetters(pw.Document(), null);
    final page = PdfPageFormat.a4.landscape.width - 56;
    final panels =
        pdfColumnPanels(_headers, _rows(123), page: page, wide: wide);
    expect(panels.length, greaterThan(1));
    // Every column appears; later panels repeat row/status/name.
    final seen = panels.expand((p) => p).toSet();
    expect(seen, {for (var i = 0; i < _headers.length; i++) i});
    for (final p in panels.skip(1)) {
      expect(p.take(3), [0, 1, 2]);
    }
    // Each panel fits at a readable scale — no ribbon columns.
    for (final p in panels) {
      final c = pdfColumns(
        [for (final i in p) _headers[i]],
        [
          for (final r in _rows(123))
            [for (final i in p) r[i]],
        ],
        page: page,
        wide: wide,
      );
      expect(c.scale, greaterThanOrEqualTo(0.9), reason: '$p');
      expect(c.widths.every((w) => w >= 26), isTrue, reason: '$p');
    }
  });

  test('a narrow report stays one panel, exactly as before', () {
    final wide = paperLetters(pw.Document(), null);
    final page = PdfPageFormat.a4.landscape.width - 56;
    final panels = pdfColumnPanels(
      const ['Date', 'Ref', 'Party', 'Amount'],
      const [
        ['22 Dec 26', 'SV-1', 'Sample Agency', '244,749']
      ],
      page: page,
      wide: wide,
    );
    expect(panels, [
      [0, 1, 2, 3]
    ]);
  });

  test('123-row sample PDF builds and is written for the owner proof',
      () async {
    final bytes = await buildExportPdfBytes(
        'Travellers — Ticket', _headers, _rows(123),
        note: '123 rows shown (filtered view)');
    expect(bytes.length, greaterThan(10000));
    final out = File('build/travellers-ticket-sample.pdf');
    await out.parent.create(recursive: true);
    await out.writeAsBytes(bytes);
  });
}
