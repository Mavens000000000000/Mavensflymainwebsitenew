import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/analytics.dart';
import 'firebase/firebase_bootstrap.dart';
import 'models/booking.dart';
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

  Future<void> submitInquiry(Inquiry inquiry) async {
    await _db.collection('inquiries').add(inquiry.toMap());
    Analytics.inquirySubmit(); // GA4 lead conversion (all inquiry forms)
  }

  /// Creates a booking. If [receiptBytes] is provided, the receipt image is
  /// uploaded to Storage (not embedded as base64) and its path recorded on the
  /// booking as `receiptPath`. The doc id is generated up front so the receipt
  /// lands under `receipts/{bookingId}/…` before the booking doc is written.
  Future<String> createBooking(
    Booking booking, {
    Uint8List? receiptBytes,
    String? receiptContentType,
    String? receiptFileName,
  }) async {
    final docRef = _db.collection('bookings').doc();
    var map = booking.toMap();
    if (receiptBytes != null) {
      final safeName = (receiptFileName ?? 'receipt')
          .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final path = 'receipts/${docRef.id}/$safeName';
      await FirebaseStorage.instance.ref(path).putData(
            receiptBytes,
            SettableMetadata(contentType: receiptContentType),
          );
      map['receiptPath'] = path;
    }
    await docRef.set(map);
    return docRef.id;
  }

  /// Attach a booking-document *record* (no file bytes) — used for the
  /// "documents will follow on WhatsApp" marker.
  Future<void> addBookingDocument(
          String bookingId, Map<String, dynamic> data) =>
      _db
          .collection('bookings')
          .doc(bookingId)
          .collection('documents')
          .add(data);

  /// Upload a customer document scan (passport/CNIC/photo) to Firebase
  /// Storage and record a pointer in the booking's `documents` subcollection.
  ///
  /// Replaces the previous base64-data-URI-in-Firestore approach, which
  /// (a) silently failed once a phone photo pushed the Firestore document
  /// past the 1 MB/doc limit, and (b) parked raw PII in a collection anyone
  /// could write to. The scan bytes now live in Storage (size/type enforced
  /// by storage.rules); Firestore keeps only `storagePath` + `contentType`,
  /// which staff resolve to a download URL at view time.
  Future<void> uploadBookingDocument(
    String bookingId, {
    required String title,
    required String fileName,
    required Uint8List bytes,
    required String contentType,
  }) async {
    final docRef = _db
        .collection('bookings')
        .doc(bookingId)
        .collection('documents')
        .doc();
    final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path = 'bookingDocs/$bookingId/${docRef.id}_$safeName';
    await FirebaseStorage.instance.ref(path).putData(
          bytes,
          SettableMetadata(contentType: contentType),
        );
    await docRef.set({
      'title': title,
      'fileName': fileName,
      'storagePath': path,
      'contentType': contentType,
      'uploadedAt': DateTime.now().toUtc().toIso8601String(),
    });
  }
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
