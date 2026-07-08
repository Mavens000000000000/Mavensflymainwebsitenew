import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase/firebase_bootstrap.dart';
import 'models/group_ticket.dart';

/// All group tickets (admin view — includes disabled).
final groupTicketsProvider = StreamProvider<List<GroupTicket>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('groupTickets')
      .snapshots()
      .map((s) {
    final items = s.docs
        .map((d) => GroupTicket.fromMap(d.id, d.data()))
        .toList();
    items.sort((a, b) {
      final byOrder = a.order.compareTo(b.order);
      if (byOrder != 0) return byOrder;
      return (b.createdAt ?? DateTime(2000))
          .compareTo(a.createdAt ?? DateTime(2000));
    });
    return List<GroupTicket>.unmodifiable(items);
  });
});

/// Storefront view: enabled tickets only, sellable statuses first.
final publicGroupTicketsProvider =
    Provider<AsyncValue<List<GroupTicket>>>((ref) {
  return ref.watch(groupTicketsProvider).whenData((all) => [
        for (final t in all)
          if (t.enabled && t.status != 'closed') t
      ]);
});
