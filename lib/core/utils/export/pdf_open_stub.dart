import 'dart:typed_data';

import 'package:printing/printing.dart';

/// Non-web fallback: no browser tabs — use the system print dialog.
/// Always reports success: the dialog itself is the feedback.
Future<bool> openPdfInNewTab(Uint8List bytes, String filename) async {
  await Printing.layoutPdf(onLayout: (_) async => bytes, name: filename);
  return true;
}

/// Non-web fallback for a download. There is no downloads folder to write to
/// from a sandboxed app, so hand the file to the platform's share/save sheet —
/// which is what "save this document" means on Android and iOS, and keeps
/// this path meaningful for the future mobile client.
Future<void> downloadPdfBytes(Uint8List bytes, String filename) =>
    Printing.sharePdf(bytes: bytes, filename: filename);

/// System print dialog.
Future<void> printPdfBytes(Uint8List bytes, String filename) =>
    Printing.layoutPdf(onLayout: (_) async => bytes, name: filename);
