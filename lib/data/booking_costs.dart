/// What a booking cost us, served by the API
/// (`functions/booking-costs.js`). The figures are not on the booking
/// document: every booking desk can read that. Only Accounts, the CEO
/// and logins given costing are answered here.
library;

import '../core/utils/format.dart';
import 'server_status.dart';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';
import 'models/booking_crm.dart';
import 'models/finance_models.dart';

class BookingCosts {
  const BookingCosts(
      {this.components = const {},
      this.otherCosts = const [],
      this.fx = const {}});

  factory BookingCosts.fromMap(Map<String, dynamic> m) => BookingCosts(
        components: {
          for (final e in (m['components'] as Map? ?? const {}).entries)
            '${e.key}': (e.value as num?) ?? 0,
        },
        otherCosts: [
          for (final l in (m['otherCosts'] as List? ?? const []))
            if (l is Map) CostLine.fromMap(Map<String, dynamic>.from(l)),
        ],
        fx: {
          for (final e in (m['fx'] as Map? ?? const {}).entries)
            if (e.value is Map)
              '${e.key}': (
                currency: '${(e.value as Map)['currency'] ?? ''}',
                amount: '${(e.value as Map)['amount'] ?? ''}',
                rate: '${(e.value as Map)['rate'] ?? ''}',
              ),
        },
      );

  /// Service line id to its cost as typed in SAR or USD, with the rate.
  final Map<String, ({String currency, String amount, String rate})> fx;

  /// Service line id to its cost in rupees.
  final Map<String, num> components;
  final List<CostLine> otherCosts;
}

/// [b] carrying [costs] in memory. Nothing here is ever written back to
/// the booking document: `toMap` leaves costs out.
ConfirmedBooking withBookingCosts(ConfirmedBooking b, BookingCosts? costs) {
  if (costs == null) return b;
  return b.copyWith(
    components: [
      for (final c in b.components)
        c.copyWith(costPkr: costs.components[c.id] ?? c.costPkr, fields: {
          ...c.fields,
          if (costs.fx[c.id] case final f?) ...{
            'costCurrency': f.currency,
            'costFx': f.amount,
            'costRate': f.rate,
          },
        }),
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
  Future<void> setComponentCost(String number, String componentId, num pkr,
      {({String currency, String amount, String rate})? fx});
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
      403 => '${map['error']}' == 'not authorised' || map['error'] == null
          ? 'Your account cannot enter purchase costs. Ask the CEO office '
              'for Add Purchase / Vendor Cost and for the permission to '
              'update bookings.'
          : '${map['error']}',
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
  Future<void> setComponentCost(String number, String componentId, num pkr,
          {({String currency, String amount, String rate})? fx}) =>
      _call({
        'number': number,
        'op': 'component',
        'id': componentId,
        'costPkr': money2(pkr),
        if (fx != null)
          'fx': {'currency': fx.currency, 'amount': fx.amount, 'rate': fx.rate},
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

/// Passes required documents of a booking without a file, or takes the
/// pass back (CEO and Admin Manager; the server refuses anyone else).
Future<void> passBookingDocuments(String number, List<String> keys,
    {required bool pass, String reason = ''}) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw const BookingCostsFailure('Sign in again.');
  http.Response r;
  try {
    r = await http
        .post(Uri.parse('$kApiBase/admin/bookings/doc-pass'),
            headers: {
              'Authorization': 'Bearer ${await user.getIdToken() ?? ''}',
              'Content-Type': 'application/json',
            },
            body: json.encode({
              'number': number,
              'keys': keys,
              'pass': pass,
              'reason': reason,
            }))
        .timeout(const Duration(seconds: 30));
  } catch (_) {
    throw const BookingCostsFailure(
        'Could not reach the server. Nothing was changed.');
  }
  if (r.statusCode == 200) return;
  Map<String, dynamic> m = const {};
  try {
    m = Map<String, dynamic>.from(json.decode(r.body) as Map);
  } catch (_) {}
  throw BookingCostsFailure(r.statusCode == 404
      ? 'This needs the latest server. Nothing was changed.'
      : '${m['error'] ?? 'Nothing was changed. Try again.'}');
}

/// Passes red service statuses and overdue tasks of a booking, or takes
/// the pass back (CEO and Admin Manager; the server refuses others).
Future<void> passBookingStatuses(String number,
    {List<String> components = const [],
    List<String> tasks = const [],
    required bool pass,
    String reason = ''}) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw const BookingCostsFailure('Sign in again.');
  http.Response r;
  try {
    r = await http
        .post(Uri.parse('$kApiBase/admin/bookings/status-pass'),
            headers: {
              'Authorization': 'Bearer ${await user.getIdToken() ?? ''}',
              'Content-Type': 'application/json',
            },
            body: json.encode({
              'number': number,
              'components': components,
              'tasks': tasks,
              'pass': pass,
              'reason': reason,
            }))
        .timeout(const Duration(seconds: 30));
  } catch (_) {
    throw const BookingCostsFailure(
        'Could not reach the server. Nothing was changed.');
  }
  if (r.statusCode == 200) return;
  Map<String, dynamic> m = const {};
  try {
    m = Map<String, dynamic>.from(json.decode(r.body) as Map);
  } catch (_) {}
  throw BookingCostsFailure(r.statusCode == 404
      ? 'This needs the latest server. Nothing was changed.'
      : '${m['error'] ?? 'Nothing was changed. Try again.'}');
}

/// Deletes bookings for good (CEO and Admin Manager). Answers the
/// numbers deleted and, for each one refused, why.
final bookingDeleterProvider = Provider<
        Future<({List<String> deleted, List<String> refused})> Function(
            List<String> numbers, {bool dryRun})>(
    (ref) => (numbers, {dryRun = false}) async {
          final user = FirebaseAuth.instance.currentUser;
          if (user == null) throw const BookingCostsFailure('Sign in again.');
          http.Response r;
          try {
            r = await http
                .post(Uri.parse('$kApiBase/admin/bookings/delete'),
                    headers: {
                      'Authorization': 'Bearer ${await user.getIdToken() ?? ''}',
                      'Content-Type': 'application/json',
                    },
                    body: json.encode({'numbers': numbers, 'dryRun': dryRun}))
                .timeout(const Duration(seconds: 60));
          } catch (_) {
            throw const BookingCostsFailure(
                'Could not reach the server. Nothing was deleted.');
          }
          Map<String, dynamic> m = const {};
          try {
            m = Map<String, dynamic>.from(json.decode(r.body) as Map);
          } catch (_) {}
          if (r.statusCode != 200) {
            throw BookingCostsFailure(
                '${m['error'] ?? 'Nothing was deleted. Try again.'}');
          }
          return (
            deleted: [
              for (final n in (m[dryRun ? 'eligible' : 'deleted'] as List? ??
                  const []))
                '$n'
            ],
            refused: [
              for (final x in (m['refused'] as List? ?? const []))
                '${(x as Map)['number']}: ${x['reason']}',
            ],
          );
        });
