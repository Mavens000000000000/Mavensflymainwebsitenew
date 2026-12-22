import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'file_ready_sheet.dart';

/// Hands [bytes] to the browser as a download of [filename].
///
/// The anchor goes INTO the document before the click (Firefox only
/// honours a click on an anchor that is in the page) and the object
/// URL stays alive for 30 seconds after it. Revoking it in the same
/// breath as the click — as this file used to — can kill the
/// download at the very end: Chrome's download manager fetches the
/// blob after the click returns, and a revoked URL has nothing left
/// to fetch, so the download sits at the end and never finishes
/// (owner, 22 Dec: import templates "end par ja kar ruk jate hain").
/// The blob is made in the page, so no network is involved; this was
/// a coding fault, not the internet. The PDF path
/// (`saveBytesNow`/`downloadPdfBytes`) already worked this way.
void _download(String filename, Uint8List bytes, String mime) {
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: mime),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = filename
    ..style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  Future.delayed(
      const Duration(seconds: 30), () => web.URL.revokeObjectURL(url));
}

/// Triggers a browser download of [content] as [filename].
Future<void> downloadTextFile(
    String filename, String content, String mime) async {
  // UTF-8 BOM so Excel renders Urdu/Arabic text correctly.
  final bytes = Uint8List.fromList(
      [0xEF, 0xBB, 0xBF, ...utf8.encode(content)]);
  // iPhone/iPad: a download link does nothing once the tap is used up
  // (and never from a Home Screen icon): hand it over from the sheet.
  if (fileHandOver.needsFreshTap) {
    unawaited(showFileReady(bytes: bytes, name: filename, mime: mime));
    return;
  }
  _download(filename, bytes, mime);
}

/// Triggers a browser download of raw [bytes] — an .xlsx is a zip, and
/// a UTF-8 BOM in front of a zip makes it an unopenable file, so this
/// deliberately does NOT reuse the text path.
Future<void> downloadBytesFile(
    String filename, Uint8List bytes, String mime) async {
  if (fileHandOver.needsFreshTap) {
    unawaited(showFileReady(bytes: bytes, name: filename, mime: mime));
    return;
  }
  _download(filename, bytes, mime);
}
