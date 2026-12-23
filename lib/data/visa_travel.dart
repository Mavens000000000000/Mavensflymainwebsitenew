/// Visa Travel & Return Tracking: the report the server builds from the
/// posted visa rows, and the three changes it accepts (travel dates,
/// confirmed return, a corrected confirmation). Days remaining arrive
/// counted for today in the company's timezone; nothing here stores
/// them.
library;

import 'server_status.dart';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';
import 'fx_api.dart' show pkDayOf;

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov',
  'Dec'
];

/// `2026-12-05` as `05 Dec 2026`; '' stays ''. A text that is not a real
/// date (`30/02/2027` in a sheet) is shown as it stands.
String travelDate(String ymd) {
  final d = ymdDate(ymd);
  return d == null
      ? ymd
      : '${ymd.substring(8, 10)} ${_months[d.month - 1]} ${ymd.substring(0, 4)}';
}

/// A picked date as the calendar day it names, `YYYY-MM-DD`.
String ymdOf(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// The calendar day `YYYY-MM-DD` names; null for '' and for a text that
/// is not a real one (30 February).
DateTime? ymdDate(String ymd) {
  final d = ymd.length == 10 ? DateTime.tryParse(ymd) : null;
  return d != null && ymdOf(d) == ymd ? d : null;
}

/// The two travel dates a window showed when it was opened. Sent with
/// what it saves, so a date that comes back as it was shown is not
/// taken for a change: somebody may have saved a newer one meanwhile.
typedef TravelSeen = ({String departure, String returnDate});

Map<String, String> travelSeenJson(TravelSeen seen) =>
    {'departure': seen.departure, 'return': seen.returnDate};

/// Planned stay between two calendar dates, or null when either is
/// missing or the return is before the departure.
int? plannedStay(String departure, String ret) {
  final a = ymdDate(departure), b = ymdDate(ret);
  if (a == null || b == null || b.isBefore(a)) return null;
  return DateTime.utc(b.year, b.month, b.day)
      .difference(DateTime.utc(a.year, a.month, a.day))
      .inDays;
}

class TravelEvent {
  const TravelEvent(this.text, this.by, this.at);
  final String text;
  final String by;
  final String at;
}

class VisaTraveller {
  VisaTraveller.fromMap(Map<String, dynamic> m)
      : id = '${m['id']}',
        posted = m['posted'] == true,
        ref = '${m['ref'] ?? ''}',
        invoice = '${m['invoice'] ?? ''}',
        postedAt = '${m['postedAt'] ?? ''}',
        postedBy = '${m['postedBy'] ?? ''}',
        reversedReason = '${m['reversedReason'] ?? ''}',
        agentId = '${m['agentId'] ?? ''}',
        agentName = '${m['agentName'] ?? ''}',
        name = '${m['name'] ?? ''}',
        passportNumber = '${m['passportNumber'] ?? ''}',
        visaType = '${m['visaType'] ?? ''}',
        nationality = '${m['nationality'] ?? ''}',
        country = '${m['country'] ?? ''}',
        passportExpiry = '${m['passportExpiry'] ?? ''}',
        visaNumber = '${m['visaNumber'] ?? ''}',
        applicationDate = '${m['applicationDate'] ?? ''}',
        issueDate = '${m['issueDate'] ?? ''}',
        visaExpiry = '${m['visaExpiry'] ?? ''}',
        departure = '${m['departure'] ?? ''}',
        returnDate = '${m['return'] ?? ''}',
        plannedDays = (m['plannedDays'] as num?)?.toInt(),
        remainingDays = (m['remainingDays'] as num?)?.toInt(),
        daysToDeparture = (m['daysToDeparture'] as num?)?.toInt(),
        remaining = '${m['remaining'] ?? ''}',
        status = '${m['status'] ?? 'none'}',
        statusLabel = '${m['statusLabel'] ?? ''}',
        returnedActual = '${m['returnedActual'] ?? ''}',
        returnedAt = '${m['returnedAt'] ?? ''}',
        returnedBy = '${m['returnedBy'] ?? ''}',
        updatedAt = '${m['updatedAt'] ?? ''}',
        updatedBy = '${m['updatedBy'] ?? ''}',
        history = [
          for (final h in (m['history'] as List? ?? const []))
            TravelEvent('${h['text'] ?? ''}', '${h['byName'] ?? h['by'] ?? ''}',
                '${h['at'] ?? ''}'),
        ];

  final String id;
  final bool posted;
  final String ref;
  final String invoice;
  final String postedAt;
  final String postedBy;
  final String reversedReason;
  final String agentId;
  final String agentName;
  final String name;
  final String passportNumber;
  final String visaType;
  final String nationality;
  final String country;
  final String passportExpiry;
  final String visaNumber;
  final String applicationDate;
  final String issueDate;
  final String visaExpiry;
  final String departure;
  final String returnDate;
  final int? plannedDays;
  final int? remainingDays;
  final int? daysToDeparture;
  final String remaining;
  final String status;
  final String statusLabel;
  final String returnedActual;
  final String returnedAt;
  final String returnedBy;
  final String updatedAt;
  final String updatedBy;
  final List<TravelEvent> history;

  String get stayLabel => plannedDays == null
      ? ''
      : '$plannedDays Day${plannedDays == 1 ? '' : 's'}';
  /// The posting day in Lahore, yyyy-mm-dd: after midnight there it is
  /// already the next day, when the stored moment still says yesterday.
  String get postedYmd {
    final t = DateTime.tryParse(postedAt);
    return t == null ? '' : pkDayOf(t);
  }

  String get postedDay => postedYmd.isEmpty ? '' : travelDate(postedYmd);
  bool get returned => status == 'returned';
}

class VisaTravelReport {
  const VisaTravelReport(
      {required this.rows,
      required this.today,
      required this.generatedAt,
      required this.canEdit,
      bool canSetDates = false,
      required this.canSeePosting})
      : canSetDates = canSetDates || canEdit;
  final List<VisaTraveller> rows;
  final String today;
  final String generatedAt;

  /// May change the travel dates, and confirm or correct a return.
  final bool canEdit;

  /// May change the travel dates: whoever may post, too.
  final bool canSetDates;
  final bool canSeePosting;

  /// This report with [row] in the place of the one it was.
  VisaTravelReport withRow(VisaTraveller row) => VisaTravelReport(
      rows: [for (final x in rows) x.id == row.id ? row : x],
      today: today,
      generatedAt: generatedAt,
      canEdit: canEdit,
      canSetDates: canSetDates,
      canSeePosting: canSeePosting);
}

/// The quick filters and the summary cards share these keys.
const kTravelBuckets = <String, String>{
  'all': 'All Records',
  'departing': 'Departing Soon',
  'travelling': 'Currently Travelling',
  'within7': 'Returning Within 7 Days',
  'within15': 'Returning Within 15 Days',
  'within30': 'Returning Within 30 Days',
  'today': 'Return Today',
  'overdue': 'Return Overdue',
  'returned': 'Returned',
  'missing': 'Missing Travel Dates',
};

bool inTravelBucket(VisaTraveller r, String bucket) {
  bool within(int n) =>
      r.posted &&
      !r.returned &&
      r.remainingDays != null &&
      r.remainingDays! >= 0 &&
      r.remainingDays! <= n;
  if (bucket == 'all') return true;
  if (!r.posted) return false;
  return switch (bucket) {
    'total' => true,
    'upcoming' => r.status == 'upcoming',
    'departing' => r.status == 'upcoming' && (r.daysToDeparture ?? 99) <= 7,
    'travelling' => r.status == 'travelling' || r.status == 'returningToday',
    'within7' => within(7),
    'within15' => within(15),
    'within30' => within(30),
    'today' => r.status == 'returningToday',
    'overdue' => r.status == 'overdue',
    'returned' => r.returned,
    'missing' => r.status == 'none' || r.status == 'incomplete',
    _ => true,
  };
}

class VisaTravelFailure implements Exception {
  const VisaTravelFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// What one press for many visas did: [saved], [kept] because both dates
/// were there already, and [failed] with the reason.
typedef DatesFilled = ({
  List<VisaTraveller> saved,
  List<VisaTraveller> kept,
  List<({String id, String name, String reason})> failed,
});

/// How many visas one [VisaTravelApi.fillDates] takes.
const kFillDatesMax = 200;

abstract class VisaTravelApi {
  Future<VisaTravelReport> report();

  /// [seen] the dates the window showed when it was opened; [reason] is
  /// kept in the travel history.
  Future<VisaTraveller> setDates(String id,
      {required String departure,
      required String returnDate,
      TravelSeen? seen,
      String reason = ''});

  /// The same two dates for the visas [ids] in one go. Only what is empty
  /// is filled, as the server finds each visa at that moment.
  Future<DatesFilled> fillDates(List<String> ids,
      {required String departure, required String returnDate});
  Future<VisaTraveller> confirmReturned(String id, String actual);
  Future<VisaTraveller> undoReturned(String id, String reason);
}

class HttpVisaTravelApi implements VisaTravelApi {
  const HttpVisaTravelApi();

  Future<Map<String, dynamic>> _call([Map<String, Object?>? body]) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const VisaTravelFailure('Sign in again.');
    final uri = Uri.parse('$kApiBase/admin/visa-travel');
    http.Response r;
    try {
      final token = await user.getIdToken() ?? '';
      r = await (body == null
              ? http.get(uri, headers: {'Authorization': 'Bearer $token'})
              : http.post(uri,
                  headers: {
                    'Content-Type': 'application/json',
                    'Authorization': 'Bearer $token',
                  },
                  body: json.encode(body)))
          .timeout(const Duration(seconds: 45));
    } catch (_) {
      noteServerUnreachable();
      throw const VisaTravelFailure(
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
    throw VisaTravelFailure(switch (r.statusCode) {
      401 => 'Sign in again.',
      403 when said.isNotEmpty && said != 'not authorised' => said,
      403 => 'Your login is not allowed to do this.',
      404 when said.isEmpty =>
        'This needs the latest server. Ask for the API to be deployed.',
      400 || 404 when said.isNotEmpty => said,
      _ => 'That did not work. Try again.',
    });
  }

  @override
  Future<VisaTravelReport> report() async {
    final m = await _call();
    return VisaTravelReport(
      rows: [
        for (final r in (m['rows'] as List? ?? const []))
          VisaTraveller.fromMap(Map<String, dynamic>.from(r as Map)),
      ],
      today: '${m['today'] ?? ''}',
      generatedAt: '${m['generatedAt'] ?? ''}',
      canEdit: m['canEdit'] == true,
      canSetDates: m['canSetDates'] == true,
      canSeePosting: m['canSeePosting'] == true,
    );
  }

  Future<VisaTraveller> _change(Map<String, Object?> body) async =>
      VisaTraveller.fromMap(
          Map<String, dynamic>.from((await _call(body))['row'] as Map));

  @override
  Future<VisaTraveller> setDates(String id,
          {required String departure,
          required String returnDate,
          TravelSeen? seen,
          String reason = ''}) =>
      _change({
        'id': id,
        'op': 'dates',
        'departure': departure,
        'return': returnDate,
        if (seen != null) 'travelSeen': travelSeenJson(seen),
        if (reason.isNotEmpty) 'reason': reason,
      });

  @override
  Future<DatesFilled> fillDates(List<String> ids,
      {required String departure, required String returnDate}) async {
    final m = await _call({
      'op': 'dates',
      'ids': ids,
      'departure': departure,
      'return': returnDate,
    });
    List<VisaTraveller> visas(Object? list) => [
          for (final r in (list as List? ?? const []))
            VisaTraveller.fromMap(Map<String, dynamic>.from(r as Map)),
        ];
    return (
      saved: visas(m['saved']),
      kept: visas(m['kept']),
      failed: [
        for (final f in (m['failed'] as List? ?? const []))
          (
            id: '${f['id'] ?? ''}',
            name: '${f['name'] ?? ''}',
            reason: '${f['reason'] ?? ''}',
          ),
      ],
    );
  }

  @override
  Future<VisaTraveller> confirmReturned(String id, String actual) =>
      _change({'id': id, 'op': 'returned', 'actual': actual});

  @override
  Future<VisaTraveller> undoReturned(String id, String reason) =>
      _change({'id': id, 'op': 'undoReturned', 'reason': reason});
}

final visaTravelApiProvider =
    Provider<VisaTravelApi>((ref) => const HttpVisaTravelApi());
