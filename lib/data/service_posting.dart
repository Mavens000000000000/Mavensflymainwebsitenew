/// Service imports and bulk posting to an agent's account: a sheet of
/// visa travellers, tickets, hotel stays or transfers is imported,
/// allocated to a travel agent and posted by Accounts. The API server
/// keeps the rows (`functions/service-posting.js`).
library;

import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';

const kPostingServices = <String, String>{
  'visa': 'Visa',
  'ticket': 'Ticket',
  'hotel': 'Hotel',
  'transport': 'Transport',
};

class PostingField {
  const PostingField(this.key, this.label, this.type, this.required);
  final String key;
  final String label;
  final String type;
  final bool required;
}

class PostingAgent {
  const PostingAgent(this.id, this.name);
  final String id;
  final String name;
}

/// One imported row with its four separate statuses.
class PostingRow {
  const PostingRow({
    required this.id,
    required this.line,
    required this.fields,
    required this.errors,
    required this.state,
    required this.agentId,
    required this.agentName,
    required this.importedAt,
    required this.source,
    required this.postingRef,
    required this.invoice,
    required this.postedBy,
    required this.postedAt,
    required this.paidPkr,
    required this.importStatus,
    required this.allocation,
    required this.posting,
    required this.payment,
    required this.block,
    this.reversals = const [],
  });

  final String id;
  final int line;
  final Map<String, dynamic> fields;
  final List<String> errors;
  final String state;
  final String agentId;
  final String agentName;
  final String importedAt;
  final String source;
  final String postingRef;
  final String invoice;
  final String postedBy;
  final String postedAt;
  final int paidPkr;
  final String importStatus;
  final String allocation;
  final String posting;
  final String payment;

  /// Why it cannot be posted yet; '' when it can (or already is).
  final String block;

  /// Earlier postings of this row that were reversed.
  final List<PostingReversal> reversals;

  bool get failed => state != 'imported';
  bool get posted => invoice.isNotEmpty;
  bool get ready => !failed && !posted && block.isEmpty;
  int get salePkr => (fields['salePkr'] as num?)?.toInt() ?? 0;
  String text(String key) => '${fields[key] ?? ''}';

  factory PostingRow.fromJson(Map<String, dynamic> m) {
    final p = m['posting'] is Map
        ? Map<String, dynamic>.from(m['posting'] as Map)
        : const <String, dynamic>{};
    final s = Map<String, dynamic>.from(m['status'] as Map? ?? const {});
    return PostingRow(
      id: '${m['id']}',
      line: (m['line'] as num?)?.toInt() ?? 0,
      fields: Map<String, dynamic>.from(m['fields'] as Map? ?? const {}),
      errors: [for (final e in (m['errors'] as List? ?? const [])) '$e'],
      state: '${m['state'] ?? 'imported'}',
      agentId: '${m['agentId'] ?? ''}',
      agentName: '${m['agentName'] ?? ''}',
      importedAt: '${m['importedAt'] ?? ''}',
      source: '${m['source'] ?? ''}',
      postingRef: '${p['ref'] ?? ''}',
      invoice: '${p['invoice'] ?? ''}',
      postedBy: '${p['by'] ?? ''}',
      postedAt: '${p['at'] ?? ''}',
      paidPkr: (m['paidPkr'] as num?)?.toInt() ?? 0,
      importStatus: '${s['import'] ?? ''}',
      allocation: '${s['allocation'] ?? ''}',
      posting: '${s['posting'] ?? ''}',
      payment: '${s['payment'] ?? ''}',
      block: '${m['block'] ?? ''}',
      reversals: [
        for (final x in (m['reversals'] as List? ?? const []))
          PostingReversal.fromJson(Map<String, dynamic>.from(x as Map)),
      ],
    );
  }
}

/// One reversed posting: which invoice, who, when and why.
class PostingReversal {
  const PostingReversal(this.invoice, this.agent, this.rows, this.totalPkr,
      this.by, this.at, this.reason);
  final String invoice;
  final String agent;
  final int rows;
  final int totalPkr;
  final String by;
  final String at;
  final String reason;

  factory PostingReversal.fromJson(Map<String, dynamic> m) => PostingReversal(
      '${m['invoice'] ?? ''}',
      '${m['agentName'] ?? ''}',
      (m['rows'] as num?)?.toInt() ?? 0,
      (m['totalPkr'] as num?)?.toInt() ?? 0,
      '${m['byName'] ?? m['by'] ?? ''}',
      '${m['at'] ?? ''}',
      '${m['reason'] ?? ''}');
}

class PostingBatch {
  const PostingBatch(this.source, this.by, this.at, this.total, this.valid,
      this.invalid, this.duplicates);
  final String source;
  final String by;
  final String at;
  final int total;
  final int valid;
  final int invalid;
  final int duplicates;
}

class PostingBoard {
  const PostingBoard({
    required this.service,
    required this.fields,
    required this.template,
    required this.rows,
    required this.agents,
    required this.batches,
    required this.services,
    required this.canImport,
    required this.canPost,
    this.reversals = const [],
  });
  final List<PostingReversal> reversals;
  final String service;
  final List<PostingField> fields;
  final List<List<String>> template;
  final List<PostingRow> rows;
  final List<PostingAgent> agents;
  final List<PostingBatch> batches;
  final List<String> services;
  final bool canImport;
  final bool canPost;
}

/// One row of a checked sheet, before it is stored.
class PreviewRow {
  const PreviewRow(this.line, this.fields, this.errors, this.already,
      this.agentName);
  final int line;
  final Map<String, dynamic> fields;
  final List<String> errors;
  final String already;
  final String agentName;
}

class ImportResult {
  const ImportResult(this.total, this.valid, this.invalid, this.duplicates,
      this.rows);
  final int total;
  final int valid;
  final int invalid;
  final int duplicates;
  final List<PreviewRow> rows;
}

class PostingDone {
  const PostingDone(this.ref, this.invoice, this.agent, this.rows,
      this.totalPkr);
  final String ref;
  final String invoice;
  final String agent;
  final int rows;
  final int totalPkr;
}

class PostingFailure implements Exception {
  const PostingFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class ServicePostingApi {
  Future<PostingBoard> board(String service);
  Future<ImportResult> import(String service, String source,
      List<List<String>> table,
      {required bool dryRun});
  Future<List<String>> update(String id, Map<String, String> fields);
  Future<({int done, int skipped})> allocate(List<String> ids, String agentId,
      {bool reject = false});
  Future<({List<PostingDone> postings, int already})> post(List<String> ids);

  /// Reverses the whole posting of [invoice]; returns the rows put back.
  Future<int> reverse(String invoice, String reason);
}

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

class HttpServicePostingApi implements ServicePostingApi {
  const HttpServicePostingApi();

  Future<Map<String, dynamic>> _call(String path,
      {Map<String, String>? query, Object? body}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const PostingFailure('Sign in again.');
    final token = await user.getIdToken() ?? '';
    final uri = Uri.parse('$kApiBase$path').replace(queryParameters: query);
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
          .timeout(const Duration(seconds: 60));
    } catch (_) {
      throw const PostingFailure(
          'Could not reach the server. Check your connection and try again.');
    }
    Map<String, dynamic> map = const {};
    try {
      final decoded = json.decode(r.body);
      if (decoded is Map) map = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    if (r.statusCode == 200 && map['ok'] == true) return map;
    final said = '${map['error'] ?? ''}';
    throw PostingFailure(switch (r.statusCode) {
      401 => 'Sign in again.',
      403 when said.isNotEmpty && said != 'not authorised' => said,
      403 => 'Your login is not allowed to do this.',
      404 => 'This needs the latest server. Ask for the API to be deployed.',
      413 => 'The file is too large. Split it and upload each part.',
      400 when said.isNotEmpty => said,
      _ => 'That did not work. Try again.',
    });
  }

  @override
  Future<PostingBoard> board(String service) async {
    final m = await _call('/admin/posting/rows', query: {'service': service});
    return PostingBoard(
      service: service,
      fields: [
        for (final f in (m['fields'] as List? ?? const []))
          PostingField('${f['key']}', '${f['label']}', '${f['type']}',
              f['required'] == true),
      ],
      template: [
        for (final r in (m['template'] as List? ?? const []))
          [for (final c in r as List) '$c'],
      ],
      rows: [
        for (final r in (m['rows'] as List? ?? const []))
          PostingRow.fromJson(Map<String, dynamic>.from(r as Map)),
      ],
      agents: [
        for (final a in (m['agents'] as List? ?? const []))
          PostingAgent('${a['id']}', '${a['name']}'),
      ],
      batches: [
        for (final b in (m['batches'] as List? ?? const []))
          PostingBatch('${b['source'] ?? ''}', '${b['byName'] ?? b['by'] ?? ''}',
              '${b['at'] ?? ''}', _i(b['total']), _i(b['valid']),
              _i(b['invalid']), _i(b['duplicates'])),
      ],
      services: [for (final s in (m['services'] as List? ?? const [])) '$s'],
      canImport: m['canImport'] == true,
      canPost: m['canPost'] == true,
      reversals: [
        for (final x in (m['reversals'] as List? ?? const []))
          PostingReversal.fromJson(Map<String, dynamic>.from(x as Map)),
      ],
    );
  }

  @override
  Future<ImportResult> import(String service, String source,
      List<List<String>> table,
      {required bool dryRun}) async {
    final m = await _call('/admin/posting/import', body: {
      'service': service,
      'source': source,
      'table': table,
      'dryRun': dryRun,
    });
    final c = Map<String, dynamic>.from(m['count'] as Map? ?? const {});
    return ImportResult(
        _i(c['total']), _i(c['valid']), _i(c['invalid']), _i(c['duplicates']), [
      for (final r in (m['rows'] as List? ?? const []))
        PreviewRow(
            _i(r['line']),
            Map<String, dynamic>.from(r['fields'] as Map? ?? const {}),
            [for (final e in (r['errors'] as List? ?? const [])) '$e'],
            '${r['already'] ?? ''}',
            '${r['agentName'] ?? ''}'),
    ]);
  }

  @override
  Future<List<String>> update(String id, Map<String, String> fields) async {
    final m = await _call('/admin/posting/update',
        body: {'id': id, 'fields': fields});
    return [for (final e in (m['errors'] as List? ?? const [])) '$e'];
  }

  @override
  Future<({int done, int skipped})> allocate(List<String> ids, String agentId,
      {bool reject = false}) async {
    final m = await _call('/admin/posting/allocate',
        body: {'ids': ids, 'agentId': agentId, if (reject) 'reject': true});
    return (done: _i(m['done']), skipped: _i(m['skipped']));
  }

  @override
  Future<({List<PostingDone> postings, int already})> post(
      List<String> ids) async {
    final m = await _call('/admin/posting/post', body: {'ids': ids});
    return (
      postings: [
        for (final p in (m['postings'] as List? ?? const []))
          PostingDone('${p['ref']}', '${p['invoice']}', '${p['agent']}',
              _i(p['rows']), _i(p['totalPkr'])),
      ],
      already: _i(m['already']),
    );
  }

  @override
  Future<int> reverse(String invoice, String reason) async {
    final m = await _call('/admin/posting/reverse',
        body: {'invoice': invoice, 'reason': reason});
    return _i(m['rows']);
  }
}

final servicePostingApiProvider =
    Provider<ServicePostingApi>((ref) => const HttpServicePostingApi());
