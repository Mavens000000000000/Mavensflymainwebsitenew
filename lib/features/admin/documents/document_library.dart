/// The Document Library: every file this login may open, the state of
/// the company Google Drive, and (for the CEO and a manager) the audit
/// trail.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/utils/app_messenger.dart';
import '../../../core/widgets/external_links.dart';
import '../../../data/document_vault.dart';
import '../widgets/admin_responsive.dart';
import '../widgets/admin_ui.dart';
import '../widgets/report_filters.dart';
import 'document_widgets.dart';

const _statuses = <String, String>{
  '': 'Any status',
  'uploaded': 'Uploaded',
  'verified': 'Verified',
  'pending': 'Upload Pending',
  'failed': 'Upload Failed',
};

class DocumentLibraryScreen extends ConsumerStatefulWidget {
  const DocumentLibraryScreen({super.key});

  @override
  ConsumerState<DocumentLibraryScreen> createState() => _LibraryState();
}

class _LibraryState extends ConsumerState<DocumentLibraryScreen> {
  DriveStatus? _drive;
  String _driveError = '';
  List<VaultDoc>? _docs;
  String _next = '', _error = '';
  String _category = '', _status = '', _q = '';
  DatePreset _preset = DatePreset.all;
  String _from = '', _to = '';
  bool _archived = false, _loading = false, _trail = false;
  List<DocEvent>? _events;
  int _ask = 0;

  DocumentVaultApi get _api => ref.read(documentVaultProvider);

  @override
  void initState() {
    super.initState();
    _loadDrive();
    _load();
  }

  Future<void> _loadDrive() async {
    try {
      final d = await _api.drive();
      if (mounted) setState(() => (_drive = d, _driveError = ''));
    } catch (e) {
      if (mounted) setState(() => _driveError = '$e');
    }
  }

  Future<void> _load({bool more = false}) async {
    final ask = ++_ask;
    setState(() => _loading = true);
    try {
      final r = await _api.library(
          category: _category,
          status: _status,
          q: _q,
          from: _from,
          to: _to,
          archived: _archived,
          before: more ? _next : '');
      if (!mounted || ask != _ask) return;
      setState(() {
        _docs = [...(more ? _docs ?? const <VaultDoc>[] : const <VaultDoc>[]), ...r.docs];
        _next = r.next;
        _error = '';
        _loading = false;
      });
    } catch (e) {
      if (mounted && ask == _ask) {
        setState(() => (_error = '$e', _loading = false));
      }
    }
  }

  Future<void> _loadTrail() async {
    try {
      final r = await _api.auditTrail();
      if (mounted) setState(() => _events = r.events);
    } catch (e) {
      showRootSnack('$e', error: true);
    }
  }

  Future<void> _connect() async {
    try {
      final url = await _api.connectDrive();
      await openExternal(url);
      showRootSnack('Sign in with the company Google account in the new '
          'tab, then press Refresh here.');
    } catch (e) {
      showRootSnack('$e', error: true);
    }
  }

  Future<void> _upload() async {
    var category = 'company';
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, set) => AlertDialog(
                  title: const Text('Upload to the library'),
                  content: DropdownMenu<String>(
                    width: 300,
                    label: const Text('Category'),
                    initialSelection: category,
                    onSelected: (v) => set(() => category = v ?? category),
                    dropdownMenuEntries: [
                      for (final e in kDocCategories.entries)
                        DropdownMenuEntry(value: e.key, label: e.value),
                    ],
                  ),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: const Text('Choose files')),
                  ],
                )));
    if (ok != true) return;
    final files = await pickDocuments();
    if (files.isEmpty || !mounted) return;
    final said = await uploadDocumentsFor(context, _api, files,
        category: category, link: const DocLink('none', ''));
    showRootSnack(said, error: said.contains('failed'));
    await _load();
    await _loadDrive();
  }

  Widget _driveCard() {
    final d = _drive;
    if (d == null) {
      return AdminPanel(
          padding: const EdgeInsets.all(AppSpace.smd),
          child: Text(
              _driveError.isEmpty ? 'Checking Google Drive…' : _driveError,
              style: AppType.bodySmall(
                  color: _driveError.isEmpty ? cc.textTertiary : cc.error)));
    }
    final (label, color) = switch (d.state) {
      'connected' => ('Connected', cc.success),
      'full' => ('Storage Full', cc.error),
      'expired' => ('Sign-in Expired', cc.error),
      'unreachable' => ('Not Reachable', cc.warning),
      _ => ('Not Connected', cc.warning),
    };
    final used = d.usage != null && d.limit != null && d.limit! > 0
        ? d.usage! / d.limit!
        : null;
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.smd),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(
            spacing: AppSpace.smd,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(Icons.add_to_drive_outlined, size: 20, color: cc.ink700),
              Text('Google Drive',
                  style: AppType.body().copyWith(fontWeight: FontWeight.w700)),
              StatusPill(label, color, showDot: true),
              if (d.account.isNotEmpty)
                Text(d.account,
                    style: AppType.bodySmall(color: cc.textSecondary)),
              if (d.usage != null)
                Text(
                    d.limit == null
                        ? '${docSize(d.usage!)} used'
                        : '${docSize(d.usage!)} of ${docSize(d.limit!)} used',
                    style: AppType.bodySmall(color: cc.textSecondary)),
              if ((d.pending ?? 0) > 0)
                StatusPill('${d.pending} Upload Pending', cc.warning),
              if ((d.failed ?? 0) > 0)
                StatusPill('${d.failed} Upload Failed', cc.error),
              TextButton.icon(
                  onPressed: _loadDrive,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Refresh')),
              if (d.canConnect && d.state != 'connected' && d.state != 'full')
                FilledButton.icon(
                    key: const ValueKey('drive-connect'),
                    onPressed: _connect,
                    icon: const Icon(Icons.link, size: 16),
                    label: Text(d.connected
                        ? 'Reconnect Google Drive'
                        : 'Connect Google Drive')),
              if (d.canConnect && d.state == 'connected')
                TextButton(
                    onPressed: _connect,
                    child: const Text('Use another account')),
            ]),
        if (used != null) ...[
          const SizedBox(height: AppSpace.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
                value: used.clamp(0, 1).toDouble(),
                minHeight: 6,
                backgroundColor: cc.mist,
                color: used > 0.9 ? cc.error : cc.ink700),
          ),
        ],
        if (d.state != 'connected') ...[
          const SizedBox(height: AppSpace.sm),
          Text(
              d.message.isNotEmpty
                  ? '${d.message} Entries are not held back: a file attached '
                      'now is kept safely and sent when Drive answers.'
                  : !d.configured
                      ? 'The Google sign-in keys are not on the server yet. '
                          'Until then attached files read Upload Pending; '
                          'entries are saved as usual.'
                      : 'Not connected. Attached files read Upload Pending '
                          'until the CEO connects the company Google account.',
              style: AppType.bodySmall(color: cc.textSecondary)),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final docs = _docs;
    final trailOpen = _drive?.pending != null;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionToolbar(
          title: 'Documents',
          subtitle: 'Files are kept in the company Google Drive; '
              'only an authorised login can open them',
          count: docs?.length,
          actions: [
            if (trailOpen)
              OutlinedButton.icon(
                key: const ValueKey('doc-trail'),
                onPressed: () {
                  setState(() => _trail = !_trail);
                  if (_trail) _loadTrail();
                },
                icon: Icon(_trail ? Icons.folder_outlined : Icons.history,
                    size: 16),
                label: Text(_trail ? 'Library' : 'Audit trail'),
              ),
            FilledButton.icon(
              key: const ValueKey('doc-upload'),
              onPressed: _upload,
              icon: const Icon(Icons.upload_file_outlined, size: 16),
              label: const Text('Upload'),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.smd),
        _driveCard(),
        const SizedBox(height: AppSpace.smd),
        if (_trail)
          _trailList()
        else ...[
          Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ToolbarSearch(
                    hint: 'File, record, party, employee…',
                    width: 260,
                    onChanged: (v) {
                      _q = v.trim();
                      _load();
                    }),
                FilterDropdown<String>(
                    label: 'Category',
                    value: _category,
                    items: ['', ...kDocCategories.keys],
                    display: (k) =>
                        k.isEmpty ? 'All categories' : kDocCategories[k]!,
                    onChanged: (v) {
                      _category = v;
                      _load();
                    }),
                FilterDropdown<String>(
                    label: 'Status',
                    value: _status,
                    items: _statuses.keys.toList(),
                    display: (k) => _statuses[k]!,
                    onChanged: (v) {
                      _status = v;
                      _load();
                    }),
                DateRangeFilter(
                    preset: _preset,
                    from: _from,
                    to: _to,
                    onChanged: (p, f, t) {
                      _preset = p;
                      _from = f;
                      _to = t;
                      _load();
                    }),
                FilterChip(
                    label: const Text('Removed'),
                    selected: _archived,
                    onSelected: (v) {
                      _archived = v;
                      _load();
                    }),
                if (_category.isNotEmpty ||
                    _status.isNotEmpty ||
                    _preset != DatePreset.all ||
                    _archived)
                  TextButton(
                      key: const ValueKey('doc-clear'),
                      onPressed: () {
                        _category = _status = _from = _to = '';
                        _preset = DatePreset.all;
                        _archived = false;
                        _load();
                      },
                      child: const Text('Clear filters')),
              ]),
          const SizedBox(height: AppSpace.smd),
          if (_error.isNotEmpty)
            Text(_error, style: AppType.body(color: cc.error))
          else if (docs == null)
            const ConsoleTableSkeleton()
          else if (docs.isEmpty)
            EmptyState(
                icon: Icons.folder_open_outlined,
                title: 'No documents',
                message: _q.isEmpty && _category.isEmpty && _status.isEmpty
                    ? 'Files attached to payments, postings and bookings '
                        'appear here.'
                    : 'Nothing matches these filters.')
          else
            AdminPanel(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.smd),
              child: Column(children: [
                for (final d in docs) ...[
                  DocumentRow(
                    doc: d,
                    showLink: true,
                    onVerify: () async {
                      try {
                        await _api.action(d.id,
                            d.status == 'verified' ? 'unverify' : 'verify');
                      } catch (e) {
                        showRootSnack('$e', error: true);
                      }
                      await _load();
                    },
                  ),
                  if (d != docs.last) Divider(height: 1, color: cc.line),
                ],
              ]),
            ),
          if (_next.isNotEmpty && docs != null && docs.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.smd),
              child: OutlinedButton(
                  onPressed: _loading ? null : () => _load(more: true),
                  child: Text(_loading ? 'Loading…' : 'Load more')),
            ),
        ],
      ]),
    );
  }

  Widget _trailList() {
    final events = _events;
    if (events == null) return const ConsoleTableSkeleton();
    if (events.isEmpty) {
      return const EmptyState(
          icon: Icons.history,
          title: 'Nothing recorded yet',
          message: 'Uploads, downloads, verifications and report exports '
              'are listed here.');
    }
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.smd),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final e in events)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            // Two 150 px columns left the words no width on a phone:
            // there the time and name share a line above the words.
            child: AdaptiveRow(spacing: 0, children: [
              SizedBox(
                  width: 150,
                  child: Text(docWhen(e.at),
                      style: AppType.bodySmall(color: cc.textTertiary))),
              SizedBox(
                  width: 150,
                  child: Text(e.byName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(color: cc.textSecondary))),
              Expanded(
                  child: Text(
                      '${e.kind == 'report' ? 'Report ' : ''}${e.action}: '
                      '${e.refLabel}'
                      '${e.reason.isEmpty ? '' : ' (${e.reason})'}',
                      style: AppType.bodySmall(color: cc.textPrimary))),
            ]),
          ),
      ]),
    );
  }
}
