import 'dart:typed_data';

import 'package:printing/printing.dart';

import 'share_outcome.dart';

/// Outside a browser there is no tap to lose: never ask for one.
bool get needsFreshTap => false;

/// Outside a browser there is no Home Screen web app.
bool get isHomeScreenApp => false;

/// No browser tabs outside a browser.
Future<bool> openBytesInNewTab(
        Uint8List bytes, String filename, String mime) async =>
    false;

/// No downloads folder outside a browser; the share sheet saves.
void saveBytesNow(Uint8List bytes, String filename, String mime) {}

/// Non-web: the platform share/save sheet stands in for the download list.
/// [mime] is not carried: Printing.sharePdf offers every file as a PDF.
/// Harmless while the console ships on the web only (tests replace
/// [fileHandOver]); a native client needs a share with the real type.
Future<void> downloadBytesNow(Uint8List bytes, String filename, String mime) =>
    Printing.sharePdf(bytes: bytes, filename: filename);

/// The platform share/save sheet via Printing.
Future<ShareOutcome> shareBytesRaw(Uint8List bytes, String filename,
    {String? text, String mime = 'application/pdf'}) async {
  try {
    await Printing.sharePdf(bytes: bytes, filename: filename);
    return ShareOutcome.shared;
  } catch (_) {
    return ShareOutcome.unsupported;
  }
}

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
    downloadBytesNow(bytes, filename, 'application/pdf');

/// System print dialog.
Future<void> printPdfBytes(Uint8List bytes, String filename) =>
    Printing.layoutPdf(onLayout: (_) async => bytes, name: filename);

/// What a share attempt did — see the web implementation.
enum PdfShareResult { shared, cancelled, unsupported }

/// Non-web share: the platform share/save sheet via Printing — the
/// same route the download fallback above already takes. [text]
/// cannot ride along on this route, so it is accepted and ignored.
Future<PdfShareResult> sharePdfBytes(Uint8List bytes, String filename,
    {String? text, String mime = 'application/pdf'}) async {
  try {
    await Printing.sharePdf(bytes: bytes, filename: filename);
    return PdfShareResult.shared;
  } catch (_) {
    return PdfShareResult.unsupported;
  }
}
