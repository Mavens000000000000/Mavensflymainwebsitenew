/// In-app notification center.
///
/// Every important event (new lead, assignment, invoice, payment,
/// booking, sheet import…) writes a notification targeted at a
/// department and/or a specific user. The CEO/Super Admin sees
/// everything. Read state is tracked per user.
///
/// Push (FCM) and WhatsApp delivery need a server component (Cloud
/// Functions / WhatsApp Business API). Every notification is also
/// mirrored into `notificationOutbox` so a future Cloud Function can
/// deliver externally without any client change — see
/// docs/NOTIFICATIONS.md.
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase/firebase_bootstrap.dart';
import 'models/cms_models.dart';
import 'models/permissions.dart' show StaffRole;
import 'models/notify_events.dart';

class AppNotification {
  const AppNotification({
    this.id = '',
    required this.title,
    this.body = '',
    this.type = 'general',
    this.dept = '',
    this.toEmail = '',
    this.byEmail = '',
    this.at,
    this.readBy = const [],
    this.event = '',
    this.priority = '',
    this.refPath = '',
  });

  final String id;
  final String title;
  final String body;

  /// lead | assignment | invoice | payment | booking | sheet | system…
  final String type;

  /// Target department id ('' = all staff).
  final String dept;

  /// Target user email ('' = whole department).
  final String toEmail;
  final String byEmail;
  final DateTime? at;
  final List<String> readBy;

  /// The catalogue id (`booking.deadline`, `lead.new`…). Empty on
  /// documents written before the catalogue existed, which is why the
  /// centre falls back to [type] rather than showing them as unknown.
  final String event;

  /// urgent | high | normal | low. Empty means the catalogue's.
  final String priority;

  /// `collection/id` of the record this is about, when there is one.
  /// It is what makes a notification a way IN rather than a note about
  /// something you then have to go and find.
  final String refPath;

  bool readFor(String email) => readBy.contains(email);

  /// Who may see this in the centre — the SAME set the server sends
  /// it to (resolveRecipients' isAdmin: the owner's department or the
  /// systemAdmin role see everything), and the same set
  /// firestore.rules lets read it.
  bool visibleTo(StaffMember me) {
    if (me.department == Department.superAdmin) return true;
    if (me.role == StaffRole.systemAdmin.id) return true;
    if (toEmail.isNotEmpty) return toEmail == me.email;
    return dept.isEmpty || dept == me.department.id;
  }

  Map<String, dynamic> toMap() => {
        'title': title,
        'body': body,
        'type': type,
        'dept': dept,
        'toEmail': toEmail,
        'byEmail': byEmail,
        'at': at?.toUtc().toIso8601String() ??
            DateTime.now().toUtc().toIso8601String(),
        'readBy': readBy,
        if (event.isNotEmpty) 'event': event,
        if (priority.isNotEmpty) 'priority': priority,
        if (refPath.isNotEmpty) 'refPath': refPath,
      };

  factory AppNotification.fromMap(String id, Map<String, dynamic> m) =>
      AppNotification(
        id: id,
        title: m['title'] as String? ?? '',
        body: m['body'] as String? ?? '',
        type: m['type'] as String? ?? 'general',
        dept: m['dept'] as String? ?? '',
        toEmail: m['toEmail'] as String? ?? '',
        byEmail: m['byEmail'] as String? ?? '',
        at: DateTime.tryParse(m['at'] as String? ?? '')?.toLocal(),
        readBy: List<String>.from(m['readBy'] as List? ?? const []),
        event: m['event'] as String? ?? '',
        priority: m['priority'] as String? ?? '',
        refPath: m['refPath'] as String? ?? '',
      );
}

/// The notifications this member may see, newest first.
///
/// Shaped like the rule in firestore.rules: an admin (the owner's
/// department or the systemAdmin role) streams the collection; anyone
/// else streams two queries — addressed to them by name, and addressed
/// to nobody in their department or in no department — merged and
/// sorted. The old single stream read everything and filtered on the
/// client, which is not a permission, and every enabled account could
/// read every department's notifications with a plain query.
final notificationsProvider = StreamProvider.family<List<AppNotification>,
    StaffMember?>((ref, me) {
  if (!FirebaseBootstrap.initialized || me == null) {
    return Stream.value(const []);
  }
  final col = FirebaseFirestore.instance.collection('notifications');
  List<AppNotification> parse(QuerySnapshot<Map<String, dynamic>> s) => [
        for (final d in s.docs) AppNotification.fromMap(d.id, d.data()),
      ];
  final admin = me.department == Department.superAdmin ||
      me.role == StaffRole.systemAdmin.id;
  if (admin) {
    return col
        .orderBy('at', descending: true)
        .limit(120)
        .snapshots()
        .map(parse);
  }
  final mine = col
      .where('toEmail', isEqualTo: me.email)
      .orderBy('at', descending: true)
      .limit(60)
      .snapshots()
      .map(parse);
  final dept = col
      .where('toEmail', isEqualTo: '')
      .where('dept', whereIn: ['', me.department.id])
      .orderBy('at', descending: true)
      .limit(60)
      .snapshots()
      .map(parse);
  return _mergeLatest(mine, dept);
});

/// Two streams, one list: the latest of each, merged by id and sorted
/// newest first. Emits once both have produced a value.
Stream<List<AppNotification>> _mergeLatest(
    Stream<List<AppNotification>> a, Stream<List<AppNotification>> b) {
  final out = StreamController<List<AppNotification>>();
  List<AppNotification>? la;
  List<AppNotification>? lb;
  void emit() {
    if (la == null || lb == null || out.isClosed) return;
    final byId = <String, AppNotification>{
      for (final n in lb!) n.id: n,
      for (final n in la!) n.id: n,
    };
    final merged = byId.values.toList()
      ..sort((x, y) => (y.at ?? DateTime(2000)).compareTo(
          x.at ?? DateTime(2000)));
    out.add(merged);
  }

  final subs = [
    a.listen((v) {
      la = v;
      emit();
    }, onError: out.addError),
    b.listen((v) {
      lb = v;
      emit();
    }, onError: out.addError),
  ];
  out.onCancel = () async {
    for (final s in subs) {
      await s.cancel();
    }
  };
  return out.stream;
}

/// settings/notifications — delivery toggles + CEO WhatsApp number.
final notificationSettingsProvider =
    StreamProvider<Map<String, dynamic>?>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(null);
  return FirebaseFirestore.instance
      .doc('settings/notifications')
      .snapshots()
      .map((d) => d.data());
});

/// settings/waTemplates — per-event WhatsApp message templates:
/// `{ events: { eventId: { template: String, enabled: bool } } }`
final waTemplatesProvider =
    StreamProvider<Map<String, dynamic>?>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(null);
  return FirebaseFirestore.instance
      .doc('settings/waTemplates')
      .snapshots()
      .map((d) => d.data());
});

/// Writes a notification (and mirrors it to the external-delivery
/// outbox). Fire-and-forget safe.
Future<void> pushNotification({
  required String title,
  String body = '',
  String type = 'general',
  String dept = '',
  String toEmail = '',
  String byEmail = '',
  /// `collection/id` of the record this is about, so the notification
  /// centre can open it rather than describe it.
  String refPath = '',
  /// The catalogue id from `lib/data/models/notify_events.dart`.
  ///
  /// The server decides channels, priority and recipients from THIS,
  /// not from [type]. Leaving it empty still works — the deliverer maps
  /// the legacy `type` word — but a new caller should name its event,
  /// because the mapping exists for documents already in the queue and
  /// not as a second vocabulary to keep alive.
  String event = '',
}) async {
  if (!FirebaseBootstrap.initialized) return;
  final db = FirebaseFirestore.instance;
  final n = AppNotification(
    title: title,
    body: body,
    type: type,
    dept: dept,
    toEmail: toEmail,
    byEmail: byEmail,
    refPath: refPath,
  );
  final def = event.isEmpty ? null : notifyEventById(event);
  final map = {
    ...n.toMap(),
    if (def != null) 'event': def.id,
    if (def != null) 'priority': def.priority,
  };
  await db.collection('notifications').add(map);
  // The delivery queue. `channels` is what this event MAY use before
  // the admin's matrix and each recipient's own preferences narrow it —
  // the server resolves it again per person at send time, so this is a
  // record of intent rather than an instruction.
  await db.collection('notificationOutbox').add({
    ...map,
    'channels': def?.channels ?? const ['inApp'],
    'attempts': 0,
    'delivered': false,
  });
}

Future<void> markNotificationRead(String id, String email) =>
    FirebaseFirestore.instance.collection('notifications').doc(id).update({
      'readBy': FieldValue.arrayUnion([email])
    });
