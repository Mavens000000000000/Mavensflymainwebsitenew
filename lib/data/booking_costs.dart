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
      this.fx = const {},
      this.links = const {}});

  factory BookingCosts.fromMap(Map<String, dynamic> m) => BookingCosts(
        components: {
          for (final e in (m['components'] as Map? ?? const {}).entries)
            '${e.key}': (e.value as num?) ?? 0,
        },
        otherCosts: [
          for (final l in (m['otherCosts'] as List? ?? const []))
            if (l is Map) CostLine.fromMap(Map<String, dynamic>.from(l)),
        ],
        links: {
          for (final e in (m['links'] as Map? ?? const {}).entries)
            if (e.value is Map)
              '${e.key}': (
                txnId: '${(e.value as Map)['txnId'] ?? ''}',
                refNo: '${(e.value as Map)['refNo'] ?? ''}',
                vendorId: '${(e.value as Map)['vendorId'] ?? ''}',
                vendorName: '${(e.value as Map)['vendorName'] ?? ''}',
                posted: (e.value as Map)['posted'] == true,
              ),
        },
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

  /// Service id to the vendor bill its cost IS: one already in the
  /// vendor's ledger and linked here, or (posted) one posted against
  /// the booking's invoice. The same record, never a copy.
  final Map<
      String,
      ({
        String txnId,
        String refNo,
        String vendorId,
        String vendorName,
        bool posted
      })> links;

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

/// A bill in a vendor's ledger, as the booking's costing lists it.
class VendorBill {
  const VendorBill(this.m);
  final Map<String, dynamic> m;
  String get id => '${m['id'] ?? ''}';
  String get refNo => '${m['refNo'] ?? ''}';
  String get vendorId => '${m['vendorId'] ?? ''}';
  String get vendorName => '${m['vendorName'] ?? ''}';

  /// Where it is allocated: booking number (or "invoice N") and PKR.
  List<({String booking, num amountPkr})> get allocations => [
        for (final a in (m['allocations'] as List? ?? const []))
          if (a is Map)
            (
              booking: '${a['booking']}',
              amountPkr: (a['amountPkr'] as num?) ?? 0
            ),
      ];
  String get date => '${m['date'] ?? ''}';
  String get description => '${m['description'] ?? ''}';
  String get service => '${m['service'] ?? ''}';
  String get status => '${m['status'] ?? ''}';
  String get currency => '${m['currency'] ?? 'PKR'}';
  num get amountFx => (m['amountFx'] as num?) ?? 0;
  num get amountPkr => (m['amountPkr'] as num?) ?? 0;
  num get allocatedPkr => (m['allocatedPkr'] as num?) ?? 0;
  num get remainingPkr => (m['remainingPkr'] as num?) ?? 0;
  bool get posted => m['posted'] == true;

  /// Whose sale this bill costed (server, from the linked invoice).
  String get invoiceNumber => '${m['invoiceNumber'] ?? ''}';
  String get accountName => '${m['accountName'] ?? ''}';
  String get accountType => '${m['accountType'] ?? ''}';
  num get sellingPkr => (m['sellingPkr'] as num?) ?? 0;
  num get invoiceTotalPkr => (m['invoiceTotalPkr'] as num?) ?? 0;

  /// The line it was entered for, as the invoice stands now (from 1); 0
  /// for the whole invoice, null from a server that does not say.
  int? get line => (m['line'] as num?)?.toInt();
  String get serviceTitle => '${m['serviceTitle'] ?? ''}';
  String get passengers => '${m['passengers'] ?? ''}';
  num get fxRate => (m['fxRate'] as num?) ?? 0;

  /// "BK-1, BK-2": the bookings it is already allocated to.
  String get allocatedTo => {
        for (final a in (m['allocations'] as List? ?? const []))
          if (a is Map) '${a['booking']}',
      }.join(', ');
  bool get canAllocate => status != 'Cancelled' && remainingPkr > 0;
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
      {({String currency, String amount, String rate})? fx,
      String vendorId,
      String vendorName});

  /// One vendor's bills from the ledger, with what is allocated.
  Future<List<VendorBill>> vendorBills(String vendorId);

  /// The service takes its cost from an existing vendor bill.
  /// [reason] is required when the service is already linked.
  Future<void> linkBill(String number, String componentId, String txnId,
      num amountPkr,
      {String reason});

  /// Removes the link (and the cost it gave); the bill stays.
  Future<void> unlinkBill(String number, String componentId, String reason);

  /// Every vendor bill with the bookings it is allocated to.
  Future<List<VendorBill>> billTrail({String vendorId, bool open});
  Future<void> addOther(String number, CostLine line);
  Future<void> removeOther(String number, CostLine line);
}

/// The CEO's cost entry permissions, read (no body) or changed on the
/// server. Throws [BookingCostsFailure] with the server's own words.
Future<Map<String, dynamic>> costAccessCall(Map<String, dynamic>? body) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw const BookingCostsFailure('Sign in again.');
  final headers = {
    'Authorization': 'Bearer ${await user.getIdToken() ?? ''}',
    if (body != null) 'Content-Type': 'application/json',
  };
  final uri = Uri.parse('$kApiBase/admin/cost-access');
  http.Response r;
  try {
    r = await (body == null
            ? http.get(uri, headers: headers)
            : http.post(uri, headers: headers, body: json.encode(body)))
        .timeout(const Duration(seconds: 45));
  } catch (_) {
    throw const BookingCostsFailure(
        'Could not reach the server. Check your connection and try again.');
  }
  Map<String, dynamic> map = const {};
  try {
    final decoded = json.decode(r.body);
    if (decoded is Map) map = Map<String, dynamic>.from(decoded);
  } catch (_) {}
  if (r.statusCode == 200 && map['ok'] == true) return map;
  throw BookingCostsFailure('${map['error'] ?? 'The server refused '
      '(${r.statusCode}).'}');
}

class HttpBookingCostsApi implements BookingCostsApi {
  const HttpBookingCostsApi();

  Future<Map<String, dynamic>> _call(Map<String, dynamic>? body,
      {String path = ''}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const BookingCostsFailure('Sign in again.');
    final headers = {
      'Authorization': 'Bearer ${await user.getIdToken() ?? ''}',
      if (body != null) 'Content-Type': 'application/json',
    };
    final uri = Uri.parse('$kApiBase/admin/booking-costs$path');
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
          {({String currency, String amount, String rate})? fx,
          String vendorId = '',
          String vendorName = ''}) =>
      _call({
        'number': number,
        'op': 'component',
        'id': componentId,
        'costPkr': money2(pkr),
        if (vendorId.isNotEmpty) 'vendorId': vendorId,
        if (vendorId.isNotEmpty) 'vendorName': vendorName,
        if (fx != null)
          'fx': {'currency': fx.currency, 'amount': fx.amount, 'rate': fx.rate},
      });

  @override
  Future<List<VendorBill>> vendorBills(String vendorId) async {
    final m = await _call(null,
        path: '/vendor-bills?vendorId=${Uri.encodeQueryComponent(vendorId)}');
    return [
      for (final b in (m['bills'] as List? ?? const []))
        if (b is Map) VendorBill(Map<String, dynamic>.from(b)),
    ];
  }

  @override
  Future<void> linkBill(String number, String componentId, String txnId,
          num amountPkr,
          {String reason = ''}) =>
      _call({
        'number': number,
        'op': 'link',
        'id': componentId,
        'txnId': txnId,
        'amountPkr': money2(amountPkr),
        if (reason.isNotEmpty) 'reason': reason,
      });

  @override
  Future<void> unlinkBill(String number, String componentId, String reason) =>
      _call({
        'number': number,
        'op': 'unlink',
        'id': componentId,
        'reason': reason,
      });

  @override
  Future<List<VendorBill>> billTrail(
      {String vendorId = '', bool open = false}) async {
    final m = await _call(null,
        path: '/bills?vendorId=${Uri.encodeQueryComponent(vendorId)}'
            '${open ? '&open=1' : ''}');
    return [
      for (final b in (m['bills'] as List? ?? const []))
        if (b is Map) VendorBill(Map<String, dynamic>.from(b)),
    ];
  }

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

/// Deletes bookings (CEO and Admin Manager). Answers the numbers
/// deleted and, for each one refused, why. With [force] — the CEO
/// alone, a cancelled duplicate — the booking is purged everywhere:
/// its invoice and receipts, ledger entries, vendor bills and
/// posting rows go with it, and [purged] says what went.
final bookingDeleterProvider = Provider<
        Future<
            ({
              List<String> deleted,
              List<String> refused,
              List<Map<String, dynamic>> purged
            })> Function(List<String> numbers, {bool dryRun, bool force})>(
    (ref) => (numbers, {dryRun = false, force = false}) async {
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
                    body: json.encode({
                      'numbers': numbers,
                      'dryRun': dryRun,
                      'force': force,
                    }))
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
            purged: [
              for (final x in (m['purged'] as List? ?? const []))
                Map<String, dynamic>.from(x as Map),
            ],
          );
        });

/// Reverts a booking cancellation (owner, 25 Dec 2026): a booking
/// cancelled by mistake comes back, by the CEO and the Accounts
/// Manager alone — the server re-checks who is asking, reads the
/// booking fresh, restores the stage it stood at when cancelled and
/// clears the live cancellation so the refund chase stops. No money
/// moves: booking cancel never touched the invoice or the ledger.
/// Answers the restored stage id.
final bookingRevertProvider = Provider<
    Future<String> Function(String number, {required String reason})>(
    (ref) => (number, {required reason}) async {
          final user = FirebaseAuth.instance.currentUser;
          if (user == null) throw const BookingCostsFailure('Sign in again.');
          http.Response r;
          try {
            r = await http
                .post(
                    Uri.parse(
                        '$kApiBase/admin/bookings/revert-cancellation'),
                    headers: {
                      'Authorization': 'Bearer ${await user.getIdToken() ?? ''}',
                      'Content-Type': 'application/json',
                    },
                    body: json.encode({
                      'number': number,
                      'reason': reason,
                    }))
                .timeout(const Duration(seconds: 30));
          } catch (_) {
            throw const BookingCostsFailure(
                'Could not reach the server. Nothing was changed.');
          }
          Map<String, dynamic> m = const {};
          try {
            m = Map<String, dynamic>.from(json.decode(r.body) as Map);
          } catch (_) {}
          if (r.statusCode != 200) {
            throw BookingCostsFailure(r.statusCode == 404
                ? 'This needs the latest server. Nothing was changed.'
                : '${m['error'] ?? 'Nothing was changed. Try again.'}');
          }
          return '${m['stage'] ?? ''}';
        });
