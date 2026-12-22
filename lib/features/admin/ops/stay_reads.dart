/// The two things a stay window reads when it opens (D17): the history
/// entries of that stay on its booking, and the state of its invoice's
/// payment. Each is ONE read, never a listener: the board's own listener
/// already keeps the stay itself fresh, and the allowance is small.
///
/// The payment is one word (`Paid`), never an amount, and it decides
/// nothing.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/firebase/firebase_bootstrap.dart';
import '../../../data/models/permissions.dart';
import '../admin_providers.dart';
import '../booking_line_changes.dart';
import 'ops_time.dart';

/// One entry of the booking's history, as one stay tells it.
@immutable
class StayTimelineEntry {
  const StayTimelineEntry(
      {required this.what, this.at, this.who = '', this.lines = const []});

  /// `Hotel stay changed from invoice MF-INV-…`.
  final String what;
  final DateTime? at;

  /// `sana.khalid`, or `automatic check`.
  final String who;

  /// What changed on THIS stay, one change a line; the entry's own
  /// detail when it lists no change of it.
  final List<String> lines;
}

/// The stored entries [raw] as the stay [lineId] tells them, newest
/// first. An entry without words, and anything of an odd shape, is left
/// out rather than thrown on.
List<StayTimelineEntry> stayTimelineFrom(
    List<Map<String, dynamic>> raw, String lineId) {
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
                '${c['to'] ?? ''}'),
    ].where((line) => line.isNotEmpty).toList();
    final detail = text(m['detail']);
    final by = text(m['by']);
    return StayTimelineEntry(
      what: what,
      at: DateTime.tryParse(text(m['at']))?.toUtc(),
      // Words (`automatic check`) stand as they are; an address is cut to
      // the name before it.
      who: by.contains(' ') ? by : shortName('', by),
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
