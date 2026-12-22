// A workbook with the parts Excel itself writes, which this app's own
// writer does not: words in a shared table, relations in any order, days
// as numbers with a style, a hidden tab, a chart. Every name is made up.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

Uint8List zipOf(Map<String, String> parts) {
  final a = Archive();
  parts.forEach((name, xml) {
    final bytes = utf8.encode(xml);
    a.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(a));
}

/// [book] with some rows of its first tab hidden, as a filter leaves them.
Uint8List hideRows(Uint8List book, Set<int> rows) => zipOf({
      for (final f in ZipDecoder().decodeBytes(book))
        f.name: f.name != 'xl/worksheets/sheet1.xml'
            ? utf8.decode(f.content)
            : utf8.decode(f.content).replaceAllMapped(
                RegExp(r'<row r="(\d+)"'),
                (m) => rows.contains(int.parse(m[1]!))
                    ? '${m[0]} hidden="1"'
                    : m[0]!),
    });

const _main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
const _rel =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const _package =
    'http://schemas.openxmlformats.org/package/2006/relationships';

/// Styles 0 to 7: General, a day (14), `dd-mmm-yyyy` written out, a time
/// (20), a day with its time, an amount in riyals, a text, hours that
/// run past a day.
const _styles = '<styleSheet xmlns="$_main">'
    '<numFmts count="4">'
    r'<numFmt numFmtId="164" formatCode="[$-409]dd\-mmm\-yyyy;@"/>'
    '<numFmt numFmtId="165" formatCode="yyyy\\-mm\\-dd\\ hh:mm"/>'
    '<numFmt numFmtId="166" formatCode="&quot;SAR &quot;#,##0.00;[Red]\\-#,##0.00"/>'
    '<numFmt numFmtId="167" formatCode="[h]:mm:ss"/>'
    '</numFmts>'
    '<cellStyleXfs count="1"><xf numFmtId="14" fontId="0"/></cellStyleXfs>'
    '<cellXfs count="8"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
    '<xf numFmtId="14" fontId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="164" fontId="0" xfId="0" applyNumberFormat="1"><alignment horizontal="left"/></xf>'
    '<xf numFmtId="20" fontId="0" xfId="0"/><xf numFmtId="165" fontId="0" xfId="0"/>'
    '<xf numFmtId="166" fontId="0" xfId="0"/><xf numFmtId="49" fontId="0" xfId="0"/>'
    '<xf numFmtId="167" fontId="0" xfId="0"/></cellXfs></styleSheet>';

const _shared = '<sst xmlns="$_main" count="20" uniqueCount="14">'
    '<si><t>Guest name</t></si><si><t>Hotel</t></si><si><t>Check-in</t></si>'
    '<si><t>Check-out</t></si><si><t>Selling rate</t></si><si><t/></si><si/>'
    '<si><t>Selling ROE</t></si><si><t>Description</t></si>'
    // One name in two kinds of letters.
    '<si><r><rPr><b/></rPr><t xml:space="preserve">Traveller </t></r>'
    '<r><t>One</t></r></si>'
    '<si><t>Sample Tower &amp; Suites</t></si>'
    '<si><t xml:space="preserve">Family group_x000D_\nLate arrival</t></si>'
    '<si><t>Passenger name</t></si><si><t>Traveller Two</t></si></sst>';

/// The tabs, as whoever opens the file sees them: Visa, Hotel, Umrah &
/// Hajj. A hidden one stands between, and a chart. The sheets' own file
/// numbers say another order.
Uint8List excelWorkbook({bool from1904 = false, String visa = ''}) => zipOf({
      '[Content_Types].xml': '<Types/>',
      '_rels/.rels': '<Relationships xmlns="$_package">'
          '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>'
          '<Relationship Id="rId1" Type="$_rel/officeDocument" Target="xl/workbook.xml"/></Relationships>',
      'xl/workbook.xml': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n'
          '<workbook xmlns="$_main" xmlns:r="$_rel" '
          'xmlns:x15="http://schemas.microsoft.com/office/spreadsheetml/2010/11/main">'
          '<workbookPr ${from1904 ? 'date1904="1" ' : ''}defaultThemeVersion="166925"/>'
          '<bookViews><workbookView activeTab="1"/></bookViews><sheets>'
          '<sheet name="Visa" sheetId="4" r:id="rId3"/>'
          '<sheet name="Hotel" sheetId="1" r:id="rId1"/>'
          '<sheet name="Old rates" sheetId="7" state="hidden" r:id="rId9"/>'
          '<sheet name="Chart1" sheetId="8" r:id="rId4"/>'
          '<sheet name="Umrah &amp; Hajj" sheetId="2" r:id="rId2"/></sheets>'
          '<definedNames><definedName name="_xlnm._FilterDatabase" localSheetId="1" hidden="1">Hotel!\$A\$1:\$G\$6</definedName></definedNames></workbook>',
      'xl/_rels/workbook.xml.rels': '<Relationships xmlns="$_package">'
          '<Relationship Id="rId8" Type="$_rel/sharedStrings" Target="sharedStrings.xml"/>'
          '<Relationship Id="rId9" Type="$_rel/worksheet" Target="worksheets/sheet4.xml"/>'
          '<Relationship Id="rId3" Type="$_rel/worksheet" Target="/xl/worksheets/sheet3.xml"/>'
          '<Relationship Id="rId4" Type="$_rel/chartsheet" Target="chartsheets/sheet1.xml"/>'
          '<Relationship Id="rId7" Type="$_rel/styles" Target="styles.xml"/>'
          '<Relationship Id="rId2" Type="$_rel/worksheet" Target="worksheets/sheet2.xml"/>'
          '<Relationship Id="rId1" Type="$_rel/worksheet" Target="worksheets/sheet1.xml"/></Relationships>',
      'xl/styles.xml': _styles,
      'xl/sharedStrings.xml': _shared,
      'xl/chartsheets/sheet1.xml': '<chartsheet xmlns="$_main"/>',
      'xl/worksheets/sheet1.xml': '<worksheet xmlns="$_main"><dimension ref="A1:G6"/>'
          '<sheetFormatPr defaultRowHeight="15"/><cols><col min="1" max="1" width="20"/></cols><sheetData>'
          '<row r="1" spans="1:7"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c><c r="C1" t="s"><v>2</v></c>'
          '<c r="D1" t="s"><v>3</v></c><c r="E1" t="s"><v>4</v></c><c r="F1" t="s"><v>7</v></c><c r="G1" t="s"><v>8</v></c></row>'
          '<row r="2" spans="1:7"><c r="A2" t="s"><v>9</v></c><c r="B2" t="s"><v>10</v></c>'
          '<c r="C2" s="1"><v>${from1904 ? 44935 : 46397}</v></c><c r="D2" s="2"><v>${from1904 ? 44939 : 46401}</v></c>'
          '<c r="E2" s="5"><v>470.5</v></c><c r="F2"><v>76.900000000000006</v></c><c r="G2" t="s"><v>11</v></c></row>'
          // Two empty rows, one of them with a style and nothing in it.
          '<row r="3" spans="1:7" x14ac:dyDescent="0.25"/><row r="4"><c r="A4" s="6"/><c r="B4" t="s"><v>5</v></c></row>'
          // Worked out by a formula, and a broken one.
          '<row r="5"><c r="A5" t="s"><v>13</v></c><c r="C5" s="4"><v>46397.604166666664</v></c>'
          '<c r="E5"><f>E2*1.1</f><v>517.55000000000007</v></c><c r="F5" t="e"><f>1/0</f><v>#DIV/0!</v></c>'
          '<c r="G5" t="str"><f>"Total "&amp;E5</f><v>Total 517.55</v></c></row>'
          '</sheetData><mergeCells count="1"><mergeCell ref="A7:B7"/></mergeCells></worksheet>',
      'xl/worksheets/sheet2.xml': '<worksheet xmlns="$_main"><sheetData/></worksheet>',
      'xl/worksheets/sheet3.xml': visa.isNotEmpty
          ? visa
          : '<worksheet xmlns="$_main"><sheetData>'
              // The headings stand on the third row.
              '<row r="3"><c r="A3" t="s"><v>12</v></c><c r="B3" t="inlineStr"><is><t>Time</t></is></c></row>'
              '<row r="4"><c r="A4" t="s"><v>13</v></c><c r="B4" s="3"><v>0.60416666666666663</v></c>'
              '<c r="AB4"><v>6.07123456789E+12</v></c></row></sheetData></worksheet>',
      'xl/worksheets/sheet4.xml': '<worksheet xmlns="$_main"><sheetData>'
          '<row r="1"><c r="A1"><v>1</v></c></row></sheetData></worksheet>',
    });
