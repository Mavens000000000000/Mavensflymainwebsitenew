import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:printing/printing.dart';
import 'package:web/web.dart' as web;

import 'share_outcome.dart';

/// An iPhone, iPod or iPad (iPadOS reports itself as a Mac with a touch
/// screen). Every browser there runs on Safari's engine, which lets a
/// page share, open or save a file only straight from a tap, so the
/// console shows a "file is ready" sheet instead of acting on its own
/// after the document has been built.
bool get needsFreshTap {
  try {
    final nav = web.window.navigator;
    final ua = nav.userAgent;
    if (RegExp(r'iPhone|iPad|iPod').hasMatch(ua)) return true;
    return ua.contains('Macintosh') && nav.maxTouchPoints > 1;
  } catch (_) {
    return false;
  }
}

/// The console opened from a Home Screen icon. There is no downloads
/// folder there, so "Save" is not offered; Share and Open are.
bool get isHomeScreenApp {
  // Only an iPhone/iPad Home Screen app cannot save a file; the console
  // installed on a computer or an Android phone saves as usual.
  if (!needsFreshTap) return false;
  try {
    if (web.window.matchMedia('(display-mode: standalone)').matches) {
      return true;
    }
  } catch (_) {}
  try {
    final v = (web.window.navigator as JSObject)
        .getProperty<JSAny?>('standalone'.toJS);
    return v != null && v.dartify() == true;
  } catch (_) {
    return false;
  }
}

/// Opens any file the browser can show (PDF, image) in a new tab.
/// False when the browser refused the tab.
Future<bool> openBytesInNewTab(
    Uint8List bytes, String filename, String mime) async {
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: mime),
  );
  final url = web.URL.createObjectURL(blob);
  final opened = web.window.open(url, '_blank') != null;
  Future.delayed(
      const Duration(minutes: 2), () => web.URL.revokeObjectURL(url));
  return opened;
}

/// Saves a file through a download link. Called straight from a tap.
void saveBytesNow(Uint8List bytes, String filename, String mime) {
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

/// Hands a file to the system share sheet (WhatsApp, Mail, Files,
/// Print). The share call is made before anything is awaited, so a
/// call from a tap keeps that tap.
Future<ShareOutcome> shareBytesRaw(Uint8List bytes, String filename,
    {String? text, String mime = 'application/pdf'}) async {
  final web.Navigator nav;
  final web.ShareData data;
  try {
    nav = web.window.navigator;
    final file = web.File(
      [bytes.toJS].toJS,
      filename,
      web.FilePropertyBag(type: mime),
    );
    data = text == null
        ? web.ShareData(files: [file].toJS)
        : web.ShareData(files: [file].toJS, text: text);
    if (!nav.canShare(data)) return ShareOutcome.unsupported;
  } catch (_) {
    return ShareOutcome.unsupported;
  }
  try {
    await nav.share(data).toDart;
    return ShareOutcome.shared;
  } catch (e) {
    final s = '$e';
    if (s.contains('AbortError')) return ShareOutcome.cancelled;
    if (s.contains('NotAllowedError')) return ShareOutcome.needsTap;
    return ShareOutcome.unsupported;
  }
}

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
///
/// Returns whether the tab actually opened. `window.open` hands back
/// null when a popup blocker eats the call, and a blocked preview is
/// otherwise indistinguishable from a working one — the caller turns
/// the `false` into words the operator can act on.
Future<bool> openPdfInNewTab(Uint8List bytes, String filename) async {
  var opened = false;
  _withObjectUrl(bytes, (url) {
    opened = web.window.open(url, '_blank') != null;
  }, const Duration(minutes: 2));
  return opened;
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

/// What a share attempt did — three answers, because the caller's
/// next step differs for each: `shared` is done, `cancelled` means
/// the operator closed the share sheet (do nothing more), and
/// `unsupported` means this browser cannot share files (fall back to
/// download + attach).
enum PdfShareResult { shared, cancelled, unsupported }

/// Hands the PDF to the operating system's share sheet as a real
/// file (Web Share API, level 2) — the route that restores sharing
/// for documents with no stored link: since the 2026-12-05 Drive
/// removal nothing stores quotation PDFs, so a `wa.me`/`mailto:` URL
/// has no link to carry, but the rendered bytes can ride the share
/// sheet into WhatsApp or Mail directly.
///
/// `canShare` is asked first: browsers without file sharing answer
/// false (and older ones lack the methods entirely — the call throws,
/// which the catch reads as unsupported). A rejected share whose
/// error is AbortError is the operator cancelling, not a failure.
Future<PdfShareResult> sharePdfBytes(Uint8List bytes, String filename,
    {String? text, String mime = 'application/pdf'}) async {
  switch (await shareBytesRaw(bytes, filename, text: text, mime: mime)) {
    case ShareOutcome.shared:
      return PdfShareResult.shared;
    case ShareOutcome.cancelled:
      return PdfShareResult.cancelled;
    // A refused share (the tap was used up) falls back the way an
    // unsupported one always has: the caller saves the file, which on
    // an iPhone opens the "file is ready" sheet.
    case ShareOutcome.unsupported:
    case ShareOutcome.needsTap:
      return PdfShareResult.unsupported;
  }
}
