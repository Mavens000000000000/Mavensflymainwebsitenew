import 'dart:js_interop';
import 'dart:typed_data';

import 'package:printing/printing.dart';
import 'package:web/web.dart' as web;

/// Wraps [bytes] in an object URL, hands it to [use], then frees it once the
/// browser has had time to fetch it. Revoking immediately is safe for an
/// anchor click but not for a new tab, so the two callers differ only in how
/// long they wait.
void _withObjectUrl(
    Uint8List bytes, void Function(String url) use, Duration keepAlive) {
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: 'application/pdf'),
  );
  final url = web.URL.createObjectURL(blob);
  use(url);
  Future.delayed(keepAlive, () => web.URL.revokeObjectURL(url));
}

/// Opens PDF bytes in a separate browser tab (browser's own viewer:
/// view, download and print from there).
Future<void> openPdfInNewTab(Uint8List bytes, String filename) async {
  _withObjectUrl(bytes, (url) => web.window.open(url, '_blank'),
      const Duration(minutes: 2));
}

/// Saves the PDF straight to the user's downloads folder — no print dialog,
/// no extra tab, no "Save as PDF" destination pick.
Future<void> downloadPdfBytes(Uint8List bytes, String filename) async {
  _withObjectUrl(bytes, (url) {
    final anchor = web.HTMLAnchorElement()
      ..href = url
      ..download = filename
      ..style.display = 'none';
    // Firefox only honours a click on an anchor that is in the document.
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
  }, const Duration(seconds: 30));
}

/// Opens the browser/OS print dialog for the document.
Future<void> printPdfBytes(Uint8List bytes, String filename) =>
    Printing.layoutPdf(onLayout: (_) async => bytes, name: filename);
