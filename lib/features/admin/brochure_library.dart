/// Service Catalogue › Brochures & posters: the files Sales downloads
/// and sends to customers and agents. The CEO, an Admin (Manager), the
/// Operations Department and the Accounts & Finance manager add them.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/app_messenger.dart';
import '../../core/utils/export/file_ready_sheet.dart';
import '../../core/utils/export/csv_download_stub.dart'
    if (dart.library.js_interop) '../../core/utils/export/csv_download_web.dart';
import '../../core/utils/export/pdf_open_stub.dart'
    if (dart.library.js_interop) '../../core/utils/export/pdf_open_web.dart';
import '../../data/brochure_library.dart';
import 'quotation/quotation_pdf_actions.dart' show quotationWhatsAppUrl;
import 'widgets/file_viewer.dart';
import 'widgets/entry_shell.dart';

/// Opens the upload form straight away; true when a file was added.
Future<bool> showAddBrochure(BuildContext context,
    {BrochureApi api = const BrochureApi()}) async {
  final BrochureShelf shelf;
  try {
    shelf = await api.load();
  } on BrochureFailure catch (e) {
    showRootSnack(e.message, error: true);
    return false;
  }
  if (!shelf.canUpload) {
    showRootSnack('Your account is not allowed to add brochures.',
        error: true);
    return false;
  }
  if (!context.mounted) return false;
  final added = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _AddBrochureDialog(api: api, shelf: shelf));
  return added == true;
}

class BrochureLibrary extends StatefulWidget {
  const BrochureLibrary({super.key, this.api = const BrochureApi()});
  final BrochureApi api;

  @override
  State<BrochureLibrary> createState() => _BrochureLibraryState();
}

class _BrochureLibraryState extends State<BrochureLibrary> {
  BrochureShelf? _shelf;
  String? _error;
  String _category = '';
  String _q = '';

  /// The brochure being fetched, and how far it is.
  String _working = '';
  double _progress = 0;

  /// The brochures ticked for one download.
  final _marked = <String>{};
  String _bulk = '';

  /// One file comes down as itself; several come down as one zip.
  Future<void> _downloadMarked() async {
    final picked = [
      for (final b in _shelf?.items ?? const <Brochure>[])
        if (_marked.contains(b.id)) b,
    ];
    if (picked.isEmpty) return;
    if (picked.length == 1) {
      await _download(picked.first);
      if (mounted) setState(_marked.clear);
      return;
    }
    final zip = Archive();
    final used = <String>{};
    try {
      for (var i = 0; i < picked.length; i++) {
        final b = picked[i];
        setState(() => _bulk = 'Fetching ${i + 1} of ${picked.length}');
        final bytes = await widget.api.bytes(b);
        var name = b.name;
        for (var n = 2; !used.add(name); n++) {
          name = '$n-${b.name}';
        }
        zip.addFile(ArchiveFile(name, bytes.length, bytes));
      }
      final out = Uint8List.fromList(ZipEncoder().encode(zip));
      await downloadBytesFile(
          'MavensFLY-brochures-${picked.length}.zip', out, 'application/zip');
      if (!savesThroughSheet) {
        showRootSnack(
            'Download started: one zip file with ${picked.length} files.');
      }
      if (mounted) setState(_marked.clear);
    } on BrochureFailure catch (e) {
      showRootSnack(e.message, error: true);
    } catch (_) {
      showRootSnack('The files could not be fetched. Try again.',
          error: true);
    } finally {
      if (mounted) setState(() => _bulk = '');
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final shelf = await widget.api.load();
      if (mounted) {
        setState(() {
          _shelf = shelf;
          _error = null;
        });
      }
    } on BrochureFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The brochures could not be loaded.');
      }
    }
  }

  Future<Uint8List?> _fetch(Brochure b) async {
    setState(() {
      _working = b.id;
      _progress = 0;
    });
    try {
      return await widget.api.bytes(b,
          progress: (p) => mounted ? setState(() => _progress = p) : null);
    } on BrochureFailure catch (e) {
      showRootSnack(e.message, error: true);
    } catch (_) {
      showRootSnack('The file could not be fetched. Try again.', error: true);
    } finally {
      if (mounted) setState(() => _working = '');
    }
    return null;
  }

  Future<void> _view(Brochure b) async {
    final bytes = await _fetch(b);
    if (bytes == null || !mounted) return;
    await showFileViewer(context,
        name: b.name,
        bytes: bytes,
        mime: b.mime,
        onWhatsApp: () => _share(b, bytes: bytes));
  }

  Future<void> _download(Brochure b) async {
    final bytes = await _fetch(b);
    if (bytes == null) return;
    await downloadBytesFile(b.name, bytes, b.mime);
    if (!savesThroughSheet) showRootSnack('Download started: ${b.name}.');
  }

  Future<void> _share(Brochure b, {Uint8List? bytes}) async {
    bytes ??= await _fetch(b);
    if (bytes == null) return;
    final text = '${b.title}${b.note.isEmpty ? '' : '\n${b.note}'}'
        '\nMavensFLY Travel & Tours';
    final result =
        await sharePdfBytes(bytes, b.name, text: text, mime: b.mime);
    if (result != PdfShareResult.unsupported) return;
    // iPhone/iPad: the tap was used up fetching the file; the ready
    // sheet's Share is a fresh tap.
    if (savesThroughSheet) {
      unawaited(showFileReady(
          bytes: bytes, name: b.name, mime: b.mime, shareText: text));
      return;
    }
    // This browser cannot hand a file to another app: save it, and open
    // WhatsApp with the words ready so the file is attached there.
    await downloadBytesFile(b.name, bytes, b.mime);
    showRootSnack('Download started: ${b.name}. Attach it from your '
        'downloads in the WhatsApp chat that is opening.');
    await launchUrl(Uri.parse(quotationWhatsAppUrl(text: text)),
        mode: LaunchMode.externalApplication);
  }

  Future<void> _remove(Brochure b) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: Text('Remove "${b.title}"?'),
              content: const Text(
                  'Sales will no longer find it in the catalogue.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel')),
                FilledButton(
                    key: const ValueKey('brochure-remove-confirm'),
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Remove')),
              ],
            ));
    if (ok != true) return;
    try {
      await widget.api.remove(b.id);
      showRootSnack('Removed.');
    } on BrochureFailure catch (e) {
      showRootSnack(e.message, error: true);
    }
    await _load();
  }

  Future<void> _add() async {
    final added = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _AddBrochureDialog(api: widget.api, shelf: _shelf!));
    if (added == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final shelf = _shelf;
    if (_error != null && shelf == null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error!, style: AppType.body()),
          const SizedBox(height: AppSpace.sm),
          TextButton(onPressed: _load, child: const Text('Try again')),
        ]),
      );
    }
    if (shelf == null) return const Center(child: CircularProgressIndicator());
    final q = _q.trim().toLowerCase();
    final shown = [
      for (final b in shelf.items)
        if ((_category.isEmpty || b.category == _category) &&
            (q.isEmpty ||
                '${b.title} ${b.name} ${b.note} ${b.category}'
                    .toLowerCase()
                    .contains(q)))
          b,
    ];
    final used = {for (final b in shelf.items) b.category};
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 280,
            height: 40,
            child: TextField(
              key: const ValueKey('brochure-search'),
              onChanged: (v) => setState(() => _q = v),
              decoration: const InputDecoration(
                  isDense: true,
                  hintText: 'Search brochures',
                  prefixIcon: Icon(Icons.search, size: 18)),
            ),
          ),
          for (final c in ['', ...shelf.categories.where(used.contains)])
            ChoiceChip(
              label: Text(c.isEmpty ? 'All  ${shelf.items.length}' : c),
              selected: _category == c,
              onSelected: (_) => setState(() => _category = c),
            ),
          if (shelf.canUpload)
            FilledButton.icon(
              key: const ValueKey('brochure-add'),
              onPressed: _add,
              icon: const Icon(Icons.upload_file_outlined, size: 18),
              label: const Text('Upload brochures or PDFs'),
            ),
        ],
      ),
      const SizedBox(height: AppSpace.sm),
      if (shown.isNotEmpty)
        Container(
          key: const ValueKey('brochure-select-bar'),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: _marked.isEmpty ? Colors.transparent : cc.mist,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Wrap(
            spacing: AppSpace.sm,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                key: const ValueKey('brochure-select-all'),
                onPressed: _bulk.isNotEmpty
                    ? null
                    : () => setState(() {
                          final all = shown.every(
                              (b) => _marked.contains(b.id));
                          all
                              ? _marked.clear()
                              : _marked.addAll(shown.map((b) => b.id));
                        }),
                icon: Icon(
                    shown.every((b) => _marked.contains(b.id))
                        ? Icons.check_box
                        : Icons.check_box_outline_blank,
                    size: 18),
                label: Text(shown.every((b) => _marked.contains(b.id))
                    ? 'Clear all'
                    : 'Select all'),
              ),
              Text(
                  _bulk.isNotEmpty
                      ? _bulk
                      : _marked.isEmpty
                          ? 'Tick the files you want, then download them '
                              'together.'
                          : '${_marked.length} selected',
                  style: AppType.bodySmall(color: cc.textSecondary)),
              if (_marked.isNotEmpty)
                FilledButton.icon(
                  key: const ValueKey('brochure-download-marked'),
                  onPressed: _bulk.isNotEmpty || _working.isNotEmpty
                      ? null
                      : _downloadMarked,
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: Text(_marked.length == 1
                      ? 'Download 1 file'
                      : 'Download ${_marked.length} files'),
                ),
            ],
          ),
        ),
      const SizedBox(height: AppSpace.sm),
      Expanded(
        child: shown.isEmpty
            ? Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.collections_bookmark_outlined,
                      size: 32, color: cc.textTertiary),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                      shelf.items.isEmpty
                          ? 'No brochures yet'
                          : 'Nothing matches',
                      style: AppType.body()
                          .copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                      shelf.items.isEmpty
                          ? (shelf.canUpload
                              ? 'Add the first PDF, poster or picture for '
                                  'Sales to send.'
                              : 'Operations and Accounts add them here for '
                                  'you to send to customers.')
                          : 'Try another word or category.',
                      style: AppType.bodySmall(color: cc.textSecondary)),
                ]),
              )
            : LayoutBuilder(builder: (context, box) {
                final columns = box.maxWidth >= 1100
                    ? 3
                    : box.maxWidth >= 700
                        ? 2
                        : 1;
                final w =
                    (box.maxWidth - (columns - 1) * AppSpace.md) / columns;
                return Scrollbar(
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                  primary: true,
                  padding: const EdgeInsets.only(right: 12, bottom: 12),
                  child: Wrap(
                    spacing: AppSpace.md,
                    runSpacing: AppSpace.md,
                    children: [
                      for (final b in shown)
                        SizedBox(
                            width: w - 12 / columns,
                            child: _card(b, shelf.canUpload)),
                    ],
                  ),
                  ),
                );
              }),
      ),
    ]);
  }

  Widget _card(Brochure b, bool canRemove) {
    final busy = _working == b.id;
    return Container(
      key: ValueKey('brochure-${b.id}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: _marked.contains(b.id) ? cc.accentStrong : cc.line,
            width: _marked.contains(b.id) ? 1.5 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // The first page, so a brochure is recognised before it opens.
        InkWell(
          key: ValueKey('brochure-cover-${b.id}'),
          onTap: _working.isEmpty ? () => _view(b) : null,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            height: 190,
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: cc.mist,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: cc.line),
            ),
            child: b.cover.isEmpty
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                        Icon(
                            b.isPdf
                                ? Icons.picture_as_pdf_outlined
                                : Icons.image_outlined,
                            size: 34,
                            color: cc.textTertiary),
                        const SizedBox(height: 6),
                        Text('Tap to open',
                            style: AppType.bodySmall(color: cc.textTertiary)),
                      ])
                : Image.memory(base64.decode(b.cover),
                    fit: BoxFit.cover,
                    alignment: Alignment.topCenter,
                    errorBuilder: noPicture(),
                    gaplessPlayback: true),
          ),
        ),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Checkbox(
            key: ValueKey('brochure-mark-${b.id}'),
            visualDensity: VisualDensity.compact,
            value: _marked.contains(b.id),
            onChanged: _bulk.isNotEmpty
                ? null
                : (v) => setState(() =>
                    v == true ? _marked.add(b.id) : _marked.remove(b.id)),
          ),
          EntryBadge(
              b.isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(b.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style:
                        AppType.body().copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                    '${b.category}  ·  ${b.isPdf ? 'PDF' : 'Picture'}  ·  '
                    '${b.sizeLabel}',
                    style: AppType.bodySmall(color: cc.textSecondary)),
              ],
            ),
          ),
          if (canRemove)
            IconButton(
              key: ValueKey('brochure-remove-${b.id}'),
              tooltip: 'Remove from the catalogue',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.delete_outline, size: 18),
              onPressed: busy ? null : () => _remove(b),
            ),
        ]),
        if (b.note.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(b.note,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: AppType.bodySmall(color: cc.textPrimary)),
        ],
        const SizedBox(height: 10),
        Text(
            'Added by ${b.uploadedBy}'
            '${b.uploadedAt.length >= 10 ? ' on ${b.uploadedAt.substring(0, 10)}' : ''}',
            style: AppType.bodySmall(color: cc.textTertiary)
                .copyWith(fontSize: 11.5)),
        const SizedBox(height: 12),
        if (busy)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: LinearProgressIndicator(
                value: _progress == 0 ? null : _progress, minHeight: 3),
          )
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              key: ValueKey('brochure-view-${b.id}'),
              onPressed: _working.isEmpty ? () => _view(b) : null,
              icon: const Icon(Icons.visibility_outlined, size: 18),
              label: const Text('View'),
            ),
            FilledButton.tonalIcon(
              key: ValueKey('brochure-download-${b.id}'),
              onPressed: _working.isEmpty ? () => _download(b) : null,
              icon: const Icon(Icons.download_outlined, size: 18),
              label: const Text('Download'),
            ),
            OutlinedButton.icon(
              key: ValueKey('brochure-share-${b.id}'),
              onPressed: _working.isEmpty ? () => _share(b) : null,
              icon: const Icon(Icons.share_outlined, size: 18),
              label: const Text('Share'),
            ),
          ]),
      ]),
    );
  }
}

/// A small picture of the first page of a PDF, or of a picture, as
/// base64 PNG for the shelf. '' when it cannot be drawn or is too big.
Future<String> brochureCover(Uint8List bytes, {required bool pdf}) async {
  try {
    var picture = bytes;
    if (pdf) {
      // A copy: the rasteriser may take the buffer it is given.
      final page = await Printing.raster(Uint8List.fromList(bytes),
              pages: [0], dpi: 36)
          .first;
      picture = await page.toPng();
    }
    final codec = await ui.instantiateImageCodec(picture, targetWidth: 280);
    final frame = await codec.getNextFrame();
    final data =
        await frame.image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return '';
    final text = base64.encode(data.buffer.asUint8List());
    return text.length > 160000 ? '' : text;
  } catch (_) {
    return '';
  }
}

class _AddBrochureDialog extends StatefulWidget {
  const _AddBrochureDialog({required this.api, required this.shelf});
  final BrochureApi api;
  final BrochureShelf shelf;

  @override
  State<_AddBrochureDialog> createState() => _AddState();
}

class _Pick {
  _Pick(this.name, this.bytes)
      : title = TextEditingController(
            text: name
                .replaceAll(RegExp(r'\.[A-Za-z0-9]+$'), '')
                .replaceAll(RegExp(r'[_-]+'), ' '));
  final String name;
  final Uint8List bytes;
  final TextEditingController title;
  bool done = false;
}

class _AddState extends State<_AddBrochureDialog> {
  final _note = TextEditingController();
  late String _category =
      widget.shelf.categories.isEmpty ? 'Other' : widget.shelf.categories.first;
  final _files = <_Pick>[];
  String _error = '';
  bool _saving = false;
  bool _addedAny = false;
  int _at = 0;
  double _progress = 0;

  @override
  void dispose() {
    _note.dispose();
    for (final f in _files) {
      f.title.dispose();
    }
    super.dispose();
  }

  Future<void> _pick() async {
    const group = XTypeGroup(
        label: 'PDF or picture',
        extensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp']);
    final chosen = await openFiles(acceptedTypeGroups: [group]);
    if (chosen.isEmpty) return;
    final refused = <String>[];
    final taken = <_Pick>[];
    for (final file in chosen) {
      if (brochureMimeOf(file.name) == null) {
        refused.add('${file.name} is not a PDF, JPG, PNG or WEBP');
        continue;
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > widget.shelf.maxBytes) {
        refused.add('${file.name} is larger than '
            '${widget.shelf.maxBytes ~/ (1024 * 1024)} MB');
        continue;
      }
      if (_files.any((f) => f.name == file.name) ||
          taken.any((f) => f.name == file.name)) {
        continue;
      }
      taken.add(_Pick(file.name, bytes));
    }
    if (!mounted) return;
    setState(() {
      _files.addAll(taken);
      _error = refused.isEmpty ? '' : 'Left out: ${refused.join('; ')}.';
    });
  }

  Future<void> _save() async {
    final todo = [
      for (final f in _files)
        if (!f.done) f,
    ];
    if (todo.isEmpty) return setState(() => _error = 'Choose the files.');
    if (todo.any((f) => f.title.text.trim().length < 2)) {
      return setState(
          () => _error = 'Every file needs a title Sales will recognise.');
    }
    setState(() {
      _saving = true;
      _error = '';
    });
    for (final f in todo) {
      setState(() {
        _at = _files.indexOf(f) + 1;
        _progress = 0;
      });
      try {
        await widget.api.upload(
          title: f.title.text.trim(),
          category: _category,
          note: _note.text.trim(),
          fileName: f.name,
          mime: brochureMimeOf(f.name)!,
          bytes: f.bytes,
          partChars: widget.shelf.partChars,
          cover: await brochureCover(f.bytes,
              pdf: brochureMimeOf(f.name) == 'application/pdf'),
          progress: (p) => mounted ? setState(() => _progress = p) : null,
        );
        f.done = true;
        _addedAny = true;
      } catch (e) {
        if (!mounted) return;
        // What is already up stays up; Save again sends the rest.
        return setState(() {
          _saving = false;
          _error = '${f.name}: '
              '${e is BrochureFailure ? e.message : 'the upload failed.'} '
              'Press Upload again to send the rest.';
        });
      }
    }
    if (!mounted) return;
    Navigator.pop(context, true);
    showRootSnack(todo.length == 1
        ? 'Added. Sales can download and share it now.'
        : '${todo.length} files added. Sales can download and share them '
            'now.');
  }

  @override
  Widget build(BuildContext context) {
    final left = _files.where((f) => !f.done).length;
    final megabytes = _files.fold<int>(0, (n, f) => n + f.bytes.length) /
        (1024 * 1024);
    return EntryDialogShell(
      icon: Icons.upload_file_outlined,
      title: 'Upload brochures or PDFs',
      subtitle: 'Choose one file or many at once: PDFs and pictures, up '
          'to ${widget.shelf.maxBytes ~/ (1024 * 1024)} MB each.',
      maxWidth: 620,
      error: _error,
      canClose: !_saving,
      info: _saving
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Uploading file $_at of ${_files.length}',
                    style: AppType.bodySmall(color: cc.textSecondary)),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                    value: _progress == 0 ? null : _progress, minHeight: 3),
              ],
            )
          : Text(
              _files.isEmpty
                  ? ''
                  : '${_files.length} '
                      '${_files.length == 1 ? 'file' : 'files'}  ·  '
                      '${megabytes.toStringAsFixed(1)} MB',
              style: AppType.bodySmall(color: cc.textSecondary)),
      actions: [
        TextButton(
            onPressed: _saving
                ? null
                : () => Navigator.pop(context, _addedAny ? true : null),
            child: Text(_addedAny ? 'Close' : 'Cancel')),
        FilledButton.icon(
          key: const ValueKey('brochure-save'),
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.cloud_upload_outlined, size: 18),
          label: Text(_saving
              ? 'Uploading…'
              : left <= 1
                  ? 'Upload'
                  : 'Upload $left files'),
        ),
      ],
      body: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          InkWell(
            key: const ValueKey('brochure-pick'),
            borderRadius: BorderRadius.circular(12),
            onTap: _saving ? null : _pick,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: cc.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: cc.lineStrong),
              ),
              child: Row(children: [
                Icon(Icons.attach_file, color: cc.textSecondary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                      _files.isEmpty
                          ? 'Choose PDF, JPG, PNG or WEBP files'
                          : 'Add more files',
                      style: AppType.body()),
                ),
                Text('Browse',
                    style: AppType.bodySmall(color: cc.accentStrong)
                        .copyWith(fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
          if (_files.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              key: const ValueKey('brochure-files'),
              constraints: const BoxConstraints(maxHeight: 250),
              decoration: BoxDecoration(
                color: cc.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: cc.line),
              ),
              child: Scrollbar(
                thumbVisibility: true,
                child: ListView.separated(
                  primary: true,
                  shrinkWrap: true,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  itemCount: _files.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 12, color: cc.line),
                  itemBuilder: (context, n) {
                    final f = _files[n];
                    return Row(children: [
                      Icon(
                          f.done
                              ? Icons.check_circle
                              : f.name.toLowerCase().endsWith('.pdf')
                                  ? Icons.picture_as_pdf_outlined
                                  : Icons.image_outlined,
                          size: 20,
                          color: f.done ? cc.success : cc.textSecondary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          key: ValueKey('brochure-title-$n'),
                          controller: f.title,
                          enabled: !_saving && !f.done,
                          decoration: InputDecoration(
                              isDense: true,
                              labelText: 'Title *',
                              helperText: '${f.name}  ·  '
                                  '${(f.bytes.length / (1024 * 1024)).toStringAsFixed(1)} MB'),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Leave this file out',
                        visualDensity: VisualDensity.compact,
                        onPressed: _saving || f.done
                            ? null
                            : () => setState(() {
                                  _files.removeAt(n).title.dispose();
                                }),
                        icon: const Icon(Icons.close, size: 18),
                      ),
                    ]);
                  },
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, box) => DropdownMenu<String>(
              key: const ValueKey('brochure-category'),
              width: box.maxWidth,
              label: Text(_files.length > 1
                  ? 'Category for all these files'
                  : 'Category'),
              initialSelection: _category,
              onSelected: (v) => setState(() => _category = v ?? _category),
              dropdownMenuEntries: [
                for (final c in widget.shelf.categories)
                  DropdownMenuEntry(value: c, label: c),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const ValueKey('brochure-note'),
            controller: _note,
            enabled: !_saving,
            maxLines: 2,
            decoration: const InputDecoration(
                labelText: 'Note for Sales (optional)',
                hintText: 'Valid until 30 March. For B2B agents only.'),
          ),
        ]),
      ),
    );
  }
}
