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

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase/firebase_bootstrap.dart';
import 'models/cms_models.dart';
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

  bool visibleTo(StaffMember me) {
    if (me.department == Department.superAdmin) return true;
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

/// Latest notifications (raw stream, filtered per user in the UI).
final notificationsProvider =
    StreamProvider<List<AppNotification>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('notifications')
      .orderBy('at', descending: true)
      .limit(120)
      .snapshots()
      .map((s) => s.docs
          .map((d) => AppNotification.fromMap(d.id, d.data()))
          .toList(growable: false));
});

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
