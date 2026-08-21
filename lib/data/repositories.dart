import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/analytics.dart';
import 'firebase/firebase_bootstrap.dart';
import 'models/booking.dart';
import '../core/marketing/attribution.dart';
import 'models/inquiry.dart';
import 'models/travel_package.dart';
import 'sample_data.dart';

/// True when the app is talking to live Firestore (config pasted + init OK).
final backendLiveProvider =
    Provider<bool>((_) => FirebaseBootstrap.initialized);

/// All packages — live Firestore stream when connected, sample data
/// otherwise. UI never knows the difference.
final packagesProvider = StreamProvider<List<TravelPackage>>((ref) {
  if (!FirebaseBootstrap.initialized) {
    return Stream.value(SampleData.packages);
  }
  return FirebaseFirestore.instance
      .collection('packages')
      .snapshots()
      .map((snap) {
    final items = snap.docs
        .map((d) => TravelPackage.fromMap(d.id, d.data()))
        .where((p) => p.enabled)
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    // An empty live collection means data entry hasn't happened yet —
    // keep showing samples so the storefront is never blank.
    return items.isEmpty ? SampleData.packages : items;
  });
});

final umrahPackagesProvider = Provider<AsyncValue<List<TravelPackage>>>(
  (ref) => ref.watch(packagesProvider).whenData((all) => all
      .where((p) => p.category == PackageCategory.umrah)
      .toList(growable: false)),
);

final toursProvider = Provider<AsyncValue<List<TravelPackage>>>(
  (ref) => ref.watch(packagesProvider).whenData((all) => all
      .where((p) => p.category == PackageCategory.tour)
      .toList(growable: false)),
);

final featuredPackagesProvider = Provider<AsyncValue<List<TravelPackage>>>(
  (ref) => ref.watch(packagesProvider).whenData(
      (all) => all.where((p) => p.featured).toList(growable: false)),
);

final packageByIdProvider =
    Provider.family<AsyncValue<TravelPackage?>, String>(
  (ref, id) => ref.watch(packagesProvider).whenData((all) {
    for (final p in all) {
      if (p.id == id) return p;
    }
    return null;
  }),
);

/// settings/payment document: bank-transfer details shown at checkout.
/// Public read, admin write (edited in the admin panel).
final paymentSettingsProvider =
    StreamProvider<Map<String, dynamic>?>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(null);
  return FirebaseFirestore.instance
      .doc('settings/payment')
      .snapshots()
      .map((d) => d.data());
});

/// Write-side operations. When the backend isn't live these throw
/// [BackendOfflineException]; callers fall back to WhatsApp.
class BackendOfflineException implements Exception {}

class CustomerActions {
  FirebaseFirestore get _db {
    if (!FirebaseBootstrap.initialized) throw BackendOfflineException();
    return FirebaseFirestore.instance;
  }

  /// Files the inquiry and returns its MF-REQ- reference, so the form can
  /// show the customer something to quote back. The reference is minted by
  /// [Inquiry] itself, before this is called — an inquiry that fails to
  /// reach Firestore still has one to put in the WhatsApp fallback.
  /// Files a lead, stamped with where the visitor actually came from.
  ///
  /// The attribution is applied HERE rather than in each of the six
  /// forms that build an `Inquiry`, because six copies of it is five
  /// chances to forget — and forgetting is exactly what happened: every
  /// form has always passed the default `source: 'website'`.
  ///
  /// A caller that already knows better wins. The campaign landing page
  /// names its own campaign, and a staff member typing a walk-in into
  /// the console is not to be relabelled 'google-ads' because that
  /// browser once clicked an ad.
  Future<String> submitInquiry(Inquiry inquiry) async {
    await _db.collection('inquiries')
        .add(withAttribution(inquiry, currentAttribution()).toMap());
    Analytics.inquirySubmit(); // GA4 lead conversion (all inquiry forms)
    return inquiry.requestRef;
  }

  Future<String> createBooking(Booking booking) async {
    final doc = await _db.collection('bookings').add(booking.toMap());
    return doc.id;
  }

  /// Attach an uploaded customer document (base64 data URI) to a booking.
  Future<void> addBookingDocument(
          String bookingId, Map<String, dynamic> data) =>
      _db
          .collection('bookings')
          .doc(bookingId)
          .collection('documents')
          .add(data);
}

final customerActionsProvider = Provider((_) => CustomerActions());

/// One-time helper for the admin panel: seeds the live database with the
/// built-in sample packages as editable starting content.
Future<void> seedSamplePackages() async {
  if (!FirebaseBootstrap.initialized) throw BackendOfflineException();
  final db = FirebaseFirestore.instance;
  final existing = await db.collection('packages').limit(1).get();
  if (existing.docs.isNotEmpty) return;
  final batch = db.batch();
  for (final p in SampleData.packages) {
    batch.set(db.collection('packages').doc(p.id), p.toMap());
  }
  await batch.commit();
}
