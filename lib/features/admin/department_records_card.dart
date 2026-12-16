/// Settings, CEO only: invoices and confirmed bookings saved before the
/// department walls may carry no department, and are then read only by
/// Accounts, the CEO and whoever made them. This lists what each would
/// be given, and writes it only when asked. Only a missing department
/// is ever written.
library;

import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/api_base.dart';
import '../../data/models/cms_models.dart' show Department;
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';

class DeptRecordRow {
  const DeptRecordRow(this.kind, this.number, this.name, this.dept, this.from);
  final String kind, number, name, dept, from;
}

class DeptRecordsReport {
  const DeptRecordsReport(
      {required this.stamped,
      required this.setCount,
      required this.leftCount,
      required this.set,
      required this.left});
  final int stamped, setCount, leftCount;
  final List<DeptRecordRow> set, left;

  factory DeptRecordsReport.fromMap(Map<String, dynamic> m) {
    List<DeptRecordRow> rows(Object? v) => [
          for (final r in (v as List? ?? const []))
            DeptRecordRow(
                '${(r as Map)['collection']}' == 'invoices'
                    ? 'Invoice'
                    : 'Booking',
                '${r['number'] ?? ''}',
                '${r['name'] ?? ''}',
                '${r['dept'] ?? ''}',
                '${r['from'] ?? ''}')
        ];
    return DeptRecordsReport(
        stamped: (m['stamped'] as num?)?.toInt() ?? 0,
        setCount: (m['setCount'] as num?)?.toInt() ?? 0,
        leftCount: (m['leftCount'] as num?)?.toInt() ?? 0,
        set: rows(m['set']),
        left: rows(m['left']));
  }
}

/// Reads the list ([apply] false) or writes it ([apply] true).
typedef StampRecordDepartments = Future<DeptRecordsReport> Function(
    {required bool apply});

final stampRecordDepartmentsProvider =
    Provider<StampRecordDepartments>((ref) => ({required bool apply}) async {
          final token =
              await FirebaseAuth.instance.currentUser?.getIdToken() ?? '';
          final r = await http
              .post(Uri.parse('$kApiBase/admin/records/stamp-departments'),
                  headers: {
                    'Content-Type': 'application/json',
                    'Authorization': 'Bearer $token',
                  },
                  body: json.encode({'apply': apply}))
              .timeout(const Duration(minutes: 3));
          final m = json.decode(r.body);
          if (r.statusCode != 200 || m is! Map || m['ok'] != true) {
            throw Exception('refused');
          }
          return DeptRecordsReport.fromMap(Map<String, dynamic>.from(m));
        });

String _deptLabel(String id) =>
    Department.values.where((d) => d.id == id).firstOrNull?.label ?? id;

class DepartmentRecordsCard extends ConsumerStatefulWidget {
  const DepartmentRecordsCard({super.key});

  @override
  ConsumerState<DepartmentRecordsCard> createState() => _CardState();
}

class _CardState extends ConsumerState<DepartmentRecordsCard> {
  DeptRecordsReport? _report;
  bool _busy = false;
  String? _said;
  String? _error;

  Future<void> _run(bool apply) async {
    setState(() {
      _busy = true;
      _error = null;
      _said = null;
    });
    try {
      final r = await ref.read(stampRecordDepartmentsProvider)(apply: apply);
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (apply) {
          _said = '${r.stamped} record${r.stamped == 1 ? '' : 's'} given '
              '${r.stamped == 1 ? 'its' : 'their'} department.';
          _report = DeptRecordsReport(
              stamped: r.stamped,
              setCount: 0,
              leftCount: r.leftCount,
              set: const [],
              left: r.left);
        } else {
          _report = r;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = apply
            ? 'Some records may not have been written. Press Check again '
                'to see what is left.'
            : 'Could not read the records. Check your connection and try '
                'again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(staffSelfProvider).value;
    if (me?.department != Department.superAdmin) {
      return const SizedBox.shrink();
    }
    final r = _report;
    Widget rows(List<DeptRecordRow> list, num total, {required bool placed}) =>
        Container(
          margin: const EdgeInsets.only(top: AppSpace.sm),
          constraints: const BoxConstraints(maxHeight: 260),
          decoration: BoxDecoration(
            border: Border.all(color: cc.line),
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: 4),
            children: [
              for (final x in list)
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Text(
                      placed
                          ? '${x.kind} ${x.number}'
                              '${x.name.isEmpty ? '' : ' · ${x.name}'}'
                              '  ›  ${_deptLabel(x.dept)} (from ${x.from})'
                          : '${x.kind} ${x.number}'
                              '${x.name.isEmpty ? '' : ' · ${x.name}'}',
                      style: AppType.bodySmall(color: cc.textPrimary)),
                ),
              if (total > list.length)
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Text('and ${total - list.length} more',
                      style: AppType.bodySmall(color: cc.textSecondary)),
                ),
            ],
          ),
        );
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Older invoices and bookings without a department',
              style: AppType.h3().copyWith(fontSize: 18)),
          const SizedBox(height: AppSpace.sm),
          Text(
              'Each department sees only its own invoices and bookings. One '
              'saved without a department is seen only by Accounts, you and '
              'whoever made it. Check lists them and the department each '
              'would get; nothing is written until you ask. A department '
              'already set is never changed and nothing else is touched.',
              style: AppType.bodySmall(color: cc.textSecondary)),
          const SizedBox(height: AppSpace.md),
          Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
            OutlinedButton.icon(
              key: const ValueKey('dept-records-check'),
              icon: const Icon(Icons.search, size: 18),
              label: Text(_busy ? 'Working…' : 'Check'),
              onPressed: _busy ? null : () => _run(false),
            ),
            if (r != null && r.setCount > 0)
              FilledButton.icon(
                key: const ValueKey('dept-records-apply'),
                icon: const Icon(Icons.done_all, size: 18),
                label: Text('Give ${r.setCount} record'
                    '${r.setCount == 1 ? '' : 's'} '
                    '${r.setCount == 1 ? 'its' : 'their'} department'),
                onPressed: _busy ? null : () => _run(true),
              ),
          ]),
          if (_error != null) ...[
            const SizedBox(height: AppSpace.sm),
            Text(_error!, style: AppType.bodySmall(color: cc.error)),
          ],
          if (_said != null) ...[
            const SizedBox(height: AppSpace.sm),
            Text(_said!,
                key: const ValueKey('dept-records-said'),
                style: AppType.bodySmall(color: cc.success)
                    .copyWith(fontWeight: FontWeight.w600)),
          ],
          if (r != null && _said == null && r.setCount == 0) ...[
            const SizedBox(height: AppSpace.sm),
            Text(
                r.leftCount == 0
                    ? 'Every invoice and booking has its department.'
                    : 'Nothing to set.',
                key: const ValueKey('dept-records-none'),
                style: AppType.bodySmall(color: cc.success)
                    .copyWith(fontWeight: FontWeight.w600)),
          ],
          if (r != null && r.setCount > 0) ...[
            const SizedBox(height: AppSpace.md),
            Text('${r.setCount} would be set',
                style: AppType.bodySmall()
                    .copyWith(fontWeight: FontWeight.w600)),
            rows(r.set, r.setCount, placed: true),
          ],
          if (r != null && r.leftCount > 0) ...[
            const SizedBox(height: AppSpace.md),
            Text(
                '${r.leftCount} could not be placed from what is on record. '
                'They stay visible to Accounts and you; open one and choose '
                'its department to move it.',
                style: AppType.bodySmall(color: cc.warning)
                    .copyWith(fontWeight: FontWeight.w600)),
            rows(r.left, r.leftCount, placed: false),
          ],
        ],
      ),
    );
  }
}
