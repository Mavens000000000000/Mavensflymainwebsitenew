/// Booking paperwork: what is required, what is on file, what is not.
///
/// ── WHERE THE BYTES LIVE ───────────────────────────────────────────────
///
/// `confirmedBookings/{number}/documents/{id}` holds the METADATA and
/// `.../documents/{id}/blob/main` holds the base64. Split for the reason
/// the finance vouchers were split: listing eight documents must not
/// download eight files, and a passport scan is 400 KB that nobody
/// looking at a checklist asked for.
///
/// ── WHY NOTHING IS DELETED ─────────────────────────────────────────────
///
/// Uploading into a slot that already has a file SUPERSEDES it; the
/// earlier version stays. A travel agency's document trail is evidence —
/// which passport copy was on file when the visa was applied for is a
/// question that gets asked after something has gone wrong, and by then
/// the answer must still exist. It is also the house rule: nothing in
/// this system deletes.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/firebase/firebase_bootstrap.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/booking_spec.dart';

/// The largest file that fits, with room for the metadata.
///
/// A Firestore document is capped at 1 MB and base64 inflates by a third,
/// so 600 KB of file is about 800 KB stored. The same ceiling every other
/// upload in this project uses.
const kBookingDocMaxBytes = 600 * 1024;

class BookingDocument {
  const BookingDocument({
    required this.id,
    required this.slot,
    required this.label,
    required this.fileName,
    required this.mime,
    this.sizeBytes = 0,
    this.componentId = '',
    this.uploadedBy = '',
    this.uploadedAt,
    this.supersededAt,
  });

  final String id;

  /// The [BookingDocSlot] key this fills, or empty for a loose file.
  final String slot;

  final String label;
  final String fileName;
  final String mime;
  final int sizeBytes;

  /// Which service leg it belongs to, when it belongs to one.
  final String componentId;

  final String uploadedBy;
  final DateTime? uploadedAt;

  /// Set when a newer file took this slot. Never deleted.
  final DateTime? supersededAt;

  bool get isCurrent => supersededAt == null;
  bool get isImage => mime.startsWith('image/');

  Map<String, dynamic> toMap() => {
        'slot': slot,
        'label': label,
        'fileName': fileName,
        'mime': mime,
        'sizeBytes': sizeBytes,
        'componentId': componentId,
        'uploadedBy': uploadedBy,
        if (uploadedAt != null)
          'uploadedAt': uploadedAt!.toUtc().toIso8601String(),
        if (supersededAt != null)
          'supersededAt': supersededAt!.toUtc().toIso8601String(),
      };

  static BookingDocument fromMap(String id, Map<String, dynamic> m) =>
      BookingDocument(
        id: id,
        slot: m['slot'] as String? ?? '',
        label: m['label'] as String? ?? '',
        fileName: m['fileName'] as String? ?? '',
        mime: m['mime'] as String? ?? '',
        sizeBytes: (m['sizeBytes'] as num?)?.toInt() ?? 0,
        componentId: m['componentId'] as String? ?? '',
        uploadedBy: m['uploadedBy'] as String? ?? '',
        uploadedAt: DateTime.tryParse('${m['uploadedAt'] ?? ''}')?.toUtc(),
        supersededAt:
            DateTime.tryParse('${m['supersededAt'] ?? ''}')?.toUtc(),
      );
}

/// A slot on a booking: the requirement, and whatever fills it.
class DocSlotState {
  const DocSlotState({
    required this.slot,
    required this.componentId,
    required this.componentLabel,
    this.current,
    this.history = const [],
    this.passedBy = '',
    this.passReason = '',
  });

  /// Who passed this requirement without a file ('' when nobody did).
  final String passedBy;
  final String passReason;
  bool get passed => passedBy.isNotEmpty && !filled;

  /// The key a pass is stored under.
  String get passKey => '$componentId|${slot.key}';

  final BookingDocSlot slot;

  /// Which leg needs it. Two hotels each need their own voucher, so a
  /// slot is per COMPONENT and not per booking.
  final String componentId;
  final String componentLabel;

  final BookingDocument? current;
  final List<BookingDocument> history;

  bool get filled => current != null;
  bool get missing => !filled && slot.required && passedBy.isEmpty;

  /// The document id a new upload into this slot supersedes.
  String get supersedes => current?.id ?? '';
}

/// Every slot this booking's services ask for, filled from [documents].
///
/// Derived from the specs, so adding a service adds its paperwork with
/// no code here — the same promise the detail form, the checklist, the
/// calendar and the reports all keep.
List<DocSlotState> docSlots(
    ConfirmedBooking booking, List<BookingDocument> documents) {
  final out = <DocSlotState>[];
  for (final c in booking.components) {
    if (c.status == ComponentStatus.cancelled) continue;
    final spec = bookingSpecFor(c.kind);
    for (final slot in spec.docs) {
      final mine = [
        for (final d in documents)
          if (d.slot == slot.key && d.componentId == c.id) d,
      ]..sort((a, b) => (b.uploadedAt ?? DateTime(0))
          .compareTo(a.uploadedAt ?? DateTime(0)));
      final current = [for (final d in mine) if (d.isCurrent) d];
      final pass = booking.docPasses['${c.id}|${slot.key}'];
      out.add(DocSlotState(
        slot: slot,
        componentId: c.id,
        componentLabel: spec.label,
        current: current.isEmpty ? null : current.first,
        history: [for (final d in mine) if (!d.isCurrent) d],
        passedBy: pass is Map ? '${pass['byName'] ?? pass['by'] ?? ''}' : '',
        passReason: pass is Map ? '${pass['reason'] ?? ''}' : '',
      ));
    }
  }
  return out;
}

/// Files that fill no slot — whatever the desk decided to keep — and,
/// with the [booking] given, the files of a service that was cancelled
/// or taken off: their slots are gone, the papers are not.
List<BookingDocument> looseDocuments(List<BookingDocument> documents,
    [ConfirmedBooking? booking]) {
  final live = {
    for (final c in booking?.components ?? const <BookingComponent>[])
      if (c.status != ComponentStatus.cancelled) c.id,
  };
  return [
    for (final d in documents)
      if (d.isCurrent &&
          (d.slot.isEmpty ||
              (booking != null && !live.contains(d.componentId))))
        d,
  ];
}

/// "Air ticket, cancelled" for a file whose service is off the booking;
/// '' for any other.
String documentServiceNote(ConfirmedBooking booking, BookingDocument d) {
  if (d.slot.isEmpty) return '';
  final c = booking.components.where((c) => c.id == d.componentId).firstOrNull;
  if (c == null) return 'service taken off';
  return c.status == ComponentStatus.cancelled
      ? '${bookingSpecFor(c.kind).label}, cancelled'
      : '';
}

/// What is still missing, in words, for the panel and the header.
List<String> missingDocuments(
        ConfirmedBooking booking, List<BookingDocument> documents) =>
    [
      for (final s in docSlots(booking, documents))
        if (s.missing) '${s.componentLabel}: ${s.slot.label}',
    ];

final bookingDocumentsProvider =
    StreamProvider.family<List<BookingDocument>, String>((ref, number) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('confirmedBookings')
      .doc(number)
      .collection('documents')
      .snapshots()
      .map((s) => [
            for (final d in s.docs) BookingDocument.fromMap(d.id, d.data()),
          ]);
});

/// Writes. Upload and supersede; never delete.
class BookingDocRepo {
  BookingDocRepo(this._db, this._me);
  final FirebaseFirestore _db;
  final String _me;

  CollectionReference<Map<String, dynamic>> _docs(String number) => _db
      .collection('confirmedBookings')
      .doc(number)
      .collection('documents');

  /// Stores one file and, if it takes an occupied slot, marks the
  /// previous occupant superseded in the same batch.
  Future<void> upload(
    String bookingNumber, {
    required String slot,
    required String label,
    required String fileName,
    required String mime,
    required String dataUri,
    required int sizeBytes,
    String componentId = '',
    String supersedes = '',
  }) async {
    final now = DateTime.now().toUtc();
    final ref = _docs(bookingNumber).doc();
    final batch = _db.batch()
      ..set(
          ref,
          BookingDocument(
            id: ref.id,
            slot: slot,
            label: label,
            fileName: fileName,
            mime: mime,
            sizeBytes: sizeBytes,
            componentId: componentId,
            uploadedBy: _me,
            uploadedAt: now,
          ).toMap())
      ..set(ref.collection('blob').doc('main'), {
        'data': dataUri,
        'fileName': fileName,
        'mime': mime,
      })
      ..set(
          _db
              .collection('confirmedBookings')
              .doc(bookingNumber)
              .collection('timeline')
              .doc(),
          {
            'what': 'Document uploaded',
            'detail': label.isEmpty ? fileName : '$label — $fileName',
            'by': _me,
            'at': now.toIso8601String(),
          });
    if (supersedes.isNotEmpty) {
      batch.set(_docs(bookingNumber).doc(supersedes),
          {'supersededAt': now.toIso8601String()}, SetOptions(merge: true));
    }
    await batch.commit();
  }

  /// The bytes, fetched only when somebody opens the file.
  Future<String> blob(String bookingNumber, String docId) async {
    final snap =
        await _docs(bookingNumber).doc(docId).collection('blob')
            .doc('main').get();
    return (snap.data()?['data'] as String?) ?? '';
  }
}
