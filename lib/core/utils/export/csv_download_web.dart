/// Spreadsheet and text downloads. This file and csv_download_stub.dart
/// share one body: the hand-over to the browser (or, off the web, to the
/// platform's save sheet) lives in [fileHandOver], so neither file holds
/// browser code of its own, and the "Your file is ready" path of 19 Dec
/// for an iPhone or iPad is the same on both.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'file_ready_sheet.dart';

/// A text file (CSV) through the browser's download list, with one UTF-8
/// byte-order mark in front so Excel reads Urdu and Arabic correctly. A
/// mark the caller already put there is not doubled.
Future<void> downloadTextFile(String filename, String content, String mime) {
  final text = content.startsWith('\uFEFF') ? content.substring(1) : content;
  final bytes = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(text)]);
  return downloadBytesFile(filename, bytes, mime);
}

/// Raw bytes (an .xlsx is a zip: no byte-order mark) through the browser's
/// download list; on an iPhone or iPad through the "Your file is ready"
/// sheet, whose buttons are fresh taps.
Future<void> downloadBytesFile(
    String filename, Uint8List bytes, String mime) async {
  if (fileHandOver.needsFreshTap) {
    unawaited(showFileReady(bytes: bytes, name: filename, mime: mime));
    return;
  }
  await fileHandOver.download(bytes, filename, mime);
}
