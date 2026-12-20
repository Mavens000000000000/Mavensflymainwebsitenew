/// Management reports: run on the server, which filters, totals and
/// pages them; saved views and their email schedule.
library;

import 'server_status.dart';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';

class ReportColumn {
  ReportColumn.fromMap(Map<String, dynamic> m)
      : key = '${m['key']}',
        label = '${m['label']}',
        type = '${m['type'] ?? 'text'}';
  final String key, label, type;
  bool get numeric => type == 'int' || type == 'money' || type == 'pct';
}

class ReportInfo {
  ReportInfo.fromMap(Map<String, dynamic> m)
      : key = '${m['key']}',
        title = '${m['title']}',
        category = '${m['category']}',
        about = '${m['about'] ?? ''}',
        section = '${m['section'] ?? ''}',
        group = m['group'] == true,
        filters = [for (final f in (m['filters'] as List? ?? const [])) '$f'],
        drillReport = '${(m['drill'] as Map?)?['report'] ?? ''}',
        drillFilter = '${(m['drill'] as Map?)?['filter'] ?? ''}';
  final String key, title, category, about, section, drillReport, drillFilter;
  final bool group;
  final List<String> filters;
}

class ReportResult {
  ReportResult.fromMap(Map<String, dynamic> m)
      : title = '${m['title'] ?? ''}',
        columns = [
          for (final c in (m['columns'] as List? ?? const []))
            ReportColumn.fromMap(Map<String, dynamic>.from(c as Map)),
        ],
        rows = [
          for (final r in (m['rows'] as List? ?? const []))
            Map<String, dynamic>.from(r as Map),
        ],
        totals = Map<String, dynamic>.from(m['totals'] as Map? ?? const {}),
        options = {
          for (final e in (m['options'] as Map? ?? const {}).entries)
            '${e.key}': [for (final v in (e.value as List)) '$v'],
        },
        total = (m['total'] as num?)?.toInt() ?? 0,
        page = (m['page'] as num?)?.toInt() ?? 1,
        pages = (m['pages'] as num?)?.toInt() ?? 1;
  final String title;
  final List<ReportColumn> columns;
  final List<Map<String, dynamic>> rows;
  final Map<String, dynamic> totals;
  final Map<String, List<String>> options;
  final int total, page, pages;
}

class ReportView {
  ReportView.fromMap(Map<String, dynamic> m)
      : id = '${m['id'] ?? ''}',
        name = '${m['name'] ?? ''}',
        report = '${m['report'] ?? ''}',
        frequency = '${m['frequency'] ?? 'none'}',
        lastSentDay = '${m['lastSentDay'] ?? ''}',
        lastError = '${m['lastError'] ?? ''}',
        emails = [for (final e in (m['emails'] as List? ?? const [])) '$e'],
        filters = {
          for (final e in (m['filters'] as Map? ?? const {}).entries)
            '${e.key}': '${e.value}',
        };
  final String id, name, report, frequency, lastSentDay, lastError;
  final List<String> emails;
  final Map<String, String> filters;
}

class ReportFailure implements Exception {
  const ReportFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class ManagementReportsApi {
  Future<List<ReportInfo>> catalog();
  Future<ReportResult> run(String report,
      {Map<String, String> filters,
      String sortKey,
      bool ascending,
      int page,
      int pageSize});

  /// The whole filtered result as CSV: (file name, content).
  Future<(String, String)> export(String report,
      {Map<String, String> filters, String sortKey, bool ascending});
  /// The whole filtered result, for the Excel file.
  Future<ReportResult> exportAll(String report,
      {Map<String, String> filters, String sortKey, bool ascending});

  /// The figures above the report cards; a block is absent when the
  /// login may not open the report behind it.
  Future<Map<String, dynamic>> summary();
  Future<List<ReportView>> views();
  Future<void> saveView(
      {String id,
      required String name,
      required String report,
      required Map<String, String> filters,
      String frequency,
      String emails});
  Future<void> deleteView(String id);
}

class HttpManagementReportsApi implements ManagementReportsApi {
  const HttpManagementReportsApi();

  Future<Map<String, dynamic>> _call(String path,
      [Map<String, Object?>? body]) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const ReportFailure('Sign in again.');
    final token = await user.getIdToken() ?? '';
    final uri = Uri.parse('$kApiBase/admin/reports/$path');
    http.Response r;
    try {
      r = await (body == null
              ? http.get(uri, headers: {'Authorization': 'Bearer $token'})
              : http.post(uri,
                  headers: {
                    'Content-Type': 'application/json',
                    'Authorization': 'Bearer $token',
                  },
                  body: json.encode(body)))
          .timeout(const Duration(minutes: 5)); // big exports get time
    } catch (_) {
      noteServerUnreachable();
      throw const ReportFailure('Could not reach the server. Try again.');
    }
    Map<String, dynamic> map = const {};
    try {
      final decoded = json.decode(r.body);
      if (decoded is Map) map = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    if (r.statusCode == 200 && map['ok'] == true) return map;
    final said = '${map['error'] ?? ''}';
    noteGatewayStatus(r.statusCode);
    throw ReportFailure(switch (r.statusCode) {
      401 => 'Sign in again.',
      404 when said.isEmpty =>
        'This needs the latest server. Ask for the API to be deployed.',
      _ when said.isNotEmpty && said != 'not authorised' => said,
      403 => 'Your login cannot open this report.',
      _ => 'The report could not be run. Try again.',
    });
  }

  Map<String, Object?> _body(String report, Map<String, String> filters,
          String sortKey, bool ascending) =>
      {
        'report': report,
        'filters': filters,
        if (sortKey.isNotEmpty)
          'sort': {'key': sortKey, 'dir': ascending ? 'asc' : 'desc'},
      };

  @override
  Future<List<ReportInfo>> catalog() async => [
        for (final r in ((await _call('catalog'))['reports'] as List))
          ReportInfo.fromMap(Map<String, dynamic>.from(r as Map)),
      ];

  @override
  Future<ReportResult> run(String report,
          {Map<String, String> filters = const {},
          String sortKey = '',
          bool ascending = false,
          int page = 1,
          int pageSize = 50}) async =>
      ReportResult.fromMap(await _call('run', {
        ..._body(report, filters, sortKey, ascending),
        'page': page,
        'pageSize': pageSize,
      }));

  @override
  Future<(String, String)> export(String report,
      {Map<String, String> filters = const {},
      String sortKey = '',
      bool ascending = false}) async {
    final m =
        await _call('export', _body(report, filters, sortKey, ascending));
    return ('${m['fileName']}', '${m['csv']}');
  }

  @override
  Future<ReportResult> exportAll(String report,
          {Map<String, String> filters = const {},
          String sortKey = '',
          bool ascending = false}) async =>
      ReportResult.fromMap(Map<String, dynamic>.from((await _call(
              'export', _body(report, filters, sortKey, ascending)))['result']
          as Map));

  @override
  Future<Map<String, dynamic>> summary() async => Map<String, dynamic>.from(
      (await _call('summary'))['summary'] as Map? ?? const {});

  @override
  Future<List<ReportView>> views() async => [
        for (final v in ((await _call('views'))['views'] as List))
          ReportView.fromMap(Map<String, dynamic>.from(v as Map)),
      ];

  @override
  Future<void> saveView(
          {String id = '',
          required String name,
          required String report,
          required Map<String, String> filters,
          String frequency = 'none',
          String emails = ''}) =>
      _call('views', {
        if (id.isNotEmpty) 'id': id,
        'name': name,
        'report': report,
        'filters': filters,
        'frequency': frequency,
        'emails': emails,
      });

  @override
  Future<void> deleteView(String id) =>
      _call('views', {'op': 'delete', 'id': id});
}

final managementReportsProvider = Provider<ManagementReportsApi>(
    (ref) => const HttpManagementReportsApi());
