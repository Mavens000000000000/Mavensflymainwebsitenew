import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../app_messenger.dart';
import 'pdf_open_stub.dart' if (dart.library.js_interop) 'pdf_open_web.dart'
    as io;
import 'share_outcome.dart';

/// How a finished file is handed over: share sheet, new tab, download.
///
/// The owner (19 Dec): "On my iPhone I was trying to download the
/// statement and send it to a travel agent, but the screen was stuck at
/// the download button." Safari on an iPhone or iPad lets a page share,
/// open or save a file only straight from a tap. Building the document
/// first uses that tap up, so the console's old one-step download did
/// nothing (and from a Home Screen icon a download can never work).
/// On those devices the console now builds the file, then shows a small
/// "Your file is ready" sheet whose buttons are fresh taps.
///
/// A class so a test can stand in for the browser.
class FileHandOver {
  const FileHandOver();

  bool get needsFreshTap => io.needsFreshTap;
  bool get isHomeScreenApp => io.isHomeScreenApp;

  Future<ShareOutcome> share(
          Uint8List bytes, String name, String mime, String? text) =>
      io.shareBytesRaw(bytes, name, text: text, mime: mime);

  Future<bool> open(Uint8List bytes, String name, String mime) =>
      io.openBytesInNewTab(bytes, name, mime);

  void save(Uint8List bytes, String name, String mime) =>
      io.saveBytesNow(bytes, name, mime);

  /// The one-step download on a computer: straight into the browser's
  /// download list. Awaitable so a caller can say when it could not start.
  Future<void> download(Uint8List bytes, String name, String mime) =>
      io.downloadBytesNow(bytes, name, mime);
}

/// The hand-over in use. Tests replace it.
FileHandOver fileHandOver = const FileHandOver();

/// True when a file goes through the "Your file is ready" sheet instead
/// of being saved at once: a caller must not then say "Saved" or "in
/// your downloads".
bool get savesThroughSheet => fileHandOver.needsFreshTap;

/// The console's look for the sheet, set while the console is open
/// (the sheet opens on the root navigator, outside the console's own
/// Theme). Null on the public website, which keeps its own look.
ThemeData? fileReadyTheme;

/// Whether the browser can show this kind of file in a tab.
bool _canOpen(String mime) =>
    mime == 'application/pdf' || mime.startsWith('image/');

String _size(int bytes) => bytes >= 1024 * 1024
    ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
    : '${(bytes / 1024).ceil()} KB';

/// Shows the "Your file is ready" sheet over whatever is on screen.
/// Returns when it closes. With no screen to show it on (a test with
/// no app, a page still loading) it says so in a message instead.
Future<void> showFileReady({
  required Uint8List bytes,
  required String name,
  required String mime,
  String? shareText,
}) async {
  final context = rootNavigatorKey.currentContext;
  if (context == null) {
    showRootSnack('Your file is ready, but this screen cannot show it. '
        'Please try again.',
        error: true);
    return;
  }
  // The job's "Preparing…" message has nothing left to say: the sheet
  // speaks now, and no "Download started" message comes to replace it.
  rootMessengerKey.currentState?.hideCurrentSnackBar();
  final look = fileReadyTheme;
  await showDialog<void>(
    context: context,
    builder: (_) {
      final sheet = FileReadySheet(
          bytes: bytes, name: name, mime: mime, shareText: shareText);
      return look == null ? sheet : Theme(data: look, child: sheet);
    },
  );
}

/// The sheet. Every button calls the browser first thing in its own
/// tap, before anything is awaited, so the phone accepts it.
class FileReadySheet extends StatefulWidget {
  const FileReadySheet({
    super.key,
    required this.bytes,
    required this.name,
    required this.mime,
    this.shareText,
  });

  final Uint8List bytes;
  final String name;
  final String mime;
  final String? shareText;

  @override
  State<FileReadySheet> createState() => _FileReadySheetState();
}

class _FileReadySheetState extends State<FileReadySheet> {
  String? _note;

  void _say(String words) {
    if (mounted) setState(() => _note = words);
  }

  bool get _canSave => !fileHandOver.isHomeScreenApp;

  /// Closes this sheet only: by the time a share or a new page answers,
  /// another window may be on top of it.
  void _close(ModalRoute<dynamic>? route) {
    if (!mounted || route == null || !route.isActive) return;
    final nav = Navigator.of(context);
    if (route.isCurrent) {
      nav.pop();
    } else {
      nav.removeRoute(route);
    }
  }

  void _share() {
    final route = ModalRoute.of(context);
    final going = fileHandOver.share(
        widget.bytes, widget.name, widget.mime, widget.shareText);
    going.then((outcome) {
      switch (outcome) {
        case ShareOutcome.shared:
          _close(route);
        case ShareOutcome.cancelled:
          break;
        case ShareOutcome.needsTap:
          _say('The share screen did not open. Tap Share again.');
        case ShareOutcome.unsupported:
          _say(_canSave
              ? 'This browser cannot share files. Tap Save instead.'
              : _canOpen(widget.mime)
                  ? 'This browser cannot share files. Tap Open, then '
                      'share it from there.'
                  : 'This browser cannot share this file. Open the '
                      'console in Safari and try again.');
      }
    }, onError: (_) => _say('That did not work. Tap Share again.'));
  }

  void _open() {
    final route = ModalRoute.of(context);
    final going = fileHandOver.open(widget.bytes, widget.name, widget.mime);
    going.then((opened) {
      if (opened) {
        _close(route);
      } else {
        _say(_canSave
            ? 'The browser did not open a new page. Tap Share or Save '
                'instead.'
            : 'The browser did not open a new page. Tap Share instead.');
      }
    }, onError: (_) => _say('That did not work. Tap Share instead.'));
  }

  void _save() {
    fileHandOver.save(widget.bytes, widget.name, widget.mime);
    Navigator.of(context).pop();
    showRootSnack('Saving ${widget.name}. On an iPhone it goes to Files '
        '› Downloads.');
  }

  @override
  Widget build(BuildContext context) {
    final canSave = _canSave;
    final canOpen = _canOpen(widget.mime);
    return AlertDialog(
      key: const ValueKey('file-ready-sheet'),
      title: const Text('Your file is ready'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.name,
              style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(_size(widget.bytes.length)),
          const SizedBox(height: 12),
          const Text('Share sends it to WhatsApp, Mail or Files.'),
          if (_note != null) ...[
            const SizedBox(height: 12),
            Text(_note!,
                key: const ValueKey('file-ready-note'),
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ],
      ),
      actionsOverflowDirection: VerticalDirection.down,
      actionsOverflowButtonSpacing: 8,
      actions: [
        TextButton(
          key: const ValueKey('file-ready-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        if (canSave)
          OutlinedButton.icon(
            key: const ValueKey('file-ready-save'),
            icon: const Icon(Icons.download_outlined, size: 18),
            label: const Text('Save'),
            onPressed: _save,
          ),
        if (canOpen)
          OutlinedButton.icon(
            key: const ValueKey('file-ready-open'),
            icon: const Icon(Icons.open_in_new, size: 18),
            label: const Text('Open'),
            onPressed: _open,
          ),
        FilledButton.icon(
          key: const ValueKey('file-ready-share'),
          icon: const Icon(Icons.ios_share, size: 18),
          label: const Text('Share'),
          onPressed: _share,
        ),
      ],
    );
  }
}
