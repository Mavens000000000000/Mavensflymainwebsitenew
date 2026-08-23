import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Triggers a browser download of [content] as [filename].
Future<void> downloadTextFile(
    String filename, String content, String mime) async {
  // UTF-8 BOM so Excel renders Urdu/Arabic text correctly.
  final bytes = [0xEF, 0xBB, 0xBF, ...utf8.encode(content)];
  final blob = web.Blob(
    [Uint8List.fromList(bytes).toJS].toJS,
    web.BlobPropertyBag(type: mime),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = filename;
  anchor.click();
  web.URL.revokeObjectURL(url);
}

/// Triggers a browser download of raw [bytes] — an .xlsx is a zip, and
/// a UTF-8 BOM in front of a zip makes it an unopenable file, so this
/// deliberately does NOT reuse the text path.
Future<void> downloadBytesFile(
    String filename, Uint8List bytes, String mime) async {
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: mime),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = filename;
  anchor.click();
  web.URL.revokeObjectURL(url);
}
