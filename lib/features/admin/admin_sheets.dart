/// Google Sheets → CRM integration console.
///
/// The CEO/admin connects each campaign's Google Sheet, maps its columns
/// onto CRM fields, and every new row lands in Leads & CRM — synced
/// automatically while the console is open, or on demand.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/permissions.dart' show staffCan;
import '../../data/models/sheet_connection.dart';
import '../../data/sheets/sheets_sync.dart';
import 'admin_providers.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

class AdminSheetsSection extends ConsumerStatefulWidget {
  const AdminSheetsSection({super.key});

  @override
  ConsumerState<AdminSheetsSection> createState() =>
      _AdminSheetsSectionState();
}

class _AdminSheetsSectionState
    extends ConsumerState<AdminSheetsSection> {
  Timer? _autoTimer;
  final _syncing = <String>{};

  /// Running a sync, or testing one, which is a dry-run of the same
  /// call. firestore.rules lets `sheets.manage`, `sheets.sync` OR
  /// `crm.edit` stamp a connection's lastSync fields, and server/app.js
  /// now accepts the same three on syncLeadSheet/readLeadsSheet — so
  /// this asks the same question they do, and no more.
  bool get _canSync =>
      staffCan(ref.watch(staffSelfProvider).value, 'sheets.sync') ||
      staffCan(ref.watch(staffSelfProvider).value, 'sheets.manage') ||
      staffCan(ref.watch(staffSelfProvider).value, 'crm.edit');

  /// Connecting a new sheet, or disconnecting one: create and delete on
  /// `sheetConnections`, which the rules hold to `sheets.manage` alone.
  /// Repointing the lead importer at another spreadsheet is the one
  /// thing on this screen that changes where customer data comes from.
  bool get _canManage =>
      staffCan(ref.watch(staffSelfProvider).value, 'sheets.manage');

  @override
  void initState() {
    super.initState();
    // Auto-sync every 5 minutes while this screen is open.
    _autoTimer = Timer.periodic(
        const Duration(minutes: 5), (_) => _syncAll(auto: true));
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    super.dispose();
  }

  Future<void> _syncAll({bool auto = false}) async {
    final connections =
        ref.read(sheetConnectionsProvider).value ?? const [];
    for (final c in connections) {
      if (c.enabled && (!auto || c.autoSync)) {
        await _sync(c, quiet: auto);
      }
    }
  }

  Future<void> _sync(SheetConnection c, {bool quiet = false}) async {
    if (_syncing.contains(c.id)) return;
    setState(() => _syncing.add(c.id));
    try {
      // The server runs the sync (same engine as its 5-minute cron):
      // it reads the PRIVATE sheet through the Gateway and records the
      // outcome on the connection. The in-browser importer survives
      // only as a fallback for when the API is unreachable.
      String line;
      try {
        final r = await ref
            .read(sheetsSyncProvider)
            .serverSyncConnection(c.id);
        line = '"${c.name}": ${r['imported'] ?? 0} new lead(s) '
            'imported, ${r['skipped'] ?? 0} already in CRM'
            '${(r['unusable'] ?? 0) != 0 ? ', ${r['unusable']} row(s) had no name or phone' : ''}.';
      } catch (serverError) {
        final result =
            await ref.read(sheetsSyncProvider).syncConnection(c);
        line = result.ok
            ? '"${c.name}": ${result.imported} new lead(s) imported, '
                '${result.skipped} already in CRM (browser fallback — '
                'API said: $serverError).'
            : 'Sync failed: ${result.error}';
      }
      if (!mounted || quiet) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(line)));
    } finally {
      if (mounted) setState(() => _syncing.remove(c.id));
    }
  }

  /// "Test connection": the server computes the full sync — tab found,
  /// columns mapped, rows counted, duplicates recognised — and writes
  /// NOTHING. The result dialog is the proof a save alone never gives.
  Future<void> _testConnection(SheetConnection c) async {
    if (_syncing.contains(c.id)) return;
    setState(() => _syncing.add(c.id));
    Map<String, dynamic>? r;
    Object? error;
    try {
      r = await ref
          .read(sheetsSyncProvider)
          .serverSyncConnection(c.id, dryRun: true);
    } catch (e) {
      error = e;
    } finally {
      if (mounted) setState(() => _syncing.remove(c.id));
    }
    if (!mounted) return;
    final mapped = Map<String, dynamic>.from(
        r?['mappedFields'] as Map? ?? const {});
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(error == null
            ? 'Connection OK — ${c.name}'
            : 'Connection test failed — ${c.name}'),
        content: SizedBox(
          width: dialogWidth(context, 480),
          child: SingleChildScrollView(
            child: error != null
                ? Text('$error', style: AppType.bodySmall())
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          'Tab: ${r!['tab'] ?? '(first tab)'} · '
                          '${r['totalRows'] ?? 0} data row(s) · '
                          '${r['imported'] ?? 0} would import now · '
                          '${r['skipped'] ?? 0} already in CRM'
                          '${(r['unusable'] ?? 0) != 0 ? ' · ${r['unusable']} unusable (no name/phone)' : ''}',
                          style: AppType.bodySmall().copyWith(
                              color: cc.textPrimary,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: AppSpace.sm),
                      if ((r['truncated'] ?? false) == true)
                        Text(
                            'NOTE: the sheet is longer than the 5000-row '
                            'read window — older rows beyond it are not '
                            'imported.',
                            style: AppType.bodySmall()
                                .copyWith(color: cc.error)),
                      Text('Column mapping in effect:',
                          style: AppType.bodySmall()),
                      const SizedBox(height: 4),
                      if (mapped.isEmpty)
                        Text('— none recognised; open Column mapping —',
                            style: AppType.bodySmall()
                                .copyWith(color: cc.error)),
                      for (final e in mapped.entries)
                        Text('  ${e.key}  ‹  "${e.value}"',
                            style: AppType.bodySmall()),
                      const SizedBox(height: AppSpace.sm),
                      Text(
                          'Nothing was written — this test is read-only.',
                          style: AppType.bodySmall()),
                    ],
                  ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final connections = ref.watch(sheetConnectionsProvider);
    final settings = ref.watch(integrationSettingsProvider).value;
    final me = ref.watch(staffSelfProvider).value;
    final isSuper = me?.department == Department.superAdmin;
    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: AsyncSection<List<SheetConnection>>(
        value: connections,
        what: 'the connected sheets',
        onRetry: () => ref.invalidate(sheetConnectionsProvider),
        builder: (list) => TablePageColumn(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionToolbar(
              title: 'Google Sheets Integration',
              subtitle:
                  'Campaign sheets connected to Leads & CRM — the server '
                  'imports new rows every 5 minutes, even with this '
                  'screen closed.',
              count: list.length,
              actions: [
                if (isSuper)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.key_outlined, size: 16),
                    label: Text(
                        (settings?['googleSheetsApiKey'] as String?)
                                    ?.isNotEmpty ==
                                true
                            ? 'API key set'
                            : 'Add API key'),
                    onPressed: () => _editApiKey(context, settings),
                  ),
                // The procurement pipeline's own settings. The docs have
                // said "Admin → Integrations" for these since the fan-out
                // shipped and there was no screen — the owner was
                // expected to hand-edit settings/integrations in the
                // Firebase console, including the switch that decides
                // whether real customers get emailed.
                OutlinedButton.icon(
                  icon: const Icon(Icons.sync, size: 16),
                  label: const Text('Sync all now'),
                  onPressed:
                      list.isEmpty || !_canSync ? null : () => _syncAll(),
                ),
                if (_canManage)
                  FilledButton.icon(
                    icon: const Icon(Icons.add_link, size: 18),
                    label: const Text('Connect Sheet'),
                    onPressed: () => _editConnection(context, null),
                  ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            Expanded(
              child: list.isEmpty
                  ? EmptyState.noneExist(
                      icon: Icons.table_chart_outlined,
                      title: 'No sheets connected yet',
                      message:
                          'Connect the Google Sheet behind a campaign '
                          'form and its leads will appear in Leads & '
                          'CRM automatically.',
                      action: _canManage
                          ? FilledButton.icon(
                              icon: const Icon(Icons.add_link, size: 18),
                              label: const Text('Connect your first sheet'),
                              onPressed: () =>
                                  _editConnection(context, null),
                            )
                          : null,
                    )
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpace.sm),
                      itemBuilder: (context, i) =>
                          _connectionTile(list[i]),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _connectionTile(SheetConnection c) {
    final busy = _syncing.contains(c.id);
    // The server writes `status` after every real run; the pill used
    // to read only lastError, which an edit blanked — so a broken
    // connection turned green the moment somebody opened it to fix
    // the mapping and pressed Save.
    final hasError = c.status == 'error' || c.lastError.isNotEmpty;
    return AdminPanel(
      child: ListTile(
        // A phone's tile gives its margins to the words: beside three
        // buttons the tags under the name read "SYNC ER…" at 360 px.
        contentPadding: EdgeInsets.symmetric(
            horizontal: context.isNarrow ? AppSpace.sm : AppSpace.md,
            vertical: 4),
        horizontalTitleGap: context.isNarrow ? AppSpace.sm : null,
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: (c.enabled ? cc.success : cc.textTertiary)
                .withValues(alpha: .1),
            border: Border.all(
                color: c.enabled
                    ? cc.success
                    : cc.textTertiary),
          ),
          child: Icon(Icons.table_chart_outlined,
              size: 19,
              color: c.enabled
                  ? cc.success
                  : cc.textTertiary),
        ),
        // A Wrap, not a Row: the name and two chips ran 86 px past a
        // phone; now the chips fall under the name.
        title: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
          Text(c.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppType.h3().copyWith(fontSize: 15)),
          c.enabled
              ? (c.autoSync
                  ? const StatusChip.confirmed('Auto-sync')
                  : const StatusChip.sent('Manual'))
              : const StatusChip.draft('Off'),
          // Health is a VERIFIED fact, not a saved form: CONNECTED only
          // after a sync actually read the sheet and came back clean.
          if (hasError)
            const StatusChip.cancelled('Sync error')
          else if (c.lastSyncAt == null)
            const StatusChip.draft('Never synced')
          else
            const StatusChip.confirmed('Connected'),
        ]),
        subtitle: Text(
          [
            if (c.campaign.isNotEmpty) 'Campaign: ${c.campaign}',
            'Dept: ${Department.byId(c.dept).label}',
            '${c.importedCount} lead(s) imported',
            if (c.lastSyncAt != null && !hasError)
              'last run: ${c.lastImported} new, ${c.lastSkipped} known'
                  '${c.lastUnusable != 0 ? ', ${c.lastUnusable} unusable' : ''}',
            c.lastSyncAt == null
                ? 'never synced'
                : 'last sync ${momentOf(c.lastSyncAt)}',
            if (hasError) c.lastError,
          ].join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppType.bodySmall().copyWith(fontSize: 11.5),
        ),
        // Six icon buttons are ~290px of trailing chrome: on a
        // phone they crushed the name and status to a sliver. Below
        // 640 the two everyday actions (Sync, Edit) stay visible and
        // the rest move into an overflow menu — same handlers, same
        // permissions, the quotations-list grammar. (MediaQuery,
        // not LayoutBuilder: a ListTile trailing slot has no
        // intrinsic width for a builder to measure against.)
        trailing: Builder(builder: (context) {
          final narrow = MediaQuery.sizeOf(context).width < 640;
          final syncButton = IconButton(
            tooltip: _canSync
                ? 'Sync now'
                : 'Needs Sheets · Run syncs (or CRM · Edit)',
            onPressed: busy || !_canSync ? null : () => _sync(c),
            icon: busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.sync, size: 18),
          );
          final editButton = IconButton(
            tooltip: 'Edit',
            onPressed:
                _canManage ? () => _editConnection(context, c) : null,
            icon: const Icon(Icons.edit_outlined, size: 18),
          );
          if (narrow) {
            return Row(mainAxisSize: MainAxisSize.min, children: [
              syncButton,
              editButton,
              PopupMenuButton<String>(
                tooltip: 'More actions',
                icon: const Icon(Icons.more_vert, size: 18),
                onSelected: (v) async {
                  if (v == 'test') _testConnection(c);
                  if (v == 'mapping') _editMapping(context, c);
                  if (v == 'toggle') {
                    // Was fire-and-forget: a denied toggle flipped
                    // nothing and said nothing (az-audit 2026-12-07).
                    await runGuarded(
                        context,
                        () => ref.read(adminRepoProvider).saveDoc(
                            'sheetConnections', c.id,
                            {'enabled': !c.enabled},
                            logAs: 'Sheet "${c.name}" '
                                '${c.enabled ? 'disabled' : 'enabled'}'),
                        success: '"${c.name}" '
                            '${c.enabled ? 'disabled' : 'enabled'}.');
                  }
                  if (v == 'remove' && context.mounted) {
                    final ok = await confirmDialog(context,
                        title: 'Remove sheet connection?',
                        message:
                            'Leads already imported from "${c.name}" stay in '
                            'the CRM. Only the connection is removed.');
                    if (!ok || !context.mounted) return;
                    await runGuarded(
                        context,
                        () => ref.read(adminRepoProvider).deleteDoc(
                            'sheetConnections', c.id,
                            logAs: 'Sheet connection "${c.name}" removed'),
                        success: '"${c.name}" disconnected.');
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'test',
                    enabled: !busy && _canSync,
                    child: const Text('Test connection'),
                  ),
                  PopupMenuItem(
                    value: 'mapping',
                    enabled: _canManage,
                    child: const Text('Column mapping'),
                  ),
                  PopupMenuItem(
                    value: 'toggle',
                    enabled: _canSync,
                    child: Text(c.enabled ? 'Disable' : 'Enable'),
                  ),
                  PopupMenuItem(
                    value: 'remove',
                    enabled: _canManage,
                    child: Text('Remove',
                        style: TextStyle(color: cc.error)),
                  ),
                ],
              ),
            ]);
          }
          return Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              // A dry run of the import, so it goes through the same
              // server action and answers to the same permission.
              tooltip: _canSync
                  ? 'Test connection (reads, writes nothing)'
                  : 'Needs Sheets · Run syncs (or CRM · Edit)',
              onPressed:
                  busy || !_canSync ? null : () => _testConnection(c),
              icon: const Icon(Icons.network_check, size: 18),
            ),
            syncButton,
            IconButton(
              tooltip: 'Column mapping',
              onPressed:
                  _canManage ? () => _editMapping(context, c) : null,
              icon: const Icon(Icons.account_tree_outlined, size: 18),
            ),
            editButton,
            IconButton(
              // Pausing an importer is an UPDATE, which the rules open to
              // the sync holders too — a sales lead who can run the
              // import can stop one that is pulling in rubbish.
              // Guarded like every other write here: the bare call
              // swallowed denials whole (az-audit 2026-12-07).
              tooltip: c.enabled ? 'Disable' : 'Enable',
              onPressed: !_canSync
                  ? null
                  : () => runGuarded(
                      context,
                      () => ref.read(adminRepoProvider).saveDoc(
                          'sheetConnections', c.id,
                          {'enabled': !c.enabled},
                          logAs: 'Sheet "${c.name}" '
                              '${c.enabled ? 'disabled' : 'enabled'}'),
                      success: '"${c.name}" '
                          '${c.enabled ? 'disabled' : 'enabled'}.'),
              icon: Icon(
                  c.enabled
                      ? Icons.toggle_on_outlined
                      : Icons.toggle_off_outlined,
                  size: 20,
                  color: c.enabled
                      ? cc.success
                      : cc.textTertiary),
            ),
            IconButton(
              tooltip: 'Remove',
              onPressed: !_canManage ? null : () async {
                final ok = await confirmDialog(context,
                    title: 'Remove sheet connection?',
                    message:
                        'Leads already imported from "${c.name}" stay in '
                        'the CRM. Only the connection is removed.');
                if (!ok || !context.mounted) return;
                await runGuarded(
                    context,
                    () => ref.read(adminRepoProvider).deleteDoc(
                        'sheetConnections', c.id,
                        logAs: 'Sheet connection "${c.name}" removed'),
                    success: '"${c.name}" disconnected.');
              },
              icon: Icon(Icons.delete_outline,
                  size: 18, color: cc.error),
            ),
          ]);
        }),
      ),
    );
  }

  void _editApiKey(BuildContext context, Map<String, dynamic>? settings) {
    final key = TextEditingController(
        text: settings?['googleSheetsApiKey'] as String? ?? '');
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Google Sheets API key'),
        content: SingleChildScrollView(child: SizedBox(
          width: dialogWidth(context, 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'LEGACY sheets only — the ones connected by URL before '
                  'the Gateway. Gateway-managed vendor sheets never need '
                  'this: they stay PRIVATE, each vendor gets Editor '
                  'access by email, and quotes come back through the '
                  '5-minute server pull.\n\n'
                  'Never make a vendor sheet public to silence a sync '
                  'error — it exposes supplier rates to anyone with the '
                  'link. A free Google Cloud API key (Sheets API '
                  'enabled) is the safe way to read a legacy sheet.',
                  style: AppType.bodySmall()),
              const SizedBox(height: AppSpace.md),
              TextField(
                controller: key,
                decoration:
                    const InputDecoration(labelText: 'API key'),
              ),
            ],
          ),
        )),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final saved = await runGuarded(
                  context,
                  () => ref.read(adminRepoProvider).saveSettings(
                  'integrations',
                  {'googleSheetsApiKey': key.text.trim()}),
                  success: 'Google Sheets API key saved.');
              if (saved && context.mounted) Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  /// §3c — one row per service, admin-editable, no deploys to operate.
  ///
  /// The seed IS today's behaviour (everything enabled, no required
  /// fields, zero margin), so opening and saving this changes nothing
  /// until a value is actually edited. The server merges what is saved
  /// here over the same defaults — functions/service-registry.js.

  /// The settings the request → vendor → quote pipeline runs on.

  void _editConnection(BuildContext context, SheetConnection? existing) {
    final name = TextEditingController(text: existing?.name);
    final url = TextEditingController(text: existing?.sheetUrl);
    final tab = TextEditingController(text: existing?.tabName);
    final campaign = TextEditingController(text: existing?.campaign);
    var dept = existing?.dept ?? 'sales';
    var autoSync = existing?.autoSync ?? true;
    showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(existing == null
              ? 'Connect Google Sheet'
              : 'Edit "${existing.name}"'),
          content: SizedBox(
            width: dialogWidth(context, 520),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                      controller: name,
                      decoration: const InputDecoration(
                          labelText: 'Connection name *',
                          hintText:
                              'Umrah Ramadan Campaign — Meta form')),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                      controller: url,
                      decoration: const InputDecoration(
                          labelText: 'Google Sheet link *',
                          hintText:
                              'https://docs.google.com/spreadsheets/d/…')),
                  const SizedBox(height: AppSpace.md),
                  AdaptiveRow(spacing: AppSpace.sm, children: [
                    Expanded(
                      child: TextField(
                          controller: tab,
                          decoration: const InputDecoration(
                              labelText: 'Tab name (optional)',
                              hintText: 'Form Responses 1')),
                    ),
                    Expanded(
                      child: TextField(
                          controller: campaign,
                          decoration: const InputDecoration(
                              labelText: 'Campaign name')),
                    ),
                  ]),
                  const SizedBox(height: AppSpace.md),
                  AdaptiveRow(spacing: AppSpace.sm, children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: serviceCategoryOf(dept),
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'Default category'),
                        items: [
                          for (final c in kServiceCategories.entries)
                            DropdownMenuItem(
                                value: c.key, child: Text(c.value)),
                        ],
                        onChanged: (v) =>
                            setLocal(() => dept = v ?? 'sales'),
                      ),
                    ),
                    Expanded(
                      child: SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('Auto-sync',
                            style: AppType.bodySmall()),
                        value: autoSync,
                        onChanged: (v) =>
                            setLocal(() => autoSync = v),
                      ),
                    ),
                  ]),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final sheetId =
                    SheetConnection.parseSheetId(url.text.trim());
                if (name.text.trim().isEmpty || sheetId.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text(
                              'Enter a name and a valid Google Sheet '
                              'link.')));
                  return;
                }
                final data = SheetConnection(
                  name: name.text.trim(),
                  sheetUrl: url.text.trim(),
                  sheetId: sheetId,
                  gid: SheetConnection.parseGid(url.text.trim()),
                  tabName: tab.text.trim(),
                  campaign: campaign.text.trim(),
                  dept: dept,
                  autoSync: autoSync,
                  // Was not passed: the constructor defaults
                  // enabled=true and toMap writes it, so editing a
                  // DISABLED connection and pressing Save silently
                  // switched its importer back on (az-audit
                  // 2026-12-07).
                  enabled: existing?.enabled ?? true,
                  mapping: existing?.mapping ?? const {},
                  headers: existing?.headers ?? const [],
                  importedCount: existing?.importedCount ?? 0,
                  lastSyncAt: existing?.lastSyncAt,
                  // Server-owned: an edit carries it, never blanks it.
                  lastError: existing?.lastError ?? '',
                  status: existing?.status ?? '',
                  createdAt: existing?.createdAt,
                ).toMap();
                final saved = await runGuarded(
                    context,
                    () => ref.read(adminRepoProvider).saveDoc(
                    'sheetConnections', existing?.id, data,
                    logAs:
                        'Sheet connection "${name.text.trim()}" saved'),
                    success: 'Sheet connection saved.');
                if (saved && context.mounted) Navigator.pop(context);
              },
              child: const Text('Save connection'),
            ),
          ],
        ),
      ),
    );
  }

  /// Column-mapping editor: fetches the live header row, then lets the
  /// admin bind each CRM field to a sheet column.
  Future<void> _editMapping(
      BuildContext context, SheetConnection c) async {
    List<String> headers = c.headers;
    try {
      final rows = await ref.read(sheetsSyncProvider).fetchRows(c);
      if (rows.isNotEmpty) {
        headers =
            rows.first.map((h) => h.trim()).toList(growable: false);
      }
    } catch (e) {
      if (context.mounted && headers.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Could not read the sheet headers: $e')));
        return;
      }
    }
    if (!context.mounted) return;
    final mapping = Map<String, String>.from(c.mapping);
    // First-time convenience: guess obvious matches.
    if (mapping.isEmpty) {
      for (final (field, _) in kSheetMappableFields) {
        for (final h in headers) {
          final l = h.toLowerCase();
          final match = switch (field) {
            'name' => l.contains('name'),
            'phone' =>
              l.contains('phone') || l.contains('whatsapp') ||
                  l.contains('number'),
            'email' => l.contains('mail'),
            'city' => l.contains('city'),
            'service' =>
              l.contains('service') || l.contains('package'),
            'message' =>
              l.contains('message') || l.contains('detail'),
            'createdAt' =>
              l.contains('timestamp') || l.contains('date'),
            _ => false,
          };
          if (match) {
            mapping[field] = h;
            break;
          }
        }
      }
    }
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text('Column mapping — ${c.name}'),
          content: SizedBox(
            width: dialogWidth(context, 520),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      'Bind each CRM field to a column of the sheet. '
                      'Every unmapped column is still imported as a '
                      'custom question & answer on the lead.',
                      style: AppType.bodySmall()),
                  const SizedBox(height: AppSpace.md),
                  for (final (field, label) in kSheetMappableFields)
                    Padding(
                      padding:
                          const EdgeInsets.only(bottom: AppSpace.sm),
                      // Label beside the dropdown on desktop, above
                      // it on a phone — a fixed 160px label left the
                      // dropdown ~150px in a 342px dialog, truncating
                      // every sheet header it offered.
                      child: LayoutBuilder(builder: (context, box) {
                        final dropdown =
                            DropdownButtonFormField<String>(
                            initialValue: headers
                                    .contains(mapping[field])
                                ? mapping[field]
                                : '',
                            isDense: true,
                            decoration: const InputDecoration(
                                isDense: true),
                            items: [
                              const DropdownMenuItem(
                                  value: '',
                                  child: Text('— not mapped —')),
                              for (final h in headers)
                                DropdownMenuItem(
                                    value: h, child: Text(h)),
                            ],
                            onChanged: (v) => setLocal(() {
                              if (v == null || v.isEmpty) {
                                mapping.remove(field);
                              } else {
                                mapping[field] = v;
                              }
                            }),
                        );
                        final fieldLabel = Text(label,
                            style: AppType.bodySmall().copyWith(
                                color: cc.textPrimary,
                                fontWeight: FontWeight.w600));
                        if (box.maxWidth >= 480) {
                          return Row(children: [
                            SizedBox(width: 160, child: fieldLabel),
                            Expanded(child: dropdown),
                          ]);
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            fieldLabel,
                            const SizedBox(height: 4),
                            dropdown,
                          ],
                        );
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final saved = await runGuarded(
                    context,
                    () => ref.read(adminRepoProvider).saveDoc(
                    'sheetConnections',
                    c.id,
                    {'mapping': mapping, 'headers': headers},
                    logAs: 'Sheet "${c.name}" mapping updated'),
                    success: 'Column mapping saved.');
                if (saved && context.mounted) Navigator.pop(context);
              },
              child: const Text('Save mapping'),
            ),
          ],
        ),
      ),
    );
  }
}
