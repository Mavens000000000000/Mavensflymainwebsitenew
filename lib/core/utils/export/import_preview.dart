/// Generic Excel (CSV) import flow used by every module:
/// download template → pick file → validate → preview with errors →
/// confirm import. Only valid rows import; every problem is listed with
/// its row number so the sheet can be fixed and re-uploaded.
library;

import 'package:flutter/material.dart';

import '../../design/console_palette.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import 'csv_import.dart';
import 'exporter.dart';

/// One expected column in an import sheet.
class ImportColumn {
  const ImportColumn(
    this.header, {
    this.required = false,
    this.example = '',
    this.validator,
  });

  final String header;
  final bool required;

  /// Example value written into the downloadable template.
  final String example;

  /// Returns an error string when the value is invalid.
  final String? Function(String value)? validator;
}

String? requiredNumber(String v) =>
    v.trim().isEmpty || int.tryParse(v.replaceAll(',', '').trim()) == null
        ? 'must be a number'
        : null;

String? optionalNumber(String v) =>
    v.trim().isEmpty || int.tryParse(v.replaceAll(',', '').trim()) != null
        ? null
        : 'must be a number';

/// Downloads the sample template for a module (headers + example row).
Future<void> downloadImportTemplate(
        String filename, List<ImportColumn> columns) =>
    exportSheet(filename, [for (final c in columns) c.header],
        [
          [for (final c in columns) c.example]
        ],
        chooseColumns: false);

/// Full import flow. [onImport] receives the validated rows as
/// header→value maps and returns how many records were written.
Future<void> showCsvImportDialog(
  BuildContext context, {
  required String title,
  required String templateFilename,
  required List<ImportColumn> columns,
  required Future<int> Function(List<Map<String, String>> rows) onImport,
}) async {
  final rows = await _pickAndParse(context, title, templateFilename,
      columns);
  if (rows == null || !context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (context) => _ImportPreviewDialog(
        title: title, columns: columns, rows: rows, onImport: onImport),
  );
}

Future<List<List<String>>?> _pickAndParse(
    BuildContext context,
    String title,
    String templateFilename,
    List<ImportColumn> columns) async {
  final action = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      // Premium chrome (close-out): icon-chip title + sectioned
      // columns. Same template/pick actions, same parsing.
      title: Row(children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: cc.gold100,
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Icon(Icons.upload_file_outlined,
              size: 17, color: cc.gold600),
        ),
        const SizedBox(width: AppSpace.sm),
        Expanded(
            child: Text(title,
                maxLines: 1, overflow: TextOverflow.ellipsis)),
      ]),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                'Upload an Excel-compatible CSV file. Start from the '
                'sample template so the columns match — extra columns '
                'are ignored.',
                style: AppType.bodySmall()),
            const SizedBox(height: AppSpace.md),
            Text('COLUMNS IN THIS FILE',
                style: AppType.eyebrow(color: cc.textTertiary)),
            const SizedBox(height: AppSpace.sm),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final c in columns)
                Chip(
                  label: Text(
                      c.required ? '${c.header} *' : c.header,
                      style: AppType.bodySmall().copyWith(fontSize: 11)),
                  visualDensity: VisualDensity.compact,
                ),
            ]),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        OutlinedButton.icon(
          icon: const Icon(Icons.download_outlined, size: 16),
          label: const Text('Sample template'),
          onPressed: () =>
              downloadImportTemplate(templateFilename, columns),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.upload_file_outlined, size: 16),
          label: const Text('Choose file'),
          onPressed: () => Navigator.pop(context, 'pick'),
        ),
      ],
    ),
  );
  if (action != 'pick' || !context.mounted) return null;
  final parsed = await pickCsvRows();
  if (parsed == null) return null;
  if (parsed.length < 2) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text('The file has no data rows below the header.')));
    }
    return null;
  }
  return parsed;
}

class _ImportPreviewDialog extends StatefulWidget {
  const _ImportPreviewDialog({
    required this.title,
    required this.columns,
    required this.rows,
    required this.onImport,
  });

  final String title;
  final List<ImportColumn> columns;
  final List<List<String>> rows;
  final Future<int> Function(List<Map<String, String>>) onImport;

  @override
  State<_ImportPreviewDialog> createState() =>
      _ImportPreviewDialogState();
}

class _ImportPreviewDialogState extends State<_ImportPreviewDialog> {
  late final List<Map<String, String>> _valid;
  late final List<String> _errors;
  late final List<String> _missingRequired;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final headers = widget.rows.first
        .map((h) => h.trim().toLowerCase())
        .toList(growable: false);
    int col(ImportColumn c) =>
        headers.indexOf(c.header.trim().toLowerCase());

    _missingRequired = [
      for (final c in widget.columns)
        if (c.required && col(c) < 0) c.header
    ];

    final valid = <Map<String, String>>[];
    final errors = <String>[];
    if (_missingRequired.isEmpty) {
      for (var r = 1; r < widget.rows.length; r++) {
        final row = widget.rows[r];
        final map = <String, String>{};
        final rowErrors = <String>[];
        for (final c in widget.columns) {
          final i = col(c);
          final value = (i >= 0 && i < row.length) ? row[i].trim() : '';
          if (c.required && value.isEmpty) {
            rowErrors.add('${c.header} is empty');
          }
          final vErr =
              value.isEmpty ? null : c.validator?.call(value);
          if (vErr != null) rowErrors.add('${c.header} $vErr');
          map[c.header] = value;
        }
        if (rowErrors.isEmpty) {
          valid.add(map);
        } else {
          errors.add('Row ${r + 1}: ${rowErrors.join(', ')}');
        }
      }
    }
    _valid = valid;
    _errors = errors;
  }

  @override
  Widget build(BuildContext context) {
    final preview = _valid.take(12).toList(growable: false);
    // Premium treatment (close-out): icon-chip title, sectioned
    // body (summary / problems / preview), error banner pinned
    // above the actions, navy preview header, PopScope while
    // importing. Validation + onImport untouched.
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
      title: Row(children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: cc.gold100,
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Icon(Icons.fact_check_outlined,
              size: 17, color: cc.gold600),
        ),
        const SizedBox(width: AppSpace.sm),
        Expanded(
            child: Text('Preview — ${widget.title}',
                maxLines: 1, overflow: TextOverflow.ellipsis)),
      ]),
      content: SizedBox(
        width: 760,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_missingRequired.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: cc.error.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(
                      color: cc.error.withValues(alpha: .4)),
                ),
                child: Text(
                    'Missing required columns: '
                    '${_missingRequired.join(', ')}. Download the sample '
                    'template and match its headers.',
                    style: AppType.bodySmall(color: cc.error)),
              )
            else ...[
              Row(children: [
                Icon(
                    _valid.isEmpty
                        ? Icons.error_outline
                        : Icons.check_circle_outline,
                    size: 18,
                    color: _valid.isEmpty ? cc.error : cc.success),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                      '${_valid.length} valid row(s) ready · '
                      '${_errors.length} row(s) with problems',
                      style: AppType.body()
                          .copyWith(fontWeight: FontWeight.w600)),
                ),
              ]),
              if (_errors.isNotEmpty) ...[
                const SizedBox(height: AppSpace.md),
                Text('ROWS WITH PROBLEMS',
                    style: AppType.eyebrow(color: cc.error)),
                const SizedBox(height: AppSpace.sm),
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 110),
                  padding: const EdgeInsets.all(AppSpace.sm),
                  decoration: BoxDecoration(
                    color: cc.error.withValues(alpha: .06),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(
                        color: cc.error.withValues(alpha: .3)),
                  ),
                  child: SingleChildScrollView(
                    child: Text(_errors.join('\n'),
                        style: AppType.bodySmall()
                            .copyWith(fontSize: 11)),
                  ),
                ),
              ],
              if (preview.isNotEmpty) ...[
                const SizedBox(height: AppSpace.md),
                Text('PREVIEW',
                    style: AppType.eyebrow(color: cc.textTertiary)),
                const SizedBox(height: AppSpace.sm),
                Flexible(
                  child: SingleChildScrollView(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        headingRowHeight: 34,
                        dataRowMinHeight: 30,
                        dataRowMaxHeight: 34,
                        headingRowColor:
                            WidgetStatePropertyAll(AppColors.ink800),
                        columns: [
                          for (final c in widget.columns)
                            DataColumn(
                                label: Text(c.header,
                                    style: AppType.bodySmall(
                                            color: Colors.white)
                                        .copyWith(
                                            fontWeight:
                                                FontWeight.w700))),
                        ],
                        rows: [
                          for (final row in preview)
                            DataRow(cells: [
                              for (final c in widget.columns)
                                DataCell(SizedBox(
                                  width: 130,
                                  child: Text(row[c.header] ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppType.bodySmall()
                                          .copyWith(fontSize: 11)),
                                )),
                            ]),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_valid.length > preview.length)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                        '…and ${_valid.length - preview.length} more '
                        'row(s)',
                        style: AppType.bodySmall(
                            color: cc.textTertiary)),
                  ),
              ],
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed:
                _busy ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton.icon(
          icon: _busy
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.download_done, size: 16),
          label: Text('Import ${_valid.length} row(s)'),
          onPressed: _valid.isEmpty || _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  try {
                    final n = await widget.onImport(_valid);
                    if (context.mounted) {
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                              content: Text(
                                  '$n record(s) imported.')));
                    }
                  } catch (e) {
                    setState(() => _busy = false);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                              content: Text('Import failed: $e')));
                    }
                  }
                },
        ),
      ],
      ),
    );
  }
}
