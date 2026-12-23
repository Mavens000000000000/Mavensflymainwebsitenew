/// One management report: filters, the table, its totals, paging, the
/// CSV, saved views and their schedule. Everything shown is the
/// server's answer.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/app_messenger.dart';
import '../../core/utils/export/file_ready_sheet.dart';
import '../../core/utils/export/csv_download_stub.dart'
    if (dart.library.js_interop) '../../core/utils/export/csv_download_web.dart';
import '../../core/utils/export/xlsx.dart';
import '../../core/utils/format.dart';
import '../../data/management_reports.dart';
import 'widgets/admin_ui.dart';
import 'widgets/report_filters.dart';

const _filterLabels = {
  'status': 'Status',
  'clientType': 'Client',
  'service': 'Service',
  'staff': 'Employee',
  'agent': 'Agent',
  'department': 'Department',
};

Future<void> showManagementReport(BuildContext context, ReportInfo info,
        {required List<ReportInfo> all,
        Map<String, String> filters = const {},
        DatePreset preset = DatePreset.thisMonth,
        void Function(String section)? onOpenSection,
        bool Function(String section)? canOpenSection}) =>
    showDialog<void>(
        context: context,
        builder: (_) => Dialog(
              insetPadding: const EdgeInsets.all(AppSpace.md),
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: 1240, maxHeight: 820),
                child: ManagementReportPanel(
                    info: info,
                    all: all,
                    initialFilters: filters,
                    initialPreset: preset,
                    onOpenSection: onOpenSection,
                    canOpenSection: canOpenSection),
              ),
            ));

class ManagementReportPanel extends ConsumerStatefulWidget {
  const ManagementReportPanel(
      {super.key,
      required this.info,
      required this.all,
      this.initialFilters = const {},
      this.initialPreset = DatePreset.thisMonth,
      this.onOpenSection,
      this.canOpenSection});
  final ReportInfo info;
  final List<ReportInfo> all;
  final Map<String, String> initialFilters;
  final DatePreset initialPreset;
  final void Function(String section)? onOpenSection;

  /// Whether this login has the page: a Manager reads Collections and has
  /// no Vouchers. No page, no button that closes the report for nothing.
  final bool Function(String section)? canOpenSection;

  @override
  ConsumerState<ManagementReportPanel> createState() => _PanelState();
}

class _PanelState extends ConsumerState<ManagementReportPanel> {
  late DatePreset _preset = widget.initialPreset;
  String _from = '', _to = '', _search = '', _sortKey = '', _error = '';
  bool _asc = false, _busy = true, _exporting = false;
  int _page = 1;
  final Map<String, String> _picked = {};
  ReportResult? _result;
  int _run = 0;

  ReportInfo get _info => widget.info;
  ManagementReportsApi get _api => ref.read(managementReportsProvider);

  @override
  void initState() {
    super.initState();
    final f = widget.initialFilters;
    for (final k in _filterLabels.keys) {
      if ((f[k] ?? '').isNotEmpty) _picked[k] = f[k]!;
    }
    _search = f['search'] ?? '';
    final named = f['preset'] ?? '';
    if (named.isNotEmpty) _preset = DatePreset.byName(named);
    if ((f['from'] ?? '').isNotEmpty || (f['to'] ?? '').isNotEmpty) {
      _preset = DatePreset.custom;
      _from = f['from'] ?? '';
      _to = f['to'] ?? '';
    } else {
      final r = presetRange(_preset, DateTime.now());
      _from = r.from;
      _to = r.to;
    }
    _load();
  }

  /// What is sent to the server. A named period is sent by name, so a
  /// saved view means "this month" on the day it runs.
  Map<String, String> _filters({bool forView = false}) => {
        if (_info.filters.contains('date')) ...{
          if (forView &&
              _preset != DatePreset.custom &&
              _preset != DatePreset.all)
            'preset': _preset.name
          else ...{
            if (_from.isNotEmpty) 'from': _from,
            if (_to.isNotEmpty) 'to': _to,
          },
        },
        ..._picked,
        if (_search.trim().isNotEmpty) 'search': _search.trim(),
      };

  Future<void> _load() async {
    final run = ++_run;
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final r = await _api.run(_info.key,
          filters: _filters(),
          sortKey: _sortKey,
          ascending: _asc,
          page: _page);
      if (!mounted || run != _run) return;
      setState(() {
        _result = r;
        _page = r.page;
        _busy = false;
      });
    } catch (e) {
      if (!mounted || run != _run) return;
      setState(() {
        _error = '$e';
        _busy = false;
      });
    }
  }

  void _refilter(VoidCallback change) {
    change();
    _page = 1;
    _load();
  }

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final (name, csv) = await _api.export(_info.key,
          filters: _filters(), sortKey: _sortKey, ascending: _asc);
      await downloadTextFile(name, csv, 'text/csv');
      if (!savesThroughSheet) showRootSnack('Download started: $name.');
    } catch (e) {
      showRootSnack('$e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportExcel() async {
    setState(() => _exporting = true);
    try {
      final r = await _api.exportAll(_info.key,
          filters: _filters(), sortKey: _sortKey, ascending: _asc);
      String raw(ReportColumn c, Object? v) =>
          c.type == 'day' ? showYmd('${v ?? ''}') : '${v ?? ''}';
      await exportXlsx(
          '${_info.key}-${DateTime.now().toIso8601String().substring(0, 10)}.xlsx',
          XlsxSheet(
              name: _info.title.length > 30
                  ? _info.title.substring(0, 30)
                  : _info.title,
              title: _info.title,
              headers: [for (final c in r.columns) c.label],
              types: [
                for (final c in r.columns)
                  c.numeric ? XlsxType.number : XlsxType.text,
              ],
              rows: [
                for (final row in r.rows)
                  [for (final c in r.columns) raw(c, row[c.key])],
                if (r.totals.isNotEmpty)
                  [
                    for (var i = 0; i < r.columns.length; i++)
                      r.totals.containsKey(r.columns[i].key)
                          ? '${r.totals[r.columns[i].key]}'
                          : (i == 0 ? 'TOTAL' : ''),
                  ],
              ]));
      // On a phone the "Your file is ready" sheet speaks.
      if (!savesThroughSheet) {
        showRootSnack(
            'Download started: an Excel file with ${r.total} rows.');
      }
    } catch (e) {
      showRootSnack('$e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _saveView() async {
    final saved = await showDialog<bool>(
        context: context,
        builder: (_) => _SaveViewDialog(
            report: _info.key, filters: _filters(forView: true), api: _api));
    if (saved == true) showRootSnack('View saved.');
  }

  String _cell(ReportColumn c, Object? v) => switch (c.type) {
        'money' => money(v is num ? v : num.tryParse('$v') ?? 0),
        'day' => showYmd('${v ?? ''}'),
        'pct' => '${v ?? 0}%',
        _ => '${v ?? ''}',
      };

  void _openRow(Map<String, dynamic> row) {
    if (_info.group && _info.drillReport.isNotEmpty) {
      ReportInfo? target;
      for (final r in widget.all) {
        if (r.key == _info.drillReport) target = r;
      }
      if (target == null) return;
      showManagementReport(context, target,
          all: widget.all,
          onOpenSection: widget.onOpenSection,
          canOpenSection: widget.canOpenSection,
          filters: {
            ..._filters(),
            'search': '',
            _info.drillFilter: '${row['name']}',
          });
      return;
    }
    showDialog<void>(
        context: context,
        builder: (dlg) => AlertDialog(
              title: Text('${row['number'] ?? row['id'] ?? ''}'),
              content: SizedBox(
                width: 420,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final c in _result!.columns)
                    DetailRow(c.label, _cell(c, row[c.key])),
                ]),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dlg),
                    child: const Text('Close')),
                if (_info.section.isNotEmpty &&
                    widget.onOpenSection != null &&
                    (widget.canOpenSection?.call(_info.section) ?? true))
                  FilledButton(
                      key: const ValueKey('report-open-section'),
                      onPressed: () {
                        Navigator.pop(dlg);
                        Navigator.of(context).pop();
                        widget.onOpenSection!(_info.section);
                      },
                      child: Text('Open ${_info.section}')),
              ],
            ));
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_info.title,
                      style: AppType.h3(color: cc.textPrimary)),
                  Text(_info.about,
                      style: AppType.bodySmall(color: cc.textTertiary)),
                ]),
          ),
          OutlinedButton.icon(
              key: const ValueKey('report-save-view'),
              onPressed: _saveView,
              icon: const Icon(Icons.bookmark_add_outlined, size: 16),
              label: const Text('Save view')),
          const SizedBox(width: AppSpace.sm),
          OutlinedButton.icon(
              key: const ValueKey('report-export'),
              onPressed: _exporting || r == null || r.total == 0
                  ? null
                  : _export,
              icon: const Icon(Icons.download_outlined, size: 16),
              label: Text(_exporting ? 'Exporting…' : 'Export CSV')),
          const SizedBox(width: AppSpace.sm),
          OutlinedButton.icon(
              key: const ValueKey('report-export-xlsx'),
              onPressed: _exporting || r == null || r.total == 0
                  ? null
                  : _exportExcel,
              icon: const Icon(Icons.grid_on_outlined, size: 16),
              label: const Text('Excel')),
          const SizedBox(width: AppSpace.sm),
          IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close)),
        ]),
        const SizedBox(height: AppSpace.smd),
        Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (_info.filters.contains('date'))
                DateRangeFilter(
                    preset: _preset,
                    from: _from,
                    to: _to,
                    onChanged: (p, f, t) => _refilter(() {
                          _preset = p;
                          _from = f;
                          _to = t;
                        })),
              for (final k in _filterLabels.keys)
                if (_info.filters.contains(k))
                  _choice(k, r?.options[k] ?? const []),
              if (_info.filters.contains('search'))
                ToolbarSearch(
                    hint: 'Search…',
                    width: 220,
                    onChanged: (v) => _refilter(() => _search = v)),
            ]),
        const SizedBox(height: AppSpace.smd),
        if (_error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.sm),
            child: Row(children: [
              Expanded(
                  child: Text(_error,
                      key: const ValueKey('report-error'),
                      style: AppType.body(color: cc.error))),
              TextButton(onPressed: _load, child: const Text('Try again')),
            ]),
          ),
        if (_busy) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: r == null
              ? const SizedBox.shrink()
              : r.rows.isEmpty
                  ? Center(
                      child: Text('Nothing matches these filters.',
                          key: const ValueKey('report-empty'),
                          style: AppType.body(color: cc.textTertiary)))
                  : _table(r),
        ),
        if (r != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.sm),
            child: Row(children: [
              Text('${r.total} ${r.total == 1 ? 'row' : 'rows'}',
                  key: const ValueKey('report-count'),
                  style: AppType.bodySmall(color: cc.textSecondary)),
              const Spacer(),
              if (r.pages > 1) ...[
                IconButton(
                    tooltip: 'Previous page',
                    onPressed: _page <= 1
                        ? null
                        : () {
                            _page -= 1;
                            _load();
                          },
                    icon: const Icon(Icons.chevron_left)),
                Text('Page ${r.page} of ${r.pages}',
                    style: AppType.bodySmall(color: cc.textSecondary)),
                IconButton(
                    tooltip: 'Next page',
                    onPressed: _page >= r.pages
                        ? null
                        : () {
                            _page += 1;
                            _load();
                          },
                    icon: const Icon(Icons.chevron_right)),
              ],
            ]),
          ),
      ]),
    );
  }

  Widget _choice(String key, List<String> options) {
    final picked = _picked[key] ?? '';
    return PopupMenuButton<String>(
      key: ValueKey('report-filter-$key'),
      tooltip: _filterLabels[key],
      onSelected: (v) => _refilter(() {
        if (v.isEmpty) {
          _picked.remove(key);
        } else {
          _picked[key] = v;
        }
      }),
      itemBuilder: (_) => [
        PopupMenuItem(value: '', child: Text('All ${_filterLabels[key]}')),
        for (final o in {...options, if (picked.isNotEmpty) picked})
          PopupMenuItem(value: o, child: Text(o)),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
            color: picked.isEmpty ? cc.surface : cc.mist,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: cc.line)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(picked.isEmpty ? _filterLabels[key]! : picked,
              style: AppType.bodySmall(color: cc.textPrimary)),
          Icon(Icons.arrow_drop_down, size: 18, color: cc.textSecondary),
        ]),
      ),
    );
  }

  Widget _table(ReportResult r) {
    Widget head(ReportColumn c) => InkWell(
          key: ValueKey('report-sort-${c.key}'),
          onTap: () {
            setState(() {
              if (_sortKey == c.key) {
                _asc = !_asc;
              } else {
                _sortKey = c.key;
                _asc = !c.numeric && c.type != 'day';
              }
            });
            _page = 1;
            _load();
          },
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(c.label.toUpperCase(),
                style: AppType.eyebrow(color: cc.textTertiary)),
            if (_sortKey == c.key)
              Icon(_asc ? Icons.arrow_upward : Icons.arrow_downward,
                  size: 12, color: cc.textSecondary),
          ]),
        );
    final hasTotals = r.totals.isNotEmpty;
    return Scrollbar(
      child: SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            showCheckboxColumn: false,
            headingRowHeight: 38,
            dataRowMinHeight: 38,
            dataRowMaxHeight: 44,
            columnSpacing: 22,
            columns: [
              for (final c in r.columns)
                DataColumn(label: head(c), numeric: c.numeric),
            ],
            rows: [
              for (final row in r.rows)
                DataRow(
                    key: ValueKey('report-row-${row['id']}'),
                    onSelectChanged: (_) => _openRow(row),
                    cells: [
                      for (final c in r.columns)
                        DataCell(Text(_cell(c, row[c.key]),
                            style: AppType.bodySmall(color: cc.textPrimary))),
                    ]),
              if (hasTotals)
                DataRow(
                    key: const ValueKey('report-totals'),
                    color: WidgetStatePropertyAll(cc.mist),
                    cells: [
                      for (var i = 0; i < r.columns.length; i++)
                        DataCell(Text(
                            r.totals.containsKey(r.columns[i].key)
                                ? _cell(r.columns[i],
                                    r.totals[r.columns[i].key])
                                : (i == 0 ? 'TOTAL' : ''),
                            style: AppType.bodySmall(color: cc.textPrimary)
                                .copyWith(fontWeight: FontWeight.w700))),
                    ]),
            ],
          ),
        ),
      ),
    );
  }
}

class _SaveViewDialog extends StatefulWidget {
  const _SaveViewDialog(
      {required this.report, required this.filters, required this.api});
  final String report;
  final Map<String, String> filters;
  final ManagementReportsApi api;

  @override
  State<_SaveViewDialog> createState() => _SaveViewState();
}

class _SaveViewState extends State<_SaveViewDialog> {
  final _name = TextEditingController();
  final _emails = TextEditingController();
  String _frequency = 'none', _error = '';
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _emails.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await widget.api.saveView(
          name: _name.text,
          report: widget.report,
          filters: widget.filters,
          frequency: _frequency,
          emails: _emails.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Save this view'),
        content: SingleChildScrollView(child: SizedBox(
          width: 420,
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                    key: const ValueKey('view-name'),
                    controller: _name,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'Name')),
                const SizedBox(height: AppSpace.smd),
                DropdownButtonFormField<String>(
                    key: const ValueKey('view-frequency'),
                    initialValue: _frequency,
                    decoration:
                        const InputDecoration(labelText: 'Email this report'),
                    items: const [
                      DropdownMenuItem(value: 'none', child: Text('Never')),
                      DropdownMenuItem(
                          value: 'daily', child: Text('Every day')),
                      DropdownMenuItem(
                          value: 'weekly', child: Text('Every Monday')),
                      DropdownMenuItem(
                          value: 'monthly',
                          child: Text('On the 1st of each month')),
                    ],
                    onChanged: (v) =>
                        setState(() => _frequency = v ?? 'none')),
                if (_frequency != 'none') ...[
                  const SizedBox(height: AppSpace.smd),
                  TextField(
                      key: const ValueKey('view-emails'),
                      controller: _emails,
                      decoration: const InputDecoration(
                          labelText: 'Send to (staff emails, comma separated)',
                          helperText:
                              'Goes to staff logins only, as a CSV file.')),
                ],
                if (_error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.sm),
                    child: Text(_error,
                        key: const ValueKey('view-error'),
                        style: AppType.bodySmall(color: cc.error)),
                  ),
              ]),
        )),
        actions: [
          TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              key: const ValueKey('view-save'),
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Saving…' : 'Save')),
        ],
      );
}
