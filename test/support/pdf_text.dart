// Reads the words of a PDF the console wrote, page after page, the way
// its reader sees them: a test of a paper that only looks at the strings
// behind it does not see what the paper prints.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// The text of [bytes], one space between words. Reads what the `pdf`
/// package writes: embedded fonts with a character map, and the built-in
/// Helvetica of a test without fonts.
String pdfText(Uint8List bytes) {
  final raw = latin1.decode(bytes);
  final heads = <int, String>{};
  final streams = <int, String>{};
  for (final m in RegExp(r'(?:^|[\r\n])(\d+) 0 obj').allMatches(raw)) {
    final id = int.parse(m[1]!);
    final from = m.end;
    final at = raw.indexOf('stream', from);
    final end = raw.indexOf('endobj', from);
    if (at < 0 || at > end) {
      heads[id] = raw.substring(from, end < 0 ? raw.length : end);
      continue;
    }
    final head = heads[id] = raw.substring(from, at);
    final size = int.tryParse(
        RegExp(r'/Length (\d+)').firstMatch(head)?.group(1) ?? '');
    if (size == null) continue;
    var start = at + 'stream'.length;
    if (raw[start] == '\r') start++;
    if (raw[start] == '\n') start++;
    final data = bytes.sublist(start, start + size);
    if (head.contains('/Subtype/Image') || head.contains('/Length1')) continue;
    try {
      streams[id] = latin1.decode(
          head.contains('/FlateDecode') ? zlib.decode(data) : data);
    } on FormatException {
      continue;
    }
  }
  final maps = <int, Map<int, int>>{};
  Map<int, int>? mapOf(int font) {
    final to = RegExp(r'/ToUnicode (\d+) 0 R').firstMatch(heads[font] ?? '');
    if (to == null) return null;
    return maps[font] ??= {
      for (final m in RegExp(r'<([0-9A-F]{4})> <([0-9A-F]{4})>')
          .allMatches(streams[int.parse(to[1]!)] ?? ''))
        int.parse(m[1]!, radix: 16): int.parse(m[2]!, radix: 16),
    };
  }

  final out = StringBuffer();
  final token = RegExp(
      r'/F(\d+) [\d.]+ Tf|<([0-9A-Fa-f]+)>|\(((?:\\.|[^\\()])*)\)');
  for (final page in heads.entries) {
    if (!RegExp(r'/Type/Page(?![A-Za-z])').hasMatch(page.value)) continue;
    final of = RegExp(r'/Contents(?:\[)?((?:\s*\d+ 0 R)+)')
        .firstMatch(page.value)?[1];
    var font = 0;
    for (final c in RegExp(r'(\d+) 0 R').allMatches(of ?? '')) {
      for (final t in token.allMatches(streams[int.parse(c[1]!)] ?? '')) {
        if (t[1] != null) {
          font = int.parse(t[1]!);
        } else if (t[2] != null) {
          final map = mapOf(font);
          for (var i = 0; i + 4 <= t[2]!.length; i += 4) {
            final glyph = int.parse(t[2]!.substring(i, i + 4), radix: 16);
            out.writeCharCode(map?[glyph] ?? 0x3F);
          }
          out.write(' ');
        } else {
          out.write(t[3]!.replaceAllMapped(
              RegExp(r'\\(.)'), (m) => m[1]!));
          out.write(' ');
        }
      }
    }
    out.write('\n');
  }
  return out.toString();
}
