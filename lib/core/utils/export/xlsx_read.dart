/// Reads the first sheet of an `.xlsx` as rows of text.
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

final _t = RegExp(r'<t\b[^>]*>(.*?)</t>', dotAll: true);

String _strings(String xml) => _t.allMatches(xml).map((m) => _text(m[1]!)).join();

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

/// The rows of the first sheet. Empty rows are dropped. Throws
/// [FormatException] when the bytes are not a workbook.
List<List<String>> readXlsxRows(Uint8List bytes) {
  final Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const FormatException('not an xlsx file');
  }
  String? part(String path) {
    final f = zip.findFile(path);
    return f == null ? null : utf8.decode(f.content, allowMalformed: true);
  }

  final sheets = [
    for (final f in zip.files)
      if (RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(f.name)) f.name,
  ]..sort((a, b) => int.parse(RegExp(r'\d+').firstMatch(a)![0]!)
      .compareTo(int.parse(RegExp(r'\d+').firstMatch(b)![0]!)));
  final sheet = sheets.isEmpty ? null : part(sheets.first);
  if (sheet == null) throw const FormatException('no sheet in the file');

  final shared = [
    for (final m in RegExp(r'<si\b[^>]*>(.*?)</si>', dotAll: true)
        .allMatches(part('xl/sharedStrings.xml') ?? ''))
      _strings(m[1]!),
  ];

  final rows = <List<String>>[];
  final cell =
      RegExp(r'<c\b([^>]*?)(?:/>|>(.*?)</c>)', dotAll: true);
  for (final r
      in RegExp(r'<row\b[^>]*>(.*?)</row>', dotAll: true).allMatches(sheet)) {
    final row = <String>[];
    for (final c in cell.allMatches(r[1]!)) {
      final attrs = c[1]!;
      final body = c[2] ?? '';
      final ref = RegExp(r'\br="([A-Z]+)\d*"').firstMatch(attrs)?[1];
      final type = RegExp(r'\bt="(\w+)"').firstMatch(attrs)?[1] ?? 'n';
      final v = RegExp(r'<v\b[^>]*>(.*?)</v>', dotAll: true)
              .firstMatch(body)?[1] ??
          '';
      final value = switch (type) {
        's' => (int.tryParse(v) ?? -1) >= 0 && int.parse(v) < shared.length
            ? shared[int.parse(v)]
            : '',
        'inlineStr' => _strings(body),
        'n' => _number(v),
        _ => _text(v),
      };
      final at = ref == null ? row.length : _column(ref);
      while (row.length < at) {
        row.add('');
      }
      row.add(value.trim());
    }
    if (row.any((v) => v.isNotEmpty)) rows.add(row);
  }
  return rows;
}
