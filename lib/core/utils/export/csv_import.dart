import 'dart:convert';

import 'package:file_selector/file_selector.dart';

/// RFC-4180-ish CSV parser: quoted cells, escaped quotes, CRLF/LF.
List<List<String>> parseCsv(String content) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var inQuotes = false;
  for (var i = 0; i < content.length; i++) {
    final c = content[i];
    if (inQuotes) {
      if (c == '"') {
        if (i + 1 < content.length && content[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        cell.write(c);
      }
    } else if (c == '"') {
      inQuotes = true;
    } else if (c == ',') {
      row.add(cell.toString());
      cell.clear();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' &&
          i + 1 < content.length &&
          content[i + 1] == '\n') {
        i++;
      }
      row.add(cell.toString());
      cell.clear();
      if (row.any((v) => v.trim().isNotEmpty)) rows.add(row);
      row = <String>[];
    } else {
      cell.write(c);
    }
  }
  row.add(cell.toString());
  if (row.any((v) => v.trim().isNotEmpty)) rows.add(row);
  return rows;
}

/// Opens a .csv file and returns its parsed rows (null if cancelled).
/// Strips a UTF-8 BOM so Excel exports round-trip cleanly.
Future<List<List<String>>?> pickCsvRows() async {
  const typeGroup =
      XTypeGroup(label: 'CSV (Excel)', extensions: ['csv', 'txt']);
  final file = await openFile(acceptedTypeGroups: [typeGroup]);
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  var content = utf8.decode(bytes, allowMalformed: true);
  if (content.isNotEmpty && content.codeUnitAt(0) == 0xFEFF) {
    content = content.substring(1);
  }
  return parseCsv(content);
}
