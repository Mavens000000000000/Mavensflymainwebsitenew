/// Document Management: files kept in the company Google Drive through
/// the server, and what this system knows about each one. The console
/// never holds a Drive address or token; it asks the server for the
/// bytes and the server checks the login first.
library;

import 'server_status.dart';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';

const kDocMaxBytes = 25 * 1024 * 1024;
const kDocExtensions = ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'docx', 'xlsx'];

/// The categories of the library, as the server names them.
const kDocCategories = <String, String>{
  'passenger': 'Passenger Documents',
  'passport': 'Passport Copies',
  'visa': 'Visa Documents',
  'ticket': 'Air Tickets',
  'hotelVoucher': 'Hotel Vouchers',
  'transportVoucher': 'Transport Vouchers',
  'tour': 'Umrah & Tour Documents',
  'receipt': 'Customer Receipts',
  'paymentProof': 'Payment Proofs',
  'supplierInvoice': 'Supplier Invoices',
  'invoice': 'Invoices',
  'quotation': 'Quotations',
  'customer': 'Customer Documents',
  'agreement': 'Agreements',
  'company': 'Company Documents',
  'other': 'Other Attachments',
};

String docSize(int bytes) => bytes >= 1024 * 1024 * 1024
    ? '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB'
    : bytes >= 1024 * 1024
        ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
        : '${max(1, (bytes / 1024).round())} KB';

/// Why a picked file cannot be attached, or '' when it can.
String docPickProblem(String name, int bytes) {
  final dot = name.lastIndexOf('.');
  final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  if (!kDocExtensions.contains(ext)) {
    return '$name: this file type is not accepted. Use PDF, JPG, PNG, '
        'WEBP, DOCX or XLSX.';
  }
  if (bytes == 0) return '$name is empty.';
  if (bytes > kDocMaxBytes) return '$name is over 25 MB.';
  return '';
}

/// The record a document belongs to.
class DocLink {
  const DocLink(this.type, this.id, [this.label = '']);
  final String type;
  final String id;
  final String label;
}

/// A file chosen on this device, not yet sent.
class PickedDoc {
  PickedDoc(this.name, this.bytes) : key = _newKey();
  final String name;
  final Uint8List bytes;

  /// One key per picked file: sending it twice is still one document.
  final String key;

  static String _newKey() {
    final r = Random.secure();
    return 'k_${List.generate(24, (_) => r.nextInt(36).toRadixString(36)).join()}';
  }
}

class VaultDoc {
  VaultDoc.fromMap(Map<String, dynamic> m)
      : id = '${m['id']}',
        fileName = '${m['fileName'] ?? ''}',
        mime = '${m['mime'] ?? ''}',
        size = (m['size'] as num?)?.toInt() ?? 0,
        category = '${m['category'] ?? ''}',
        categoryLabel = '${m['categoryLabel'] ?? ''}',
        linkType = '${m['linkType'] ?? ''}',
        linkId = '${m['linkId'] ?? ''}',
        linkLabel = '${m['linkLabel'] ?? ''}',
        bookingId = '${m['bookingId'] ?? ''}',
        partyName = '${m['partyName'] ?? ''}',
        note = '${m['note'] ?? ''}',
        uploadedByName = '${m['uploadedByName'] ?? ''}',
        dept = '${m['dept'] ?? ''}',
        createdAt = '${m['createdAt'] ?? ''}',
        status = '${m['status'] ?? ''}',
        statusLabel = '${m['statusLabel'] ?? ''}',
        verifiedBy = '${m['verifiedBy'] ?? ''}',
        received = (m['received'] as num?)?.toInt() ?? 0,
        error = '${m['error'] ?? ''}',
        version = (m['version'] as num?)?.toInt() ?? 1,
        supersededBy = '${m['supersededBy'] ?? ''}',
        archived = m['archived'] == true,
        canManage = m['canManage'] == true,
        mine = m['mine'] == true;

  final String id, fileName, mime, category, categoryLabel;
  final int size;
  final String linkType, linkId, linkLabel, bookingId, partyName, note;
  final String uploadedByName, dept, createdAt;

  /// uploaded | verified | pending | failed
  final String status, statusLabel, verifiedBy, error, supersededBy;
  final int received, version;
  final bool archived, canManage, mine;

  bool get inDrive => status == 'uploaded' || status == 'verified';
  bool get isImage => mime.startsWith('image/');
  bool get isPdf => mime == 'application/pdf';
}

/// A record's attachments as one tag.
class DocSummary {
  const DocSummary(this.key, this.label, this.count, [this.verification = '']);
  DocSummary.fromMap(Map<String, dynamic> m)
      : key = '${m['key'] ?? 'none'}',
        label = '${m['label'] ?? ''}',
        count = (m['count'] as num?)?.toInt() ?? 0,
        verification = '${m['verification'] ?? ''}';

  /// The files of several records as one tag, by the rule the server has for
  /// one (`summaryOf`, functions/document-vault.js): verified when all of them
  /// are, uploaded once any file is in Drive, else the worst news first.
  static DocSummary together(List<DocSummary> all) {
    final held = [
      for (final s in all)
        if (s.count > 0) s,
    ];
    if (held.length < 2) return held.firstOrNull ?? all.first;
    DocSummary? of(String key) => held.where((s) => s.key == key).firstOrNull;
    final count = held.fold<int>(0, (n, s) => n + s.count);
    final up = of('uploaded'), verified = of('verified');
    if (verified != null && held.every((s) => s.key == 'verified')) {
      return DocSummary('verified', verified.label, count);
    }
    if (up != null || verified != null) {
      return DocSummary('uploaded', up?.label ?? 'Receipt Uploaded', count,
          up?.verification ?? 'Verification Pending');
    }
    final worst = of('pending') ?? held.first;
    return DocSummary(worst.key, worst.label, count);
  }

  /// none | uploaded | verified | pending | failed
  final String key, label, verification;
  final int count;
}

class DocEvent {
  DocEvent.fromMap(Map<String, dynamic> m)
      : kind = '${m['kind'] ?? ''}',
        action = '${m['action'] ?? ''}',
        refLabel = '${m['refLabel'] ?? ''}',
        byName = '${m['byName'] ?? m['by'] ?? ''}',
        at = '${m['at'] ?? ''}',
        before = '${m['before'] ?? ''}',
        after = '${m['after'] ?? ''}',
        reason = '${m['reason'] ?? ''}';
  final String kind, action, refLabel, byName, at, before, after, reason;
}

class DriveStatus {
  DriveStatus.fromMap(Map<String, dynamic> m)
      : configured = m['configured'] == true,
        connected = m['connected'] == true,
        canConnect = m['canConnect'] == true,
        state = '${m['state'] ?? ''}',
        message = '${m['message'] ?? ''}',
        account = '${m['account'] ?? ''}',
        usage = (m['usage'] as num?)?.toInt(),
        limit = (m['limit'] as num?)?.toInt(),
        pending = (m['pending'] as num?)?.toInt(),
        failed = (m['failed'] as num?)?.toInt();
  final bool configured, connected, canConnect;

  /// notConnected | connected | full | expired | unreachable
  final String state, message, account;
  final int? usage, limit, pending, failed;
}

class DocFailure implements Exception {
  const DocFailure(this.message, [this.doc]);
  final String message;

  /// The document as the server left it, when one was made.
  final VaultDoc? doc;
  @override
  String toString() => message;
}

abstract class DocumentVaultApi {
  /// Sends [file]. Completes with the document as the server holds it:
  /// in Drive, or held until Drive answers. Throws [DocFailure] when
  /// the file was refused or the connection gave out.
  Future<VaultDoc> upload(PickedDoc file,
      {required String category,
      required DocLink link,
      String bookingId = '',
      String partyId = '',
      String partyName = '',
      String paymentId = '',
      String passengerId = '',
      String replaces = '',
      void Function(double done)? onProgress});

  /// Sends [file] again into a document whose upload failed.
  Future<VaultDoc> retry(String id, PickedDoc file,
      {void Function(double done)? onProgress});

  Future<({List<VaultDoc> docs, DocSummary summary, int hidden})> forLink(
      DocLink link);
  Future<Map<String, DocSummary>> summaries(String linkType, List<String> ids);
  Future<({List<VaultDoc> docs, String next})> library(
      {String category = '',
      String status = '',
      String q = '',
      String from = '',
      String to = '',
      String before = '',
      bool archived = false});
  Future<VaultDoc> action(String id, String op, {String reason = ''});
  Future<Uint8List> content(String id, {bool download = false});
  Future<({List<VaultDoc> versions, List<DocEvent> events})> history(String id);
  Future<DriveStatus> drive();

  /// The Google address the CEO signs in at.
  Future<String> connectDrive();
  Future<void> disconnectDrive();
  Future<({List<DocEvent> events, String next})> auditTrail(
      {String kind = '', String q = '', String before = ''});
}

class HttpDocumentVaultApi implements DocumentVaultApi {
  const HttpDocumentVaultApi();

  Future<Map<String, String>> _auth() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const DocFailure('Sign in again.');
    return {'Authorization': 'Bearer ${await user.getIdToken() ?? ''}'};
  }

  static const _noServer =
      'Could not reach the server. Check your connection and try again.';

  String _said(http.Response r, Map<String, dynamic> map) {
    final said = '${map['error'] ?? ''}';
    noteGatewayStatus(r.statusCode);
    return switch (r.statusCode) {
      401 => 'Sign in again.',
      403 when said.isNotEmpty && said != 'not authorised' => said,
      403 => 'Your login is not allowed to do this.',
      404 when said.isEmpty || said == 'Not found.' && r.body.length < 4 =>
        'This needs the latest server. Ask for the API to be deployed.',
      _ when said.isNotEmpty => said,
      _ => 'That did not work. Try again.',
    };
  }

  Map<String, dynamic> _map(http.Response r) {
    try {
      final decoded = json.decode(r.body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return const {};
  }

  Future<Map<String, dynamic>> _get(String path,
      [Map<String, String> query = const {}]) async {
    final uri = Uri.parse('$kApiBase$path').replace(queryParameters: {
      for (final e in query.entries)
        if (e.value.isNotEmpty) e.key: e.value,
    });
    http.Response r;
    try {
      r = await http
          .get(uri, headers: await _auth())
          .timeout(const Duration(seconds: 45));
    } on DocFailure {
      rethrow;
    } catch (_) {
      noteServerUnreachable();
      throw const DocFailure(_noServer);
    }
    final map = _map(r);
    if (r.statusCode == 200 && map['ok'] == true) return map;
    throw DocFailure(_said(r, map));
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, Object?> body) async {
    http.Response r;
    try {
      r = await http
          .post(Uri.parse('$kApiBase$path'),
              headers: {...await _auth(), 'Content-Type': 'application/json'},
              body: json.encode(body))
          .timeout(const Duration(seconds: 60));
    } on DocFailure {
      rethrow;
    } catch (_) {
      noteServerUnreachable();
      throw const DocFailure(_noServer);
    }
    final map = _map(r);
    if (r.statusCode == 200 && map['ok'] == true) return map;
    throw DocFailure(_said(r, map));
  }

  VaultDoc _doc(Map<String, dynamic> map) =>
      VaultDoc.fromMap(Map<String, dynamic>.from(map['doc'] as Map));

  /// Sends the parts the server does not hold yet, in order. A part
  /// that Drive did not take is tried again from where Drive stands.
  Future<VaultDoc> _send(VaultDoc started, int chunk, PickedDoc file,
      void Function(double done)? onProgress) async {
    var doc = started;
    var offset = doc.received;
    var tries = 0;
    final total = file.bytes.length;
    while (!doc.inDrive && doc.status != 'failed' && offset < total) {
      final end = min(offset + chunk, total);
      http.Response? r;
      try {
        r = await http
            .post(
                Uri.parse('$kApiBase/admin/documents/chunk').replace(
                    queryParameters: {'id': doc.id, 'offset': '$offset'}),
                headers: {
                  ...await _auth(),
                  'Content-Type': 'application/octet-stream',
                },
                body: Uint8List.sublistView(file.bytes, offset, end))
            .timeout(const Duration(seconds: 150));
      } on DocFailure {
        rethrow;
      } catch (_) {}
      final map = r == null ? const <String, dynamic>{} : _map(r);
      if (r != null && r.statusCode == 200 && map['ok'] == true) {
        doc = _doc(map);
        offset = doc.received;
        tries = 0;
        onProgress?.call(total == 0 ? 1 : offset / total);
        continue;
      }
      final again = r == null || (r.statusCode == 503 && map['retry'] == true);
      if (again && tries < 4) {
        tries++;
        if (map['received'] is num) offset = (map['received'] as num).toInt();
        await Future<void>.delayed(Duration(seconds: 1 << tries));
        continue;
      }
      final message = r == null
          ? 'The connection was lost while uploading ${file.name}.'
          : _said(r, map);
      try {
        doc = _doc(await _post('/admin/documents/action',
            {'id': doc.id, 'op': 'fail', 'error': message}));
      } catch (_) {}
      throw DocFailure(message, doc);
    }
    if (doc.status == 'failed') {
      throw DocFailure(
          doc.error.isEmpty ? 'The upload failed.' : doc.error, doc);
    }
    onProgress?.call(1);
    return doc;
  }

  @override
  Future<VaultDoc> upload(PickedDoc file,
      {required String category,
      required DocLink link,
      String bookingId = '',
      String partyId = '',
      String partyName = '',
      String paymentId = '',
      String passengerId = '',
      String replaces = '',
      void Function(double done)? onProgress}) async {
    final map = await _post('/admin/documents/start', {
      'key': file.key,
      'fileName': file.name,
      'size': file.bytes.length,
      'category': category,
      'link': {'type': link.type, 'id': link.id, 'label': link.label},
      'bookingId': bookingId,
      'partyId': partyId,
      'partyName': partyName,
      'paymentId': paymentId,
      'passengerId': passengerId,
      'replaces': replaces,
    });
    return _send(_doc(map), (map['chunk'] as num).toInt(), file, onProgress);
  }

  @override
  Future<VaultDoc> retry(String id, PickedDoc file,
      {void Function(double done)? onProgress}) async {
    final map =
        await _post('/admin/documents/action', {'id': id, 'op': 'restart'});
    final doc = _doc(map);
    if (doc.size != file.bytes.length) {
      throw DocFailure(
          'Choose the same file again (${doc.fileName}, ${docSize(doc.size)}).',
          doc);
    }
    return _send(doc, (map['chunk'] as num).toInt(), file, onProgress);
  }

  List<VaultDoc> _docs(Map<String, dynamic> map) => [
        for (final d in (map['docs'] as List? ?? const []))
          VaultDoc.fromMap(Map<String, dynamic>.from(d as Map)),
      ];
  List<DocEvent> _events(Map<String, dynamic> map) => [
        for (final d in (map['events'] as List? ?? const []))
          DocEvent.fromMap(Map<String, dynamic>.from(d as Map)),
      ];

  @override
  Future<({List<VaultDoc> docs, DocSummary summary, int hidden})> forLink(
      DocLink link) async {
    final map = await _get(
        '/admin/documents', {'linkType': link.type, 'linkId': link.id});
    return (
      docs: _docs(map),
      summary:
          DocSummary.fromMap(Map<String, dynamic>.from(map['summary'] as Map)),
      hidden: (map['hidden'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<Map<String, DocSummary>> summaries(
      String linkType, List<String> ids) async {
    final out = <String, DocSummary>{};
    for (var i = 0; i < ids.length; i += 100) {
      final map = await _get('/admin/documents/summary', {
        'linkType': linkType,
        'ids': ids.sublist(i, min(i + 100, ids.length)).join(','),
      });
      (map['summary'] as Map).forEach((k, v) => out['$k'] =
          DocSummary.fromMap(Map<String, dynamic>.from(v as Map)));
    }
    return out;
  }

  @override
  Future<({List<VaultDoc> docs, String next})> library(
      {String category = '',
      String status = '',
      String q = '',
      String from = '',
      String to = '',
      String before = '',
      bool archived = false}) async {
    final map = await _get('/admin/documents', {
      'category': category,
      'status': status,
      'q': q,
      'from': from,
      'to': to,
      'before': before,
      'archived': archived ? '1' : '',
    });
    return (docs: _docs(map), next: '${map['next'] ?? ''}');
  }

  @override
  Future<VaultDoc> action(String id, String op, {String reason = ''}) async =>
      _doc(await _post(
          '/admin/documents/action', {'id': id, 'op': op, 'reason': reason}));

  @override
  Future<Uint8List> content(String id, {bool download = false}) async {
    http.Response r;
    try {
      r = await http
          .get(
              Uri.parse('$kApiBase/admin/documents/content').replace(
                  queryParameters: {'id': id, if (download) 'download': '1'}),
              headers: await _auth())
          .timeout(const Duration(seconds: 180));
    } on DocFailure {
      rethrow;
    } catch (_) {
      noteServerUnreachable();
      throw const DocFailure(_noServer);
    }
    if (r.statusCode == 200) return r.bodyBytes;
    throw DocFailure(_said(r, _map(r)));
  }

  @override
  Future<({List<VaultDoc> versions, List<DocEvent> events})> history(
      String id) async {
    final map = await _get('/admin/documents/history', {'id': id});
    return (
      versions: [
        for (final d in (map['versions'] as List? ?? const []))
          VaultDoc.fromMap(Map<String, dynamic>.from(d as Map)),
      ],
      events: _events(map),
    );
  }

  @override
  Future<DriveStatus> drive() async =>
      DriveStatus.fromMap(await _get('/admin/documents/drive'));

  @override
  Future<String> connectDrive() async =>
      '${(await _post('/admin/documents/drive', {'op': 'connect'}))['url']}';

  @override
  Future<void> disconnectDrive() =>
      _post('/admin/documents/drive', {'op': 'disconnect'});

  @override
  Future<({List<DocEvent> events, String next})> auditTrail(
      {String kind = '', String q = '', String before = ''}) async {
    final map = await _get(
        '/admin/audit-trail', {'kind': kind, 'q': q, 'before': before});
    return (events: _events(map), next: '${map['next'] ?? ''}');
  }
}

final documentVaultProvider =
    Provider<DocumentVaultApi>((ref) => const HttpDocumentVaultApi());

/// The one-tag status of many records: `type|id1,id2,…`. Invalidate
/// after an upload so every list shows the new tag.
final docSummariesProvider =
    FutureProvider.family<Map<String, DocSummary>, String>((ref, key) {
  final at = key.indexOf('|');
  final ids = key.substring(at + 1).split(',')..removeWhere((s) => s.isEmpty);
  if (ids.isEmpty) return const {};
  return ref.read(documentVaultProvider).summaries(key.substring(0, at), ids);
});

String docSummaryKey(String linkType, Iterable<String> ids) =>
    '$linkType|${(ids.toSet().toList()..sort()).join(',')}';
