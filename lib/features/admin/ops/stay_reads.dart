/// The two things a stay window reads when it opens (D17): the history
/// entries of that stay on its booking, and the state of its invoice's
/// payment. Each is ONE read, never a listener: the board's own listener
/// already keeps the stay itself fresh, and the allowance is small. The
/// window of a trip reads the history the same way, and no payment.
///
/// The payment is one word (`Paid`), never an amount, and it decides
/// nothing.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/firebase/firebase_bootstrap.dart';
import '../../../data/models/cms_models.dart' show StaffMember;
import '../../../data/models/permissions.dart';
import '../admin_providers.dart';
import '../booking_line_changes.dart';
import 'ops_time.dart';

/// One entry of the booking's history, as one stay tells it.
@immutable
class StayTimelineEntry {
  const StayTimelineEntry(
      {required this.what,
      this.at,
      this.who = '',
      this.by = '',
      this.lines = const []});

  /// `Hotel stay changed from invoice MF-INV-…`.
  final String what;
  final DateTime? at;

  /// `sana.khalid`, or `automatic check`: what the entry says of itself,
  /// with no staff list to hand. [stayWho] names the person.
  final String who;

  /// The stored `by` as it is: a login's address, or the words of the
  /// automatic check.
  final String by;

  /// What changed on THIS stay, one change a line; the entry's own
  /// detail when it lists no change of it.
  final List<String> lines;
}

/// Who made [e], as the board names people (`Sana K.`): the staff record
/// whose address wrote it, else [StayTimelineEntry.who] (the part before
/// the at sign of an address no record has, or the words of the
/// automatic check as they stand).
String stayWho(StayTimelineEntry e, List<StaffMember> staff) {
  final by = e.by.trim().toLowerCase();
  if (by.isEmpty) return e.who;
  for (final s in staff) {
    if (s.email.trim().toLowerCase() == by && s.name.trim().isNotEmpty) {
      return shortName(s.name, s.email);
    }
  }
  return e.who;
}

/// The stored entries [raw] as the stay [lineId] tells them, newest
/// first; with [facts] of a transfer, as that one does. An entry without
/// words, and anything of an odd shape, is left out rather than thrown on.
List<StayTimelineEntry> stayTimelineFrom(
    List<Map<String, dynamic>> raw, String lineId,
    [ServiceFacts facts = kStayFacts]) {
  String text(Object? v) => v is String ? v.trim() : '';
  StayTimelineEntry? entry(Map<String, dynamic> m) {
    final what = text(m['what']);
    if (what.isEmpty) return null;
    final changes = m['changes'];
    final told = [
      if (changes is List)
        for (final c in changes)
          if (c is Map && c['componentId'] == lineId)
            changeWords('${c['field'] ?? ''}', '${c['from'] ?? ''}',
                '${c['to'] ?? ''}', facts),
    ].where((line) => line.isNotEmpty).toList();
    final detail = text(m['detail']);
    final by = text(m['by']);
    return StayTimelineEntry(
      what: what,
      at: DateTime.tryParse(text(m['at']))?.toUtc(),
      // Words (`automatic check`) stand as they are; an address is cut to
      // the name before it.
      who: by.contains(' ') ? by : shortName('', by),
      by: by,
      lines: told.isNotEmpty ? told : [if (detail.isNotEmpty) detail],
    );
  }

  final never = DateTime.utc(1970);
  return [for (final m in raw) ?entry(m)]
    ..sort((a, b) => (b.at ?? never).compareTo(a.at ?? never));
}

/// `Unpaid`, `Part paid`, `Paid` or `Invoice cancelled` for an invoice's
/// status; null for anything else.
String? paymentWords(Object? status) => switch (status) {
      'unpaid' => 'Unpaid',
      'partial' => 'Part paid',
      'paid' => 'Paid',
      'cancelled' => 'Invoice cancelled',
      _ => null,
    };

/// The two requests themselves, apart, so a test can count them.
typedef StayReader = ({
  Future<List<Map<String, dynamic>>> Function(String number, String lineId)
      timeline,
  Future<Map<String, dynamic>?> Function(String doc) invoice,
});

final stayReaderProvider = Provider<StayReader>((ref) {
  if (!FirebaseBootstrap.initialized) {
    return (timeline: (_, _) async => const [], invoice: (_) async => null);
  }
  final db = FirebaseFirestore.instance;
  return (
    // At most 50, in no order: an order would need an index of its own.
    timeline: (number, lineId) async => [
          for (final d in (await db
                  .collection('confirmedBookings')
                  .doc(number)
                  .collection('timeline')
                  .where('componentIds', arrayContains: lineId)
                  .limit(50)
                  .get())
              .docs)
            d.data(),
        ],
    invoice: (doc) async =>
        (await db.collection('invoices').doc(doc).get()).data(),
  );
});

/// The history of the stay (booking number, line id), read once each time
/// its window opens.
final stayTimelineProvider = FutureProvider.autoDispose
    .family<List<StayTimelineEntry>, (String, String)>((ref, stay) async {
  final (number, lineId) = stay;
  return stayTimelineFrom(
      await ref.watch(stayReaderProvider).timeline(number, lineId), lineId);
});

/// The same for the trip (booking number, line id).
final tripTimelineProvider = FutureProvider.autoDispose
    .family<List<StayTimelineEntry>, (String, String)>((ref, trip) async {
  final (number, lineId) = trip;
  return stayTimelineFrom(
      await ref.watch(stayReaderProvider).timeline(number, lineId),
      lineId,
      kTripFacts);
});

/// The payment of the invoice document [doc] in one word, or null when
/// there is none or this login may not see invoices: then nothing is
/// asked at all. An invoice of another department is refused by the
/// server, which reads the same.
final stayPaymentProvider =
    FutureProvider.autoDispose.family<String?, String>((ref, doc) async {
  final me = ref.watch(staffSelfProvider).value;
  if (doc.isEmpty || !staffCan(me, 'invoices.view')) return null;
  try {
    final invoice = await ref.watch(stayReaderProvider).invoice(doc);
    return paymentWords(invoice?['status']);
  } on FirebaseException catch (e) {
    if (e.code == 'permission-denied') return null;
    rethrow;
  }
});
