/// Service Rate Management: Admin's rate catalogue, kept on the server.
library;

import 'server_status.dart';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';

class RateField {
  RateField.fromMap(Map<String, dynamic> m)
      : key = '${m['key']}',
        label = '${m['label']}',
        type = '${m['type']}',
        required = m['required'] == true,
        rate = m['rate'] == true;
  final String key, label, type;
  final bool required, rate;
}

class RateCategory {
  const RateCategory(this.key, this.label, this.kind, this.category);
  final String key, label, kind;

  /// For the service catalogue: the Category this tab holds; '' for
  /// "Other" (every category no other tab names).
  final String? category;
}

const kRateCategories = [
  RateCategory('hotel', 'Hotel Rates', 'hotel', null),
  RateCategory('transport', 'Transport Rates', 'transport', null),
  RateCategory('ziyarat', 'Ziyarat Rates', 'ziyarat', null),
  RateCategory('visa', 'Visa Rates', 'visa', null),
  RateCategory('umrah', 'Umrah Package Rates', 'service', 'Umrah Package'),
  RateCategory('hajj', 'Hajj Package Rates', 'service', 'Hajj Package'),
  RateCategory('ticketing', 'Ticketing Rates', 'service', 'Ticketing'),
  RateCategory('groupTicket', 'Group Ticket Rates', 'service', 'Group Ticket'),
  RateCategory('tour', 'Tour Rates', 'service', 'Tour'),
  RateCategory('other', 'Other Service Rates', 'service', ''),
];

/// Does [row] belong on [c]'s tab?
bool rateInCategory(RateCategory c, Map<String, dynamic> row) {
  if (c.category == null) return true;
  final cat = '${row['category'] ?? ''}'.trim().toLowerCase();
  final named = [
    for (final x in kRateCategories)
      if (x.kind == 'service' && (x.category ?? '').isNotEmpty)
        x.category!.toLowerCase(),
  ];
  return c.category!.isEmpty
      ? !named.contains(cat)
      : cat == c.category!.toLowerCase();
}

class RateSheet {
  RateSheet.fromMap(Map<String, dynamic> m)
      : canEdit = m['canEdit'] == true,
        today = '${m['today'] ?? ''}',
        rows = [
          for (final r in (m['rows'] as List? ?? const []))
            Map<String, dynamic>.from(r as Map),
        ],
        fields = [
          for (final f in (m['fields'] as List? ?? const []))
            RateField.fromMap(Map<String, dynamic>.from(f as Map)),
        ],
        imports = [
          for (final r in (m['imports'] as List? ?? const []))
            Map<String, dynamic>.from(r as Map),
        ];
  final bool canEdit;
  final String today;
  final List<Map<String, dynamic>> rows, imports;
  final List<RateField> fields;
}

class RateFailure implements Exception {
  const RateFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class ServiceRatesApi {
  Future<RateSheet> sheet(String kind);
  Future<List<Map<String, dynamic>>> history(String kind, String id);
  Future<void> save(String kind, Map<String, Object?> row);
  Future<void> setState(String kind, String id, String op);

  /// The server's account of an import; with [dryRun] nothing is saved.
  Future<Map<String, dynamic>> import(String kind,
      {required List<String> header,
      required List<List<String>> lines,
      required String mode,
      required bool dryRun,
      String fileName = '',
      String category = ''});
}

class HttpServiceRatesApi implements ServiceRatesApi {
  const HttpServiceRatesApi();

  Future<Map<String, dynamic>> _call(Map<String, String> query,
      [Map<String, Object?>? body]) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const RateFailure('Sign in again.');
    final token = await user.getIdToken() ?? '';
    final uri = Uri.parse('$kApiBase/admin/service-rates')
        .replace(queryParameters: query.isEmpty ? null : query);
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
      noteServerUnreachable();
      throw const RateFailure(
          'Could not reach the server. Nothing was saved. Try again.');
    }
    Map<String, dynamic> map = const {};
    try {
      final decoded = json.decode(r.body);
      if (decoded is Map) map = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    if (r.statusCode == 200 && map['ok'] == true) return map;
    final said = '${map['error'] ?? ''}';
    noteGatewayStatus(r.statusCode);
    throw RateFailure(switch (r.statusCode) {
      401 => 'Sign in again.',
      404 when said.isEmpty =>
        'This needs the latest server. Ask for the API to be deployed.',
      _ when said.isNotEmpty && said != 'not authorised' => said,
      403 => 'Your login is not allowed to do this.',
      _ => 'That did not work. Nothing was saved.',
    });
  }

  @override
  Future<RateSheet> sheet(String kind) async =>
      RateSheet.fromMap(await _call({'kind': kind}));

  @override
  Future<List<Map<String, dynamic>>> history(String kind, String id) async => [
        for (final e
            in ((await _call({'kind': kind, 'history': id}))['events'] as List))
          Map<String, dynamic>.from(e as Map),
      ];

  @override
  Future<void> save(String kind, Map<String, Object?> row) =>
      _call(const {}, {'kind': kind, 'op': 'save', 'row': row});

  @override
  Future<void> setState(String kind, String id, String op) =>
      _call(const {}, {'kind': kind, 'op': op, 'id': id});

  @override
  Future<Map<String, dynamic>> import(String kind,
          {required List<String> header,
          required List<List<String>> lines,
          required String mode,
          required bool dryRun,
          String fileName = '',
          String category = ''}) =>
      _call(const {}, {
        'kind': kind,
        'op': 'import',
        'header': header,
        'lines': lines,
        'mode': mode,
        'dryRun': dryRun,
        'fileName': fileName,
        if (category.isNotEmpty) 'category': category,
      });
}

final serviceRatesProvider =
    Provider<ServiceRatesApi>((ref) => const HttpServiceRatesApi());
