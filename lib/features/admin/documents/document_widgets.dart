/// Document attachments, as every screen uses them: the status tag, the
/// optional "attach" field of an entry form, the upload with its
/// progress, and a record's documents panel.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/utils/app_messenger.dart';
import '../../../core/utils/export/csv_download_stub.dart'
    if (dart.library.js_interop) '../../../core/utils/export/csv_download_web.dart';
import '../../../core/utils/export/pdf_deliver.dart';
import '../../../data/document_vault.dart';
import '../widgets/admin_responsive.dart';
import '../widgets/admin_ui.dart';
import '../widgets/file_viewer.dart' show noPicture;

Color docStatusColor(String key) => switch (key) {
      'verified' => cc.success,
      'uploaded' => cc.info,
      'pending' => cc.warning,
      'failed' => cc.error,
      _ => cc.textTertiary,
    };

/// `2026-12-14T09:05:00Z` → `14 Dec 2026, 14:05` in this device's time.
String docWhen(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  const m = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct',
    'Nov', 'Dec'
  ];
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)} ${m[d.month - 1]} ${d.year}, ${two(d.hour)}:${two(d.minute)}';
}

/// The tag of one record: Receipt Not Attached, Receipt Uploaded, …
class DocStatusTag extends StatelessWidget {
  const DocStatusTag(this.summary, {super.key});
  final DocSummary summary;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: summary.count == 0
            ? 'No file is attached. The entry itself is not affected.'
            : '${summary.count} file${summary.count == 1 ? '' : 's'}'
                '${summary.verification.isEmpty ? '' : ' · ${summary.verification}'}',
        child: StatusPill(summary.label, docStatusColor(summary.key),
            showDot: true),
      );
}

/// The tag for [id] in a list: asks for the whole page of ids at once.
class DocStatusCell extends ConsumerWidget {
  const DocStatusCell(
      {super.key, required this.linkType, required this.id, required this.ids});
  final String linkType;
  final String id;

  /// Every id on the page, so one request serves the column.
  final Iterable<String> ids;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(docSummariesProvider(docSummaryKey(linkType, ids)));
    return all.when(
      data: (m) => m[id] == null
          ? const SizedBox.shrink()
          : Align(alignment: Alignment.centerLeft, child: DocStatusTag(m[id]!)),
      loading: () => Text('…', style: AppType.bodySmall(color: cc.textTertiary)),
      error: (_, _) => Tooltip(
          message: 'The document status could not be read.',
          child: Text('—', style: AppType.bodySmall(color: cc.textTertiary))),
    );
  }
}

/// Lets the person choose files; says why a file is refused.
Future<List<PickedDoc>> pickDocuments({bool multiple = true}) async {
  const group = XTypeGroup(
      label: 'PDF, picture, Word or Excel', extensions: kDocExtensions);
  final files = multiple
      ? await openFiles(acceptedTypeGroups: [group])
      : [?await openFile(acceptedTypeGroups: [group])];
  final out = <PickedDoc>[];
  for (final f in files) {
    final bytes = await f.readAsBytes();
    final problem = docPickProblem(f.name, bytes.length);
    if (problem.isNotEmpty) {
      showRootSnack(problem, error: true);
      continue;
    }
    out.add(PickedDoc(f.name, bytes));
  }
  return out;
}

/// The optional attachment field of an entry form. The files wait in
/// [files] until the entry is saved; nothing is sent from here, and
/// the entry never waits for a file.
class AttachDocumentsField extends StatefulWidget {
  const AttachDocumentsField(
      {super.key, required this.files, this.label = 'Attach receipt (optional)'});
  final List<PickedDoc> files;
  final String label;

  @override
  State<AttachDocumentsField> createState() => _AttachFieldState();
}

class _AttachFieldState extends State<AttachDocumentsField> {
  @override
  Widget build(BuildContext context) {
    final files = widget.files;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.smd),
      decoration: BoxDecoration(
          color: cc.mist,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: cc.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.attach_file, size: 18, color: cc.ink700),
          const SizedBox(width: AppSpace.sm),
          Expanded(
              child: Text(widget.label,
                  style: AppType.body(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w600))),
          OutlinedButton.icon(
            key: const ValueKey('attach-pick'),
            onPressed: () async {
              final picked = await pickDocuments();
              if (picked.isNotEmpty) setState(() => files.addAll(picked));
            },
            icon: const Icon(Icons.upload_file_outlined, size: 16),
            label: Text(files.isEmpty ? 'Choose files' : 'Add more'),
          ),
        ]),
        const SizedBox(height: 4),
        Text(
            files.isEmpty
                ? 'Not required. PDF, JPG, PNG, WEBP, DOCX or XLSX, up to '
                    '25 MB each. You can also attach it later.'
                : 'Sent to Google Drive after the entry is saved. The entry '
                    'is saved even if a file cannot be sent.',
            style: AppType.bodySmall(color: cc.textTertiary)),
        for (final f in files)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.sm),
            child: Row(children: [
              Icon(Icons.insert_drive_file_outlined,
                  size: 16, color: cc.textSecondary),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                  child: Text(f.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(color: cc.textPrimary))),
              Text(docSize(f.bytes.length),
                  style: AppType.bodySmall(color: cc.textTertiary)),
              IconButton(
                tooltip: 'Remove',
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => files.remove(f)),
                icon: Icon(Icons.close, size: 16, color: cc.textSecondary),
              ),
            ]),
          ),
      ]),
    );
  }
}

/// Sends [files] for a record that is already saved, showing each
/// file's progress. Answers what to tell the person; never throws: a
/// file that did not go up leaves the record as it is.
Future<String> uploadDocumentsFor(BuildContext context, DocumentVaultApi api,
    List<PickedDoc> files,
    {required String category,
    required DocLink link,
    String bookingId = '',
    String partyId = '',
    String partyName = '',
    String paymentId = ''}) async {
  if (files.isEmpty) return '';
  final progress = ValueNotifier<(int, double)>((0, 0));
  final nav = Navigator.of(context, rootNavigator: true);
  unawaited(showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        title: const Text('Sending to Google Drive'),
        content: ValueListenableBuilder(
          valueListenable: progress,
          builder: (_, v, _) => SizedBox(
            width: 340,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                  '${files[v.$1].name}  (${v.$1 + 1} of ${files.length}, '
                  '${docSize(files[v.$1].bytes.length)})',
                  style: AppType.bodySmall(color: cc.textSecondary)),
              const SizedBox(height: AppSpace.smd),
              LinearProgressIndicator(value: v.$2 <= 0 ? null : v.$2),
              const SizedBox(height: AppSpace.sm),
              Text('${(v.$2 * 100).round()}%',
                  style: AppType.bodySmall(color: cc.textTertiary)),
            ]),
          ),
        ),
      ),
    ),
  ));
  var sent = 0, held = 0;
  final failed = <String>[];
  for (var i = 0; i < files.length; i++) {
    progress.value = (i, 0);
    try {
      final doc = await api.upload(files[i],
          category: category,
          link: link,
          bookingId: bookingId,
          partyId: partyId,
          partyName: partyName,
          paymentId: paymentId,
          onProgress: (p) => progress.value = (i, p));
      doc.inDrive ? sent++ : held++;
    } catch (e) {
      failed.add('${files[i].name}: $e');
    }
  }
  if (nav.mounted) nav.pop();
  return [
    if (sent > 0) '$sent file${sent == 1 ? '' : 's'} uploaded.',
    if (held > 0)
      '$held held: Google Drive is not available. It will be sent '
          'automatically (Upload Pending).',
    if (failed.isNotEmpty)
      'Upload failed, the entry is saved. ${failed.join(' ')} Retry from '
          'its Documents.',
  ].join(' ');
}

/// Opens a record's documents, and those of [also] with them
/// ([DocumentsPanel.also]).
Future<void> showDocumentsFor(BuildContext context,
        {required DocLink link,
        required String category,
        List<DocLink> also = const [],
        String title = 'Documents',
        String bookingId = '',
        String partyId = '',
        String partyName = '',
        bool canAdd = true}) =>
    showDialog<void>(
        context: context,
        builder: (_) => Dialog(
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: 720, maxHeight: 640),
                child: DocumentsPanel(
                    link: link,
                    also: also,
                    category: category,
                    title: title,
                    bookingId: bookingId,
                    partyId: partyId,
                    partyName: partyName,
                    canAdd: canAdd),
              ),
            ));

/// A button that opens a record's documents, with its status tag.
class DocumentsButton extends ConsumerWidget {
  const DocumentsButton(
      {super.key,
      required this.link,
      required this.category,
      this.title = 'Documents',
      this.partyId = '',
      this.partyName = '',
      this.bookingId = ''});
  final DocLink link;
  final String category, title, partyId, partyName, bookingId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = docSummaryKey(link.type, [link.id]);
    final s = ref.watch(docSummariesProvider(key)).value?[link.id];
    return Wrap(
        spacing: AppSpace.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton.icon(
            key: ValueKey('documents-${link.type}-${link.id}'),
            onPressed: () async {
              await showDocumentsFor(context,
                  link: link,
                  category: category,
                  title: title,
                  partyId: partyId,
                  partyName: partyName,
                  bookingId: bookingId);
              ref.invalidate(docSummariesProvider(key));
            },
            icon: const Icon(Icons.attach_file, size: 16),
            label: Text(s == null || s.count == 0
                ? 'Attach file'
                : 'Files (${s.count})'),
          ),
          if (s != null) DocStatusTag(s),
        ]);
  }
}

/// The same door as [DocumentsButton], as a row's icon.
class DocumentsIconButton extends StatelessWidget {
  const DocumentsIconButton(
      {super.key,
      required this.link,
      required this.category,
      this.also = const [],
      this.title = 'Documents',
      this.partyId = '',
      this.partyName = '',
      this.bookingId = ''});
  final DocLink link;

  /// See [DocumentsPanel.also].
  final List<DocLink> also;
  final String category, title, partyId, partyName, bookingId;

  @override
  Widget build(BuildContext context) => IconButton(
        key: ValueKey('documents-${link.type}-${link.id}'),
        iconSize: 18,
        tooltip: 'Files',
        icon: const Icon(Icons.attach_file),
        onPressed: () => showDocumentsFor(context,
            link: link,
            also: also,
            category: category,
            title: title,
            partyId: partyId,
            partyName: partyName,
            bookingId: bookingId),
      );
}

/// Where a service's files are filed.
String documentCategoryForService(String service) {
  final s = service.toLowerCase();
  if (s.contains('visa')) return 'visa';
  if (s.contains('ticket')) return 'ticket';
  if (s.contains('hotel')) return 'hotelVoucher';
  if (s.contains('transport')) return 'transportVoucher';
  if (s.contains('umrah') || s.contains('hajj') || s.contains('tour')) {
    return 'tour';
  }
  return 'other';
}

class DocumentsPanel extends ConsumerStatefulWidget {
  const DocumentsPanel(
      {super.key,
      required this.link,
      required this.category,
      this.also = const [],
      this.title = 'Documents',
      this.bookingId = '',
      this.partyId = '',
      this.partyName = '',
      this.canAdd = true});
  final DocLink link;

  /// The other records whose files stand here too: a payment over several
  /// invoices has a receipt for each part, and its one bank slip hangs on one
  /// of them. A new file goes on [link].
  final List<DocLink> also;
  final String category, title, bookingId, partyId, partyName;
  final bool canAdd;

  @override
  ConsumerState<DocumentsPanel> createState() => _DocumentsPanelState();
}

class _DocumentsPanelState extends ConsumerState<DocumentsPanel> {
  List<VaultDoc>? _docs;
  DocSummary? _summary;
  int _hidden = 0;
  String _error = '';
  bool _history = false;

  /// File name → progress of what is being sent now.
  final _sending = <String, double>{};

  DocumentVaultApi get _api => ref.read(documentVaultProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final found = await Future.wait([
        for (final l in [widget.link, ...widget.also]) _api.forLink(l),
      ]);
      if (!mounted) return;
      final docs = [for (final r in found) ...r.docs];
      // Each record's own come newest first.
      if (found.length > 1) {
        docs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      }
      setState(() {
        _docs = docs;
        _summary = DocSummary.together([for (final r in found) r.summary]);
        _hidden = found.fold(0, (n, r) => n + r.hidden);
        _error = '';
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _send(PickedDoc f, Future<VaultDoc> Function(void Function(double)) run) async {
    setState(() => _sending[f.name] = 0);
    try {
      final doc = await run((p) {
        if (mounted) setState(() => _sending[f.name] = p);
      });
      showRootSnack(doc.inDrive
          ? '${f.name} uploaded.'
          : '${f.name} is held: ${doc.error.isEmpty ? 'Google Drive is not available.' : doc.error} '
              'It will be sent automatically.');
    } catch (e) {
      showRootSnack('${f.name}: $e', error: true);
    }
    if (!mounted) return;
    setState(() => _sending.remove(f.name));
    await _load();
  }

  Future<void> _add({VaultDoc? replacing}) async {
    // A new version stays on the record the old one hangs on: the server
    // takes it nowhere else.
    final link = replacing == null || replacing.linkId == widget.link.id
        ? widget.link
        : DocLink(replacing.linkType, replacing.linkId, replacing.linkLabel);
    final picked = await pickDocuments(multiple: replacing == null);
    for (final f in picked) {
      await _send(
          f,
          (on) => _api.upload(f,
              category: widget.category,
              link: link,
              bookingId: widget.bookingId,
              partyId: widget.partyId,
              partyName: widget.partyName,
              paymentId: ['payment', 'receipt'].contains(link.type)
                  ? link.id
                  : '',
              replaces: replacing?.id ?? '',
              onProgress: on));
    }
  }

  Future<void> _retry(VaultDoc d) async {
    final picked = await pickDocuments(multiple: false);
    if (picked.isEmpty) return;
    await _send(picked.first,
        (on) => _api.retry(d.id, picked.first, onProgress: on));
  }

  Future<void> _act(VaultDoc d, String op, {String reason = ''}) async {
    try {
      await _api.action(d.id, op, reason: reason);
    } catch (e) {
      showRootSnack('$e', error: true);
    }
    await _load();
  }

  Future<void> _remove(VaultDoc d) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
              title: Text('Remove ${d.fileName}?'),
              content: SingleChildScrollView(child: SizedBox(
                width: 360,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(
                      'The file is taken off this record and kept in the '
                      'archive with its history. Nothing is deleted.',
                      style: AppType.bodySmall(color: cc.textSecondary)),
                  const SizedBox(height: AppSpace.smd),
                  TextField(
                      key: const ValueKey('doc-remove-reason'),
                      controller: reason,
                      autofocus: true,
                      decoration:
                          const InputDecoration(labelText: 'Reason *')),
                ]),
              )),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: const Text('Keep')),
                FilledButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Remove')),
              ],
            ));
    if (ok != true) return;
    if (reason.text.trim().isEmpty) {
      showRootSnack('Say why it is being removed.', error: true);
      return;
    }
    await _act(d, 'archive', reason: reason.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final docs = _docs;
    final shown = [
      for (final d in docs ?? const <VaultDoc>[])
        if (_history || (!d.archived && d.supersededBy.isEmpty)) d,
    ];
    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.title, style: AppType.h3()),
              if (widget.link.label.isNotEmpty)
                Text(widget.link.label,
                    style: AppType.bodySmall(color: cc.textTertiary)),
            ]),
          ),
          if (_summary != null) DocStatusTag(_summary!),
          const SizedBox(width: AppSpace.sm),
          IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close)),
        ]),
        const SizedBox(height: AppSpace.smd),
        Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
          if (widget.canAdd)
            FilledButton.icon(
              key: const ValueKey('doc-add'),
              onPressed: _sending.isNotEmpty ? null : () => _add(),
              icon: const Icon(Icons.upload_file_outlined, size: 16),
              label: const Text('Upload files'),
            ),
          TextButton.icon(
            onPressed: () => setState(() => _history = !_history),
            icon: Icon(_history ? Icons.visibility_off_outlined : Icons.history,
                size: 16),
            label: Text(_history ? 'Hide earlier versions' : 'Earlier versions'),
          ),
        ]),
        for (final e in _sending.entries)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.sm),
            child: Row(children: [
              Expanded(
                  child: Text('Sending ${e.key}…',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(color: cc.textSecondary))),
              SizedBox(
                  width: 180,
                  child: LinearProgressIndicator(
                      value: e.value <= 0 ? null : e.value)),
              const SizedBox(width: AppSpace.sm),
              Text('${(e.value * 100).round()}%',
                  style: AppType.bodySmall(color: cc.textTertiary)),
            ]),
          ),
        const SizedBox(height: AppSpace.smd),
        if (_error.isNotEmpty)
          Text(_error, style: AppType.bodySmall(color: cc.error))
        else if (docs == null)
          const Padding(
              padding: EdgeInsets.all(AppSpace.md),
              child: Center(child: CircularProgressIndicator()))
        else if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.lg),
            child: Text(
                _hidden > 0
                    ? 'Files are attached, but they are not open to your login.'
                    : 'No file is attached. Attaching one is optional.',
                style: AppType.body(color: cc.textTertiary)),
          )
        else
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: shown.length,
              separatorBuilder: (_, _) => Divider(height: 1, color: cc.line),
              itemBuilder: (_, i) => DocumentRow(
                doc: shown[i],
                // Among the files of several records each says its own.
                showLink: widget.also.isNotEmpty,
                onRetry: () => _retry(shown[i]),
                onReplace: () => _add(replacing: shown[i]),
                onVerify: () => _act(
                    shown[i], shown[i].status == 'verified' ? 'unverify' : 'verify'),
                onRemove: () => _remove(shown[i]),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Opens the file: a picture here, a PDF in the browser's viewer,
/// anything else as a download.
Future<void> openDocument(BuildContext context, DocumentVaultApi api,
    VaultDoc d, {bool download = false}) async {
  showRootSnack('${download ? 'Downloading' : 'Opening'} ${d.fileName}…');
  Uint8List bytes;
  try {
    bytes = await api.content(d.id, download: download);
  } catch (e) {
    showRootSnack('$e', error: true);
    return;
  }
  if (download || !(d.isImage || d.isPdf)) {
    await downloadBytesFile(d.fileName, bytes, d.mime);
    return;
  }
  if (d.isPdf) {
    if (!await openPdfInNewTab(bytes, d.fileName)) {
      await downloadBytesFile(d.fileName, bytes, d.mime);
    }
    return;
  }
  if (!context.mounted) return;
  await showDialog<void>(
      context: context,
      builder: (c) => Dialog(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                child: Row(children: [
                  Expanded(
                      child: Text(d.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.body()
                              .copyWith(fontWeight: FontWeight.w600))),
                  IconButton(
                      onPressed: () => Navigator.pop(c),
                      icon: const Icon(Icons.close)),
                ]),
              ),
              Flexible(
                  child: InteractiveViewer(
                      child: Image.memory(bytes,
                          fit: BoxFit.contain,
                          errorBuilder:
                              noPicture(name: d.fileName, bytes: bytes)))),
            ]),
          ));
}

class DocumentRow extends ConsumerWidget {
  const DocumentRow(
      {super.key,
      required this.doc,
      this.onRetry,
      this.onReplace,
      this.onVerify,
      this.onRemove,
      this.showLink = false});
  final VaultDoc doc;
  final VoidCallback? onRetry, onReplace, onVerify, onRemove;

  /// The library says what each file belongs to.
  final bool showLink;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.read(documentVaultProvider);
    final d = doc;
    final old = d.archived || d.supersededBy.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(
            d.isPdf
                ? Icons.picture_as_pdf_outlined
                : d.isImage
                    ? Icons.image_outlined
                    : Icons.description_outlined,
            size: 22,
            color: old ? cc.textTertiary : cc.ink700),
        const SizedBox(width: AppSpace.smd),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.fileName,
                // The name is the record's identity: two lines on a
                // phone rather than "passport-zz000000…".
                maxLines: context.isNarrow ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.body(
                        color: old ? cc.textTertiary : cc.textPrimary)
                    .copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(
                [
                  docSize(d.size),
                  if (d.version > 1) 'version ${d.version}',
                  d.uploadedByName,
                  docWhen(d.createdAt),
                  if (showLink) d.categoryLabel,
                  if (showLink && d.linkType != 'none')
                    '${d.linkType} ${d.linkLabel.isEmpty ? d.linkId : d.linkLabel}',
                  // The link label usually ends with the party already
                  // ("MF-INV-… · Name"): said once.
                  if (showLink &&
                      d.partyName.isNotEmpty &&
                      !d.linkLabel.contains(d.partyName))
                    d.partyName,
                ].where((s) => s.isNotEmpty).join(' · '),
                style: AppType.bodySmall(color: cc.textTertiary)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 4, children: [
              if (d.archived)
                StatusPill('Removed', cc.textTertiary)
              else if (d.supersededBy.isNotEmpty)
                StatusPill('Replaced', cc.textTertiary)
              else ...[
                StatusPill(d.statusLabel, docStatusColor(d.status),
                    showDot: true),
                if (d.status == 'uploaded')
                  StatusPill('Verification Pending', cc.warning),
                if (d.status == 'verified' && d.verifiedBy.isNotEmpty)
                  Text('by ${d.verifiedBy}',
                      style: AppType.bodySmall(color: cc.textTertiary)),
              ],
            ]),
            if (d.error.isNotEmpty && !d.inDrive && !old)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(d.error,
                    style: AppType.bodySmall(
                        color: d.status == 'failed' ? cc.error : cc.warning)),
              ),
          ]),
        ),
        if (d.inDrive) ...[
          IconButton(
              tooltip: 'Open',
              onPressed: () => openDocument(context, api, d),
              icon: const Icon(Icons.visibility_outlined, size: 18)),
          IconButton(
              tooltip: 'Download',
              onPressed: () => openDocument(context, api, d, download: true),
              icon: const Icon(Icons.download_outlined, size: 18)),
        ],
        if (d.status == 'failed' && !old && (d.mine || d.canManage) && onRetry != null)
          TextButton.icon(
              key: ValueKey('doc-retry-${d.id}'),
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Retry')),
        if (!old)
          PopupMenuButton<String>(
            tooltip: 'More',
            icon: const Icon(Icons.more_vert, size: 18),
            onSelected: (v) async {
              switch (v) {
                case 'replace':
                  onReplace?.call();
                case 'verify':
                  onVerify?.call();
                case 'remove':
                  onRemove?.call();
                case 'history':
                  await showDocumentHistory(context, api, d);
              }
            },
            itemBuilder: (_) => [
              if (d.inDrive && onReplace != null)
                const PopupMenuItem(
                    value: 'replace', child: Text('Replace with a new version')),
              if (d.inDrive && d.canManage && onVerify != null)
                PopupMenuItem(
                    value: 'verify',
                    child: Text(d.status == 'verified'
                        ? 'Withdraw verification'
                        : 'Mark verified')),
              const PopupMenuItem(value: 'history', child: Text('History')),
              if ((d.mine || d.canManage) && onRemove != null)
                const PopupMenuItem(value: 'remove', child: Text('Remove')),
            ],
          ),
      ]),
    );
  }
}

Future<void> showDocumentHistory(
    BuildContext context, DocumentVaultApi api, VaultDoc d) async {
  ({List<VaultDoc> versions, List<DocEvent> events}) h;
  try {
    h = await api.history(d.id);
  } catch (e) {
    showRootSnack('$e', error: true);
    return;
  }
  if (!context.mounted) return;
  await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
            title: Text('History of ${d.fileName}'),
            content: SizedBox(
              width: 460,
              child: h.events.isEmpty
                  ? const Text('Nothing recorded yet.')
                  : ListView(shrinkWrap: true, children: [
                      for (final e in h.events)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpace.sm),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    '${e.action[0].toUpperCase()}${e.action.substring(1)}'
                                    '${e.after.isEmpty ? '' : ' (${e.after})'}',
                                    style: AppType.body().copyWith(
                                        fontWeight: FontWeight.w600)),
                                Text(
                                    '${e.byName} · ${docWhen(e.at)}'
                                    '${e.reason.isEmpty ? '' : ' · ${e.reason}'}',
                                    style: AppType.bodySmall(
                                        color: cc.textTertiary)),
                              ]),
                        ),
                    ]),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(c), child: const Text('Close')),
            ],
          ));
}
