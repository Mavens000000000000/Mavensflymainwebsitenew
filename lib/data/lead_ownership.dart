/// Who holds a lead, what stage it is at, and the three ownership
/// actions the server decides (claim, release, reassign).
///
/// `handledBy` on the lead is the owner's email, '' while the lead is
/// available. The database refuses a held lead to everyone but its
/// holder and the lead managers (firestore.rules, "Lead ownership").
library;

import 'server_status.dart';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';
import 'fx_api.dart' show pkDayOf;
import 'models/cms_models.dart';
import 'models/permissions.dart';

/// Statuses a lead can still be worked in.
const kOpenLeadStatuses = ['new', 'contacted', 'quoted'];

/// The CEO, an Admin (Manager), and anyone given `leads.manage`: they
/// see every lead whoever holds it, reassign, and read team performance.
bool isLeadManager(StaffMember? me) =>
    me != null &&
    me.enabled &&
    (me.department == Department.superAdmin ||
        me.role == StaffRole.systemAdmin.id ||
        me.perms['leads.manage'] == true);

enum LeadStage {
  available('Available'),
  released('Released'),
  claimed('Claimed'),
  inProgress('In Progress'),
  followUp('Follow-up Required'),
  converted('Converted'),
  lost('Lost'),
  closed('Closed');

  const LeadStage(this.label);
  final String label;
}

DateTime? _date(Object? v) {
  if (v == null) return null;
  if (v is DateTime) return v.toLocal();
  if (v is String) return DateTime.tryParse(v)?.toLocal();
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v).toLocal();
  try {
    final ms = (v as dynamic).millisecondsSinceEpoch as int;
    return DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  } catch (_) {
    return null;
  }
}

/// A counter the server keeps on a lead; 0 for anything that is no number.
int _count(Object? v) => v is num ? v.toInt() : 0;

extension LeadOwnership on Lead {
  /// The holder's email; '' when the lead is available. A lead assigned
  /// before ownership existed belongs to that person.
  String get owner {
    final held = raw['handledBy'];
    if (held is String) return held.trim().toLowerCase();
    return assignedTo.trim().toLowerCase();
  }

  String get ownerName {
    final n = '${raw['handledByName'] ?? ''}'.trim();
    return n.isNotEmpty ? n : owner;
  }

  bool get isAvailable => owner.isEmpty && isOpen;
  bool get isOpen => status != LeadStatus.won && status != LeadStatus.lost;
  bool heldBy(String email) =>
      owner.isNotEmpty && owner == email.trim().toLowerCase();

  /// The same enquiry sent again; shown on the first lead, not as a row.
  bool get isDuplicate => '${raw['duplicateOf'] ?? ''}'.isNotEmpty;
  int get resubmitCount => _count(raw['resubmitCount']);

  DateTime? get claimedAt => _date(raw['handledAt']);
  DateTime? get firstClaimedAt => _date(raw['firstClaimedAt']);
  DateTime? get releasedAt => _date(raw['releasedAt']);
  DateTime? get firstContactAt => _date(raw['firstContactAt']);
  DateTime? get lastActivityAt =>
      _date(raw['lastActivityAt']) ?? claimedAt ?? createdAt;
  int get followUpsDone => _count(raw['followUpsDone']);
  String get closeReason => '${raw['closeReason'] ?? ''}';
  String get whatsapp => '${raw['whatsapp'] ?? ''}'.trim();

  bool get contacted =>
      firstContactAt != null ||
      status == LeadStatus.contacted ||
      status == LeadStatus.quoted ||
      status == LeadStatus.won;

  /// A follow-up is a DAY on Lahore's calendar: today's is due until
  /// midnight, and only a day gone by is overdue.
  bool followUpOverdue(DateTime now) =>
      isOpen &&
      followUpAt != null &&
      pkDayOf(followUpAt!).compareTo(pkDayOf(now)) < 0;

  bool followUpToday(DateTime now) =>
      isOpen && followUpAt != null && pkDayOf(followUpAt!) == pkDayOf(now);

  LeadStage get stage {
    if (status == LeadStatus.won) return LeadStage.converted;
    if (status == LeadStatus.lost) {
      return raw['closure'] == 'closed' ? LeadStage.closed : LeadStage.lost;
    }
    if (owner.isEmpty) {
      return releasedAt != null ? LeadStage.released : LeadStage.available;
    }
    if (followUpAt != null) return LeadStage.followUp;
    return status == LeadStatus.fresh
        ? LeadStage.claimed
        : LeadStage.inProgress;
  }

  /// The field the pipeline status lives in on this kind of lead.
  String get statusField => kind == LeadKind.booking ? 'crmStatus' : 'status';
}

/// The numbers at the top of the Leads dashboard.
class LeadCounts {
  LeadCounts(List<Lead> leads, DateTime now)
      : total = leads.length,
        available = leads.where((l) => l.isAvailable).length,
        fresh = leads
            .where((l) => l.isAvailable && l.status == LeadStatus.fresh)
            .length,
        assigned = leads.where((l) => l.owner.isNotEmpty && l.isOpen).length,
        handling = leads
            .where((l) =>
                l.owner.isNotEmpty && l.isOpen && l.status != LeadStatus.fresh)
            .length,
        followUpsDue = leads
            .where((l) => l.followUpToday(now))
            .length,
        overdue = leads.where((l) => l.followUpOverdue(now)).length,
        converted = leads.where((l) => l.stage == LeadStage.converted).length,
        lost = leads.where((l) => l.stage == LeadStage.lost).length,
        closed = leads.where((l) => l.stage == LeadStage.closed).length;

  final num total;
  final int available;
  final int fresh;
  final int assigned;
  final int handling;
  final int followUpsDue;
  final int overdue;
  final int converted;
  final int lost;
  final int closed;
}

/// One employee's line in the performance report.
class LeadPerformance {
  LeadPerformance(this.email, this.name);
  final String email;
  final String name;
  int received = 0;
  int claimed = 0;
  int contacted = 0;
  int followUpsDone = 0;
  int converted = 0;
  int lost = 0;
  int _responses = 0;
  Duration _responseTotal = Duration.zero;

  /// Converted out of the leads this person held, as a percentage.
  double get conversionPct => received == 0 ? 0 : converted * 100 / received;

  /// From the lead arriving to this person's first contact with it.
  Duration? get averageResponse => _responses == 0
      ? null
      : Duration(seconds: _responseTotal.inSeconds ~/ _responses);
}

/// Performance per employee over [leads], best converter first.
List<LeadPerformance> leadPerformance(List<Lead> leads) {
  final by = <String, LeadPerformance>{};
  for (final l in leads) {
    if (l.owner.isEmpty || l.isDuplicate) continue;
    final p = by.putIfAbsent(l.owner, () => LeadPerformance(l.owner, l.ownerName));
    p.received++;
    if (l.firstClaimedAt != null || l.claimedAt != null) p.claimed++;
    if (l.contacted) p.contacted++;
    p.followUpsDone += l.followUpsDone;
    if (l.status == LeadStatus.won) p.converted++;
    if (l.status == LeadStatus.lost) p.lost++;
    final first = l.firstContactAt;
    final from = l.createdAt;
    if (first != null && from != null && !first.isBefore(from)) {
      p._responses++;
      p._responseTotal += first.difference(from);
    }
  }
  return by.values.toList()
    ..sort((a, b) {
      final c = b.converted.compareTo(a.converted);
      return c != 0 ? c : b.received.compareTo(a.received);
    });
}

/// "2h 05m", "3d 4h", "12m".
String durationLabel(Duration? d) {
  if (d == null) return '—';
  if (d.inDays > 0) return '${d.inDays}d ${d.inHours % 24}h';
  if (d.inHours > 0) {
    return '${d.inHours}h ${(d.inMinutes % 60).toString().padLeft(2, '0')}m';
  }
  return '${d.inMinutes}m';
}

class LeadOwnershipFailure implements Exception {
  const LeadOwnershipFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The ownership actions. The server decides each one in a transaction,
/// so two people claiming at once get one owner.
abstract class LeadOwnershipApi {
  Future<void> claim(Lead lead);
  Future<void> release(Lead lead, {String reason = ''});
  Future<void> reassign(Lead lead, {required String to, required String reason});
}

class HttpLeadOwnershipApi implements LeadOwnershipApi {
  const HttpLeadOwnershipApi();

  Future<void> _call(Lead lead, String action,
      [Map<String, String> extra = const {}]) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const LeadOwnershipFailure('Sign in again.');
    final token = await user.getIdToken() ?? '';
    http.Response r;
    try {
      r = await http
          .post(Uri.parse('$kApiBase/admin/leads/ownership'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
              body: json.encode({
                'action': action,
                'collection': lead.collection,
                'id': lead.id,
                ...extra,
              }))
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      noteServerUnreachable();
      throw const LeadOwnershipFailure(
          'Could not reach the server. Check your connection and try again.');
    }
    Map<String, dynamic> map = const {};
    try {
      final decoded = json.decode(r.body);
      if (decoded is Map) map = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    if (r.statusCode == 200 && map['ok'] == true) return;
    final said = '${map['error'] ?? ''}';
    noteGatewayStatus(r.statusCode);
    throw LeadOwnershipFailure(switch (r.statusCode) {
      401 => 'Sign in again.',
      403 => 'Your login is not allowed to do this.',
      404 when said == 'lead not found' => 'This lead no longer exists.',
      404 => 'This needs the latest server. Ask for the API to be deployed.',
      400 || 409 when said.isNotEmpty => said,
      _ => 'That did not work. Try again.',
    });
  }

  @override
  Future<void> claim(Lead lead) => _call(lead, 'claim');

  @override
  Future<void> release(Lead lead, {String reason = ''}) =>
      _call(lead, 'release', {'reason': reason});

  @override
  Future<void> reassign(Lead lead,
          {required String to, required String reason}) =>
      _call(lead, 'reassign', {'to': to, 'reason': reason});
}

final leadOwnershipApiProvider =
    Provider<LeadOwnershipApi>((ref) => const HttpLeadOwnershipApi());
