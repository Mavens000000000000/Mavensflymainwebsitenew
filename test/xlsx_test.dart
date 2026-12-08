/// The Excel export, unzipped and read back.
///
/// A test that only checks "it produced bytes" would have passed on the
/// CSV that started this: the file existed, Excel opened it, and it was
/// unusable. So these open the workbook, pull out the XML, and assert
/// the things that were actually wrong — column widths, one row per
/// row, numbers that are numbers.
library;

import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/xlsx.dart';

/// The exact lead summary from the owner's screenshot. Seven lines,
/// because `_composeMessage()` builds it with `writeln` and that is
/// right for WhatsApp.
const _realSummary = '''FLIGHT INQUIRY — Round Trip
1) Lahore, Pakistan › Jeddah, Saudi Arabia — 01-09-2026
Return: 13-09-2026
Travelers: 1 adult, 0 children, 0 infants — Economy
Preferred airline: Saudia
''';

XlsxSheet _sheet({List<List<String>>? rows}) => XlsxSheet(
      name: 'Leads',
      title: 'MavensFly — Leads & CRM',
      headers: const [
        'Date',
        'Reference',
        'Name',
        'Value (PKR)',
        'Details',
      ],
      types: const [
        XlsxType.date,
        XlsxType.text,
        XlsxType.text,
        XlsxType.number,
        XlsxType.notes,
      ],
      rows: rows ??
          [
            ['24/08/2026', 'MF-REQ-0001', 'Ayesha Khan', '480000',
              _realSummary],
            ['09/01/2026', 'MF-REQ-0002', 'Bilal Ahmed', '9000', ''],
          ],
    );

Map<String, String> _open(XlsxSheet s) {
  final archive = ZipDecoder().decodeBytes(buildXlsx(s));
  return {
    for (final f in archive.files)
      if (f.isFile) f.name: utf8.decode(f.content as List<int>),
  };
}

void main() {
  group('it is a real workbook, not a renamed CSV', () {
    test('every part a reader needs is present', () {
      final parts = _open(_sheet()).keys.toSet();
      expect(
          parts,
          containsAll([
            '[Content_Types].xml',
            '_rels/.rels',
            'xl/workbook.xml',
            'xl/_rels/workbook.xml.rels',
            'xl/styles.xml',
            'xl/worksheets/sheet1.xml',
          ]));
    });

    test('and the zip actually decodes', () {
      // A malformed zip is an "Excel cannot open this file" dialog,
      // which reads as data loss to whoever pressed the button.
      expect(() => ZipDecoder().decodeBytes(buildXlsx(_sheet())),
          returnsNormally);
    });
  });

  group('the defect from the screenshot', () {
    test('a seven-line summary becomes ONE line, and keeps every word',
        () {
      final sheet = _open(_sheet())['xl/worksheets/sheet1.xml']!;
      // No raw newline survives into a cell — that is what made one row
      // five hundred pixels tall.
      expect(sheet, isNot(contains('FLIGHT INQUIRY — Round Trip\n')));
      // But the content is all still there, separated rather than lost.
      expect(sheet, contains('FLIGHT INQUIRY — Round Trip  ·  1) Lahore'));
      expect(sheet, contains('Preferred airline: Saudia'));
      expect(sheet, contains('Return: 13-09-2026'));
    });

    test('flattenCell keeps the words and drops only the breaks', () {
      final flat = flattenCell(_realSummary);
      expect(flat, isNot(contains('\n')));
      for (final word in [
        'FLIGHT',
        'Lahore',
        'Jeddah',
        '01-09-2026',
        'Travelers:',
        'Economy',
        'Saudia',
      ]) {
        expect(flat, contains(word), reason: 'lost "$word"');
      }
    });

    test('every column carries an explicit width', () {
      // The other half of the screenshot: default widths, so eighteen
      // columns looked empty and the nineteenth was off screen.
      final sheet = _open(_sheet())['xl/worksheets/sheet1.xml']!;
      for (var i = 1; i <= 5; i++) {
        expect(sheet, contains('<col min="$i" max="$i" width='),
            reason: 'column $i has no width');
      }
    });

    test('the notes column is wide and the others are not', () {
      final s = _sheet();
      expect(columnWidth(s, 4), greaterThanOrEqualTo(40),
          reason: 'Details should be wide');
      expect(columnWidth(s, 0), lessThan(20),
          reason: 'a date column should not be');
    });

    test('and no column runs to the horizon', () {
      // A single 3,000-character note must not produce a 3,000-wide
      // column — the clamp is what keeps the sheet navigable.
      final s = _sheet(rows: [
        ['24/08/2026', 'x', 'y', '1', 'z' * 3000],
      ]);
      expect(columnWidth(s, 4), lessThanOrEqualTo(90));
    });
  });

  group('numbers are numbers', () {
    test('a value column is written as a number, not text', () {
      final sheet = _open(_sheet())['xl/worksheets/sheet1.xml']!;
      // As CSV text this left-aligned and SUM returned zero, which is
      // how somebody reconciles a month by hand.
      expect(sheet, contains('<v>480000.0</v>'));
      expect(sheet, isNot(contains('<t>480000</t>')));
    });

    test('but a non-numeric value in a number column stays text', () {
      // Losing an "n/a" to make a column tidy is losing data.
      final sheet = _open(_sheet(rows: [
        ['24/08/2026', 'r', 'n', 'n/a', ''],
      ]))['xl/worksheets/sheet1.xml']!;
      expect(sheet, contains('n/a'));
    });

    test('parseNumber tolerates how the console renders money, and '
        'nothing more', () {
      expect(parseNumber('480000'), 480000);
      expect(parseNumber('480,000'), 480000);
      expect(parseNumber('PKR 480,000'), 480000);
      expect(parseNumber('-10000'), -10000);
      expect(parseNumber(''), isNull);
      expect(parseNumber('n/a'), isNull);
      expect(parseNumber('1 adult'), isNull);
      expect(parseNumber('MF-REQ-0001'), isNull);
    });
  });

  group('dates are dates', () {
    test('so they sort chronologically, not alphabetically', () {
      // "09/01/2026" sorts above "24/08/2026" as text; as serials the
      // order is the real one.
      final jan = excelSerialDate('09/01/2026')!;
      final aug = excelSerialDate('24/08/2026')!;
      expect(jan, lessThan(aug));
      expect('09/01/2026'.compareTo('24/08/2026'), lessThan(0));
    });

    test('the epoch matches Excel on real dates', () {
      // Verified against serials any spreadsheet will confirm.
      // Off by one here and every date in every export is a day out,
      // which nobody notices until a ticketing deadline is.
      expect(excelSerialDate('01/01/2000'), 36526);
      expect(excelSerialDate('24/08/2026'), 46258);
      // Excel believes 1900 was a leap year. Counting from 1899-12-30
      // rather than 12-31 is what absorbs that phantom 29 February, and
      // it is why 1 March 1900 lands on 61 exactly as Excel says.
      expect(excelSerialDate('01/03/1900'), 61);
      expect(excelSerialDate('2026-08-24'), excelSerialDate('24/08/2026'));
    });

    test('the shapes the console actually renders all parse', () {
      expect(excelSerialDate('3 Sep 2026'), isNotNull);
      expect(excelSerialDate('2026-09-03'), excelSerialDate('3 Sep 2026'));
    });

    test('and anything else stays text rather than becoming a wrong date',
        () {
      expect(excelSerialDate('soon'), isNull);
      expect(excelSerialDate(''), isNull);
      expect(excelSerialDate('13-09'), isNull);
    });
  });

  // Run with TZ=Asia/Karachi as well as plainly: on a UTC machine the
  // old code passed every one of these, and on a Lahore computer it put
  // each day one day early.
  group('a day is the same day on every computer', () {
    // Whole days from the Excel epoch, with no clock anywhere in it.
    double serial(int y, int m, int d) => DateTime.utc(y, m, d)
        .difference(DateTime.utc(1899, 12, 30))
        .inDays
        .toDouble();

    test('year-month-day text is that day, not the day before', () {
      expect(excelSerialDate('2026-12-01'), 46357);
      expect(excelSerialDate('2026-12-01'), serial(2026, 12, 1));
      expect(excelSerialDate('2026-12-01'), excelSerialDate('01/12/2026'));
      expect(excelSerialDate('2026-12-01'), excelSerialDate('1 Dec 2026'));
    });

    test('the last day of a month and 1 January stay in their own month',
        () {
      // The accountant sums the sheet by month: a first of the month
      // written one day early lands in the month before.
      expect(excelSerialDate('2026-11-30'), serial(2026, 11, 30));
      expect(excelSerialDate('2026-12-31'), serial(2026, 12, 31));
      expect(excelSerialDate('2027-01-01'), serial(2027, 1, 1));
      expect(excelSerialDate('2027-01-01')! - excelSerialDate('2026-12-31')!,
          1);
      expect(excelSerialDate('2028-02-29'), excelSerialDate('29/02/2028'));
    });

    test('a full moment gives the day on this computer\'s clock', () {
      // "1 Dec" picked without an hour on a Lahore computer is stored
      // as 19:00 UTC on 30 Nov. On a Lahore computer this is 1 Dec; on
      // a machine whose clock is UTC the same instant is 30 Nov, and
      // 30 Nov is the right answer there. Never a day cut from the
      // text, and never two days early.
      final stored = DateTime.utc(2026, 11, 30, 19).toLocal();
      final here = serial(stored.year, stored.month, stored.day);
      expect(excelSerialDate('2026-11-30T19:00:00.000Z'), here);
      expect(excelSerialDate('2026-11-30 19:00:00Z'), here);
      expect(excelSerialDate('2026-12-01T00:00:00+05:00'), here);
      if (DateTime(2026, 12, 1).timeZoneOffset == const Duration(hours: 5)) {
        expect(here, serial(2026, 12, 1), reason: 'Lahore clock: 1 Dec');
      }
      if (DateTime(2026, 12, 1).timeZoneOffset == Duration.zero) {
        expect(here, serial(2026, 11, 30), reason: 'UTC clock: 30 Nov');
      }
      // No zone in the text means this computer's own clock already
      // (a desk-made request stores its dates this way).
      expect(excelSerialDate('2026-12-01T00:00:00.000'), serial(2026, 12, 1));
      expect(excelSerialDate('2026-12-01 14:30'), serial(2026, 12, 1));
      expect(excelSerialDate('2026-12-01T23:59:59'), serial(2026, 12, 1));
    });

    test('the two other shapes are untouched', () {
      expect(excelSerialDate('01/12/2026'), 46357);
      expect(excelSerialDate('1-12-2026'), 46357);
      expect(excelSerialDate('1 Dec 2026'), 46357);
      expect(excelSerialDate('1 December 2026'), 46357);
      expect(excelSerialDate('31/12/2026'), serial(2026, 12, 31));
      expect(excelSerialDate('1 Jan 2027'), serial(2027, 1, 1));
    });

    test('a year-month-day that is not a real date stays text', () {
      expect(excelSerialDate('2026-13-01'), isNull);
      expect(excelSerialDate('2026-12-32'), isNull);
      expect(excelSerialDate('2026-02-30'), isNull);
      expect(excelSerialDate('2026-00-10'), isNull);
      expect(excelSerialDate('2026-13-01T10:00:00Z'), isNull);
    });

    test('a time that is not a real time does not move the day', () {
      // Dart does not refuse hour 25, it rolls it into the next day.
      // Such a text is not a moment, so the day is the three numbers.
      expect(excelSerialDate('2026-12-01T25:61'), serial(2026, 12, 1));
      expect(excelSerialDate('2026-12-01 24:00:00'), serial(2026, 12, 1));
      expect(excelSerialDate('2026-12-31T23:59:75'), serial(2026, 12, 31));
      expect(excelSerialDate('2026-12-01T25:61:00Z'), serial(2026, 12, 1));
    });

    test('the Daily Sales workbook carries each sale on its own day', () {
      // Built the way the Excel button of the Daily Sales report does:
      // period keys as year-month-day text, a TOTAL row, no title, and
      // the column types worked out from the headings and the values.
      const headers = ['Date', 'Vouchers', 'Sales PKR'];
      const rows = [
        ['2026-12-01', '1', '250,000'],
        ['2026-12-02', '1', '90,000'],
        ['TOTAL', '2', '340,000'],
      ];
      final types = inferTypes(headers, rows);
      expect(types.first, XlsxType.date);
      final sheet = _open(XlsxSheet(
        name: 'Daily sales',
        title: '',
        headers: headers,
        rows: rows,
        types: types,
      ))['xl/worksheets/sheet1.xml']!;
      String cell(String ref) =>
          RegExp('<c r="$ref"[^>]*>(.*?)</c>').firstMatch(sheet)!.group(1)!;
      // Row 1 is the headings. 46357 is 1 Dec 2026 in any spreadsheet.
      expect(cell('A2'), '<v>46357</v>');
      expect(cell('C2'), '<v>250000.0</v>');
      expect(cell('A3'), '<v>46358</v>');
      expect(cell('C3'), '<v>90000.0</v>');
      expect(cell('A4'), contains('TOTAL'));
    });
  });

  group('the sheet opens ready to work', () {
    test('the header row is frozen', () {
      final sheet = _open(_sheet())['xl/worksheets/sheet1.xml']!;
      expect(sheet, contains('state="frozen"'));
    });

    test('and carries an autofilter over the data', () {
      final sheet = _open(_sheet())['xl/worksheets/sheet1.xml']!;
      // Title on 1, blank on 2, header on 3, two data rows on 4 and 5.
      expect(sheet, contains('<autoFilter ref="A3:E5"/>'));
    });

    test('an empty export has no autofilter rather than a broken one', () {
      // `A3:E2` is backwards and Excel refuses the file.
      final sheet = _open(_sheet(rows: []))['xl/worksheets/sheet1.xml']!;
      expect(sheet, isNot(contains('autoFilter')));
    });
  });

  group('things that make Excel refuse the file outright', () {
    test('a control character in a customer note is stripped', () {
      // One stray 0x0B and the whole workbook will not open, which
      // reads as "the export is broken", not "one cell had a vertical
      // tab in it".
      final sheet = _open(_sheet(rows: [
        ['24/08/2026', 'r', 'AyeshaKhan', '1', ''],
      ]))['xl/worksheets/sheet1.xml']!;
      expect(sheet, isNot(contains('')));
      expect(sheet, contains('Ayesha Khan'));
    });

    test('XML metacharacters in a name are escaped, not emitted raw', () {
      final sheet = _open(_sheet(rows: [
        ['24/08/2026', 'r', 'A & B <Travel>', '1', ''],
      ]))['xl/worksheets/sheet1.xml']!;
      expect(sheet, contains('A &amp; B &lt;Travel&gt;'));
    });

    test('a sheet name is trimmed to 31 characters and loses the '
        'characters Excel bans', () {
      expect(safeSheetName('Leads/2026:Q3'), 'Leads 2026 Q3');
      expect(safeSheetName('x' * 40).length, 31);
      expect(safeSheetName('  '), 'Sheet1');
    });
  });

  test('column letters run past Z', () {
    expect(columnLetter(0), 'A');
    expect(columnLetter(25), 'Z');
    expect(columnLetter(26), 'AA');
    expect(columnLetter(27), 'AB');
    expect(columnLetter(51), 'AZ');
    expect(columnLetter(52), 'BA');
  });
}
