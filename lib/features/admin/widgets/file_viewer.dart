/// Shows a PDF or a picture on the screen, with its own scroll, and
/// offers the download from there.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/utils/app_messenger.dart';
import '../../../core/utils/export/file_ready_sheet.dart';
import '../../../core/utils/export/csv_download_stub.dart'
    if (dart.library.js_interop) '../../../core/utils/export/csv_download_web.dart';
import '../../../core/utils/export/pdf_open_stub.dart'
    if (dart.library.js_interop) '../../../core/utils/export/pdf_open_web.dart';

bool _isPdf(String name, String mime) =>
    mime.toLowerCase().contains('pdf') || name.toLowerCase().endsWith('.pdf');

bool _isImage(String name, String mime) =>
    mime.toLowerCase().startsWith('image/') ||
    RegExp(r'\.(png|jpe?g|webp|gif)$').hasMatch(name.toLowerCase());

/// Opens [bytes] in the viewer. A file that is neither a PDF nor a
/// picture is downloaded instead.
Future<void> showFileViewer(BuildContext context,
    {required String name,
    required Uint8List bytes,
    String mime = '',
    Future<void> Function()? onWhatsApp}) async {
  final pdf = _isPdf(name, mime);
  if (!pdf && !_isImage(name, mime)) {
    await downloadBytesFile(name, bytes, mime);
    if (!savesThroughSheet) showRootSnack('Download started: $name.');
    return;
  }
  if (!context.mounted) return;
  await showDialog<void>(
      context: context,
      builder: (_) => _FileViewer(
          name, bytes, pdf ? 'application/pdf' : mime, pdf, onWhatsApp));
}

class _FileViewer extends StatefulWidget {
  const _FileViewer(
      this.name, this.bytes, this.mime, this.pdf, this.onWhatsApp);

  /// Sends the file to a customer; null hides the button.
  final Future<void> Function()? onWhatsApp;
  final String name;
  final Uint8List bytes;
  final String mime;
  final bool pdf;

  @override
  State<_FileViewer> createState() => _FileViewerState();
}

class _FileViewerState extends State<_FileViewer> {
  final _scroll = ScrollController();
  double _zoom = 1;

  /// The PDF's pages as pictures, in order, as each one is drawn.
  final _pages = <Uint8List>[];
  bool _drawing = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (widget.pdf) _draw();
  }

  Future<void> _draw() async {
    setState(() => _drawing = true);
    try {
      // A copy: New tab and Download still need the bytes afterwards.
      await for (final page in Printing.raster(
          Uint8List.fromList(widget.bytes),
          dpi: 130)) {
        final png = await page.toPng();
        if (!mounted) return;
        setState(() => _pages.add(png));
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
    if (mounted) setState(() => _drawing = false);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Page under page, one scroll bar for the whole document.
  Widget _document(BoxConstraints box) {
    if (_failed && _pages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Text(
              'This PDF could not be shown here. Use New tab or Download.',
              key: const ValueKey('file-viewer-failed'),
              textAlign: TextAlign.center,
              style: AppType.body(color: Colors.white)),
        ),
      );
    }
    if (_pages.isEmpty) {
      return const Center(
          child: CircularProgressIndicator(color: Colors.white));
    }
    final gap = box.maxWidth < 700 ? 0.0 : 32.0;
    final fit = box.maxWidth - gap > 900 ? 900.0 : box.maxWidth - gap;
    final width = fit * _zoom;
    return Scrollbar(
      controller: _scroll,
      thumbVisibility: true,
      child: SingleChildScrollView(
        key: const ValueKey('file-viewer-pages'),
        controller: _scroll,
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: box.maxWidth),
            child: Column(children: [
              for (final (i, png) in _pages.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Container(
                    width: width,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      boxShadow: [
                        BoxShadow(color: Colors.black38, blurRadius: 8),
                      ],
                    ),
                    child: Image.memory(png,
                        key: ValueKey('file-viewer-page-${i + 1}'),
                        fit: BoxFit.fitWidth,
                        errorBuilder: noPicture(),
                        gaplessPlayback: true),
                  ),
                ),
              if (_drawing)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white)),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _picture(BoxConstraints box) => Scrollbar(
        controller: _scroll,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _scroll,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: box.maxWidth * _zoom,
              child: Image.memory(widget.bytes,
                  key: const ValueKey('file-viewer-image'),
                  fit: BoxFit.fitWidth,
                  // The ground is dark here, and Download stands above.
                  errorBuilder: noPicture(color: Colors.white)),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final phone = size.width < 700;
    final close = IconButton(
        key: const ValueKey('file-viewer-close'),
        tooltip: 'Close',
        onPressed: () => Navigator.pop(context),
        icon: const Icon(Icons.close));
    final send = widget.onWhatsApp == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(left: 8, right: 4),
            child: FilledButton.icon(
                key: const ValueKey('file-viewer-whatsapp'),
                style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF128C4A),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 14)),
                onPressed: widget.onWhatsApp,
                icon: const Icon(Icons.send_rounded, size: 18),
                label: const Text('WhatsApp')),
          );
    final name = Expanded(
      child: Text(widget.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppType.body().copyWith(fontWeight: FontWeight.w600)),
    );
    final pageCount = widget.pdf && _pages.isNotEmpty
        ? Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
                '${_pages.length} page${_pages.length == 1 ? '' : 's'}'
                '${_drawing ? '…' : ''}',
                key: const ValueKey('file-viewer-page-count'),
                style: AppType.bodySmall(color: cc.textSecondary)),
          )
        : const SizedBox.shrink();
    final zoom = [
      IconButton(
          key: const ValueKey('file-viewer-zoom-out'),
          tooltip: 'Smaller',
          onPressed:
              _zoom <= 0.5 ? null : () => setState(() => _zoom -= 0.25),
          icon: const Icon(Icons.zoom_out)),
      Text('${(_zoom * 100).round()}%',
          style: AppType.bodySmall(color: cc.textSecondary)),
      IconButton(
          key: const ValueKey('file-viewer-zoom-in'),
          tooltip: 'Larger',
          onPressed: _zoom >= 4 ? null : () => setState(() => _zoom += 0.25),
          icon: const Icon(Icons.zoom_in)),
    ];
    Future<void> newTab() async {
      if (!await openPdfInNewTab(widget.bytes, widget.name)) {
        showRootSnack('The browser blocked the new tab. Use Download.',
            error: true);
      }
    }

    Future<void> download() async {
      await downloadBytesFile(widget.name, widget.bytes, widget.mime);
      if (!savesThroughSheet) {
        showRootSnack('Download started: ${widget.name}.');
      }
    }

    // A phone: the viewer is the whole screen, Close is first and
    // always in reach, and the tools sit on their own line.
    final bar = phone
        ? Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 0),
              child: Row(children: [
                close,
                const SizedBox(width: 4),
                name,
                send,
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 4, 4),
              child: Row(children: [
                pageCount,
                const Spacer(),
                ...zoom,
                if (widget.pdf)
                  IconButton(
                      key: const ValueKey('file-viewer-new-tab'),
                      tooltip: 'Open in a new tab',
                      onPressed: newTab,
                      icon: const Icon(Icons.open_in_new)),
                IconButton(
                    key: const ValueKey('file-viewer-download'),
                    tooltip: 'Download',
                    onPressed: download,
                    icon: const Icon(Icons.download_outlined)),
              ]),
            ),
          ])
        : Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.md, 8, 8, 8),
            child: Row(children: [
              Icon(
                  widget.pdf
                      ? Icons.picture_as_pdf_outlined
                      : Icons.image_outlined,
                  size: 20,
                  color: cc.textSecondary),
              const SizedBox(width: 8),
              name,
              pageCount,
              ...zoom,
              if (widget.pdf)
                TextButton.icon(
                    key: const ValueKey('file-viewer-new-tab'),
                    onPressed: newTab,
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: const Text('New tab')),
              FilledButton.tonalIcon(
                  key: const ValueKey('file-viewer-download'),
                  onPressed: download,
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: const Text('Download')),
              send,
              close,
            ]),
          );
    return Dialog(
      key: const ValueKey('file-viewer'),
      insetPadding: EdgeInsets.all(phone ? 0 : 28),
      shape: phone ? const RoundedRectangleBorder() : null,
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: phone ? size.width : 1100,
        height: size.height,
        child: SafeArea(
          child: Column(children: [
          bar,
          Divider(height: 1, color: cc.line),
          Expanded(
            child: ColoredBox(
              color: const Color(0xFF525659),
              child: LayoutBuilder(
                  builder: (_, box) =>
                      widget.pdf ? _document(box) : _picture(box)),
            ),
          ),
        ]),
        ),
      ),
    );
  }
}

/// What stands where a picture cannot be drawn: a damaged file, or a kind
/// this browser does not know. Without it the console behind the window was
/// taken away with the picture. With [bytes] the file is handed over from
/// here; without them the window has its own Download.
ImageErrorWidgetBuilder noPicture(
        {String name = '', Uint8List? bytes, Color? color}) =>
    (context, error, stack) => Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('This picture cannot be shown here. Download it.',
                    key: const ValueKey('no-picture'),
                    textAlign: TextAlign.center,
                    style: AppType.body(color: color)),
                if (bytes != null) ...[
                  const SizedBox(height: AppSpace.sm),
                  OutlinedButton.icon(
                      onPressed: () => downloadBytesFile(name, bytes, ''),
                      icon: const Icon(Icons.download_outlined, size: 16),
                      label: const Text('Download')),
                ],
              ]),
        );
