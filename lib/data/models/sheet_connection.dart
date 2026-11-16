/// A Google Sheet connected to the CRM — one connection per campaign
/// sheet. New rows are imported as leads; column mapping decides which
/// sheet column feeds which CRM field, and every unmapped column is kept
/// as a custom form answer on the lead.
library;

/// Firestore dates arrive in three shapes (Timestamp, ISO string,
/// millis int): the web console and `FieldValue.serverTimestamp()`
/// both write real Timestamps, while `toMap()` writes ISO strings.
/// Never cast a date field to String first — a Timestamp cast throws
/// `type 'Timestamp' is not a subtype of type 'String?'` and kills
/// the whole list that maps through `fromMap` (same class as the
/// staff-list crash, web admin, 2026-11-16). Same shape as the `_dt`
/// helper in the staff app (`lib/models/staff_member.dart`, REG-015,
/// 2026-11-11) and in `cms_models.dart` / `booking.dart`. Uses dynamic
/// dispatch on `millisecondsSinceEpoch` so this file needs no
/// `cloud_firestore` import.
DateTime? _dt(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v.toLocal();
  try {
    final ms = (v as dynamic).millisecondsSinceEpoch as int;
    return DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  } catch (_) {}
  if (v is String) return DateTime.tryParse(v)?.toLocal();
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v).toLocal();
  return null;
}

/// CRM fields a sheet column can be mapped onto.
const kSheetMappableFields = <(String, String)>[
  ('name', 'Customer name'),
  ('phone', 'Phone / WhatsApp'),
  ('email', 'Email'),
  ('city', 'City'),
  ('service', 'Service required'),
  ('message', 'Message / requirement'),
  ('createdAt', 'Submitted date/time'),
];

class SheetConnection {
  const SheetConnection({
    this.id = '',
    required this.name,
    this.sheetUrl = '',
    this.sheetId = '',
    this.gid = '',
    this.tabName = '',
    this.campaign = '',
    this.dept = 'sales',
    this.mapping = const {},
    this.headers = const [],
    this.autoSync = true,
    this.enabled = true,
    this.lastSyncAt,
    this.lastError = '',
    this.importedCount = 0,
    this.createdAt,
    this.lastImported = 0,
    this.lastSkipped = 0,
    this.lastUnusable = 0,
    this.status = '',
  });

  final String id;

  /// Display name, e.g. "Umrah Ramadan Campaign — Meta form".
  final String name;
  final String sheetUrl;

  /// Spreadsheet ID parsed out of the URL.
  final String sheetId;

  /// Worksheet gid (from #gid=… in the URL); '' = first sheet.
  final String gid;

  /// Optional worksheet/tab name (used by the Sheets API mode).
  final String tabName;

  /// Campaign this sheet collects leads for (stamped on every lead).
  final String campaign;

  /// Department new leads land in by default.
  final String dept;

  /// CRM field → sheet column header. Unmapped columns become custom
  /// form answers on the lead.
  final Map<String, String> mapping;

  /// Header row discovered on the last fetch (for the mapping UI).
  final List<String> headers;
  final bool autoSync;
  final bool enabled;
  final DateTime? lastSyncAt;
  final String lastError;
  final int importedCount;
  final DateTime? createdAt;

  /// Last-run outcome counters, written by the server importer.
  final int lastImported;
  final int lastSkipped;
  final int lastUnusable;

  /// '' (never validated) | 'connected' | 'error' — written by the
  /// server importer after each real run. The UI derives its health
  /// pill from this plus [lastError]; a connection is never shown as
  /// connected merely because it was saved.
  final String status;

  Map<String, dynamic> toMap() => {
        'name': name,
        'sheetUrl': sheetUrl,
        'sheetId': sheetId,
        'gid': gid,
        'tabName': tabName,
        'campaign': campaign,
        'dept': dept,
        'mapping': mapping,
        'headers': headers,
        'autoSync': autoSync,
        'enabled': enabled,
        'lastSyncAt': lastSyncAt?.toUtc().toIso8601String(),
        'lastError': lastError,
        'status': status,
        'importedCount': importedCount,
        'createdAt': createdAt?.toUtc().toIso8601String() ??
            DateTime.now().toUtc().toIso8601String(),
      };

  factory SheetConnection.fromMap(String id, Map<String, dynamic> m) =>
      SheetConnection(
        id: id,
        name: m['name'] as String? ?? '',
        sheetUrl: m['sheetUrl'] as String? ?? '',
        sheetId: m['sheetId'] as String? ?? '',
        gid: m['gid'] as String? ?? '',
        tabName: m['tabName'] as String? ?? '',
        campaign: m['campaign'] as String? ?? '',
        dept: m['dept'] as String? ?? 'sales',
        mapping: Map<String, String>.from(m['mapping'] as Map? ?? const {}),
        headers: List<String>.from(m['headers'] as List? ?? const []),
        autoSync: m['autoSync'] as bool? ?? true,
        enabled: m['enabled'] as bool? ?? true,
        lastSyncAt: _dt(m['lastSyncAt']),
        lastError: m['lastError'] as String? ?? '',
        importedCount: (m['importedCount'] as num?)?.toInt() ?? 0,
        createdAt: _dt(m['createdAt']),
        lastImported: (m['lastImported'] as num?)?.toInt() ?? 0,
        lastSkipped: (m['lastSkipped'] as num?)?.toInt() ?? 0,
        lastUnusable: (m['lastUnusable'] as num?)?.toInt() ?? 0,
        status: m['status'] as String? ?? '',
      );

  /// Extracts the spreadsheet ID from any Google Sheets URL.
  static String parseSheetId(String url) {
    final m = RegExp(r'/spreadsheets/d/([a-zA-Z0-9_-]+)').firstMatch(url);
    if (m != null) return m.group(1)!;
    // Accept a bare ID pasted directly.
    final bare = RegExp(r'^[a-zA-Z0-9_-]{20,}$');
    return bare.hasMatch(url.trim()) ? url.trim() : '';
  }

  /// Extracts the worksheet gid from the URL fragment (#gid=123).
  static String parseGid(String url) =>
      RegExp(r'[#&?]gid=(\d+)').firstMatch(url)?.group(1) ?? '';
}
