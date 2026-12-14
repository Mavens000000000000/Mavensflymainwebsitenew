/// What a booking cost us, served by the API
/// (`functions/booking-costs.js`). The figures are not on the booking
/// document: every booking desk can read that. Only Accounts, the CEO
/// and logins given costing are answered here.
library;

import 'server_status.dart';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';
import 'models/booking_crm.dart';
import 'models/finance_models.dart';

class BookingCosts {
  const BookingCosts({this.components = const {}, this.otherCosts = const []});

  factory BookingCosts.fromMap(Map<String, dynamic> m) => BookingCosts(
        components: {
          for (final e in (m['components'] as Map? ?? const {}).entries)
            '${e.key}': (e.value as num?)?.toInt() ?? 0,
        },
        otherCosts: [
          for (final l in (m['otherCosts'] as List? ?? const []))
            if (l is Map) CostLine.fromMap(Map<String, dynamic>.from(l)),
        ],
      );

  /// Service line id to its cost in rupees.
  final Map<String, int> components;
  final List<CostLine> otherCosts;
}

/// [b] carrying [costs] in memory. Nothing here is ever written back to
/// the booking document: `toMap` leaves costs out.
ConfirmedBooking withBookingCosts(ConfirmedBooking b, BookingCosts? costs) {
  if (costs == null) return b;
  return b.copyWith(
    components: [
      for (final c in b.components)
        c.copyWith(costPkr: costs.components[c.id] ?? c.costPkr),
    ],
    otherCosts: costs.otherCosts.isNotEmpty ? costs.otherCosts : b.otherCosts,
  );
}

class BookingCostsFailure implements Exception {
  const BookingCostsFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract interface class BookingCostsApi {
  Future<Map<String, BookingCosts>> all();
  Future<void> setComponentCost(String number, String componentId, int pkr);
  Future<void> addOther(String number, CostLine line);
  Future<void> removeOther(String number, CostLine line);
}

class HttpBookingCostsApi implements BookingCostsApi {
  const HttpBookingCostsApi();

  Future<Map<String, dynamic>> _call(Map<String, dynamic>? body) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const BookingCostsFailure('Sign in again.');
    final headers = {
      'Authorization': 'Bearer ${await user.getIdToken() ?? ''}',
      if (body != null) 'Content-Type': 'application/json',
    };
    final uri = Uri.parse('$kApiBase/admin/booking-costs');
    http.Response r;
    try {
      r = await (body == null
              ? http.get(uri, headers: headers)
              : http.post(uri, headers: headers, body: json.encode(body)))
          .timeout(const Duration(seconds: 45));
    } catch (_) {
      noteServerUnreachable();
      throw const BookingCostsFailure(
          'Could not reach the server. Check your connection and try '
          'again.');
    }
    Map<String, dynamic> map = const {};
    try {
      final decoded = json.decode(r.body);
      if (decoded is Map) map = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    if (r.statusCode == 200 && map['ok'] == true) return map;
    noteGatewayStatus(r.statusCode);
    throw BookingCostsFailure(switch (r.statusCode) {
      401 => 'Sign in again.',
      403 => 'Your account cannot change booking costs. Ask the CEO '
          'office for costing and for the permission to update bookings.',
      400 || 404 => '${map['error'] ?? 'The cost was not saved.'}',
      _ => 'The cost was not saved. Try again.',
    });
  }

  @override
  Future<Map<String, BookingCosts>> all() async {
    final m = await _call(null);
    return {
      for (final e in (m['costs'] as Map? ?? const {}).entries)
        if (e.value is Map)
          '${e.key}':
              BookingCosts.fromMap(Map<String, dynamic>.from(e.value as Map)),
    };
  }

  @override
  Future<void> setComponentCost(String number, String componentId, int pkr) =>
      _call({
        'number': number,
        'op': 'component',
        'id': componentId,
        'costPkr': pkr,
      });

  @override
  Future<void> addOther(String number, CostLine line) =>
      _call({'number': number, 'op': 'addOther', 'line': line.toMap()});

  @override
  Future<void> removeOther(String number, CostLine line) =>
      _call({'number': number, 'op': 'removeOther', 'line': line.toMap()});
}

final bookingCostsApiProvider =
    Provider<BookingCostsApi>((ref) => const HttpBookingCostsApi());
