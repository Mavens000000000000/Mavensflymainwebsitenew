import 'dart:typed_data';

import '../app_messenger.dart';
import 'pdf_open_stub.dart' if (dart.library.js_interop) 'pdf_open_web.dart';

export 'pdf_open_stub.dart' if (dart.library.js_interop) 'pdf_open_web.dart'
    show openPdfInNewTab, downloadPdfBytes, printPdfBytes;

/// Turns a human document title into a filename a browser will accept.
///
/// The old `Printing.layoutPdf(name:)` argument was a *print job* name, so it
/// was allowed to contain em dashes, slashes and spaces. A `download`
/// attribute is a real filename: Chrome silently rewrites `/` and Windows
/// refuses `\ : * ? " < > |` outright, so a quotation titled
/// "Umrah — Feb/Mar" would have landed as something the customer could not
/// find.
String pdfFileName(String title) {
  final cleaned = title
      .replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '')
      .replaceAll(RegExp(r'[\\/:*?"<>|]'), '-')
      .replaceAll('—', '-')
      .replaceAll('–', '-')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAll(' ', '-')
      .replaceAll(RegExp(r'-{2,}'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final base = cleaned.isEmpty ? 'MavensFly-document' : cleaned;
  // Keep well under the 255-byte limit every filesystem shares.
  final trimmed = base.length > 120 ? base.substring(0, 120) : base;
  return '$trimmed.pdf';
}

/// One click, one file. [title] is a human document title — the extension and
/// filename-safety are handled here.
///
/// This replaces `Printing.layoutPdf`, whose web implementation renders into a
/// hidden iframe and opens the OS **print** dialog; saving a copy then took a
/// further "Destination -> Save as PDF" plus a folder pick. Downloading is
/// what the desk actually wants; anyone who needs paper can still print from
/// the browser's own PDF viewer.
Future<void> deliverPdf(Uint8List bytes, String title) async {
  final name = pdfFileName(title);
  try {
    await downloadPdfBytes(bytes, name);
  } catch (_) {
    // A download that fails does so silently in the browser; without this the
    // press is indistinguishable from a working one. Plain words only —
    // no raw exception text for the operator (Console UX Phase 1, item 18).
    showRootSnack('Could not save $name to your downloads. Try again.',
        error: true);
    rethrow;
  }
  showRootSnack('Saved $name to your downloads.');
}

/// Opens the document in the browser's PDF viewer in a new tab (view first,
/// then download or print from there).
///
/// A popup blocker can eat the new tab without any visible sign, which
/// reads exactly like a broken button — so a blocked preview says so,
/// in words, with the way out.
Future<void> previewPdf(Uint8List bytes, String title) async {
  final opened = await openPdfInNewTab(bytes, pdfFileName(title));
  if (!opened) {
    showRootSnack(
        'Your browser blocked the preview tab. Allow popups for this '
        'site, or use Download instead.',
        error: true);
  }
}

/// Straight to the print dialog — for the rare document a user genuinely
/// wants on paper rather than on disk.
Future<void> printPdf(Uint8List bytes, String title) =>
    printPdfBytes(bytes, pdfFileName(title));

/// The one guarded runner for admin PDF work: shows "Preparing…" while
/// the document builds, and turns any render/deliver failure into a
/// plain-words message instead of an unhandled exception behind a dead
/// button.
///
/// This is the admin-side counterpart of `LazyPdf._run` (which guards
/// the public site's deferred loads): same contract, but through the
/// root messenger so it works from the many `onPressed` handlers that
/// have no useful `BuildContext` of their own. [deliverPdf] replaces
/// the "Preparing…" message with "Saved …" on success; on failure its
/// own message is replaced by the plain one here — either way the
/// operator is never left guessing. Returns whether the job finished.
Future<bool> runPdfGuarded(Future<void> Function() body,
    {String label = 'PDF'}) async {
  showRootSnack('Preparing the $label…',
      duration: const Duration(seconds: 20));
  try {
    await body();
    return true;
  } catch (_) {
    showRootSnack('Could not build the $label. Please try again.',
        error: true);
    return false;
  }
}
