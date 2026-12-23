// Lists and reports on paper (audit 29, accounts-E5, accounts-E6 and
// costing-E12): an amount stood on two lines ('1,215,' over '730'), a
// department ran downwards letter by letter, and the Cash Book cut the
// voucher's words after its widest column, the date.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/pdf_columns.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

final _wide = paperLetters(pw.Document(), null);
final _landscape = PdfPageFormat.a4.landscape.width - 56;

/// What prints in column [i], in the letters of the paper: no figure, date
/// or code is wider than its column, and no single word either.
void _nothingBreaks(PdfColumns c, List<String> headers,
    List<List<String>> rows, double page) {
  expect(c.widths.fold<double>(0, (a, b) => a + b), lessThanOrEqualTo(page + .1));
  const beside = 12.0; // the room left and right of a cell
  for (var i = 0; i < headers.length; i++) {
    final room = c.widths[i] / c.scale - beside;
    for (final w in headers[i].split(' ')) {
      expect(_wide(w, bold: true) * 9, lessThanOrEqualTo(room), reason: w);
    }
    for (final r in rows) {
      final whole = c.words.contains(i) ? r[i].split(' ') : [r[i]];
      for (final w in whole) {
        expect(_wide(w) * 8.5, lessThanOrEqualTo(room),
            reason: '${headers[i]}: $w');
      }
    }
  }
}

void main() {
  test('the Voucher Register: every figure, date and number on one line', () {
    const headers = [
      'Date', 'Ref', 'Type', 'Party', 'Debit', 'Credit', 'Amount PKR',
      'Dept', 'Description', 'Status', //
    ];
    const rows = [
      [
        '12 Dec 26', 'SV-20261212-0007', 'Sales Invoice', 'Sample Agency One',
        'Accounts receivable', 'Umrah sales', '1,215,730', 'umrah',
        'Umrah visa · Test Traveller One · Passport ZZ1000001 and nine more '
            'travellers of the group that leaves on 5 January 2027',
        '',
      ],
      [
        '22 Dec 26', 'BP-20261222-0112', 'Vendor Payment', 'Sample Visa Desk',
        'Accounts payable', 'Sample Bank current account', '244,749.50',
        'visas', 'Part payment of the December bills', 'AWAITING APPROVAL',
      ],
    ];
    final c = pdfColumns(headers, rows, page: _landscape, wide: _wide);
    expect(c.figures, {6});
    expect(c.words, containsAll([3, 4, 5, 8, 9]));
    expect(c.words.intersection({0, 1, 6}), isEmpty);
    _nothingBreaks(c, headers, rows, _landscape);
    // The description has the most to say and gets the most room.
    expect(c.widths[8], c.widths.reduce((a, b) => a > b ? a : b));
  });

  test('Invoices & Receipts, nineteen columns: smaller letters, none broken',
      () {
    const headers = [
      'Number', 'Kind', 'B2B/B2C', 'Name', 'Agency', 'Phone', 'Email',
      'Dept', 'Category', 'Subtotal', 'Discount', 'Service charges', 'Tax',
      'Total', 'Paid', 'Balance', 'Status', 'Created', 'Paid on', //
    ];
    const rows = [
      [
        'MF-INV-20261222-0007', 'invoice', 'B2B', 'Test Traveller One',
        'Sample Agency One', '03001234567', '', 'Umrah & Hajj', 'Umrah',
        '1215730', '15000', '5000', '0', '1205730', '1000000', '205730',
        'partial', '22 Dec 2026', '22 Dec 2026',
      ],
    ];
    final c = pdfColumns(headers, rows, page: _landscape, wide: _wide);
    expect(c.scale, lessThan(1));
    expect(c.figures, {9, 10, 11, 12, 13, 14, 15},
        reason: 'a phone is no amount');
    _nothingBreaks(c, headers, rows, _landscape);
  });

  test('a report keeps its amounts apart and gives the words the rest', () {
    final page = PdfPageFormat.a4.width - 60;
    const headers = ['DATE', 'ACCOUNT', 'VOUCHER', 'IN', 'OUT'];
    const rows = [
      [
        '22 Dec 2026', 'Sample Bank',
        'BP-20261222-0112 · Vendor Payment — Part payment of the December '
            'bills by online transfer, reference ZZ-4471',
        '', '244,750',
      ],
      ['', '', '', '1,215,730', '244,750'],
    ];
    final c =
        pdfColumns(headers, rows, page: page, wide: _wide, figure: 92);
    expect(c.scale, 1);
    expect(c.widths[3], closeTo(92, .1));
    expect(c.widths[4], closeTo(92, .1));
    expect(c.words, {1, 2});
    expect(c.widths[2], greaterThan(c.widths[0] * 2),
        reason: 'the date was the widest column of the Cash Book');
    _nothingBreaks(c, headers, rows, page);
  });

  test('an empty list still has its columns', () {
    final c = pdfColumns(const ['Item', 'Amount'], const [],
        page: _landscape, wide: _wide);
    expect(c.widths, hasLength(2));
    expect(c.widths.every((w) => w > 0), isTrue);
    expect(c.scale, 1);
  });
}
