/// Google Sheets → CRM lead sync.
///
/// Three fetch modes, tried in order:
///  1. The Gateway, proxied through the API server — the Apps Script
///     runs as the owner's Google account, so it reads a PRIVATE sheet.
///     This is the path that works for Meta-campaign lead sheets, which
///     hold customer names and phone numbers and must never be
///     link-shared. Needs Gateway v19+ deployed and a staff login the
///     server accepts for gateway actions.
///  2. Google Sheets API v4 (when the admin pasted an API key in
///     settings/integrations.googleSheetsApiKey) — works for any sheet
///     shared "anyone with the link can view".
///  3. The public gviz CSV endpoint — needs the sheet to be link-shared
///     or published; no key required.
///
/// Imported rows become `inquiries` documents (the CRM lead pipeline
/// already unifies inquiries + bookings), stamped with campaign, sheet
/// source and every unmapped column as a custom form answer. A content
/// fingerprint per row makes the sync idempotent — re-running only
/// imports new rows.
library;

import 'dart:convert' show json;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/utils/export/csv_import.dart' show parseCsv;
import '../admin_api.dart' show adminGateway;
import '../firebase/firebase_bootstrap.dart';
import '../models/sheet_connection.dart';
import '../notifications.dart';

/// All configured sheet connections, ordered newest first.
final sheetConnectionsProvider =
    StreamProvider<List<SheetConnection>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('sheetConnections')
      .snapshots()
      .map((s) {
    final items = s.docs
        .map((d) => SheetConnection.fromMap(d.id, d.data()))
        .toList();
    items.sort((a, b) => (b.createdAt ?? DateTime(2000))
        .compareTo(a.createdAt ?? DateTime(2000)));
    return List<SheetConnection>.unmodifiable(items);
  });
});

/// settings/integrations — Google Sheets API key etc. (super admin).
final integrationSettingsProvider =
    StreamProvider<Map<String, dynamic>?>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(null);
  return FirebaseFirestore.instance
      .doc('settings/integrations')
      .snapshots()
      .map((d) => d.data());
});

/// CRM field → header-synonym table, used when the admin never opened
/// the mapping dialog. A Meta Lead Ads export names its columns
/// full_name / phone_number / created_time / platform — none of which
/// an exact-match mapping knows, so an unconfigured connection imported
/// every lead as "Sheet lead". MUST stay in step with FIELD_SYNONYMS in
/// server/sheets-import.js (the primary importer) —
/// tool/rules/leadsync.test.mjs pins the two tables against each other.
const Map<String, List<String>> kSheetFieldSynonyms = {
  'name': ['full_name', 'full name', 'name', 'customer name', 'your name'],
  'phone': [
    'phone_number', 'phone number', 'phone', 'whatsapp', 'mobile',
    'contact number', 'contact'
  ],
  'email': ['email', 'e-mail', 'email_address', 'mail'],
  'city': ['city', 'city_name', 'your city', 'location'],
  'service': [
    'service', 'package', 'which_service', 'interested in', 'destination'
  ],
  'message': ['message', 'details', 'requirement', 'comments', 'notes'],
  'createdAt': [
    'created_time', 'created time', 'timestamp', 'created',
    'submitted at', 'date'
  ],
};

/// Columns that carry the platform's own stable lead id (Meta leadgen).
const List<String> kSheetIdColumns = [
  'id', 'lead_id', 'leadgen_id', 'lead id', 'leadgen id'
];

/// Guesses a field→header mapping from the header row. Exact synonym
/// match beats contains-match; a column never serves two fields.
Map<String, String> guessSheetMapping(List<String> headers) {
  final lower =
      headers.map((h) => h.trim().toLowerCase()).toList(growable: false);
  final used = <int>{};
  final mapping = <String, String>{};
  for (final entry in kSheetFieldSynonyms.entries) {
    var hit = -1;
    for (final syn in entry.value) {
      final exact =
          lower.indexWhere((h) => h == syn);
      if (exact != -1 && !used.contains(exact)) {
        hit = exact;
        break;
      }
    }
    if (hit == -1) {
      for (final syn in entry.value) {
        final part = lower.indexWhere(
            (h) => h.isNotEmpty && h.contains(syn));
        if (part != -1 && !used.contains(part)) {
          hit = part;
          break;
        }
      }
    }
    if (hit != -1) {
      mapping[entry.key] = headers[hit];
      used.add(hit);
    }
  }
  return mapping;
}

/// Meta's platform column → the CRM source label.
String sheetSourceFromPlatform(String value) {
  final v = value.toLowerCase();
  if (v.contains('ig') || v.contains('insta')) return 'instagram';
  if (v.contains('fb') || v.contains('face')) return 'facebook';
  return '';
}

class SheetSyncResult {
  const SheetSyncResult({
    required this.imported,
    required this.skipped,
    required this.headers,
    this.error,
  });

  final int imported;
  final int skipped;
  final List<String> headers;
  final String? error;

  bool get ok => error == null;
}

class SheetsSyncService {
  SheetsSyncService({this.apiKey});

  /// Optional Google Sheets API v4 key (settings/integrations).
  final String? apiKey;

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  /// Fetches the sheet as rows of cells (first row = headers).
  Future<List<List<String>>> fetchRows(SheetConnection c) async {
    // The Gateway first: it is the only path that reads a PRIVATE
    // sheet, and a Meta-campaign leads sheet is private by design. The
    // legacy paths stay as fallbacks for link-shared sheets and for
    // staff whose login the gateway proxy does not accept.
    Object? gatewayError;
    try {
      return await _fetchViaGateway(c);
    } catch (e) {
      gatewayError = e;
    }
    final key = apiKey?.trim() ?? '';
    Object? apiError;
    if (key.isNotEmpty) {
      try {
        return await _fetchViaApi(c, key);
      } catch (e) {
        apiError = e; // fall through to the public CSV endpoint
      }
    }
    try {
      return await _fetchViaCsv(c);
    } catch (e) {
      // NEVER tell an operator to publish a sheet.
      //
      // This message used to say "make sure it is shared as Anyone with
      // the link can view". The CEO followed it on 14 Aug 2026 and set a
      // vendor sheet to link-viewable, exposing supplier rates — to
      // silence an error that was not real, because the sheet was
      // gateway-managed and private BY DESIGN. Advice that costs a
      // security boundary must not be the default suggestion for a read
      // failure. The same applies to a campaign leads sheet: it is a
      // list of customer names and phone numbers.
      final gw = '$gatewayError';
      final needsDeploy = gw.contains('unknown action');
      throw Exception(
          'Could not read this sheet. The Gateway read failed '
          '(${needsDeploy ? 'the live Gateway is older than v19 — open '
              'the Apps Script, Manage deployments, edit the ACTIVE '
              'deployment, Version: New version, Deploy' : gw}), and '
          'the legacy paths need the sheet to be link-shared '
          '(${apiError ?? e}). Do NOT make the sheet public — it holds '
          'customer names and phone numbers. A private sheet imports '
          'through the Gateway once v19 is deployed.');
    }
  }

  /// Runs the WHOLE sync on the API server: gateway read, mapping,
  /// dedupe, CRM writes, connection stamps — the same engine the
  /// 5-minute server cron runs, so a manual "Sync now" and the
  /// background sync can never disagree. With [dryRun] nothing is
  /// written: that is the "Test connection" answer.
  Future<Map<String, dynamic>> serverSyncConnection(String connectionId,
      {bool dryRun = false}) async {
    return adminGateway({
      'action': 'syncLeadSheet',
      'connectionId': connectionId,
      if (dryRun) 'dryRun': true,
    });
  }

  /// Reads the sheet through the Gateway (server-proxied). Works on a
  /// private sheet because the Apps Script executes as the owner.
  Future<List<List<String>>> _fetchViaGateway(SheetConnection c) async {
    final r = await adminGateway({
      'action': 'readLeadsSheet',
      'sheetId': c.sheetId,
      if (c.tabName.isNotEmpty) 'tab': c.tabName,
      if (c.gid.isNotEmpty) 'gid': c.gid,
    });
    // `rows` is an array of arrays, which Firestore cannot hold, so the
    // server records it as JSON text on the job document and it arrives
    // here as a String. It came back as a List when the API still
    // answered synchronously; both are accepted, because which one you
    // get is a detail of how the answer travelled, not of what it is.
    var rows = r['rows'];
    if (rows is String) {
      try {
        rows = json.decode(rows);
      } on FormatException {
        throw Exception('Gateway answered with unreadable rows');
      }
    }
    if (rows is! List) {
      throw Exception('Gateway answered without rows');
    }
    return [
      for (final row in rows)
        if (row is List) [for (final v in row) '$v'],
    ];
  }

  Future<List<List<String>>> _fetchViaApi(
      SheetConnection c, String key) async {
    final range = c.tabName.isNotEmpty
        ? Uri.encodeComponent(c.tabName)
        : 'A1:ZZ100000';
    final uri = Uri.parse(
        'https://sheets.googleapis.com/v4/spreadsheets/${c.sheetId}'
        '/values/$range?key=$key');
    final res = await http.get(uri).timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      throw Exception('Sheets API HTTP ${res.statusCode}');
    }
    final body = res.body;
    // Minimal JSON pick without a full model: use dart:convert.
    final values = (const JsonValuesParser()).parse(body);
    return values;
  }

  Future<List<List<String>>> _fetchViaCsv(SheetConnection c) async {
    final gidPart = c.gid.isNotEmpty ? '&gid=${c.gid}' : '';
    final tabPart = c.tabName.isNotEmpty
        ? '&sheet=${Uri.encodeComponent(c.tabName)}'
        : '';
    final uri = Uri.parse(
        'https://docs.google.com/spreadsheets/d/${c.sheetId}/gviz/tq'
        '?tqx=out:csv$gidPart$tabPart');
    final res = await http.get(uri).timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      throw Exception('CSV export HTTP ${res.statusCode}');
    }
    if (res.body.trimLeft().startsWith('<')) {
      throw Exception('sheet is not link-shared (got a sign-in page)');
    }
    return parseCsv(res.body);
  }

  /// Imports new rows from [c] into the CRM. Idempotent per row content.
  Future<SheetSyncResult> syncConnection(SheetConnection c) async {
    List<List<String>> rows;
    try {
      rows = await fetchRows(c);
    } catch (e) {
      await _db.collection('sheetConnections').doc(c.id).set({
        'lastSyncAt': DateTime.now().toUtc().toIso8601String(),
        'lastError': '$e',
      }, SetOptions(merge: true));
      return SheetSyncResult(
          imported: 0, skipped: 0, headers: const [], error: '$e');
    }
    if (rows.isEmpty) {
      return const SheetSyncResult(
          imported: 0, skipped: 0, headers: []);
    }

    final headers =
        rows.first.map((h) => h.trim()).toList(growable: false);
    final dataRows = rows.skip(1).toList(growable: false);

    // Keys of rows already imported for this connection.
    final existing = await _db
        .collection('inquiries')
        .where('sheetConnectionId', isEqualTo: c.id)
        .get();
    final seen = <String>{
      for (final d in existing.docs)
        if (d.data()['sheetRowKey'] is String)
          d.data()['sheetRowKey'] as String
    };

    // Column index per mapped CRM field. An explicit mapping wins;
    // with none saved the synonym table guesses — same behaviour as
    // the server importer, so the fallback files leads identically.
    final mapping =
        c.mapping.isNotEmpty ? c.mapping : guessSheetMapping(headers);
    int colOf(String field) {
      final header = mapping[field];
      if (header == null || header.isEmpty) return -1;
      return headers.indexWhere(
          (h) => h.toLowerCase() == header.toLowerCase());
    }

    final idCol = headers.indexWhere(
        (h) => kSheetIdColumns.contains(h.trim().toLowerCase()));
    final platformCol = headers.indexWhere((h) =>
        h.trim().toLowerCase() == 'platform' ||
        h.trim().toLowerCase() == 'source');

    final nameCol = colOf('name');
    final phoneCol = colOf('phone');
    final emailCol = colOf('email');
    final cityCol = colOf('city');
    final serviceCol = colOf('service');
    final messageCol = colOf('message');
    final createdCol = colOf('createdAt');
    final mappedCols = {
      nameCol, phoneCol, emailCol, cityCol, serviceCol, messageCol,
      createdCol, idCol, platformCol
    }..remove(-1);

    String cell(List<String> row, int i) =>
        (i >= 0 && i < row.length) ? row[i].trim() : '';

    var imported = 0, skipped = 0;
    final duplicateCounter = <String, int>{};
    var batch = _db.batch();
    var pending = 0;

    for (final row in dataRows) {
      if (row.every((v) => v.trim().isEmpty)) continue;
      // The platform's own lead id is the stable key when present — a
      // content hash turns into a "new lead" the moment a cell is
      // edited. Both key namespaces are honoured on the skip check so
      // rows imported by either importer are never duplicated.
      final metaId = cell(row, idCol);
      final base = _fingerprint(row.join(''));
      final n = (duplicateCounter[base] ?? 0) + 1;
      duplicateCounter[base] = n;
      final legacyKey = n == 1 ? base : '$base#$n';
      final key = metaId.isNotEmpty ? 'id:$metaId' : legacyKey;
      if (seen.contains(key) ||
          (metaId.isNotEmpty && seen.contains(legacyKey))) {
        skipped++;
        continue;
      }

      final answers = <String, String>{
        for (var i = 0; i < headers.length; i++)
          if (!mappedCols.contains(i) &&
              headers[i].isNotEmpty &&
              cell(row, i).isNotEmpty)
            headers[i]: cell(row, i),
      };
      final submitted =
          DateTime.tryParse(cell(row, createdCol))?.toUtc() ??
              DateTime.now().toUtc();
      final name = cell(row, nameCol);
      final phone = cell(row, phoneCol);
      if (name.isEmpty && phone.isEmpty) {
        skipped++;
        continue; // unusable row — nothing to contact
      }

      batch.set(_db.collection('inquiries').doc(), {
        'handledBy': '',
        'handledByName': '',
        // Bulk-written, so the vendor fan-out must skip it.
        //
        // functions/index.js registers an onCreate trigger over
        // `inquiries`, and its only duplicate guard is a `fanout.done`
        // field. An importer that omits it turns one click on a 300-row
        // Meta campaign sheet into 300 WhatsApps to every enabled vendor,
        // 300 more to the CEO number, and 300 junk rows in every vendor
        // sheet — real Twilio spend, a plausible burst-rate block, and
        // suppliers who stop reading MavensFly messages. Historical rows
        // are a backfill, not new demand.
        'fanout': {'done': true, 'skipped': 'bulk import'},
        'name': name.isEmpty ? 'Sheet lead' : name,
        'phone': phone,
        'email': cell(row, emailCol),
        'city': cell(row, cityCol),
        'service': cell(row, serviceCol),
        'message': cell(row, messageCol),
        'campaign': c.campaign.isNotEmpty ? c.campaign : c.name,
        // Meta's platform column names the real origin; the generic
        // label is only for sheets that do not say.
        'source': platformCol >= 0 &&
                sheetSourceFromPlatform(cell(row, platformCol)).isNotEmpty
            ? sheetSourceFromPlatform(cell(row, platformCol))
            : 'google-sheet',
        'sheetSource': c.name,
        'sheetConnectionId': c.id,
        'sheetRowKey': key,
        'formAnswers': answers,
        'dept': c.dept,
        'status': 'new',
        'handled': false,
        'paymentStatus': 'pending',
        'docsStatus': 'pending',
        'createdAt': submitted.toIso8601String(),
        'importedAt': DateTime.now().toUtc().toIso8601String(),
      });
      imported++;
      pending++;
      if (pending >= 400) {
        await batch.commit();
        batch = _db.batch();
        pending = 0;
      }
    }
    if (pending > 0) await batch.commit();

    await _db.collection('sheetConnections').doc(c.id).set({
      'lastSyncAt': DateTime.now().toUtc().toIso8601String(),
      'lastError': '',
      'headers': headers,
      'importedCount': FieldValue.increment(imported),
    }, SetOptions(merge: true));

    if (imported > 0) {
      await pushNotification(
        title: '$imported new lead(s) from "${c.name}"',
        body: c.campaign.isEmpty
            ? 'Google Sheet sync'
            : 'Campaign: ${c.campaign}',
        type: 'sheet',
        event: 'lead.imported',
        dept: c.dept,
      );
    }

    return SheetSyncResult(
        imported: imported, skipped: skipped, headers: headers);
  }

  /// Double 32-bit FNV-style hash over the row content — stable, fast,
  /// no crypto dependency, and safe for the web (JS number) runtime.
  static String _fingerprint(String s) {
    var h1 = 0x811c9dc5;
    var h2 = 0x01000193;
    for (final code in s.codeUnits) {
      h1 = ((h1 ^ code) * 16777619) & 0x7FFFFFFF;
      h2 = ((h2 + code) * 31 + code) & 0x7FFFFFFF;
    }
    return '${h1.toRadixString(36)}-${h2.toRadixString(36)}';
  }
}

final sheetsSyncProvider = Provider<SheetsSyncService>((ref) {
  final settings = ref.watch(integrationSettingsProvider).value;
  return SheetsSyncService(
      apiKey: settings?['googleSheetsApiKey'] as String?);
});

/// Tiny JSON extractor for the Sheets API `values` response, avoiding a
/// second JSON model layer.
class JsonValuesParser {
  const JsonValuesParser();

  List<List<String>> parse(String body) {
    final decoded = jsonDecodeSafe(body);
    final values = decoded?['values'];
    if (values is! List) return const [];
    return [
      for (final row in values)
        if (row is List) [for (final v in row) '$v'],
    ];
  }

  Map<String, dynamic>? jsonDecodeSafe(String body) {
    try {
      final v = json.decode(body);
      return v is Map<String, dynamic> ? v : null;
    } catch (_) {
      return null;
    }
  }
}
