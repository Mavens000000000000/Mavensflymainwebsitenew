import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;

import '../app_messenger.dart';
import 'file_ready_sheet.dart';
import 'pdf_open_stub.dart' if (dart.library.js_interop) 'pdf_open_web.dart';
import 'share_outcome.dart';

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
  // iPhone/iPad: the tap that started this was used up building the
  // document, so the file is handed over from the "ready" sheet.
  if (fileHandOver.needsFreshTap) {
    unawaited(showFileReady(bytes: bytes, name: name, mime: _pdf));
    return;
  }
  try {
    await fileHandOver.download(bytes, name, _pdf);
  } catch (_) {
    // A download that fails to start does so silently in the browser;
    // without this the press is indistinguishable from a working one.
    // Plain words only, no raw exception text.
    showRootSnack('Could not save $name to your downloads. Try again.',
        error: true);
    throw const _DeliverFailed();
  }
  // The page cannot see whether the browser finishes a download: say what
  // is true, and offer the document at once.
  showRootSnack(
      "Download started: $name. Your browser's downloads list shows when "
      'it is complete.',
      actionLabel: 'Open', onAction: () => openPdfInNewTab(bytes, name));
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
  final name = pdfFileName(title);
  if (fileHandOver.needsFreshTap) {
    unawaited(showFileReady(bytes: bytes, name: name, mime: _pdf));
    return;
  }
  final opened = await openPdfInNewTab(bytes, name);
  if (!opened) {
    // The browser blocked the tab because the click was used up while
    // the document was built: the sheet's Open is a fresh click.
    unawaited(showFileReady(bytes: bytes, name: name, mime: _pdf));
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
  final name = pdfFileName(title);
  switch (await fileHandOver.share(bytes, name, _pdf, text)) {
    case ShareOutcome.shared:
      return PdfShareResult.shared;
    case ShareOutcome.cancelled:
      return PdfShareResult.cancelled;
    case ShareOutcome.needsTap:
      // The phone refused because the tap was used up: share from
      // the sheet's fresh tap. The caller has nothing more to do.
      unawaited(showFileReady(
          bytes: bytes, name: name, mime: _pdf, shareText: text));
      return PdfShareResult.shared;
    case ShareOutcome.unsupported:
      if (fileHandOver.needsFreshTap) {
        unawaited(showFileReady(
            bytes: bytes, name: name, mime: _pdf, shareText: text));
        return PdfShareResult.shared;
      }
      return PdfShareResult.unsupported;
  }
}

/// Straight to the print dialog — for the rare document a user genuinely
/// wants on paper rather than on disk.
Future<void> printPdf(Uint8List bytes, String title) {
  if (bytes.isEmpty) {
    // Guarded callers turn this into the plain "Could not build …"
    // message; an empty print job must never reach the dialog.
    throw StateError('The document came out empty.');
  }
  // The print dialog hangs on an iPhone; its share sheet has Print.
  if (fileHandOver.needsFreshTap) {
    unawaited(
        showFileReady(bytes: bytes, name: pdfFileName(title), mime: _pdf));
    return Future.value();
  }
  return printPdfBytes(bytes, pdfFileName(title));
}

const _pdf = 'application/pdf';

/// How long one PDF job may take before the button is given back.
/// A job that never finished (a browser promise that never settles)
/// used to hold every later press at "A PDF is already being
/// prepared" for good: the "stuck" button. Long enough that a share
/// screen left open for a while does not trip it.
@visibleForTesting
Duration pdfJobLimit = const Duration(minutes: 30); // owner: unlimited — a huge statement gets time, not a refusal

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
/// the "Preparing…" message with "Download started …" once the browser
/// has the file (on a phone, with the "Your file is ready" sheet); on
/// failure its own message is replaced by the plain one here — either way the
/// operator is never left guessing. A job that ends without a message
/// of its own (a preview opened, a print dialog closed) takes the
/// "Preparing…" message down: the document is ready, so the word is
/// no longer true. Returns whether the job finished.
Future<bool> runPdfGuarded(Future<void> Function() body,
    {String label = 'PDF'}) async {
  if (_pdfInFlight) {
    showRootSnack('A PDF is already being prepared. '
        'Please wait for it to finish.');
    return false;
  }
  _pdfInFlight = true;
  final preparing = _Preparing.show('Preparing the $label…');
  try {
    await body().timeout(pdfJobLimit);
    return true;
  } on _DeliverFailed {
    // deliverPdf already showed the accurate "Could not save …"
    // message — replacing it here would blame the render for a
    // downloads failure (audit N-3).
    return false;
  } catch (e, stack) {
    // The job limit and every other failure: plain words on screen,
    // with the real reason kept short (owner, 20 Dec: "show the real
    // reason"; 21 Dec: in plain words). The whole technical error goes
    // to the console log for whoever fixes it, never to the screen.
    debugPrint('PDF job failed ($label): $e\n$stack');
    showRootSnack(pdfFailureMessage(e), error: true);
    return false;
  } finally {
    // Here, not only after a success: a job that fails while its
    // "Preparing…" message is still waiting behind an earlier one
    // must not leave it to come up afterwards for 20 seconds. When a
    // message of the job's own has already replaced it, this only
    // repeats a hide that is under way.
    preparing?.takeDown();
    _pdfInFlight = false;
  }
}

/// What staff read when a PDF job fails. It always starts "Could not
/// build the PDF." and goes on in plain words: the common causes say
/// what to do about them; anything else ends "Please try again." with
/// the error's own words, short, in brackets ([pdfFailureReason]) —
/// unless it is a fault in the program itself ([_programFault]), whose
/// words mean nothing to staff: then the message ends at "Please try
/// again." and the words stay in the console log.
///
/// Owner, 20 Dec: show the real reason (a bare "try again" had hidden
/// a 20-page cap behind a dead button). Plan step 4, 21 Dec: the reason
/// in plain words, never the raw error, and the 30-minute wait
/// ([pdfJobLimit]) kept.
@visibleForTesting
String pdfFailureMessage(Object error) {
  const head = 'Could not build the PDF.';
  if (error is TimeoutException) {
    // The job limit ran out, or a wait inside the job did.
    return '$head It took too long: press the button again.';
  }
  final text = _errorText(error).toLowerCase();
  // The pdf package's page cap: "This widget created more than N pages".
  if (RegExp(r'more than \d+ pages').hasMatch(text)) {
    return '$head It is too long for one file: choose a shorter date '
        'range and try again.';
  }
  // One row taller than a page: "Widget won't fit into the page as its
  // height (…) exceed a page height (…)".
  if (text.contains("won't fit into the page") ||
      text.contains('exceed a page height')) {
    return '$head One entry is too long for a page: shorten its details '
        'and try again.';
  }
  if (_fontOrPicture.hasMatch(text)) {
    return '$head A font or picture could not be loaded: check the '
        'connection and try again.';
  }
  if (_noConnection.hasMatch(text)) {
    return '$head The server could not be reached: check the connection '
        'and try again.';
  }
  final why = _programFault(error, text) ? '' : pdfFailureReason(error);
  return why.isEmpty
      ? '$head Please try again.'
      : '$head Please try again. ($why)';
}

/// The error's own words for the brackets of [pdfFailureMessage]: the
/// first line only (never a stack or a dump), without the type name in
/// front ("Exception:", "Bad state:", "[plugin/code]"), web addresses,
/// file paths or file names, at most 80 characters. Empty when nothing
/// plain is left. Only the line's first 300 characters are read.
@visibleForTesting
String pdfFailureReason(Object error) {
  var s = error is PlatformException ? (error.message ?? error.code) : '$error';
  s = s
      .split('\n')
      .map((line) => line.trim())
      .firstWhere((line) => line.isNotEmpty, orElse: () => '');
  // Cut before any search below: on a very long line (a dump on one
  // line) they took seconds, and the console froze meanwhile.
  if (s.length > 300) s = String.fromCharCodes(s.runes.take(300));
  // A thrown object with nothing to say ("Instance of 'Foo'").
  if (s.startsWith('Instance of ')) return '';
  // A stack frame run into the line.
  s = s.replaceFirst(RegExp(r'\s#\d+\s.*$'), '');
  for (var before = ''; before != s;) {
    before = s;
    s = s.replaceFirst(_typePrefix, '').trimLeft();
  }
  if (_bareTypeName.hasMatch(s)) return '';
  s = s
      .replaceAll(_webAddress, ' ')
      .replaceAllMapped(_absolutePath, (m) => '${m[1]} ')
      .replaceAll(_windowsPath, ' ')
      .replaceAll(_relativePath, ' ')
      .replaceAll(_fileName, ' ')
      .replaceAll(RegExp(r'\b(?:uri|url)\s*[=:]\s*', caseSensitive: false), ' ')
      // Quotes and brackets the removals left empty.
      .replaceAll(RegExp(r'''(["'`])\s*\1'''), ' ')
      .replaceAll(RegExp(r'\(\s*\)'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAllMapped(RegExp(r'\s+([.,:;!?])'), (m) => m[1]!)
      .replaceAll(RegExp(r'[,:;]+(?=\.|$)'), '')
      .trim()
      .replaceAll(RegExp(r'^[\s,:;.\-–—]+|[\s,:;.\-–—]+$'), '');
  final chars = s.runes.toList();
  if (chars.length > 80) {
    final cut = String.fromCharCodes(chars.take(79));
    final space = cut.lastIndexOf(' ');
    s = '${(space > 40 ? cut.substring(0, space) : cut).trimRight()}…';
  }
  return s;
}

String _errorText(Object error) => error is PlatformException
    ? '${error.code} ${error.message ?? ''}'
    : '$error';

/// A fault in the program, not a cause staff can do anything about:
/// every Error but StateError (TypeError, NoSuchMethodError, RangeError
/// and IndexError, ArgumentError, LateInitializationError,
/// UnsupportedError, UnimplementedError, ConcurrentModificationError,
/// JsonUnsupportedObjectError, AssertionError, …), and the same faults
/// when they arrive as text ([text] is lower case): passed on inside an
/// Exception, or a browser's own TypeError. StateError is the program's
/// own plain sentence ("The document came out empty.") and keeps it.
bool _programFault(Object error, String text) =>
    (error is Error && error is! StateError) ||
    _programFaultWords.hasMatch(text);

final _programFaultWords = RegExp(r'null check operator|is not a subtype of'
    r'|was called on null|has not been initialized|cannot read properties of');

/// A font, an image or the logo did not load or would not read.
final _fontOrPicture = RegExp(
    r'\bfonts?\b|\btypeface|\.ttf\b|\.otf\b|\bimage|\bpicture|\blogo\b'
    r'|unable to load asset|\.png\b|\.jpe?g\b|\.webp\b');

/// The browser or the server could not be reached.
final _noConnection = RegExp(
    r'failed to fetch|xmlhttprequest|clientexception|socketexception'
    r'|network ?error|failed host lookup|\boffline\b'
    r'|connection (?:refused|reset|closed|failed|timed out)'
    r'|cloud_firestore/unavailable|service is currently unavailable');

/// "Exception: ", "Bad state: ", "FormatException: ", "RangeError
/// (index): ", "[cloud_firestore/unavailable] ", a minified type name.
final _typePrefix = RegExp(r'^(?:\[[^\]\s]{1,80}\]\s*'
    r'|minified:[\w$]+\s*:?\s*'
    r'|(?:[A-Z][\w$]*)?(?:Exception|Error)(?:\s*\([^)]*\))?\s*:\s*'
    r'|Bad state:\s*'
    r'|Invalid argument(?:\(s\))?(?:\s*\([^)]*\))?:\s*'
    r'|Unsupported operation:\s*'
    r'|Assertion failed:?\s*)');

/// Nothing but a type name: "Exception", "StateError", "minified:Ab".
final _bareTypeName =
    RegExp(r'^(?:(?:[A-Z][\w$]*)?(?:Exception|Error)|minified:[\w$]+)$');

final _webAddress = RegExp(
    r'''\b(?:https?|wss?|file|blob|package|dart|data|chrome-extension):[^\s"'()<>]+''');
final _absolutePath = RegExp(r'''(^|[\s"'(=])/(?:[^\s/"'()]+/)+[^\s"'()]*''');
final _windowsPath = RegExp(r'''\b[A-Za-z]:\\[^\s"']+''');
final _relativePath = RegExp(r'\b[\w.\-]+(?:/[\w.\-]+)+\.[A-Za-z0-9]{1,5}\b');
final _fileName = RegExp(r'\b[\w\-]+(?:\.[\w\-]+)*'
    r'\.(?:dart|m?js|cjs|json|html?|css|ttf|otf|woff2?|png|jpe?g|webp|svg|gif)\b');

/// One job's "Preparing…" message, and the one thing that knows
/// whether it is still the message on screen.
///
/// It used to stay up for its full 20 seconds after a preview or a
/// print had finished. Taking it down is not a plain "hide": the
/// messenger can only hide whichever message is current, and by the
/// time a job ends that may be somebody else's — the job's own
/// "Download started …", an Undo offer from the screen behind, a message
/// still waiting its turn ahead of this one. So the message watches itself.
/// It notes the moment it is first drawn (only the current message is
/// drawn) and the moment the messenger removes it, and [takeDown]
/// hides the current message only between those two.
class _Preparing {
  _Preparing._(this._messenger);

  /// Shows the message exactly as [showRootSnack] would — replacing
  /// whatever is up, for at most 20 seconds — and returns its handle,
  /// or null when there is no messenger to show it on.
  static _Preparing? show(String message) {
    final messenger = rootMessengerKey.currentState;
    if (messenger == null) return null;
    final preparing = _Preparing._(messenger);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: _PreparingText(message, preparing),
        duration: const Duration(seconds: 20),
      ));
    return preparing;
  }

  final ScaffoldMessengerState _messenger;

  /// The messenger's show-and-hide animation, held from the moment
  /// this message is on screen.
  Animation<double>? _bar;
  bool _removed = false;
  bool _jobEnded = false;

  void _drawn(BuildContext context) {
    if (_bar != null) return;
    final bar = context.findAncestorWidgetOfExactType<SnackBar>()?.animation;
    if (bar == null) return;
    _bar = bar..addStatusListener(_watch);
    // The job was over before this message got its turn (it waited
    // behind an earlier one, or the job took no time at all). It has
    // nothing true left to say, so it goes as soon as it has arrived.
    if (_jobEnded) {
      WidgetsBinding.instance.addPostFrameCallback((_) => takeDown());
    }
  }

  void _watch(AnimationStatus status) {
    // The messenger runs this animation back to nothing and only then
    // drops the message and starts the next one, all in one step.
    if (status != AnimationStatus.dismissed) return;
    _removed = true;
    _bar?.removeStatusListener(_watch);
  }

  /// The job is over and said nothing itself: take the message down,
  /// if it is the one on screen. Never hides any other message.
  void takeDown() {
    _jobEnded = true;
    if (_bar == null || _removed || !_messenger.mounted) return;
    _messenger.hideCurrentSnackBar();
  }
}

/// The words of the "Preparing…" message. Being drawn is how the
/// message learns that its turn on screen has come.
class _PreparingText extends StatefulWidget {
  const _PreparingText(this.message, this.owner);

  final String message;
  final _Preparing owner;

  @override
  State<_PreparingText> createState() => _PreparingTextState();
}

class _PreparingTextState extends State<_PreparingText> {
  @override
  void initState() {
    super.initState();
    widget.owner._drawn(context);
  }

  @override
  Widget build(BuildContext context) => Text(widget.message);
}
