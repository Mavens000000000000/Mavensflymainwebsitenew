/// The brochure library of the Service Catalogue: PDFs, posters and
/// pictures Sales downloads and sends to customers and agents. The
/// gateway decides who may add one (functions/brochure-library.js).
library;

import 'server_status.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';
import 'models/cms_models.dart';
import 'models/permissions.dart';

/// Who is offered the upload button: the CEO, an Admin (Manager), the
/// Operations Department and the Accounts & Finance manager. The
/// gateway decides for real (functions/brochure-library.js).
bool canUploadBrochures(StaffMember? me) =>
    me != null &&
    me.enabled &&
    (me.department == Department.superAdmin ||
        me.role == StaffRole.systemAdmin.id ||
        const {
          'operations', 'umrah', 'visas', 'hotels', 'ticketing',
          'groupTickets', 'transport', 'tours',
        }.contains(me.department.id) ||
        (me.department == Department.accounts &&
            me.role == StaffRole.deptAdmin.id));

class BrochureFailure implements Exception {
  const BrochureFailure(this.message);
  final String message;
}

class Brochure {
  const Brochure({
    required this.id,
    required this.title,
    required this.name,
    required this.mime,
    required this.size,
    required this.category,
    required this.note,
    required this.parts,
    required this.uploadedBy,
    required this.uploadedAt,
    this.cover = '',
  });

  /// A small picture of the first page (base64 PNG); '' when none.
  final String cover;

  final String id, title, name, mime, category, note, uploadedBy, uploadedAt;
  final int size, parts;

  bool get isPdf => mime == 'application/pdf';

  /// 3.2 MB, 640 KB.
  String get sizeLabel => size >= 1024 * 1024
      ? '${(size / (1024 * 1024)).toStringAsFixed(1)} MB'
      : '${(size / 1024).ceil()} KB';

  factory Brochure.fromMap(Map<String, dynamic> m) => Brochure(
        id: '${m['id'] ?? ''}',
        title: '${m['title'] ?? ''}',
        name: '${m['name'] ?? ''}',
        mime: '${m['mime'] ?? ''}',
        size: (m['size'] as num?)?.toInt() ?? 0,
        category: '${m['category'] ?? 'Other'}',
        note: '${m['note'] ?? ''}',
        parts: (m['parts'] as num?)?.toInt() ?? 0,
        uploadedBy: '${m['uploadedBy'] ?? ''}',
        uploadedAt: '${m['uploadedAt'] ?? ''}',
        cover: '${m['cover'] ?? ''}',
      );
}

class BrochureShelf {
  const BrochureShelf({
    this.items = const [],
    this.canUpload = false,
    this.categories = const [],
    this.maxBytes = 40 * 1024 * 1024,
    this.partChars = 600 * 1024,
  });
  final List<Brochure> items;
  final bool canUpload;
  final List<String> categories;
  final int maxBytes, partChars;
}

/// The mime type of a file by its extension, or null when it is not one
/// the library takes.
String? brochureMimeOf(String fileName) =>
    switch (fileName.split('.').last.toLowerCase()) {
      'pdf' => 'application/pdf',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'jpg' || 'jpeg' => 'image/jpeg',
      _ => null,
    };

/// [text] cut into the parts it is uploaded in.
List<String> brochureParts(String text, int partChars) => [
      for (var i = 0; i < text.length; i += partChars)
        text.substring(i, i + partChars > text.length ? text.length : i + partChars),
    ];

class BrochureApi {
  const BrochureApi();

  Future<Map<String, dynamic>> _call(String path,
      {Map<String, String>? query, Object? body}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const BrochureFailure('Sign in again.');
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
      noteServerUnreachable();
      throw const BrochureFailure(
          'Could not reach the server. Check your connection and try again.');
    }
    Map<String, dynamic> map = const {};
    try {
      final decoded = json.decode(r.body);
      if (decoded is Map) map = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    if (r.statusCode == 200 && map['ok'] == true) return map;
    final said = '${map['error'] ?? ''}';
    noteGatewayStatus(r.statusCode);
    throw BrochureFailure(switch (r.statusCode) {
      401 => 'Sign in again.',
      403 => 'Your account is not allowed to do this.',
      400 || 404 when said.isNotEmpty => said,
      _ => 'That did not work. Try again.',
    });
  }

  Future<BrochureShelf> load() async {
    final m = await _call('/admin/catalogue/brochures');
    return BrochureShelf(
      items: [
        for (final x in (m['items'] as List? ?? const []))
          if (x is Map) Brochure.fromMap(Map<String, dynamic>.from(x)),
      ],
      canUpload: m['canUpload'] == true,
      categories: [for (final c in (m['categories'] as List? ?? const [])) '$c'],
      maxBytes: (m['maxBytes'] as num?)?.toInt() ?? 40 * 1024 * 1024,
      partChars: (m['partChars'] as num?)?.toInt() ?? 600 * 1024,
    );
  }

  /// Uploads in parts; [progress] is told the share done, 0 to 1.
  Future<void> upload({
    required String title,
    required String category,
    required String note,
    required String fileName,
    required String mime,
    required Uint8List bytes,
    required int partChars,
    String cover = '',
    void Function(double)? progress,
  }) async {
    final text = base64.encode(bytes);
    final started = await _call('/admin/catalogue/brochures', body: {
      'action': 'start',
      'title': title,
      'category': category,
      'note': note,
      'fileName': fileName,
      'mime': mime,
      'size': bytes.length,
      'chars': text.length,
      if (cover.isNotEmpty) 'cover': cover,
    });
    final id = '${started['id']}';
    final parts = brochureParts(text, partChars);
    for (var n = 0; n < parts.length; n++) {
      await _call('/admin/catalogue/brochures',
          body: {'action': 'part', 'id': id, 'n': n, 'data': parts[n]});
      progress?.call((n + 1) / parts.length);
    }
  }

  Future<void> remove(String id) => _call('/admin/catalogue/brochures',
      body: {'action': 'remove', 'id': id});

  Future<Uint8List> bytes(Brochure b, {void Function(double)? progress}) async {
    final text = StringBuffer();
    for (var n = 0; n < b.parts; n++) {
      final m = await _call('/admin/catalogue/brochures/part',
          query: {'id': b.id, 'n': '$n'});
      text.write('${m['data'] ?? ''}');
      progress?.call((n + 1) / b.parts);
    }
    return base64.decode(text.toString());
  }
}
