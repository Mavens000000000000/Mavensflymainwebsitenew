/// The Service Catalogue: published rates and services for the selling
/// desks, and the rate desk (add, upload, submit, approve, publish,
/// archive) for whoever holds those permissions.
library;

import 'widgets/admin_responsive.dart';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/app_messenger.dart';
import '../../core/utils/export/catalogue_pdf.dart';
import '../../core/utils/export/pdf_deliver.dart';
import '../../data/finance_providers.dart' show docSettingsProvider;
import '../../data/models/cms_models.dart';
import '../../data/service_catalogue.dart';
import '../../data/brochure_library.dart' show canUploadBrochures;
import 'admin_providers.dart' show staffSelfProvider;
import 'brochure_library.dart';
import 'catalogue_editor.dart';
import 'quotation/admin_quotation_builder.dart';
import 'quotation/quotation_new_flow.dart';
import 'quotation/quotation_pdf_actions.dart' show quotationWhatsAppUrl;
import 'widgets/file_viewer.dart';
import 'widgets/admin_ui.dart';

String _day(String iso) => iso.length >= 10 ? iso.substring(0, 10) : iso;

String deptLabel(String id) => id == 'super'
    ? 'CEO office'
    : id.isEmpty
        ? ''
        : Department.byId(id).label;

class ServiceCatalogueSection extends ConsumerStatefulWidget {
  const ServiceCatalogueSection({super.key, required this.viewer});
  final StaffMember viewer;

  @override
  ConsumerState<ServiceCatalogueSection> createState() => _State();
}

class _State extends ConsumerState<ServiceCatalogueSection> {
  Catalogue? _cat;
  String? _error;
  bool _busy = false;
  String _query = '';
  String _category = '';
  bool _sellable = false;
  bool _desk = false;
  String _stage = '';
  final _compare = <String>{};

  CatalogueApi get _api => ref.read(catalogueApiProvider);

  /// Showing the brochure library instead of the services.
  bool _brochures = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _cat = await _api.load();
    } on CatalogueFailure catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'The catalogue could not be loaded. Try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Runs a change, says what went wrong, and reloads.
  Future<bool> _do(Future<void> Function() work, String done) async {
    setState(() => _busy = true);
    var ok = false;
    try {
      await work();
      ok = true;
      showRootSnack(done);
    } on CatalogueFailure catch (e) {
      showRootSnack(e.message, error: true);
    } catch (_) {
      showRootSnack('That did not work. Try again.', error: true);
    }
    if (mounted) await _load();
    return ok;
  }

  /// Builds the brochure inside the PDF guard, then shows it: the
  /// viewer stays open as long as the operator likes, which must not
  /// count against the guard's time limit.
  Future<void> _brochure(CatalogueItem i) async {
    Uint8List? bytes;
    await runPdfGuarded(() async {
      bytes = await buildCatalogueBrochureBytes(i,
          docSettings: ref.read(docSettingsProvider).value);
    }, label: 'brochure');
    final built = bytes;
    if (built == null || !mounted) return;
    await showFileViewer(context,
        name: 'brochure-${i.content.name}.pdf',
        bytes: built,
        mime: 'application/pdf');
  }

  Future<void> _share(CatalogueItem i) => runPdfGuarded(() async {
        final text = catalogueShareText(i);
        final title = 'brochure-${i.content.name}';
        final bytes = await buildCatalogueBrochureBytes(i,
            docSettings: ref.read(docSettingsProvider).value);
        final result = await sharePdf(bytes, title, text: text);
        if (result != PdfShareResult.unsupported) return;
        await deliverPdf(bytes, title);
        showRootSnack('The brochure PDF download has started. Attach it '
            'from your downloads in the WhatsApp chat that is opening.');
        await launchUrl(Uri.parse(quotationWhatsAppUrl(text: text)),
            mode: LaunchMode.externalApplication);
      }, label: 'brochure');

  Future<void> _openFile(String id, RateFile f) async {
    try {
      final got = await _api.file(id, f.id);
      final comma = got.dataUri.indexOf(',');
      final bytes = base64.decode(got.dataUri.substring(comma + 1));
      if (!mounted) return;
      await showFileViewer(context,
          name: got.name, bytes: bytes, mime: got.mime);
    } on CatalogueFailure catch (e) {
      showRootSnack(e.message, error: true);
    } catch (_) {
      showRootSnack('The file could not be opened. Try again.', error: true);
    }
  }

  Future<void> _quote(CatalogueItem i) async {
    final c = i.content;
    await Clipboard.setData(ClipboardData(
        text: [
      c.name,
      for (final r in c.rates) '${r.label}: ${r.words}',
      'Validity: ${c.validity}',
    ].join('\n')));
    if (!mounted) return;
    final navigator = Navigator.of(context);
    final choice = await showNewQuotationFlow(context, viewer: widget.viewer);
    if (choice == null || !mounted) return;
    showRootSnack('The rates of ${c.name} are copied. Paste them where the '
        'quotation needs them.');
    await navigator.push(MaterialPageRoute(
        builder: (_) => AdminQuotationBuilder(
            viewer: widget.viewer, type: choice.type, header: choice.header)));
  }

  Future<void> _edit({DeskItem? item}) async {
    final content = await showRateEditor(context, initial: item?.shown);
    if (content == null) return;
    await _do(() => _api.save(content, id: item?.id ?? ''),
        item == null ? 'Saved as a draft.' : 'Draft saved.');
  }

  Future<void> _upload(DeskItem item) async {
    const group = XTypeGroup(
        label: 'PDF or picture', extensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp']);
    final file = await openFile(acceptedTypeGroups: [group]);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.length > 700 * 1024) {
      showRootSnack('The file is larger than 700 KB. Compress it and '
          'upload again.', error: true);
      return;
    }
    final ext = file.name.split('.').last.toLowerCase();
    final mime = switch (ext) {
      'pdf' => 'application/pdf',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    await _do(
        () => _api.addFile(item.id,
            fileName: file.name,
            dataUri: 'data:$mime;base64,${base64.encode(bytes)}'),
        'File added to the working copy.');
  }

  Future<void> _act(DeskItem item, String action, String done,
      {bool askNote = false}) async {
    var note = '';
    if (askNote) {
      final typed = await showDialog<String>(
          context: context, builder: (_) => const _NoteDialog());
      if (typed == null) return;
      note = typed;
    }
    await _do(() => _api.act(item.id, action, note: note), done);
  }

  @override
  Widget build(BuildContext context) {
    final cat = _cat;
    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: TablePageColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionToolbar(
            title: 'Service catalogue',
            subtitle: 'Approved rates and services of every department, '
                'ready to sell.',
            actions: [
              SegmentedButton<bool>(
                key: const ValueKey('catalogue-brochures-toggle'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                      value: false,
                      icon: Icon(Icons.sell_outlined, size: 18),
                      label: Text('Services')),
                  ButtonSegment(
                      value: true,
                      icon: Icon(Icons.collections_bookmark_outlined,
                          size: 18),
                      label: Text('Brochures & posters')),
                ],
                selected: {_brochures},
                onSelectionChanged: (s) =>
                    setState(() => _brochures = s.first),
              ),
              if (!_brochures &&
                  canUploadBrochures(ref.watch(staffSelfProvider).value))
                OutlinedButton.icon(
                  key: const ValueKey('catalogue-upload-brochure'),
                  onPressed: () async {
                    final added = await showAddBrochure(context);
                    if (added && mounted) setState(() => _brochures = true);
                  },
                  icon: const Icon(Icons.upload_file_outlined, size: 18),
                  label: const Text('Upload brochures or PDFs'),
                ),
              if (cat != null && cat.isDesk && !_brochures)
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: [
                    const ButtonSegment(
                        value: false,
                        icon: Icon(Icons.storefront_outlined, size: 18),
                        label: Text('Catalogue')),
                    ButtonSegment(
                        value: true,
                        icon: const Icon(Icons.rule_folder_outlined, size: 18),
                        label: Text('Rate desk'
                            '${_waiting(cat) == 0 ? '' : ' (${_waiting(cat)})'}')),
                  ],
                  selected: {_desk},
                  onSelectionChanged: (s) => setState(() => _desk = s.first),
                ),
              IconButton(
                  tooltip: 'Refresh',
                  onPressed: _busy ? null : _load,
                  icon: const Icon(Icons.refresh)),
              if (cat != null && cat.allowed('rates.add') && !_brochures)
                FilledButton.icon(
                    key: const ValueKey('catalogue-add'),
                    onPressed: _busy ? null : () => _edit(),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add service')),
            ],
          ),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: AppSpace.md),
          if (_brochures)
            const Expanded(child: BrochureLibrary())
          else if (_error != null)
            AdminPanel(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Row(children: [
                Icon(Icons.error_outline, color: cc.error),
                const SizedBox(width: AppSpace.sm),
                Expanded(child: Text(_error!, style: AppType.body())),
                TextButton(onPressed: _load, child: const Text('Try again')),
              ]),
            )
          else if (cat == null)
            const Expanded(child: ConsoleTableSkeleton())
          else
            // The search and the chips of the view below join this
            // page's header, so on a phone they leave with it and the
            // list has the screen.
            ..._flat(_desk && cat.isDesk ? _deskView(cat) : _shop(cat)),
        ],
      ),
    );
  }

  int _waiting(Catalogue cat) => cat.desk
      .where((d) =>
          !d.archived &&
          ((d.draftStatus == 'submitted' && cat.allowed('rates.approve')) ||
              (d.draftStatus == 'approved' && cat.allowed('rates.publish'))))
      .length;

  // ── The selling view ────────────────────────────────────────────────

  List<Widget> _flat(Widget view) =>
      view is Column ? view.children : [Expanded(child: view)];

  Widget _shop(Catalogue cat) {
    final shown = filterCatalogue(cat.items,
        query: _query, category: _category, sellableOnly: _sellable);
    final counts = <String, int>{};
    for (final i in cat.items) {
      counts[i.content.category] = (counts[i.content.category] ?? 0) + 1;
    }
    Widget chip(String id, String label, int n) => Padding(
          padding: const EdgeInsets.only(right: AppSpace.xs2),
          child: ChoiceChip(
            label: Text('$label  $n'),
            selected: _category == id,
            onSelected: (_) => setState(() => _category = id),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ToolbarSearch(
                hint: 'Search service, city or rate',
                width: 300,
                onChanged: (v) => setState(() => _query = v)),
            FilterChip(
                label: const Text('Can be sold today'),
                selected: _sellable,
                onSelected: (v) => setState(() => _sellable = v)),
            if (_compare.length >= 2)
              FilledButton.tonalIcon(
                  key: const ValueKey('catalogue-compare'),
                  onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => _CompareDialog([
                            for (final i in cat.items)
                              if (_compare.contains(i.id)) i,
                          ])),
                  icon: const Icon(Icons.compare_arrows, size: 18),
                  label: Text('Compare ${_compare.length}')),
            if (_compare.isNotEmpty)
              TextButton(
                  onPressed: () => setState(_compare.clear),
                  child: const Text('Clear selection')),
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            chip('', 'All services', cat.items.length),
            for (final c in kRateCategories)
              if ((counts[c.$1] ?? 0) > 0) chip(c.$1, c.$2, counts[c.$1]!),
          ]),
        ),
        const SizedBox(height: AppSpace.md),
        Expanded(
          child: shown.isEmpty
              ? EmptyState(
                  icon: Icons.storefront_outlined,
                  title: cat.items.isEmpty
                      ? 'No published rates yet'
                      : 'Nothing matches',
                  message: cat.items.isEmpty
                      ? 'A service appears here once its rate is approved '
                          'and published.'
                      : 'Change the search or the category.')
              : LayoutBuilder(builder: (context, box) {
                  final cols = (box.maxWidth / 360).floor().clamp(1, 4);
                  final w = (box.maxWidth - (cols - 1) * AppSpace.md) / cols;
                  return SingleChildScrollView(
                    child: Wrap(
                      spacing: AppSpace.md,
                      runSpacing: AppSpace.md,
                      children: [
                        for (final i in shown)
                          SizedBox(
                            width: w,
                            child: CatalogueCard(
                              item: i,
                              compared: _compare.contains(i.id),
                              onCompare: (v) => setState(() => v
                                  ? (_compare.length < 4
                                      ? _compare.add(i.id)
                                      : showRootSnack(
                                          'Compare four services at most.'))
                                  : _compare.remove(i.id)),
                              onOpen: () => _detail(i),
                              onBrochure: () => _brochure(i),
                              onShare: () => _share(i),
                            ),
                          ),
                      ],
                    ),
                  );
                }),
        ),
      ],
    );
  }

  Future<void> _detail(CatalogueItem i) => showDialog<void>(
        context: context,
        builder: (_) => CatalogueDetailDialog(
          item: i,
          onBrochure: () => _brochure(i),
          onShare: () => _share(i),
          onQuote: () {
            Navigator.of(context, rootNavigator: true).pop();
            _quote(i);
          },
          onFile: (f) => _openFile(i.id, f),
        ),
      );

  // ── The rate desk ───────────────────────────────────────────────────

  Widget _deskView(Catalogue cat) {
    final rows = [
      for (final d in cat.desk)
        if (_stage.isEmpty || d.stage == _stage) d,
    ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    int n(String s) => cat.desk.where((d) => d.stage == s).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
            'A rate reaches Sales only after it is approved and published. '
            'Changing a published rate makes a working copy; the published '
            'one stays on sale until the new one is published.',
            style: AppType.bodySmall(color: cc.textSecondary)),
        const SizedBox(height: AppSpace.sm),
        Wrap(spacing: AppSpace.xs2, runSpacing: AppSpace.xs2, children: [
          ChoiceChip(
              label: Text('All  ${cat.desk.length}'),
              selected: _stage.isEmpty,
              onSelected: (_) => setState(() => _stage = '')),
          for (final s in kStageLabels.entries)
            ChoiceChip(
                label: Text('${s.value}  ${n(s.key)}'),
                selected: _stage == s.key,
                onSelected: (_) => setState(() => _stage = s.key)),
        ]),
        const SizedBox(height: AppSpace.md),
        Expanded(
          child: rows.isEmpty
              ? const EmptyState(
                  icon: Icons.rule_folder_outlined,
                  title: 'Nothing here',
                  message: 'Add a service, or choose another stage.')
              : ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpace.sm),
                  itemBuilder: (_, i) => _deskRow(cat, rows[i]),
                ),
        ),
      ],
    );
  }

  Widget _deskRow(Catalogue cat, DeskItem d) {
    final c = d.shown;
    final st = d.draftStatus;
    final (fg, label) = switch (d.stage) {
      'published' => (cc.success, 'Published v${d.version}'),
      'submitted' => (cc.warning, 'Waiting for approval'),
      'approved' => (cc.info, 'Approved, not published'),
      'returned' => (cc.error, 'Sent back'),
      'archived' => (cc.textTertiary, 'Archived'),
      _ => (cc.textSecondary, 'Draft'),
    };
    Widget action(String key, String text, IconData icon, VoidCallback run,
            {bool primary = false}) =>
        primary
            ? FilledButton.icon(
                key: ValueKey('rate-$key-${d.id}'),
                onPressed: _busy ? null : run,
                icon: Icon(icon, size: 16),
                label: Text(text))
            : OutlinedButton.icon(
                key: ValueKey('rate-$key-${d.id}'),
                onPressed: _busy ? null : run,
                icon: Icon(icon, size: 16),
                label: Text(text));
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(rateCategoryLabel(c.category).toUpperCase(),
                      style: AppType.eyebrow(color: cc.textTertiary)),
                  Text(c.name,
                      style: AppType.body()
                          .copyWith(fontWeight: FontWeight.w700)),
                  Text(
                      [
                        if (c.fromRate != null) 'From ${c.fromRate!.words}',
                        c.validity,
                        if (c.files.isNotEmpty)
                          '${c.files.length} file${c.files.length == 1 ? '' : 's'}',
                        'By ${d.postedBy}'
                            '${d.sourceDept.isEmpty ? '' : ', ${deptLabel(d.sourceDept)}'}',
                        'Changed ${_day(d.updatedAt)}',
                      ].join('  ·  '),
                      style: AppType.bodySmall(color: cc.textSecondary)),
                  if (st != 'none' && d.live != null)
                    Text(
                        'Version ${d.version} is on sale. This working copy '
                        'replaces it when published.',
                        style: AppType.bodySmall(color: cc.info)),
                  if (st == 'returned' && d.returnNote.isNotEmpty)
                    Text('Sent back: ${d.returnNote}',
                        style: AppType.bodySmall(color: cc.error)),
                ],
              ),
            ),
            StatusPill(label, fg, showDot: true),
          ]),
          const SizedBox(height: AppSpace.sm),
          Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
            if (!d.archived && cat.allowed('rates.edit'))
              action('edit', 'Edit', Icons.edit_outlined, () => _edit(item: d)),
            if (!d.archived && cat.allowed('rates.upload'))
              action('upload', 'Upload PDF or picture',
                  Icons.upload_file_outlined, () => _upload(d)),
            if ((st == 'draft' || st == 'returned') &&
                cat.allowed('rates.submit'))
              action('submit', 'Send for approval', Icons.send_outlined,
                  () => _act(d, 'submit', 'Sent for approval.'),
                  primary: true),
            if (st == 'submitted' && cat.allowed('rates.approve'))
              action('approve', 'Approve', Icons.check_circle_outline,
                  () => _act(d, 'approve', 'Approved.'),
                  primary: true),
            if ((st == 'submitted' || st == 'approved') &&
                cat.allowed('rates.approve'))
              action('return', 'Send back', Icons.undo_outlined,
                  () => _act(d, 'return', 'Sent back.', askNote: true)),
            if (st != 'none' && cat.allowed('rates.publish'))
              action('publish', 'Publish to Sales', Icons.publish_outlined,
                  () => _act(d, 'publish', 'Published. Sales can sell it now.'),
                  primary: true),
            if (cat.allowed('rates.archive'))
              d.archived
                  ? action('restore', 'Restore', Icons.unarchive_outlined,
                      () => _act(d, 'restore', 'Restored.'))
                  : action('archive', 'Archive', Icons.archive_outlined,
                      () async {
                      if (await confirmDialog(context,
                          title: 'Archive ${c.name}?',
                          message: 'Sales will no longer see it. Nothing is '
                              'deleted; it can be restored.')) {
                        await _act(d, 'archive', 'Archived.');
                      }
                    }),
            action(
                'history',
                'History',
                Icons.history,
                () => showDialog<void>(
                    context: context,
                    builder: (_) => _HistoryDialog(
                        item: d,
                        api: _api,
                        onFile: (f) => _openFile(d.id, f),
                        onRemoveFile: cat.allowed('rates.upload') && !d.archived
                            ? (f) => _do(() => _api.removeFile(d.id, f.id),
                                'File removed from the working copy.')
                            : null))),
          ]),
        ],
      ),
    );
  }
}

/// One published service, as a selling desk sees it in the grid.
class CatalogueCard extends StatelessWidget {
  const CatalogueCard({
    super.key,
    required this.item,
    required this.compared,
    required this.onCompare,
    required this.onOpen,
    required this.onBrochure,
    required this.onShare,
  });

  final CatalogueItem item;
  final bool compared;
  final ValueChanged<bool> onCompare;
  final VoidCallback onOpen;
  final VoidCallback onBrochure;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final c = item.content;
    final from = c.fromRate;
    final (fg, word) = switch (item.state) {
      'expired' => (cc.error, 'Expired'),
      'upcoming' => (cc.info, 'Starts ${c.validFrom}'),
      _ => switch (c.availability) {
          'soldOut' => (cc.error, 'Sold out'),
          'limited' => (cc.warning, 'Limited'),
          'onRequest' => (cc.info, 'On request'),
          _ => (cc.success, 'Available'),
        },
    };
    return Material(
      color: cc.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: BorderSide(
              color: compared ? cc.accent : cc.line,
              width: compared ? 1.5 : 1)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('catalogue-card-${item.id}'),
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.md, AppSpace.smd, AppSpace.sm, AppSpace.smd),
              color: cc.ink50,
              child: Row(children: [
                Expanded(
                  child: Text(rateCategoryLabel(c.category).toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.eyebrow(color: cc.ink500)),
                ),
                StatusPill(word, fg, showDot: true),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.h3()),
                  if (c.destination.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpace.xxs),
                      child: Row(children: [
                        Icon(Icons.place_outlined,
                            size: 15, color: cc.textTertiary),
                        const SizedBox(width: AppSpace.xs),
                        Expanded(
                            child: Text(c.destination,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.bodySmall(
                                    color: cc.textSecondary))),
                      ]),
                    ),
                  const SizedBox(height: AppSpace.smd),
                  if (from != null) ...[
                    Text('FROM', style: AppType.eyebrow(color: cc.textTertiary)),
                    Text(from.words,
                        style: AppType.price(color: cc.textPrimary)),
                    if (c.rates.length > 1)
                      Text('${c.rates.length} rates inside',
                          style: AppType.bodySmall(color: cc.textSecondary)),
                  ] else
                    Text('Rate on request',
                        style: AppType.body(color: cc.textSecondary)),
                  const SizedBox(height: AppSpace.smd),
                  _line(Icons.event_outlined, c.validity),
                  _line(
                      Icons.badge_outlined,
                      'By ${item.postedBy}'
                      '${item.sourceDept.isEmpty ? '' : ', ${deptLabel(item.sourceDept)}'}'),
                  _line(Icons.update,
                      'Updated ${_day(item.publishedAt)}  ·  v${item.version}'),
                  if (c.files.isNotEmpty)
                    _line(Icons.attach_file,
                        '${c.files.length} file${c.files.length == 1 ? '' : 's'} attached'),
                  const SizedBox(height: AppSpace.sm),
                  Row(children: [
                    Expanded(
                      child: FilledButton(
                          onPressed: onOpen, child: const Text('View details')),
                    ),
                    IconButton(
                        tooltip: 'View brochure PDF',
                        onPressed: onBrochure,
                        icon: const Icon(Icons.picture_as_pdf_outlined)),
                    IconButton(
                        tooltip: 'Share on WhatsApp',
                        onPressed: onShare,
                        icon: Icon(Icons.share_outlined, color: cc.success)),
                    Tooltip(
                      message: 'Compare',
                      child: Checkbox(
                          value: compared,
                          onChanged: (v) => onCompare(v ?? false)),
                    ),
                  ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _line(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.xxs),
        child: Row(children: [
          Icon(icon, size: 15, color: cc.textTertiary),
          const SizedBox(width: AppSpace.xs),
          Expanded(
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall(color: cc.textSecondary))),
        ]),
      );
}

/// Everything about one published service.
class CatalogueDetailDialog extends StatelessWidget {
  const CatalogueDetailDialog({
    super.key,
    required this.item,
    required this.onBrochure,
    required this.onShare,
    required this.onQuote,
    required this.onFile,
  });

  final CatalogueItem item;
  final VoidCallback onBrochure;
  final VoidCallback onShare;
  final VoidCallback onQuote;
  final ValueChanged<RateFile> onFile;

  @override
  Widget build(BuildContext context) {
    final c = item.content;
    Widget head(String t) => Padding(
          padding: const EdgeInsets.only(top: AppSpace.md, bottom: AppSpace.xs),
          child: Text(t, style: AppType.eyebrow(color: cc.textTertiary)),
        );
    Widget bullets(List<String> list, IconData icon, Color colour) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final l in list)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.xxs),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, size: 16, color: colour),
                      const SizedBox(width: AppSpace.xs2),
                      Expanded(child: Text(l, style: AppType.body())),
                    ]),
              ),
          ],
        );
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpace.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 860),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(rateCategoryLabel(c.category).toUpperCase(),
                          style: AppType.eyebrow(color: cc.ink500)),
                      Text(c.name, style: AppType.h2Page()),
                      Text(
                          [
                            if (c.destination.isNotEmpty) c.destination,
                            kRateAvailability[c.availability] ?? '',
                            'Version ${item.version}',
                            'Published ${_day(item.publishedAt)} by '
                                '${item.publishedBy}',
                          ].join('  ·  '),
                          style: AppType.bodySmall(color: cc.textSecondary)),
                    ],
                  ),
                ),
                IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.close)),
              ]),
              if (item.state == 'expired')
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.sm),
                  child: Text(
                      'This rate expired on ${c.validTo}. Do not sell it; ask '
                      'for the new rate.',
                      style: AppType.body(color: cc.error)
                          .copyWith(fontWeight: FontWeight.w700)),
                ),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (c.description.isNotEmpty) ...[
                        head('DESCRIPTION'),
                        Text(c.description, style: AppType.body()),
                      ],
                      head('RATES'),
                      if (c.rates.isEmpty)
                        Text('Rate on request.', style: AppType.body())
                      else
                        Container(
                          decoration: BoxDecoration(
                              border: Border.all(color: cc.line),
                              borderRadius:
                                  BorderRadius.circular(AppRadius.xs)),
                          child: Column(children: [
                            for (var i = 0; i < c.rates.length; i++)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpace.smd,
                                    vertical: AppSpace.sm),
                                decoration: BoxDecoration(
                                    border: i == 0
                                        ? null
                                        : Border(
                                            top: BorderSide(color: cc.line))),
                                child: Row(children: [
                                  Expanded(
                                      child: Text(c.rates[i].label,
                                          style: AppType.body())),
                                  Text(c.rates[i].words,
                                      style: AppType.body().copyWith(
                                          fontWeight: FontWeight.w700)),
                                ]),
                              ),
                          ]),
                        ),
                      head('VALIDITY'),
                      Text(c.validity, style: AppType.body()),
                      if (c.sellingDetails.isNotEmpty) ...[
                        head('SELLING DETAILS'),
                        Text(c.sellingDetails, style: AppType.body()),
                      ],
                      if (c.inclusions.isNotEmpty) ...[
                        head('INCLUDED'),
                        bullets(c.inclusions, Icons.check, cc.success),
                      ],
                      if (c.exclusions.isNotEmpty) ...[
                        head('NOT INCLUDED'),
                        bullets(c.exclusions, Icons.remove, cc.textTertiary),
                      ],
                      if (c.terms.isNotEmpty) ...[
                        head('TERMS AND CONDITIONS'),
                        Text(c.terms, style: AppType.body()),
                      ],
                      if (c.instructions.isNotEmpty) ...[
                        head('SELLING INSTRUCTIONS (STAFF ONLY)'),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(AppSpace.smd),
                          decoration: BoxDecoration(
                              color: cc.warning.withValues(alpha: .09),
                              borderRadius:
                                  BorderRadius.circular(AppRadius.xs)),
                          child: Text(c.instructions, style: AppType.body()),
                        ),
                      ],
                      if (c.files.isNotEmpty) ...[
                        head('DOCUMENTS AND PICTURES'),
                        Wrap(
                            spacing: AppSpace.sm,
                            runSpacing: AppSpace.sm,
                            children: [
                              for (final f in c.files)
                                OutlinedButton.icon(
                                    onPressed: () => onFile(f),
                                    icon: Icon(
                                        f.isPdf
                                            ? Icons.picture_as_pdf_outlined
                                            : Icons.image_outlined,
                                        size: 18),
                                    label: Text(f.name)),
                            ]),
                      ],
                      if (c.offer.isNotEmpty) ...[
                        head('TICKET / OFFER DETAILS'),
                        for (final f in kOfferFields)
                          if ((c.offer[f.$1] ?? '').isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                        width: 150,
                                        child: Text(f.$2,
                                            style: AppType.bodySmall(
                                                color: cc.textSecondary))),
                                    Expanded(
                                        child: Text(c.offer[f.$1]!,
                                            style: AppType.body().copyWith(
                                                fontWeight:
                                                    FontWeight.w600))),
                                  ]),
                            ),
                      ],
                      head('SOURCE'),
                      Text(
                          'Posted by ${item.postedBy}'
                          '${item.sourceDept.isEmpty ? '' : ', ${deptLabel(item.sourceDept)}'}'
                          '${item.publishedAt.isEmpty ? '' : ' · published ${item.publishedAt.substring(0, 10)}'}.',
                          style: AppType.body()),
                      if (c.sourcing.isNotEmpty) ...[
                        head('VENDOR AND SOURCE  ·  ACCOUNTS, RATE DESK AND CEO ONLY'),
                        for (final f in kSourcingFields)
                          if ((c.sourcing[f.$1] ?? '').isNotEmpty)
                            Padding(
                              key: ValueKey('catalogue-sourcing-${f.$1}'),
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                        width: 150,
                                        child: Text(f.$2,
                                            style: AppType.bodySmall(
                                                color: cc.textSecondary))),
                                    Expanded(
                                        child: Text(c.sourcing[f.$1]!,
                                            style: AppType.body())),
                                  ]),
                            ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.md),
              Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
                FilledButton.icon(
                    key: const ValueKey('catalogue-quote'),
                    onPressed: item.sellable ? onQuote : null,
                    icon: const Icon(Icons.request_quote_outlined, size: 18),
                    label: const Text('Make quotation')),
                OutlinedButton.icon(
                    onPressed: onBrochure,
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                    label: const Text('View brochure')),
                OutlinedButton.icon(
                    onPressed: onShare,
                    icon: const Icon(Icons.share_outlined, size: 18),
                    label: const Text('Share on WhatsApp')),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompareDialog extends StatelessWidget {
  const _CompareDialog(this.items);
  final List<CatalogueItem> items;

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String Function(CatalogueItem))>[
      ('Category', (i) => rateCategoryLabel(i.content.category)),
      ('Destination', (i) => i.content.destination),
      ('Rates', (i) => [
            for (final r in i.content.rates) '${r.label}: ${r.words}',
          ].join('\n')),
      ('Validity', (i) => i.content.validity),
      ('Availability',
          (i) => kRateAvailability[i.content.availability] ?? ''),
      ('Included', (i) => i.content.inclusions.join('\n')),
      ('Not included', (i) => i.content.exclusions.join('\n')),
      ('Source', (i) => '${i.postedBy} ${deptLabel(i.sourceDept)}'.trim()),
    ];
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpace.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100, maxHeight: 820),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Expanded(
                    child: Text('Compare rates', style: AppType.h2Page())),
                IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.close)),
              ]),
              const SizedBox(height: AppSpace.sm),
              Flexible(
                child: SingleChildScrollView(
                  child: Table(
                    border: TableBorder.all(color: cc.line),
                    columnWidths: const {0: FixedColumnWidth(130)},
                    defaultVerticalAlignment: TableCellVerticalAlignment.top,
                    children: [
                      TableRow(
                          decoration: BoxDecoration(color: cc.ink50),
                          children: [
                            const SizedBox(),
                            for (final i in items)
                              Padding(
                                padding: const EdgeInsets.all(AppSpace.sm),
                                child: Text(i.content.name,
                                    style: AppType.body().copyWith(
                                        fontWeight: FontWeight.w700)),
                              ),
                          ]),
                      for (final r in rows)
                        TableRow(children: [
                          Padding(
                            padding: const EdgeInsets.all(AppSpace.sm),
                            child: Text(r.$1,
                                style: AppType.bodySmall(
                                    color: cc.textSecondary)),
                          ),
                          for (final i in items)
                            Padding(
                              padding: const EdgeInsets.all(AppSpace.sm),
                              child: Text(
                                  r.$2(i).isEmpty ? '—' : r.$2(i),
                                  style: AppType.bodySmall()),
                            ),
                        ]),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog();
  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final _c = TextEditingController();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Send back'),
        content: SingleChildScrollView(child: SizedBox(
          width: 420,
          child: TextField(
            controller: _c,
            autofocus: true,
            maxLines: 3,
            maxLength: 300,
            decoration:
                const InputDecoration(labelText: 'What needs to change'),
          ),
        )),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, _c.text.trim()),
              child: const Text('Send back')),
        ],
      );
}

/// Who did what to a service, its files and its replaced versions.
class _HistoryDialog extends StatefulWidget {
  const _HistoryDialog(
      {required this.item,
      required this.api,
      required this.onFile,
      this.onRemoveFile});
  final DeskItem item;
  final CatalogueApi api;
  final ValueChanged<RateFile> onFile;
  final ValueChanged<RateFile>? onRemoveFile;

  @override
  State<_HistoryDialog> createState() => _HistoryDialogState();
}

class _HistoryDialogState extends State<_HistoryDialog> {
  List<RateVersion>? _versions;

  @override
  void initState() {
    super.initState();
    widget.api.versions(widget.item.id).then((v) {
      if (mounted) setState(() => _versions = v);
    }).catchError((_) {
      if (mounted) setState(() => _versions = const []);
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.item;
    Widget head(String t) => Padding(
          padding: const EdgeInsets.only(top: AppSpace.md, bottom: AppSpace.xs),
          child: Text(t, style: AppType.eyebrow(color: cc.textTertiary)),
        );
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpace.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 780),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Expanded(
                    child: Text(d.shown.name, style: AppType.h2Page())),
                IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.close)),
              ]),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      head('FILES ON THE ${d.draft != null ? 'WORKING' : 'PUBLISHED'} COPY'),
                      if (d.shown.files.isEmpty)
                        Text('No files.', style: AppType.bodySmall()),
                      for (final f in d.shown.files)
                        Row(children: [
                          Icon(
                              f.isPdf
                                  ? Icons.picture_as_pdf_outlined
                                  : Icons.image_outlined,
                              size: 18,
                              color: cc.textSecondary),
                          const SizedBox(width: AppSpace.sm),
                          Expanded(
                              child: Text(
                                  '${f.name}  ·  ${(f.size / 1024).round()} KB'
                                  '${f.uploadedBy.isEmpty ? '' : '  ·  ${f.uploadedBy}'}',
                                  style: AppType.bodySmall())),
                          IconButton(
                              tooltip: 'Download',
                              onPressed: () => widget.onFile(f),
                              icon: const Icon(Icons.download_outlined,
                                  size: 18)),
                          if (widget.onRemoveFile != null)
                            IconButton(
                                tooltip: 'Remove from the working copy',
                                onPressed: () {
                                  Navigator.maybePop(context);
                                  widget.onRemoveFile!(f);
                                },
                                icon: const Icon(Icons.delete_outline,
                                    size: 18)),
                        ]),
                      head('REPLACED VERSIONS'),
                      if (_versions == null)
                        const LinearProgressIndicator(minHeight: 2)
                      else if (_versions!.isEmpty)
                        Text('No earlier version.',
                            style: AppType.bodySmall()),
                      for (final v in _versions ?? const <RateVersion>[])
                        Padding(
                          padding:
                              const EdgeInsets.only(bottom: AppSpace.xs2),
                          child: Text(
                              'v${v.version}  ·  ${v.content.rates.map((r) => '${r.label} ${r.words}').join(', ')}'
                              '  ·  on sale ${_day(v.publishedAt)} to '
                              '${_day(v.replacedAt)}',
                              style: AppType.bodySmall()),
                        ),
                      head('ACTIVITY'),
                      for (final h in d.history.reversed)
                        Padding(
                          padding:
                              const EdgeInsets.only(bottom: AppSpace.xs2),
                          child: Text(
                              '${h.at.length >= 16 ? h.at.substring(0, 16).replaceFirst('T', ' ') : h.at}'
                              '  ·  ${h.what}  ·  ${h.by}'
                              '${h.note.isEmpty ? '' : '  ·  ${h.note}'}',
                              style: AppType.bodySmall()),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
