/// Non-web platforms: downloads are not wired (the admin is web-first).
library;

import 'dart:typed_data';

Future<void> downloadTextFile(
    String filename, String content, String mime) async {
  throw UnsupportedError('File download is available in the web admin.');
}

Future<void> downloadBytesFile(
    String filename, Uint8List bytes, String mime) async {
  throw UnsupportedError('File download is available in the web admin.');
}
