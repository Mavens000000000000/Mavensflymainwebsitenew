/// A real `.xlsx`, not a `.csv` with an Excel icon on it.
///
/// ── WHAT WENT WRONG ────────────────────────────────────────────────────
///
/// The owner opened `mavensfly-leads-2026-08-24.csv` and got a
/// spreadsheet where one row was five hundred pixels tall, every column
/// was the same default width, and the first eighteen columns looked
/// empty because the nineteenth had pushed everything off screen.
///
/// The cause is not Excel and not the columns. A lead's `summary` is
/// genuinely multi-line — `_composeMessage()` builds it with `writeln`,
/// because on WhatsApp and in a supplier's sheet those line breaks are
/// exactly right:
///
///     FLIGHT INQUIRY — Round Trip
///     1) Lahore, Pakistan › Jeddah, Saudi Arabia — 01-09-2026
///     Return: 13-09-2026
///     Travelers: 1 adult, 0 children, 0 infants — Economy
///     Preferred airline: Saudia
///
/// Put that in a CSV cell and Excel is obeying it: seven lines of text
/// means a seven-line row. CSV carries no column widths, no alignment,
/// no wrap setting and no cell types, so there is nowhere to say
/// otherwise. **The format was the defect.**
///
/// ── WHAT THIS PRODUCES ─────────────────────────────────────────────────
///
/// An `.xlsx` is a zip of XML parts, so it can carry everything a CSV
/// cannot, and this writes it directly — no new runtime dependency
/// beyond `archive`, which does the zipping:
///
///   * **Column widths measured from the content**, clamped, so nothing
///     is a sliver and nothing is a mile wide.
///   * **A frozen, styled header row** with an autofilter, so a
///     thousand-row export is sortable and filterable the moment it
///     opens.
///   * **Numbers as numbers.** `480000` right-aligns, formats as
///     `480,000` and sums. As CSV text it left-aligned and `SUM` gave
///     zero, which is how somebody reconciles a month by hand.
///   * **Dates as dates**, so they sort chronologically rather than
///     alphabetically.
///   * **Long free text flattened to one line** and its column set
///     wide, so the detail is all there and the row stays one row high.
///     The full text is intact — the newlines become `·`.
///
/// ── WHY BY HAND ────────────────────────────────────────────────────────
///
/// A spreadsheet package would be a large dependency for four XML files
/// and a zip. The parts here are the minimum a conforming reader needs,
/// and `test/xlsx_test.dart` unzips the output and checks them rather
/// than trusting that it looks right.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'csv_download_stub.dart'
    if (dart.library.js_interop) 'csv_download_web.dart';

/// How a column should be written, and how wide.
enum XlsxType {
  /// Plain text. Newlines are flattened; the cell never wraps.
  text,

  /// Written as a number when it parses as one, text otherwise — a
  /// column of amounts with one "n/a" in it must not lose the "n/a".
  number,

  /// `dd/MM/yyyy` or an ISO date, written as a real date.
  date,

  /// Long free text — the wide column, flattened to one line.
  notes,

  /// A number just as it is, in a cell without a format of its own: a
  /// template's example, where whoever types 470.5 over it must see
  /// 470.5 and not 471.
  plain,

  /// An amount with its two decimals, `289,520.00`: a paper money is
  /// checked against must not hide the paisa.
  money,
}

/// One sheet's worth of data, ready to write.
class XlsxSheet {
  const XlsxSheet({
    required this.name,
    required this.headers,
    required this.rows,
    this.types = const [],
    this.title = '',
  });

  final String name;
  final List<String> headers;
  final List<List<String>> rows;

  /// Per column. Shorter than [headers] is fine — the rest are text.
  final List<XlsxType> types;

  /// An optional line above the header, for a report name and date.
  final String title;

  XlsxType typeAt(int i) => i < types.length ? types[i] : XlsxType.text;
}

/// Escapes the five XML entities. Also strips control characters, which
/// Excel rejects outright — one stray 0x0B in a customer's note and the
/// whole workbook refuses to open, which reads as "the export is
/// broken" rather than "one cell had a vertical tab in it".
String _xml(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    if (r == 0x26) {
      b.write('&amp;');
    } else if (r == 0x3C) {
      b.write('&lt;');
    } else if (r == 0x3E) {
      b.write('&gt;');
    } else if (r == 0x22) {
      b.write('&quot;');
    } else if (r == 0x27) {
      b.write('&apos;');
    } else if (r < 0x20 && r != 0x09) {
      // Tab survives; everything else below space goes.
      b.write(' ');
    } else {
      b.writeCharCode(r);
    }
  }
  return b.toString();
}

/// A multi-line value on one line, with the breaks still visible as
/// separators. Nothing is truncated — the row just stops being seven
/// rows tall.
String flattenCell(String s) => s
    .replaceAll('\r\n', '\n')
    .split('\n')
    .map((l) => l.trim())
    .where((l) => l.isNotEmpty)
    .join('  ·  ');

/// `A`, `B`, … `Z`, `AA`. Column 0 is `A`.
String columnLetter(int i) {
  var n = i;
  final b = StringBuffer();
  while (true) {
    b.write(String.fromCharCode(65 + n % 26));
    if (n < 26) break;
    n = n ~/ 26 - 1;
  }
  return String.fromCharCodes(b.toString().runes.toList().reversed);
}

/// Excel counts days from 1899-12-30 (its leap-year bug is why it is
/// not the 31st). Returns null when [s] is not a date this app writes.
double? excelSerialDate(String s) {
  final t = s.trim();
  if (t.isEmpty) return null;
  DateTime? d;
  final dmy = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$').firstMatch(t);
  if (dmy != null) {
    d = DateTime.utc(int.parse(dmy.group(3)!), int.parse(dmy.group(2)!),
        int.parse(dmy.group(1)!));
  } else if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(t)) {
    // The day comes from the three numbers, as in the other two
    // shapes. Parsing the text gave LOCAL midnight, and counting whole
    // days from a UTC epoch then came up one short on every computer
    // east of Greenwich: 1 Dec was written as 30 Nov on a Lahore one.
    final year = int.parse(t.substring(0, 4));
    final month = int.parse(t.substring(5, 7));
    final date = int.parse(t.substring(8, 10));
    final day = DateTime.utc(year, month, date);
    // Month 13 or day 32 is not a date; it stays text.
    if (day.year != year || day.month != month || day.day != date) {
      return null;
    }
    // A full moment (a time after the date) is one instant, and the day
    // it belongs to is the day on this computer's clock: a date picked
    // without an hour is stored as 19:00 UTC of the day before.
    // Hour 25 or minute 61 is not a time: Dart would roll it into the
    // next day, so such a text keeps the day of its three numbers.
    final time = RegExp(r'^[T ](\d{2}):(\d{2})(?::(\d{2}))?')
        .firstMatch(t.substring(10));
    final moment = time != null &&
            int.parse(time.group(1)!) < 24 &&
            int.parse(time.group(2)!) < 60 &&
            int.parse(time.group(3) ?? '0') < 60
        ? DateTime.tryParse(t)?.toLocal()
        : null;
    d = moment == null
        ? day
        : DateTime.utc(moment.year, moment.month, moment.day);
  } else {
    // "3 Sep 2026" — the shape the console renders.
    const mo = [
      'jan', 'feb', 'mar', 'apr', 'may', 'jun',
      'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
    ];
    final m = RegExp(r'^(\d{1,2}) ([A-Za-z]{3})[a-z]* (\d{4})$').firstMatch(t);
    if (m != null) {
      final i = mo.indexOf(m.group(2)!.toLowerCase());
      if (i >= 0) {
        d = DateTime.utc(int.parse(m.group(3)!), i + 1, int.parse(m.group(1)!));
      }
    }
  }
  if (d == null) return null;
  return d.difference(DateTime.utc(1899, 12, 30)).inDays.toDouble();
}

/// A number, or null when the text is not purely one. Commas and a
/// leading `PKR` are tolerated because that is how the console renders
/// money; anything else stays text.
double? parseNumber(String s) {
  final t = s.trim().replaceAll(',', '').replaceAll(RegExp(r'^PKR\s*'), '');
  if (t.isEmpty) return null;
  if (!RegExp(r'^-?\d+(\.\d+)?$').hasMatch(t)) return null;
  return double.tryParse(t);
}

/// Column width in Excel's units, from the widest cell — clamped so a
/// notes column cannot run to the horizon and a `Qty` column is still
/// readable.
double columnWidth(XlsxSheet s, int i) {
  var widest = s.headers[i].length;
  for (final r in s.rows) {
    if (i >= r.length) continue;
    final len = flattenCell(r[i]).length;
    if (len > widest) widest = len;
  }
  final type = s.typeAt(i);
  final min = type == XlsxType.notes ? 40.0 : 9.0;
  final max = type == XlsxType.notes ? 90.0 : 34.0;
  return (widest + 2.0).clamp(min, max);
}

/// Works out what each column IS, from its heading and from the values
/// actually in it.
///
/// Evidence, not just naming. A column headed "Value (PKR)" that holds
/// "n/a" in every row is not a number column, and forcing it would turn
/// a readable answer into a blank cell. The rule is: the name makes a
/// column a *candidate*, and the data has to agree — more than half the
/// non-empty values must parse.
///
/// This is what lets every existing export improve without eighteen
/// call sites each having to describe their own columns.
List<XlsxType> inferTypes(List<String> headers, List<List<String>> rows) {
  bool mostly(int i, Object? Function(String) parse) {
    var seen = 0;
    var ok = 0;
    for (final r in rows) {
      if (i >= r.length) continue;
      final v = r[i].trim();
      if (v.isEmpty) continue;
      seen++;
      if (parse(v) != null) ok++;
    }
    return seen > 0 && ok * 2 > seen;
  }

  int longest(int i) {
    var n = 0;
    for (final r in rows) {
      if (i >= r.length) continue;
      final len = r[i].length;
      if (len > n) n = len;
    }
    return n;
  }

  bool multiline(int i) {
    for (final r in rows) {
      if (i >= r.length) continue;
      if (r[i].contains('\n')) return true;
    }
    return false;
  }

  final date = RegExp(
      r'date|raised|check.?in|check.?out|follow|sent|created|received|'
      r'travel (start|end)|deadline|paid on|when',
      caseSensitive: false);
  final number = RegExp(
      r'pkr|amount|total|value|price|cost|margin|paid|outstanding|'
      r'balance|qty|quantity|rooms|pax|adults|children|infants|count|'
      r'quotes|nights|days|%|rate',
      caseSensitive: false);
  final notes = RegExp(
      r'detail|note|summary|remark|message|description|address|'
      r'itinerary|reason|what was asked|needs doing|problem',
      caseSensitive: false);

  return [
    for (var i = 0; i < headers.length; i++)
      if (notes.hasMatch(headers[i]) || multiline(i) || longest(i) > 80)
        // A column that HOLDS newlines is a notes column whatever it is
        // called — that is the one from the screenshot.
        XlsxType.notes
      else if (date.hasMatch(headers[i]) && mostly(i, excelSerialDate))
        XlsxType.date
      else if (number.hasMatch(headers[i]) && mostly(i, parseNumber))
        XlsxType.number
      else
        XlsxType.text,
  ];
}

// ── the parts ──────────────────────────────────────────────────────────

/// The list of parts for a workbook of [sheets] tabs.
String _contentTypes(int sheets) => '''<?xml version="1.0" encoding="UTF-8"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
<Default Extension="xml" ContentType="application/xml"/>
<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
${[
          for (var n = 1; n <= sheets; n++)
            '<Override PartName="/xl/worksheets/sheet$n.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
        ].join('\n')}
<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
</Types>''';

const _rootRels = '''<?xml version="1.0" encoding="UTF-8"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>''';

String _workbookRels(int sheets) => '''<?xml version="1.0" encoding="UTF-8"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
${[
          for (var n = 1; n <= sheets; n++)
            '<Relationship Id="rId$n" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$n.xml"/>',
        ].join('\n')}
<Relationship Id="rId${sheets + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
</Relationships>''';

/// Style indices used below, in the order they are declared:
/// 0 body text · 1 header · 2 number · 3 date · 4 title · 5 notes ·
/// 6 money.
const _styles = '''<?xml version="1.0" encoding="UTF-8"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
<numFmts count="1"><numFmt numFmtId="164" formatCode="#,##0"/></numFmts>
<fonts count="4">
<font><sz val="11"/><name val="Calibri"/></font>
<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>
<font><b/><sz val="14"/><color rgb="FF102748"/><name val="Calibri"/></font>
<font><sz val="11"/><color rgb="FF2E425C"/><name val="Calibri"/></font>
</fonts>
<fills count="3">
<fill><patternFill patternType="none"/></fill>
<fill><patternFill patternType="gray125"/></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FF102748"/><bgColor indexed="64"/></patternFill></fill>
</fills>
<borders count="2">
<border><left/><right/><top/><bottom/><diagonal/></border>
<border><left/><right/><top/><bottom style="thin"><color rgb="FFD6DEE8"/></bottom><diagonal/></border>
</borders>
<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
<cellXfs count="7">
<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1"><alignment vertical="center" wrapText="0"/></xf>
<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"><alignment vertical="center" horizontal="left" wrapText="0"/></xf>
<xf numFmtId="164" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1"><alignment vertical="center" horizontal="right"/></xf>
<xf numFmtId="14" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1"><alignment vertical="center" horizontal="left"/></xf>
<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"><alignment vertical="center"/></xf>
<xf numFmtId="0" fontId="3" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1"><alignment vertical="center" wrapText="0"/></xf>
<xf numFmtId="4" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1"><alignment vertical="center" horizontal="right"/></xf>
</cellXfs>
</styleSheet>''';

String _workbook(List<String> names) => '''<?xml version="1.0" encoding="UTF-8"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
<sheets>${[
          for (var n = 1; n <= names.length; n++)
            '<sheet name="${_xml(names[n - 1])}" sheetId="$n" r:id="rId$n"/>',
        ].join()}</sheets>
</workbook>''';

/// Sheet names cannot exceed 31 characters or contain `[]:*?/\`, and
/// Excel refuses to open the file rather than sanitising it for you.
String safeSheetName(String s) {
  final cleaned = s.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').trim();
  final name = cleaned.isEmpty ? 'Sheet1' : cleaned;
  return name.length <= 31 ? name : name.substring(0, 31);
}

/// The names of the tabs of one workbook. Excel opens no file with two
/// tabs of one name, capitals or not: the second is `Hotel (2)`.
List<String> tabNames(List<String> names) {
  final out = <String>[];
  for (final wanted in names) {
    final base = safeSheetName(wanted);
    var name = base;
    for (var n = 2;
        out.any((o) => o.toLowerCase() == name.toLowerCase());
        n++) {
      final tail = ' ($n)';
      name = '${base.length + tail.length <= 31 ? base : base.substring(0, 31 - tail.length)}$tail';
    }
    out.add(name);
  }
  return out;
}

String _sheetXml(XlsxSheet s) {
  final cols = s.headers.length;
  final titleRows = s.title.isEmpty ? 0 : 2;
  final headerRow = titleRows + 1;
  final b = StringBuffer()
    ..write('<?xml version="1.0" encoding="UTF-8"?>')
    ..write('<worksheet xmlns="http://schemas.openxmlformats.org/'
        'spreadsheetml/2006/main">')
    ..write('<sheetPr><outlinePr summaryBelow="0"/></sheetPr>')
    // Freeze everything above the first data row, so the headers stay
    // put on a thousand-row export.
    ..write('<sheetViews><sheetView workbookViewId="0" '
        'showGridLines="0"><pane ySplit="$headerRow" '
        'topLeftCell="A${headerRow + 1}" activePane="bottomLeft" '
        'state="frozen"/></sheetView></sheetViews>')
    ..write('<sheetFormatPr defaultRowHeight="16"/>')
    ..write('<cols>');
  for (var i = 0; i < cols; i++) {
    b.write('<col min="${i + 1}" max="${i + 1}" '
        'width="${columnWidth(s, i).toStringAsFixed(2)}" customWidth="1"/>');
  }
  b.write('</cols><sheetData>');

  var row = 1;
  if (s.title.isNotEmpty) {
    b
      ..write('<row r="$row" ht="22" customHeight="1">')
      ..write('<c r="A$row" s="4" t="inlineStr"><is><t>${_xml(s.title)}'
          '</t></is></c></row>')
      ..write('<row r="${row + 1}"/>');
    row += 2;
  }

  b.write('<row r="$row" ht="20" customHeight="1">');
  for (var i = 0; i < cols; i++) {
    b.write('<c r="${columnLetter(i)}$row" s="1" t="inlineStr"><is><t>'
        '${_xml(s.headers[i])}</t></is></c>');
  }
  b.write('</row>');
  row++;

  for (final r in s.rows) {
    b.write('<row r="$row">');
    for (var i = 0; i < cols; i++) {
      final raw = i < r.length ? r[i] : '';
      final ref = '${columnLetter(i)}$row';
      final type = s.typeAt(i);
      if (raw.trim().isEmpty) {
        b.write('<c r="$ref" s="${type == XlsxType.notes ? 5 : 0}"/>');
        continue;
      }
      if (type == XlsxType.number ||
          type == XlsxType.plain ||
          type == XlsxType.money) {
        final n = parseNumber(raw);
        if (n != null) {
          final style = switch (type) {
            XlsxType.number => 2,
            XlsxType.money => 6,
            _ => 0,
          };
          b.write('<c r="$ref" s="$style"><v>$n</v></c>');
          continue;
        }
      } else if (type == XlsxType.date) {
        final d = excelSerialDate(raw);
        if (d != null) {
          b.write('<c r="$ref" s="3"><v>${d.toStringAsFixed(0)}</v></c>');
          continue;
        }
      }
      b.write('<c r="$ref" s="${type == XlsxType.notes ? 5 : 0}" '
          't="inlineStr"><is><t xml:space="preserve">'
          '${_xml(flattenCell(raw))}</t></is></c>');
    }
    b.write('</row>');
    row++;
  }

  b.write('</sheetData>');
  // The autofilter covers the header and every data row, so the file
  // opens ready to sort and filter rather than needing it switched on.
  if (s.rows.isNotEmpty) {
    b.write('<autoFilter ref="A$headerRow:'
        '${columnLetter(cols - 1)}${row - 1}"/>');
  }
  b.write('</worksheet>');
  return b.toString();
}

/// The workbook, as bytes.
Uint8List buildXlsx(XlsxSheet sheet) => buildXlsxBook([sheet]);

/// One workbook with a tab for each of [sheets], in this order.
Uint8List buildXlsxBook(List<XlsxSheet> sheets) {
  final a = Archive();
  void add(String path, String xml) {
    final bytes = utf8.encode(xml);
    a.addFile(ArchiveFile(path, bytes.length, bytes));
  }

  add('[Content_Types].xml', _contentTypes(sheets.length));
  add('_rels/.rels', _rootRels);
  add('xl/workbook.xml', _workbook(tabNames([for (final s in sheets) s.name])));
  add('xl/_rels/workbook.xml.rels', _workbookRels(sheets.length));
  add('xl/styles.xml', _styles);
  for (var n = 1; n <= sheets.length; n++) {
    add('xl/worksheets/sheet$n.xml', _sheetXml(sheets[n - 1]));
  }
  return Uint8List.fromList(ZipEncoder().encode(a));
}

/// Build and hand it to the browser.
Future<void> exportXlsx(String filename, XlsxSheet sheet) =>
    exportXlsxBook(filename, [sheet]);

/// The same for a workbook of several tabs.
Future<void> exportXlsxBook(String filename, List<XlsxSheet> sheets) {
  final name = filename.endsWith('.xlsx') ? filename : '$filename.xlsx';
  return downloadBytesFile(
    name,
    buildXlsxBook(sheets),
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  );
}
