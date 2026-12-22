/// Non-web platforms: downloads are not wired (the admin is web-first).
library;

import 'dart:typed_data';

Future<void> downloadTextFile(
    String filename, String content, String mime) async {
  throw UnsupportedError('File download is available in the web admin.');
}

/// Where a test catches the file a button hands out; null anywhere else.
void Function(String filename, Uint8List bytes)? catchDownload;

Future<void> downloadBytesFile(
    String filename, Uint8List bytes, String mime) async {
  if (catchDownload case final caught?) return caught(filename, bytes);
  throw UnsupportedError('File download is available in the web admin.');
}
