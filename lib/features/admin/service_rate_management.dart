/// Service Rate Management: the rates quotations are priced from,
/// maintained by Admin. Each category has its own fields; a changed
/// rate keeps its history; the Last Rate Updated tag is shown here and
/// nowhere a customer or a selling desk looks.
library;

import '../../core/debug/mobile_before.dart';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/app_messenger.dart';
import '../../core/utils/export/csv_download_stub.dart'
    if (dart.library.js_interop) '../../core/utils/export/csv_download_web.dart';
import '../../core/utils/export/csv_import.dart';
import '../../core/utils/export/xlsx.dart';
import '../../core/utils/export/xlsx_read.dart';
import '../../data/service_rates.dart';
import 'widgets/admin_ui.dart';
import 'widgets/app_table.dart';
import 'widgets/report_filters.dart' show showYmd;

class ServiceRateManagementScreen extends ConsumerStatefulWidget {
  const ServiceRateManagementScreen({super.key});

  @override
  ConsumerState<ServiceRateManagementScreen> createState() => _RatesState();
}

class _RatesState extends ConsumerState<ServiceRateManagementScreen> {
  RateCategory _cat = kRateCategories.first;
  RateSheet? _sheet;
  String _error = '';
  bool _showAll = false;
  int _ask = 0;

  ServiceRatesApi get _api => ref.read(serviceRatesProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  String? _city;
  String? _standing;
  String? _basis;

  Future<void> _load() async {
    final ask = ++_ask;
    setState(() => _error = '');
    try {
      final s = await _api.sheet(_cat.kind);
      if (mounted && ask == _ask) setState(() => _sheet = s);
    } catch (e) {
      if (mounted && ask == _ask) setState(() => _error = '$e');
    }
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      showRootSnack(done);
    } catch (e) {
      showRootSnack('$e', error: true);
    }
    await _load();
  }

  /// Proper delete (owner, 22 Dec): the rate itself goes, after a
  /// plain confirm. Archive and Switch off stay separate choices.
  Future<void> _delete(List<Map<String, dynamic>> chosen) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(chosen.length == 1
            ? 'Delete ${chosen.first['name'] ?? 'this rate'}?'
            : 'Delete ${chosen.length} rates?'),
        content: const Text(
            'The rate is removed for good and will not show in '
            'quotations or invoices. This is not archive. '
            'Quotations already saved keep their price.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          FilledButton(
            key: const ValueKey('rate-delete-confirm'),
            style: FilledButton.styleFrom(backgroundColor: cc.error),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete permanently'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async {
      for (final r in chosen) {
        await _api.setState(_cat.kind, '${r['id']}', 'delete');
      }
    }, '${chosen.length} rate${chosen.length == 1 ? '' : 's'} deleted.');
  }

  Future<void> _edit([Map<String, dynamic>? row]) async {
    final sheet = _sheet!;
    final ctrls = {
      for (final f in sheet.fields)
        f.key: TextEditingController(
            text: row == null
                ? (f.key == 'category' ? _cat.category ?? '' : '')
                : '${row[f.key] ?? ''}'),
    };
    var error = '';
    var busy = false;
    await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (c) => StatefulBuilder(builder: (c, set) {
              Widget field(RateField f) => SizedBox(
                    width: f.key == 'notes' || f.key == 'terms' ? 560 : 270,
                    child: TextField(
                      key: ValueKey('rate-field-${f.key}'),
                      controller: ctrls[f.key],
                      keyboardType: f.type == 'num'
                          ? const TextInputType.numberWithOptions(decimal: true)
                          : null,
                      decoration: InputDecoration(
                          labelText: '${f.label}${f.required ? ' *' : ''}',
                          hintText: f.type == 'day' ? 'YYYY-MM-DD' : null),
                    ),
                  );
              return AlertDialog(
                title: Text(row == null
                    ? 'Add to ${_cat.label}'
                    : 'Edit ${row['name'] ?? 'rate'}'),
                content: SizedBox(
                  width: 580,
                  child: SingleChildScrollView(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('DETAILS',
                              style: AppType.eyebrow(color: cc.textTertiary)),
                          const SizedBox(height: AppSpace.sm),
                          Wrap(spacing: 20, runSpacing: 12, children: [
                            for (final f in sheet.fields)
                              if (!f.rate) field(f),
                          ]),
                          const SizedBox(height: AppSpace.md),
                          Text('RATES (at least one)',
                              style: AppType.eyebrow(color: cc.textTertiary)),
                          const SizedBox(height: AppSpace.sm),
                          Wrap(spacing: 20, runSpacing: 12, children: [
                            for (final f in sheet.fields)
                              if (f.rate) field(f),
                          ]),
                          if (row != null) ...[
                            const SizedBox(height: AppSpace.smd),
                            Text(
                                'Changing a rate keeps the earlier one in the '
                                'history. Quotations already saved keep their '
                                'price.',
                                style: AppType.bodySmall(
                                    color: cc.textTertiary)),
                          ],
                          if (error.isNotEmpty) ...[
                            const SizedBox(height: AppSpace.smd),
                            Text(error,
                                key: const ValueKey('rate-error'),
                                style: AppType.bodySmall(color: cc.error)),
                          ],
                        ]),
                  ),
                ),
                actions: [
                  TextButton(
                      onPressed: busy ? null : () => Navigator.pop(c),
                      child: const Text('Cancel')),
                  FilledButton(
                      key: const ValueKey('rate-save'),
                      onPressed: busy
                          ? null
                          : () async {
                              set(() => (busy = true, error = ''));
                              try {
                                await _api.save(_cat.kind, {
                                  if (row != null) 'id': row['id'],
                                  for (final f in sheet.fields)
                                    f.key: ctrls[f.key]!.text.trim(),
                                });
                                if (c.mounted) Navigator.pop(c);
                                showRootSnack('Rate saved.');
                              } catch (e) {
                                set(() => (busy = false, error = '$e'));
                              }
                            },
                      child: Text(busy ? 'Saving…' : 'Save')),
                ],
              );
            }));
    await _load();
  }

  Future<void> _history(Map<String, dynamic> row) async {
    List<Map<String, dynamic>> events;
    try {
      events = await _api.history(_cat.kind, '${row['id']}');
    } catch (e) {
      showRootSnack('$e', error: true);
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
              title: Text('Rate history: ${row['name']}'),
              content: SizedBox(
                width: 520,
                child: events.isEmpty
                    ? const Text('No change has been recorded since this '
                        'rate was brought into the system.')
                    : ListView(shrinkWrap: true, children: [
                        for (final e in events)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      '${showYmd('${e['at']}'.substring(0, 10))}'
                                      ' · ${e['byName']} · ${e['action']}',
                                      style: AppType.body().copyWith(
                                          fontWeight: FontWeight.w600)),
                                  if ('${e['before'] ?? ''}'.isNotEmpty)
                                    Text('Previous: ${e['before']}',
                                        style: AppType.bodySmall(
                                            color: cc.textTertiary)),
                                  if ('${e['after'] ?? ''}'.isNotEmpty)
                                    Text('New: ${e['after']}',
                                        style: AppType.bodySmall(
                                            color: cc.textSecondary)),
                                ]),
                          ),
                      ]),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Close')),
              ],
            ));
  }

  Future<void> _template(bool excel) async {
    final header = [for (final f in _sheet!.fields) f.label];
    final name = '${_cat.kind}-rates-template';
    if (excel) {
      await exportXlsx('$name.xlsx',
          XlsxSheet(name: 'Rates', headers: header, rows: const []));
    } else {
      await downloadTextFile('$name.csv', '${header.join(',')}\n', 'text/csv');
    }
  }

  Future<void> _import() async {
    const group = XTypeGroup(
        label: 'Excel or CSV', extensions: ['xlsx', 'csv', 'txt']);
    final file = await openFile(acceptedTypeGroups: [group]);
    if (file == null) return;
    List<List<String>> table;
    try {
      final bytes = await file.readAsBytes();
      table = file.name.toLowerCase().endsWith('.xlsx')
          ? readXlsxRows(bytes)
          // UTF-8: a hotel named in Arabic or Urdu must survive the import.
          : parseCsv(utf8
              .decode(bytes, allowMalformed: true)
              .replaceFirst('\uFEFF', ''));
    } catch (_) {
      showRootSnack('${file.name} could not be read.', error: true);
      return;
    }
    if (table.length < 2) {
      showRootSnack('${file.name} has no rows under its headings.',
          error: true);
      return;
    }
    final header = table.first, lines = table.sublist(1);
    var mode = 'add';
    Map<String, dynamic>? plan;
    var error = '';
    var busy = false;
    if (!mounted) return;
    await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (c) => StatefulBuilder(builder: (c, set) {
              Future<void> ask(bool dryRun) async {
                set(() => (busy = true, error = ''));
                try {
                  final r = await _api.import(_cat.kind,
                      header: header,
                      lines: lines,
                      mode: mode,
                      dryRun: dryRun,
                      fileName: file.name,
                      category: _cat.category ?? '');
                  if (!dryRun) {
                    if (c.mounted) Navigator.pop(c);
                    showRootSnack('${r['added']} added, ${r['updated']} '
                        'updated, ${r['skipped']} skipped, '
                        '${r['conflicts']} conflicts, ${r['errors']} errors.');
                    return;
                  }
                  set(() => (plan = r, busy = false));
                } catch (e) {
                  set(() => (busy = false, error = '$e'));
                }
              }

              if (plan == null && !busy && error.isEmpty) {
                WidgetsBinding.instance.addPostFrameCallback((_) => ask(true));
              }
              final p = plan;
              List<Widget> list(String title, String key, Color color) => [
                    for (final x in (p?[key] as List? ?? const []).take(60))
                      Text(
                          'Line ${x['line']}: ${x['name']}'
                          '${x['why'] == null ? '' : ' — ${x['why']}'}'
                          '${x['before'] == null || '${x['before']}'.isEmpty ? '' : ' — ${x['before']} › ${x['after']}'}',
                          style: AppType.bodySmall(color: color)),
                  ];
              final missing = (p?['missing'] as List? ?? const []);
              final can = p != null &&
                  missing.isEmpty &&
                  ((p['added'] as num) + (p['updated'] as num)) > 0;
              return AlertDialog(
                title: Text('Import into ${_cat.label}'),
                content: SizedBox(
                  width: 620,
                  child: SingleChildScrollView(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${file.name} · ${lines.length} rows',
                              style: AppType.bodySmall(color: cc.textTertiary)),
                          const SizedBox(height: AppSpace.smd),
                          Text('A rate that is already in the list:',
                              style: AppType.bodySmall(color: cc.textSecondary)),
                          const SizedBox(height: 6),
                          SegmentedButton<String>(
                            segments: const [
                              ButtonSegment(
                                  value: 'add', label: Text('Review conflicts')),
                              ButtonSegment(
                                  value: 'update',
                                  label: Text('Update existing')),
                              ButtonSegment(
                                  value: 'skip', label: Text('Skip duplicates')),
                            ],
                            selected: {mode},
                            onSelectionChanged: busy
                                ? null
                                : (s) {
                                    set(() => (mode = s.first, plan = null));
                                  },
                          ),
                          const SizedBox(height: AppSpace.smd),
                          if (error.isNotEmpty)
                            Text(error, style: AppType.body(color: cc.error))
                          else if (p == null)
                            const LinearProgressIndicator()
                          else ...[
                            if (missing.isNotEmpty)
                              Text(
                                  'The sheet has no column for: '
                                  '${missing.join(', ')}. Nothing can be '
                                  'imported. Use the template.',
                                  style: AppType.body(color: cc.error)),
                            Wrap(spacing: 8, runSpacing: 6, children: [
                              StatusPill('${p['added']} to add', cc.success),
                              StatusPill('${p['updated']} to update', cc.info),
                              StatusPill(
                                  '${p['skipped']} unchanged', cc.textTertiary),
                              if ((p['conflicts'] as num) > 0)
                                StatusPill(
                                    '${p['conflicts']} conflicts', cc.warning),
                              if ((p['errors'] as num) > 0)
                                StatusPill('${p['errors']} errors', cc.error),
                            ]),
                            if ((p['unknown'] as List).isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                    'Columns not used: '
                                    '${(p['unknown'] as List).join(', ')}',
                                    style: AppType.bodySmall(
                                        color: cc.textTertiary)),
                              ),
                            const SizedBox(height: AppSpace.sm),
                            ...list('Errors', 'error', cc.error),
                            ...list('Conflicts', 'conflict', cc.warning),
                            ...list('Update', 'update', cc.textSecondary),
                            ...list('Add', 'add', cc.textSecondary),
                            if ((p['errors'] as num) > 0)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                    'Rows with errors are left out. Correct '
                                    'them in the sheet and import it again: '
                                    'rows already in are not added twice.',
                                    style: AppType.bodySmall(
                                        color: cc.textTertiary)),
                              ),
                          ],
                        ]),
                  ),
                ),
                actions: [
                  TextButton(
                      onPressed: busy ? null : () => Navigator.pop(c),
                      child: const Text('Cancel')),
                  FilledButton(
                      key: const ValueKey('rate-import-confirm'),
                      onPressed: busy || !can ? null : () => ask(false),
                      child: Text(busy ? 'Working…' : 'Import')),
                ],
              );
            }));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final sheet = _sheet;
    final inCat = [
      for (final r in sheet?.rows ?? const <Map<String, dynamic>>[])
        if (rateInCategory(_cat, r) &&
            (_showAll || r['standing'] != 'Archived'))
          r,
    ];
    List<String> opts(String k) => ({
          for (final r in inCat)
            if ('${r[k] ?? ''}'.trim().isNotEmpty) '${r[k]}'.trim(),
        }.toList()
          ..sort());
    final rows = [
      for (final r in inCat)
        if ((_city == null || '${r['city'] ?? ''}'.trim() == _city) &&
            (_standing == null || '${r['standing'] ?? ''}' == _standing) &&
            (_basis == null || '${r['basis'] ?? ''}'.trim() == _basis))
          r,
    ];
    // One state change on every ticked rate, then one reload.
    Future<void> many(List<Map<String, dynamic>> chosen, String op) => _run(
        () async {
          for (final r in chosen) {
            await _api.setState(_cat.kind, '${r['id']}', op);
          }
        },
        '${chosen.length} rate${chosen.length == 1 ? '' : 's'} updated.');
    final edit = sheet?.canEdit == true;
    String rate(Map<String, dynamic> r, String k) =>
        r[k] == null ? '' : '${r[k]}'.replaceFirst(RegExp(r'\.0$'), '');
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionToolbar(
          title: 'Service Rate Management',
          subtitle: 'Internal MavensFLY pricing for quotations and sales. '
              'Never published to the website',
          count: sheet == null ? null : rows.length,
          actions: [
            if (edit) ...[
              PopupMenuButton<bool>(
                tooltip: 'Download an import template',
                onSelected: _template,
                itemBuilder: (_) => const [
                  PopupMenuItem(value: true, child: Text('Excel template')),
                  PopupMenuItem(value: false, child: Text('CSV template')),
                ],
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.download_outlined, size: 16),
                    SizedBox(width: 6),
                    Text('Template'),
                  ]),
                ),
              ),
              OutlinedButton.icon(
                  key: const ValueKey('rate-import'),
                  onPressed: _import,
                  icon: const Icon(Icons.upload_file_outlined, size: 16),
                  label: const Text('Import Excel / CSV')),
              FilledButton.icon(
                  key: const ValueKey('rate-add'),
                  onPressed: () => _edit(),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add rate')),
            ],
          ],
        ),
        const SizedBox(height: AppSpace.smd),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final c in kRateCategories)
            ChoiceChip(
              key: ValueKey('rate-cat-${c.key}'),
              label: Text(c.label),
              selected: c == _cat,
              onSelected: (_) {
                final reload = c.kind != _cat.kind;
                setState(() {
                  _cat = c;
                  if (reload) _sheet = null;
                });
                if (reload) _load();
              },
            ),
          FilterChip(
              label: const Text('Show archived'),
              selected: _showAll,
              onSelected: (v) => setState(() => _showAll = v)),
        ]),
        const SizedBox(height: AppSpace.smd),
        if (_error.isNotEmpty)
          Text(_error, style: AppType.body(color: cc.error))
        else if (sheet == null)
          const ConsoleTableSkeleton()
        else if (rows.isEmpty)
          EmptyState(
              icon: Icons.price_change_outlined,
              title: 'No ${_cat.label.toLowerCase()} yet',
              message: edit
                  ? 'Add a rate, or import a sheet. Until then a quotation '
                      'for this service is priced by hand.'
                  : 'Admin has not entered any.')
        else
          AppTable<Map<String, dynamic>>(
            key: ValueKey('rates-${_cat.key}'),
            rows: rows,
            rowId: (r) => '${r['id']}',
            searchHint: 'Search ${_cat.label.toLowerCase()}',
            exportName: '${_cat.key}-rates',
            toolbarExtras: [
              FilterDropdown<String?>(
                label: 'City',
                value: _city,
                items: [null, ...opts('city')],
                display: (v) => v ?? 'All',
                onChanged: (v) => setState(() => _city = v),
              ),
              FilterDropdown<String?>(
                label: 'Status',
                value: _standing,
                items: [null, ...opts('standing')],
                display: (v) => v ?? 'All',
                onChanged: (v) => setState(() => _standing = v),
              ),
              FilterDropdown<String?>(
                label: 'Rate basis',
                value: _basis,
                items: [null, ...opts('basis')],
                display: (v) => v ?? 'All',
                onChanged: (v) => setState(() => _basis = v),
              ),
              if (_city != null || _standing != null || _basis != null)
                TextButton(
                    key: const ValueKey('rates-filter-clear'),
                    onPressed: () => setState(
                        () => _city = _standing = _basis = null),
                    child: const Text('Clear all')),
            ],
            bulkActions: !edit
                ? const []
                : [
                    AppBulkAction(
                        label: 'Archive',
                        icon: Icons.archive_outlined,
                        onRun: (c) => many(c, 'archive')),
                    AppBulkAction(
                        label: 'Delete permanently',
                        icon: Icons.delete_forever_outlined,
                        onRun: (c) => _delete(c)),
                    AppBulkAction(
                        label: 'Renew dates',
                        icon: Icons.event_repeat_outlined,
                        onRun: (c) async {
                          final now = DateTime.now();
                          final d = await showDatePicker(
                              context: context,
                              helpText: 'Valid until (for ${c.length} '
                                  'rate${c.length == 1 ? '' : 's'})',
                              initialDate: now.add(const Duration(days: 90)),
                              firstDate: now,
                              lastDate: DateTime(now.year + 5));
                          if (d == null) return;
                          final day =
                              '${d.year.toString().padLeft(4, '0')}-'
                              '${d.month.toString().padLeft(2, '0')}-'
                              '${d.day.toString().padLeft(2, '0')}';
                          await _run(() async {
                            for (final r in c) {
                              await _api.save(_cat.kind, {
                                for (final e in r.entries)
                                  if (e.key != 'standing') e.key: e.value,
                                'validTo': day,
                              });
                            }
                          }, '${c.length} rate${c.length == 1 ? '' : 's'} '
                              'valid until $day.');
                        }),
                    AppBulkAction(
                        label: 'Disable (inactive)',
                        icon: Icons.toggle_off_outlined,
                        onRun: (c) => many(c, 'deactivate')),
                    AppBulkAction(
                        label: 'Enable (active)',
                        icon: Icons.toggle_on_outlined,
                        onRun: (c) => many(c, 'activate')),
                    AppBulkAction(
                        label: 'Restore',
                        icon: Icons.restore,
                        onRun: (c) => many([
                              for (final r in c)
                                if (r['archived'] == true) r,
                            ], 'restore')),
                  ],
            columns: [
              // Edit, history and delete sit first: the table is wide
              // and they used to be scrolled out of sight on the right.
              // A phone card carries the same actions along its foot.
              if (edit && (kMobileBefore || !appTableOnPhone(context)))
                AppColumn(
                    id: 'actions',
                    label: 'Actions',
                    width: 118,
                    minWidth: 118,
                    searchable: false,
                    text: (_) => '',
                    cell: (context, r) => FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                  key: ValueKey('rate-edit-${r['id']}'),
                                  tooltip: 'Edit rate',
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                      minWidth: 34, minHeight: 34),
                                  onPressed: () => _edit(r),
                                  icon: const Icon(Icons.edit_outlined,
                                      size: 17)),
                              IconButton(
                                  tooltip: 'Rate history',
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                      minWidth: 34, minHeight: 34),
                                  onPressed: () => _history(r),
                                  icon: const Icon(Icons.history, size: 17)),
                              IconButton(
                                  key: ValueKey('rate-delete-${r['id']}'),
                                  tooltip: r['archived'] == true
                                      ? 'Restore rate'
                                      : 'Delete rate permanently',
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                      minWidth: 34, minHeight: 34),
                                  onPressed: () => r['archived'] == true
                                      ? many([r], 'restore')
                                      : _delete([r]),
                                  icon: Icon(
                                      r['archived'] == true
                                          ? Icons.restore
                                          : Icons.delete_outline,
                                      size: 17,
                                      color: r['archived'] == true
                                          ? null
                                          : cc.error)),
                            ]))),
              AppColumn(
                  id: 'name', label: 'Name', flex: 3, text: (r) => '${r['name'] ?? ''}'),
              for (final f in sheet.fields)
                if (!f.rate &&
                    !['name', 'notes', 'terms', 'details', 'vendor', 'country',
                      'location', 'validFrom', 'validTo', 'currency', 'section',
                      'unit', 'brnRequired', 'capacity', 'metersFromHaram',
                      'season'].contains(f.key))
                  AppColumn(
                      id: f.key,
                      label: f.label,
                      flex: 2,
                      text: (r) => '${r[f.key] ?? ''}'),
              AppColumn(
                  id: 'b2c',
                  label: 'B2C',
                  numeric: true,
                  text: (r) => rate(r, 'b2cAdult')),
              AppColumn(
                  id: 'b2b',
                  label: 'B2B',
                  numeric: true,
                  text: (r) => rate(r, 'b2bAdult')),
              if (edit)
                AppColumn(
                    id: 'cost',
                    label: 'Cost',
                    numeric: true,
                    text: (r) => rate(r, 'costAdult')),
              AppColumn(
                  id: 'cur', label: 'Cur.', text: (r) => '${r['currency'] ?? ''}'),
              AppColumn(
                  id: 'valid',
                  label: 'Valid',
                  flex: 2,
                  text: (r) => [
                        if ('${r['validFrom'] ?? ''}'.isNotEmpty)
                          'from ${showYmd('${r['validFrom']}')}',
                        if ('${r['validTo'] ?? ''}'.isNotEmpty)
                          'until ${showYmd('${r['validTo']}')}',
                      ].join(' ')),
              if (edit) ...[
                AppColumn(
                    id: 'standing',
                    label: 'Status',
                    width: 110,
                    text: (r) => '${r['standing'] ?? ''}',
                    cell: (_, r) => Align(
                        alignment: Alignment.centerLeft,
                        child: StatusPill(
                            '${r['standing']}',
                            switch ('${r['standing']}') {
                              'Current' => cc.success,
                              'Expired' => cc.error,
                              'Not yet valid' => cc.info,
                              _ => cc.textTertiary,
                            }))),
                AppColumn(
                    id: 'updated',
                    label: 'Last Rate Updated',
                    width: 190,
                    sortKey: (r) => '${r['rateUpdatedAt'] ?? ''}',
                    text: (r) => '${r['rateUpdatedAt'] ?? ''}'.length < 10
                        ? ''
                        : showYmd('${r['rateUpdatedAt']}'.substring(0, 10)),
                    cell: (_, r) => '${r['rateUpdatedAt'] ?? ''}'.length < 10
                        ? Text('Not changed here yet',
                            style: AppType.bodySmall(color: cc.textTertiary))
                        : Tooltip(
                            message: 'by ${r['updatedByName'] ?? ''}',
                            child: Align(
                                alignment: Alignment.centerLeft,
                                child: StatusPill(
                                    'Last Updated: ${showYmd('${r['rateUpdatedAt']}'.substring(0, 10))}',
                                    cc.ink700)))),
              ],
            ],
            actionsWidth: edit ? 150 : 0,
            rowActions: !edit
                ? null
                : (context, r) => [
                      IconButton(
                          tooltip: 'Edit',
                          onPressed: () => _edit(r),
                          icon: const Icon(Icons.edit_outlined, size: 18)),
                      IconButton(
                          tooltip: 'Rate history',
                          onPressed: () => _history(r),
                          icon: const Icon(Icons.history, size: 18)),
                      PopupMenuButton<String>(
                        tooltip: 'More',
                        icon: const Icon(Icons.more_vert, size: 18),
                        onSelected: (op) => op == 'delete'
                            ? _delete([r])
                            : _run(
                                () => _api.setState(
                                    _cat.kind, '${r['id']}', op),
                                'Done.'),
                        itemBuilder: (_) => [
                          if (r['archived'] == true)
                            const PopupMenuItem(
                                value: 'restore', child: Text('Restore'))
                          else ...[
                            PopupMenuItem(
                                value: r['active'] == false
                                    ? 'activate'
                                    : 'deactivate',
                                child: Text(r['active'] == false
                                    ? 'Enable (active)'
                                    : 'Disable (inactive)')),
                            const PopupMenuItem(
                                value: 'archive', child: Text('Archive')),
                          ],
                          const PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete permanently')),
                        ],
                      ),
                    ],
          ),
        if (edit && (sheet?.imports.isNotEmpty ?? false)) ...[
          const SizedBox(height: AppSpace.lg),
          Text('IMPORT HISTORY', style: AppType.eyebrow(color: cc.textTertiary)),
          const SizedBox(height: AppSpace.sm),
          for (final i in sheet!.imports)
            Text(
                '${showYmd('${i['at']}'.substring(0, 10))} · ${i['byName']} · '
                '${i['fileName']} · ${i['added']} added, ${i['updated']} '
                'updated, ${i['skipped']} skipped, ${i['conflicts']} '
                'conflicts, ${i['errors']} errors',
                style: AppType.bodySmall(color: cc.textSecondary)),
        ],
      ]),
    );
  }
}
