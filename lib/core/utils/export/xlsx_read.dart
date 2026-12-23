/// Reads an `.xlsx` as rows of text: its first sheet ([readXlsxRows]) or
/// every tab with its name, in the order of the workbook ([readXlsxTabs]).
///
/// An `.xlsx` is a zip of XML parts; `archive` (already used to write
/// them in `xlsx.dart`) opens it and the cells are read directly.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

String _text(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAllMapped(RegExp(r'&#(x?)([0-9a-fA-F]+);'),
        (m) => String.fromCharCode(int.parse(m[2]!, radix: m[1] == 'x' ? 16 : 10)))
    .replaceAll('&amp;', '&');

final _t = RegExp(r'<t\b[^>]*?(?:/>|>(.*?)</t>)', dotAll: true);

String _strings(String xml) =>
    _t.allMatches(xml).map((m) => _text(m[1] ?? '')).join();

/// A number Excel wrote as `1.2345678E8` back to how it was typed.
String _number(String raw) {
  if (!raw.contains('E') && !raw.contains('e')) return raw;
  final d = double.tryParse(raw);
  if (d == null || d != d.roundToDouble() || d.abs() > 1e15) return raw;
  return d.toStringAsFixed(0);
}

int _column(String ref) {
  var n = 0;
  for (final u in ref.codeUnits) {
    if (u < 65 || u > 90) break;
    n = n * 26 + (u - 64);
  }
  return n - 1;
}

/// The parts of the file. Throws [FormatException] when the bytes are
/// not a zip.
Archive _open(Uint8List bytes) {
  try {
    return ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const FormatException('not an xlsx file');
  }
}

String? _part(Archive zip, String path) {
  final f = zip.findFile(path);
  return f == null ? null : utf8.decode(f.content, allowMalformed: true);
}

List<String> _shared(String? xml) => [
      for (final m in RegExp(r'<si\b[^>]*?(?:/>|>(.*?)</si>)', dotAll: true)
          .allMatches(xml ?? ''))
        _strings(m[1] ?? ''),
    ];

final _cell = RegExp(r'<c\b([^>]*?)(?:/>|>(.*?)</c>)', dotAll: true);
final _cellRef = RegExp(r'\br="([A-Z]+)\d*"');
final _cellType = RegExp(r'\bt="(\w+)"');
final _cellStyle = RegExp(r'\bs="(\d+)"');
final _cellValue = RegExp(r'<v\b[^>]*>(.*?)</v>', dotAll: true);

/// The cells of one row, a gap for every cell the file leaves out.
/// [number] writes a numeric cell, given its value and its attributes.
List<String> _cells(String body, List<String> shared,
    String Function(String value, String attrs) number) {
  final row = <String>[];
  for (final c in _cell.allMatches(body)) {
    final attrs = c[1]!;
    final inside = c[2] ?? '';
    final ref = _cellRef.firstMatch(attrs)?[1];
    final type = _cellType.firstMatch(attrs)?[1] ?? 'n';
    final v = _cellValue.firstMatch(inside)?[1] ?? '';
    final value = switch (type) {
      's' => (int.tryParse(v) ?? -1) >= 0 && int.parse(v) < shared.length
          ? shared[int.parse(v)]
          : '',
      'inlineStr' => _strings(inside),
      'n' => number(v, attrs),
      _ => _text(v),
    };
    final at = ref == null ? row.length : _column(ref);
    while (row.length < at) {
      row.add('');
    }
    row.add(value.trim());
  }
  return row;
}

/// The rows of the first sheet. Empty rows are dropped. Throws
/// [FormatException] when the bytes are not a workbook.
List<List<String>> readXlsxRows(Uint8List bytes) {
  final zip = _open(bytes);
  final sheets = [
    for (final f in zip.files)
      if (RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(f.name)) f.name,
  ]..sort((a, b) => int.parse(RegExp(r'\d+').firstMatch(a)![0]!)
      .compareTo(int.parse(RegExp(r'\d+').firstMatch(b)![0]!)));
  final sheet = sheets.isEmpty ? null : _part(zip, sheets.first);
  if (sheet == null) throw const FormatException('no sheet in the file');
  final shared = _shared(_part(zip, 'xl/sharedStrings.xml'));
  return [
    for (final r in RegExp(r'<row\b[^>]*>(.*?)</row>', dotAll: true)
        .allMatches(sheet))
      if (_cells(r[1]!, shared, (v, _) => _number(v)) case final row
          when row.any((v) => v.isNotEmpty))
        row,
  ];
}

// ── Every tab ──────────────────────────────────────────────────────────

/// One tab of a workbook, as [readXlsxTabs] reads it.
class XlsxTab {
  const XlsxTab(
      {required this.name,
      required this.rows,
      required this.rowNumbers,
      this.hiddenRows = const {},
      this.hidden = false});

  /// The name on the tab, as the person who made the file sees it.
  final String name;

  /// Hidden in the workbook: whoever opens the file does not see it.
  final bool hidden;

  /// The rows with something in them. An empty row is left out, and
  /// [rowNumbers] still says where each of the others stands.
  final List<List<String>> rows;

  /// The number each of [rows] has in the margin of the spreadsheet.
  final List<int> rowNumbers;

  /// The numbers of those [rows] that a filter, or somebody by hand, has
  /// hidden: they are in the file, and nobody sees them there.
  final Set<int> hiddenRows;
}

/// Every tab with its name and rows, in the order the workbook shows
/// them. The names and the order come from the workbook itself: the
/// number in a sheet's file name says neither. Charts are not tabs.
///
/// A cell reads as it is seen: a day as `2027-01-10` and a time as
/// `14:30`, not as Excel's day numbers, and 76.9 where Excel stores
/// 76.900000000000006. Files of Excel, Google Sheets, Numbers and the
/// usual libraries are read alike. Throws [FormatException] when the
/// bytes are not a workbook, or a tab it names is not in it.
List<XlsxTab> readXlsxTabs(Uint8List bytes) {
  final parts = _Parts(_open(bytes));
  final book = parts.related('').target('officeDocument') ?? 'xl/workbook.xml';
  final xml = parts.read(book);
  if (xml == null) throw const FormatException('no workbook in the file');
  final related = parts.related(book);
  final shared = _shared(
      parts.read(related.target('sharedStrings') ?? 'xl/sharedStrings.xml'));
  final looks = _looks(parts.read(related.target('styles') ?? 'xl/styles.xml'));
  final from1904 = RegExp(r'''<workbookPr\b[^>]*\bdate1904=["'](?:1|true)''')
      .hasMatch(xml);
  final tabs = <XlsxTab>[];
  for (final m in RegExp(r'<sheet\b[^>]*>').allMatches(xml)) {
    final tag = m[0]!;
    final to = related.byId[_attr(tag, r'[\w.-]+:id')];
    if (to == null || to.kind != 'worksheet') continue;
    final name = _attr(tag, 'name') ?? '';
    final sheet = parts.read(to.path);
    if (sheet == null) throw FormatException('the tab $name is not in the file');
    final rows = <List<String>>[];
    final numbers = <int>[];
    final unseen = <int>{};
    var at = 0;
    for (final r in _rowOfTab.allMatches(sheet)) {
      at = int.tryParse(_rowNumber.firstMatch(r[1]!)?[1] ?? '') ?? at + 1;
      final cells = _cells(r[2] ?? '', shared, (v, attrs) {
        final style = int.parse(_cellStyle.firstMatch(attrs)?[1] ?? '0');
        return _seen(v, style < looks.length ? looks[style] : _Look.number,
            from1904: from1904);
      });
      if (cells.every((c) => c.isEmpty)) continue;
      rows.add([for (final c in cells) _written(c)]);
      numbers.add(at);
      if (_rowHidden.hasMatch(r[1]!)) unseen.add(at);
    }
    tabs.add(XlsxTab(
        name: name.trim(),
        hidden: (_attr(tag, 'state') ?? '').toLowerCase().contains('hidden'),
        rows: rows,
        rowNumbers: numbers,
        hiddenRows: unseen));
  }
  if (tabs.isEmpty) throw const FormatException('no sheet in the file');
  return tabs;
}

final _rowOfTab =
    RegExp(r'<row\b([^>]*?)(?:/>|>(.*?)</row>)', dotAll: true);
final _rowNumber = RegExp(r'\br="(\d+)"');
final _rowHidden = RegExp(r'\bhidden="(?:1|true)"');

/// An attribute of a tag, whichever quotes it stands in; null when it is
/// not there. [name] may be a pattern: `[\w.-]+:id` is the `r:id` of any
/// writer.
String? _attr(String tag, String name) {
  final m = RegExp('(?:^|\\s)$name\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\')')
      .firstMatch(tag);
  return m == null ? null : _text(m[1] ?? m[2] ?? '');
}

final _escaped = RegExp(r'_x([0-9A-Fa-f]{4})_');

/// Excel writes a sign XML has no room for as `_x000D_`: that one is half
/// of a line break pasted from Windows, and is left out.
String _written(String s) => s.contains('_x')
    ? s.replaceAllMapped(_escaped, (m) {
        final code = int.parse(m[1]!, radix: 16);
        return code < 0x20 && code != 0x09 && code != 0x0A
            ? ''
            : String.fromCharCode(code);
      })
    : s;

/// The parts of a workbook, found by the names it gives them itself:
/// some writers start a name with `/`, some differ in capitals.
class _Parts {
  _Parts(Archive zip)
      : _files = {
          for (final f in zip.files)
            if (f.isFile) f.name.replaceAll(r'\', '/').toLowerCase(): f,
        };
  final Map<String, ArchiveFile> _files;

  /// The text of a part with the main tags bare: a few writers call a
  /// row `x:row`.
  String? read(String path) {
    final f = _files[path.toLowerCase()];
    if (f == null) return null;
    final xml = utf8.decode(f.content, allowMalformed: true);
    final prefix = RegExp(
            r'''xmlns:([\w.-]+)=["']http://(?:schemas\.openxmlformats\.org|purl\.oclc\.org/ooxml)/spreadsheetml/''')
        .firstMatch(xml)?[1];
    return prefix == null
        ? xml
        : xml.replaceAll('<$prefix:', '<').replaceAll('</$prefix:', '</');
  }

  /// What the part at [path] refers to; '' for the file as a whole.
  _Related related(String path) {
    final cut = path.lastIndexOf('/') + 1;
    final folder = path.substring(0, cut);
    final xml = read('${folder}_rels/${path.substring(cut)}.rels') ?? '';
    final here = Uri(path: '/$folder');
    String place(String target) {
      final p = here.resolve(target.replaceAll(r'\', '/')).path;
      return Uri.decodeComponent(p.startsWith('/') ? p.substring(1) : p);
    }

    return _Related({
      for (final m in RegExp(r'<(?:\w+:)?Relationship\b[^>]*>').allMatches(xml))
        if ((_attr(m[0]!, 'Id'), _attr(m[0]!, 'Target'))
            case (final id?, final target?))
          id: (
            kind: (_attr(m[0]!, 'Type') ?? '').split('/').last,
            path: place(target),
          ),
    });
  }
}

class _Related {
  const _Related(this.byId);
  final Map<String, ({String kind, String path})> byId;
  String? target(String kind) =>
      byId.values.where((r) => r.kind == kind).firstOrNull?.path;
}

/// How a style shows a number.
enum _Look { number, day, time, moment }

/// The look of every cell style, in the order the cells name them.
List<_Look> _looks(String? styles) {
  final cells = RegExp(r'<cellXfs\b[^>]*>(.*?)</cellXfs>', dotAll: true)
      .firstMatch(styles ?? '')?[1];
  if (cells == null) return const [];
  final codes = {
    for (final m in RegExp(r'<numFmt\b[^>]*>').allMatches(styles!))
      _attr(m[0]!, 'numFmtId'): _attr(m[0]!, 'formatCode') ?? '',
  };
  return [
    for (final m in RegExp(r'<xf\b[^>]*>').allMatches(cells))
      switch (_attr(m[0]!, 'numFmtId')) {
        final id when codes.containsKey(id) => _lookOf(codes[id]!),
        '14' || '15' || '16' || '17' => _Look.day,
        '18' || '19' || '20' || '21' || '45' || '46' || '47' => _Look.time,
        '22' => _Look.moment,
        _ => _Look.number,
      },
  ];
}

/// The look of a written format such as `dd\-mmm\-yyyy;@`: the letters
/// left once its quoted words, colours and escapes are taken out.
_Look _lookOf(String code) {
  final letters = code
      .replaceAll(RegExp(r'"[^"]*"'), '')
      .replaceAll(RegExp(r'\\.|_.|\*.'), '')
      .replaceAll(RegExp(r'\[(?![hms]+\])[^\]]*\]', caseSensitive: false), '')
      .split(';')
      .first
      .toLowerCase();
  if (letters.contains('general')) return _Look.number;
  final time = letters.contains(RegExp('[hs]'));
  final day = letters.contains(RegExp('[dy]')) ||
      (!time && letters.contains('m'));
  return day
      ? (time ? _Look.moment : _Look.day)
      : (time ? _Look.time : _Look.number);
}

final _wholeNumber = RegExp(r'^-?\d+$');

/// What a numeric cell says when it is looked at. Excel shows fifteen
/// digits and stores up to seventeen, so the rest is not a figure
/// anybody typed.
String _seen(String raw, _Look look, {required bool from1904}) {
  final v = double.tryParse(raw);
  if (v == null || !v.isFinite) return raw;
  // The days a sheet can mean: to the year 2200, as the server reads them.
  if (look != _Look.number && v >= 0 && v < 110000) {
    final minutes = (((v - v.floor()) * 86400).round() ~/ 60).clamp(0, 1439);
    String two(int n) => n.toString().padLeft(2, '0');
    final time = '${two(minutes ~/ 60)}:${two(minutes % 60)}';
    if (look == _Look.time || (v < 1 && v > 0)) return time;
    if (v >= 1) {
      final d = DateTime.utc(1899, 12, 30)
          .add(Duration(days: v.floor() + (from1904 ? 1462 : 0)));
      final day = '${d.year}-${two(d.month)}-${two(d.day)}';
      return look == _Look.moment && minutes > 0 ? '$day $time' : day;
    }
  }
  if (_wholeNumber.hasMatch(raw)) return raw;
  final n = double.parse(v.toStringAsPrecision(15));
  return n == n.roundToDouble() && n.abs() < 1e15
      ? n.toStringAsFixed(0)
      : '$n';
}
