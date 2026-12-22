/// Reading every tab of a workbook, with its name and in the workbook's
/// own order: the CEO's Full detail import has a tab for each service.
library;

import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/xlsx.dart';
import 'package:mavensfly/core/utils/export/xlsx_read.dart';

import 'support/excel_workbook.dart';

XlsxSheet _tab(String name, List<List<String>> rows) => XlsxSheet(
    name: name,
    headers: const ['Guest name', 'Check-in', 'Selling rate'],
    types: const [XlsxType.text, XlsxType.date, XlsxType.plain],
    rows: rows);

void main() {
  group('a workbook this app wrote itself', () {
    test('every tab comes back with its name, in order, cell for cell', () {
      final bytes = buildXlsxBook([
        _tab('Visa', [
          ['Traveller One', '2027-01-10', '45000'],
        ]),
        _tab('Umrah & Hajj', [
          ['Traveller <Two>', '2027-02-03', '470.5'],
          ['Traveller Three', '', ''],
        ]),
        _tab('Tour', const []),
      ]);
      final tabs = readXlsxTabs(bytes);
      expect([for (final t in tabs) t.name], ['Visa', 'Umrah & Hajj', 'Tour']);
      expect(tabs.any((t) => t.hidden), isFalse);
      expect(tabs[1].rows, [
        ['Guest name', 'Check-in', 'Selling rate'],
        ['Traveller <Two>', '2027-02-03', '470.5'],
        ['Traveller Three', '', ''],
      ]);
      expect(tabs[1].rowNumbers, [1, 2, 3]);
      expect(tabs[2].rows, hasLength(1));
      // The basic import still reads the first tab, days as Excel's
      // numbers, as it always did.
      expect(readXlsxRows(bytes).last, ['Traveller One', '46397', '45000.0']);
    });

    test('a workbook of one tab is written as it always was', () {
      final parts = {
        for (final f in ZipDecoder()
            .decodeBytes(buildXlsx(_tab('Rates', const [])))
            .files)
          f.name: String.fromCharCodes(f.content),
      };
      expect(parts.keys, [
        '[Content_Types].xml', '_rels/.rels', 'xl/workbook.xml',
        'xl/_rels/workbook.xml.rels', 'xl/styles.xml',
        'xl/worksheets/sheet1.xml', //
      ]);
      expect(parts['xl/workbook.xml'],
          contains('<sheets><sheet name="Rates" sheetId="1" r:id="rId1"/></sheets>'));
      expect(parts['xl/_rels/workbook.xml.rels'],
          contains('Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles"'));
    });

    test('two tabs never carry one name: Excel would not open the file', () {
      expect(tabNames(['Hotel', 'hotel', 'Hotel', 'A/B', '']),
          ['Hotel', 'hotel (2)', 'Hotel (3)', 'A B', 'Sheet1']);
      final long = tabNames(['x' * 40, 'x' * 40]);
      expect(long.first, 'x' * 31);
      expect(long.last, '${'x' * 27} (2)');
    });

    test('an amount keeps its paisa on paper, and a figure to type over '
        'has no format of its own', () {
      final xml = String.fromCharCodes(ZipDecoder()
          .decodeBytes(buildXlsx(const XlsxSheet(
              name: 'x',
              headers: ['Total', 'Rate'],
              types: [XlsxType.money, XlsxType.plain],
              rows: [
                ['PKR 289,520.50', '470.5'],
                ['n/a', ''],
              ])))
          .findFile('xl/worksheets/sheet1.xml')!
          .content);
      expect(xml, contains('<c r="A2" s="6"><v>289520.5</v></c>'));
      expect(xml, contains('<c r="B2" s="0"><v>470.5</v></c>'));
      expect(xml, contains('n/a'));
    });
  });

  group('a workbook as Excel writes it', () {
    final tabs = readXlsxTabs(excelWorkbook());
    XlsxTab tab(String name) => tabs.firstWhere((t) => t.name == name);

    test('names and order are the workbook\'s, not the file numbers\'', () {
      expect([for (final t in tabs) t.name],
          ['Visa', 'Hotel', 'Old rates', 'Umrah & Hajj']);
      // The basic import takes sheet1.xml, as before.
      expect(readXlsxRows(excelWorkbook()).first.first, 'Guest name');
    });

    test('a hidden tab is named and marked; a chart is no tab', () {
      expect([for (final t in tabs) if (t.hidden) t.name], ['Old rates']);
      expect(tabs.any((t) => t.name == 'Chart1'), isFalse);
      expect(tab('Umrah & Hajj').rows, isEmpty);
    });

    test('words, days, times and figures read as they are seen', () {
      expect(tab('Hotel').rows, [
        ['Guest name', 'Hotel', 'Check-in', 'Check-out', 'Selling rate',
          'Selling ROE', 'Description'],
        ['Traveller One', 'Sample Tower & Suites', '2027-01-10', '2027-01-14',
          '470.5', '76.9', 'Family group\nLate arrival'],
        ['Traveller Two', '', '2027-01-10 14:30', '', '517.55', '#DIV/0!',
          'Total 517.55'],
      ]);
      expect(tab('Visa').rows, [
        ['Passenger name', 'Time'],
        ['Traveller Two', '14:30', for (var i = 2; i < 27; i++) '',
          '6071234567890'],
      ]);
    });

    test('an empty row is left out, and the others keep their numbers', () {
      expect(tab('Hotel').rowNumbers, [1, 2, 5]);
      expect(tab('Visa').rowNumbers, [3, 4]);
    });

    test('days are right in a file that counts them from 1904', () {
      final hotel =
          readXlsxTabs(excelWorkbook(from1904: true)).firstWhere((t) => t.name == 'Hotel');
      expect(hotel.rows[1].sublist(2, 4), ['2027-01-10', '2027-01-14']);
    });
  });

  test('rows a filter hides are read, and named by their number', () {
    final book = buildXlsxBook(const [
      XlsxSheet(name: 'Hotel', headers: ['Guest name'], rows: [
        ['Traveller One'], ['Traveller Two'], ['Traveller Three'], //
      ]),
    ]);
    expect(readXlsxTabs(book).single.hiddenRows, isEmpty);
    final tab = readXlsxTabs(hideRows(book, {3})).single;
    expect(tab.rows, hasLength(4));
    expect(tab.hiddenRows, {3});
  });

  group('workbooks of other programs', () {
    const cells = '<row r="1"><c r="A1" t="inlineStr"><is><t>Guest name</t></is></c></row>'
        '<row r="2"><c r="A2" t="inlineStr"><is><t>Traveller One</t></is></c></row>';

    test('Google Sheets: every tab says it is visible', () {
      final tabs = readXlsxTabs(zipOf({
        'xl/workbook.xml': '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            '<sheets><sheet state="visible" name="Hotel" sheetId="1" r:id="rId4"/>'
            '<sheet state="veryHidden" name="Lists" sheetId="2" r:id="rId5"/></sheets></workbook>',
        'xl/_rels/workbook.xml.rels': '<Relationships>'
            '<Relationship Id="rId1" Type="x/theme" Target="theme/theme1.xml"/>'
            '<Relationship Id="rId4" Type="x/worksheet" Target="worksheets/sheet1.xml"/>'
            '<Relationship Id="rId5" Type="x/worksheet" Target="worksheets/sheet2.xml"/></Relationships>',
        'xl/worksheets/sheet1.xml': '<worksheet><sheetData>$cells</sheetData></worksheet>',
        'xl/worksheets/sheet2.xml': '<worksheet><sheetData>$cells</sheetData></worksheet>',
      }));
      expect([for (final t in tabs) (t.name, t.hidden)],
          [('Hotel', false), ('Lists', true)]);
      expect(tabs.first.rows, [['Guest name'], ['Traveller One']]);
    });

    test('a file whose tags carry a prefix, with other names for its parts',
        () {
      String x(String xml) => xml
          .replaceAllMapped(RegExp(r'<(/?)(\w)'), (m) => '<${m[1]}x:${m[2]}');
      final tabs = readXlsxTabs(zipOf({
        '_rels/.rels': '<Relationships><Relationship '
            "Target='/xl/book22.xml' Id='a' Type='x/officeDocument'/></Relationships>",
        'xl/book22.xml': '<x:workbook xmlns:x="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            '<x:sheets><x:sheet name="Tour" sheetId="1" d3p1:id="R1" xmlns:d3p1="http://schemas.openxmlformats.org/officeDocument/2006/relationships"/></x:sheets></x:workbook>',
        'xl/_rels/book22.xml.rels': '<Relationships><Relationship '
            'Type="x/worksheet" Target="/xl/Worksheets/Sheet.xml" Id="R1"/></Relationships>',
        'xl/worksheets/sheet.xml': '<x:worksheet xmlns:x="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            '${x('<sheetData>$cells</sheetData>')}</x:worksheet>',
      }));
      expect(tabs.single.name, 'Tour');
      expect(tabs.single.rows, [['Guest name'], ['Traveller One']]);
    });

    test('what is not a workbook is refused, and so is one that lost a tab',
        () {
      for (final bytes in [
        Uint8List.fromList([1, 2, 3]),
        zipOf({'content.xml': '<office:document/>'}),
        zipOf({
          'xl/workbook.xml': '<workbook><sheets><sheet name="Hotel" r:id="rId1"/></sheets></workbook>',
          'xl/_rels/workbook.xml.rels': '<Relationships><Relationship Id="rId1" Type="x/worksheet" Target="worksheets/sheet1.xml"/></Relationships>',
        }),
      ]) {
        expect(() => readXlsxTabs(bytes), throwsFormatException);
      }
    });
  });
}
