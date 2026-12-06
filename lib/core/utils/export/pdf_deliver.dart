import 'dart:typed_data';

import '../app_messenger.dart';
import 'pdf_open_stub.dart' if (dart.library.js_interop) 'pdf_open_web.dart';

export 'pdf_open_stub.dart' if (dart.library.js_interop) 'pdf_open_web.dart'
    show
        openPdfInNewTab,
        downloadPdfBytes,
        printPdfBytes,
        sharePdfBytes,
        PdfShareResult;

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

/// Marks a failure that [deliverPdf] has already explained to the
/// operator, so [runPdfGuarded] does not overwrite the accurate
/// "Could not save …" message with its generic "Could not build …"
/// one (audit N-3: a downloads failure must not read as a render
/// failure). Private to this file — the runner below is the only
/// catcher that needs to tell the two apart; everyone else still
/// sees an ordinary throw.
class _DeliverFailed implements Exception {
  const _DeliverFailed();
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
  if (bytes.isEmpty) {
    // A degenerate render must not land in Downloads as an empty file
    // with a "Saved" message (audit N-6).
    showRootSnack('Could not save $name — the document came out empty. '
        'Please try again.',
        error: true);
    throw const _DeliverFailed();
  }
  try {
    await downloadPdfBytes(bytes, name);
  } catch (_) {
    // A download that fails does so silently in the browser; without this the
    // press is indistinguishable from a working one. Plain words only —
    // no raw exception text for the operator (Console UX Phase 1, item 18).
    showRootSnack('Could not save $name to your downloads. Try again.',
        error: true);
    throw const _DeliverFailed();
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
  if (bytes.isEmpty) {
    showRootSnack('Could not preview the document — it came out empty. '
        'Please try again.',
        error: true);
    return;
  }
  final opened = await openPdfInNewTab(bytes, pdfFileName(title));
  if (!opened) {
    showRootSnack(
        'Your browser blocked the preview tab. Allow popups for this '
        'site, or use Download instead.',
        error: true);
  }
}

/// Hands the document to the system share sheet as a file, with an
/// optional covering [text]. For documents with no stored link (the
/// post-Drive-removal norm) this is the share route: the bytes ride
/// into WhatsApp/Mail directly instead of a URL nobody hosts.
///
/// Returns what happened so the caller can fall back honestly:
/// `unsupported` › download the PDF and open the channel for a manual
/// attach; `cancelled` › the operator closed the sheet, do nothing.
Future<PdfShareResult> sharePdf(Uint8List bytes, String title,
    {String? text}) async {
  if (bytes.isEmpty) {
    showRootSnack('Could not share the document — it came out empty. '
        'Please try again.',
        error: true);
    return PdfShareResult.unsupported;
  }
  return sharePdfBytes(bytes, pdfFileName(title), text: text);
}

/// Straight to the print dialog — for the rare document a user genuinely
/// wants on paper rather than on disk.
Future<void> printPdf(Uint8List bytes, String title) {
  if (bytes.isEmpty) {
    // Guarded callers turn this into the plain "Could not build …"
    // message; an empty print job must never reach the dialog.
    throw StateError('The document came out empty.');
  }
  return printPdfBytes(bytes, pdfFileName(title));
}

/// One PDF job at a time, console-wide. The buttons that call
/// [runPdfGuarded] stay enabled while a document renders (most are
/// stateless tear-offs with nowhere to keep a busy flag), so a
/// double-click used to render twice and download twice — and two
/// overlapping runs stomped each other's messages, because
/// [showRootSnack] replaces rather than queues (audit N-2). The guard
/// lives here, inside the one runner every guarded caller already
/// goes through, so no call site needs its own flag. A press that
/// arrives while a job is running is told to wait and returns false;
/// the running job is never disturbed.
bool _pdfInFlight = false;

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
  if (_pdfInFlight) {
    showRootSnack('A PDF is already being prepared. '
        'Please wait for it to finish.');
    return false;
  }
  _pdfInFlight = true;
  showRootSnack('Preparing the $label…',
      duration: const Duration(seconds: 20));
  try {
    await body();
    return true;
  } on _DeliverFailed {
    // deliverPdf already showed the accurate "Could not save …"
    // message — replacing it here would blame the render for a
    // downloads failure (audit N-3).
    return false;
  } catch (_) {
    showRootSnack('Could not build the $label. Please try again.',
        error: true);
    return false;
  } finally {
    _pdfInFlight = false;
  }
}
