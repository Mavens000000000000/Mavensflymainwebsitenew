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

/// How long a file's temporary address (its blob: URL) stays valid after
/// the console hands it to the browser. A "Save as" window, the iPhone's
/// "Do you want to download?" question, a virus scan and a slow disk all
/// fit inside five minutes. The address is not free: the browser keeps a
/// second copy of the file's bytes for as long as it is registered (a
/// Blob is a copy, not a view), which for the console's files is small,
/// and closing the page frees it in any case. Safari keeps its own hold
/// on the file while its "Do you want to download?" question is open
/// (WebKit, PolicyChecker::extendBlobURLLifetimeIfNecessary), so a slow
/// answer there does not depend on this clock.
const Duration kBlobKeepAlive = Duration(minutes: 5);

const String _pdfMime = 'application/pdf';

/// The file's temporary address. The browser holds the bytes while the
/// address is registered; it is freed after [kBlobKeepAlive]. This is the
/// only place in the console that revokes one.
String _objectUrlFor(Uint8List bytes, String mime) {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime));
  final url = web.URL.createObjectURL(blob);
  Future.delayed(kBlobKeepAlive, () => web.URL.revokeObjectURL(url));
  return url;
}

/// One line in the browser's console per hand-over, so a screenshot of
/// the console shows what the page did and when. Never throws.
void _note(String what, String filename, int size, String mime, String extra) {
  try {
    web.console.log('[mavensfly] $what: $filename ($size B, $mime); $extra'.toJS);
  } catch (_) {}
}

/// Opens any file the browser can show (PDF, image) in a new tab.
/// False when the browser refused the tab.
Future<bool> openBytesInNewTab(
    Uint8List bytes, String filename, String mime) async {
  final url = _objectUrlFor(bytes, mime);
  final opened = web.window.open(url, '_blank') != null;
  _note('open in new tab', filename, bytes.length, mime,
      opened ? 'tab opened' : 'tab refused');
  return opened;
}

/// Saves a file through the browser's download list: the one recipe for
/// every PDF, spreadsheet, CSV, zip, backup and vault file. Synchronous,
/// so a call from a tap keeps that tap. The link is in the document when
/// it is clicked and leaves it on the next turn; the address lives on for
/// [kBlobKeepAlive]. The page cannot see whether the browser finishes the
/// download: only the browser's own list shows that.
void saveBytesNow(Uint8List bytes, String filename, String mime) {
  final url = _objectUrlFor(bytes, mime);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = filename
    ..rel = 'noopener'
    ..style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  Future.delayed(Duration.zero, () => anchor.remove());
  _note('download started', filename, bytes.length, mime,
      'address kept ${kBlobKeepAlive.inMinutes} min');
}

/// The one-step download on a computer, as a Future so a caller can await
/// it and say when it could not start. Same recipe as [saveBytesNow].
Future<void> downloadBytesNow(
        Uint8List bytes, String filename, String mime) async =>
    saveBytesNow(bytes, filename, mime);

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

/// PDF in the browser's own viewer (view, download and print from there).
/// Returns whether the tab actually opened: a popup blocker hands back
/// null, and the caller turns the `false` into words.
Future<bool> openPdfInNewTab(Uint8List bytes, String filename) =>
    openBytesInNewTab(bytes, filename, _pdfMime);

/// Straight to the user's downloads folder: no print dialog, no extra tab.
Future<void> downloadPdfBytes(Uint8List bytes, String filename) =>
    downloadBytesNow(bytes, filename, _pdfMime);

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
