/// Payments a selling desk submits for Accounts to verify, and the
/// status of one transaction as the server reads it from the records
/// (`functions/payment-submissions.js`).
library;

import '../core/utils/format.dart';
import 'server_status.dart';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';

const kPaymentMethods = ['Bank Transfer', 'Cash', 'Card'];

String _s(Object? v) => v == null ? '' : '$v';
num _amt(Object? v) => (v as num?) ?? 0;

class PaymentSubmission {
  const PaymentSubmission({
    required this.id,
    required this.invoice,
    required this.amountPkr,
    required this.paidOn,
    required this.method,
    required this.status,
    this.customer = '',
    this.reference = '',
    this.account = '',
    this.remarks = '',
    this.hasReceipt = false,
    this.receiptName = '',
    this.submittedByName = '',
    this.submittedAt = '',
    this.decidedBy = '',
    this.decidedAt = '',
    this.note = '',
    this.receiptNumber = '',
  });

  final String id;
  final String invoice;
  final String customer;
  final num amountPkr;
  final String paidOn;
  final String method;
  final String reference;
  final String account;
  final String remarks;

  /// pending, evidence, verified or rejected.
  final String status;
  final bool hasReceipt;
  final String receiptName;
  final String submittedByName;
  final String submittedAt;
  final String decidedBy;
  final String decidedAt;
  final String note;
  final String receiptNumber;

  bool get open => status == 'pending' || status == 'evidence';

  String get statusLabel => switch (status) {
        'pending' => 'Verification pending',
        'evidence' => 'Evidence requested',
        'verified' => 'Verified',
        'rejected' => 'Rejected',
        _ => status,
      };

  factory PaymentSubmission.fromMap(Map<String, dynamic> m) =>
      PaymentSubmission(
        id: _s(m['id']),
        invoice: _s(m['invoice']),
        customer: _s(m['customer']),
        amountPkr: _amt(m['amountPkr']),
        paidOn: _s(m['paidOn']),
        method: _s(m['method']),
        reference: _s(m['reference']),
        account: _s(m['account']),
        remarks: _s(m['remarks']),
        status: _s(m['status']),
        hasReceipt: m['hasReceipt'] == true,
        receiptName: _s(m['receiptName']),
        submittedByName: _s(m['submittedByName']),
        submittedAt: _s(m['submittedAt']),
        decidedBy: _s(m['decidedBy']),
        decidedAt: _s(m['decidedAt']),
        note: _s(m['note']),
        receiptNumber: _s(m['receiptNumber']),
      );
}

class VendorPosting {
  const VendorPosting(this.ref, this.vendor, this.description,
      this.amountPkr, this.date, this.by);
  final String ref;
  final String vendor;
  final String description;
  final num amountPkr;
  final String date;
  final String by;
}

/// One invoice's transaction. Fields the caller may not see are null.
class TransactionStatus {
  const TransactionStatus({
    required this.invoice,
    required this.badges,
    this.quotation = '',
    this.booking = '',
    this.totalPkr = 0,
    this.paidPkr = 0,
    this.pendingPkr = 0,
    this.outstandingPkr = 0,
    this.problems,
    this.saleRef,
    this.receipts = const [],
    this.vendors,
    this.costPkr,
    this.profitPkr,
    this.reconBy = '',
    this.reconAt = '',
    this.reconNote = '',
  });

  final String invoice;
  final String quotation;
  final String booking;
  final num totalPkr;
  final num paidPkr;
  final num pendingPkr;
  final num outstandingPkr;

  /// invoice, payment and, for finance logins, vendor and reconciliation.
  final Map<String, String> badges;
  final List<String>? problems;
  final String? saleRef;
  final List<({String ref, String date, num amountPkr})> receipts;
  final List<VendorPosting>? vendors;
  final num? costPkr;
  final num? profitPkr;
  final String reconBy;
  final String reconAt;
  final String reconNote;

  factory TransactionStatus.fromMap(Map<String, dynamic> m) {
    final ledger = m['ledger'] as Map?;
    final recon = m['recon'] as Map?;
    return TransactionStatus(
      invoice: _s(m['invoice']),
      quotation: _s(m['quotation']),
      booking: _s(m['booking']),
      totalPkr: _amt(m['totalPkr']),
      paidPkr: _amt(m['paidPkr']),
      pendingPkr: _amt(m['pendingPkr']),
      outstandingPkr: _amt(m['outstandingPkr']),
      badges: {
        for (final e in (m['badges'] as Map? ?? const {}).entries)
          '${e.key}': '${e.value}',
      },
      problems: m['problems'] is List
          ? [for (final p in m['problems'] as List) '$p']
          : null,
      saleRef: ledger == null ? null : _s((ledger['sale'] as Map?)?['ref']),
      receipts: [
        for (final r in (ledger?['receipts'] as List? ?? const []))
          (
            ref: _s((r as Map)['ref']),
            date: _s(r['date']),
            amountPkr: _amt(r['amountPkr'])
          ),
      ],
      vendors: m['vendors'] is List
          ? [
              for (final v in m['vendors'] as List)
                VendorPosting(
                    _s((v as Map)['ref']),
                    _s(v['vendor']),
                    _s(v['description']),
                    _amt(v['amountPkr']),
                    _s(v['date']),
                    _s(v['by'])),
            ]
          : null,
      costPkr: m['costPkr'] == null ? null : _amt(m['costPkr']),
      profitPkr: m['profitPkr'] == null ? null : _amt(m['profitPkr']),
      reconBy: _s(recon?['by']),
      reconAt: _s(recon?['at']),
      reconNote: _s(recon?['note']),
    );
  }
}

class PaymentFailure implements Exception {
  const PaymentFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class PaymentApi {
  Future<String> submit({
    required String invoice,
    required num amountPkr,
    required String paidOn,
    required String method,
    String reference = '',
    String account = '',
    String remarks = '',
    String receiptName = '',
    String receiptDataUri = '',
  });
  Future<({List<PaymentSubmission> payments, bool canVerify})> list(
      {String invoice = '', bool open = false});
  Future<({String dataUri, String name, String mime})> receipt(String id);
  Future<void> evidence(String id,
      {required String receiptName, required String receiptDataUri});

  /// verify, reject or evidence. A verify answers `needsPosting` when
  /// the ledger does not hold the receipt voucher yet.
  Future<({bool verified, bool needsPosting})> decide(String id, String action,
      {String note = ''});
  Future<
      ({
        TransactionStatus status,
        List<PaymentSubmission> payments,
        bool canVerify
      })> status(String invoice);
  Future<void> reconcile(String invoice, String action, {String note = ''});
}

class HttpPaymentApi implements PaymentApi {
  const HttpPaymentApi();

  Future<Map<String, dynamic>> _call(String path,
      {Map<String, String>? query, Object? body}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const PaymentFailure('Sign in again.');
    final token = await user.getIdToken() ?? '';
    final uri = Uri.parse('$kApiBase$path').replace(queryParameters: query);
    http.Response r;
    try {
      r = await (body == null
              ? http.get(uri, headers: {'Authorization': 'Bearer $token'})
              : http.post(uri,
                  headers: {
                    'Content-Type': 'application/json',
                    'Authorization': 'Bearer $token',
                  },
                  body: json.encode(body)))
          .timeout(const Duration(seconds: 45));
    } catch (_) {
      noteServerUnreachable();
      throw const PaymentFailure(
          'Could not reach the server. Check your connection and try again.');
    }
    Map<String, dynamic> map = const {};
    try {
      final decoded = json.decode(r.body);
      if (decoded is Map) map = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    if (r.statusCode == 200 && map['ok'] == true) return map;
    final said = '${map['error'] ?? ''}';
    noteGatewayStatus(r.statusCode);
    throw PaymentFailure(switch (r.statusCode) {
      401 => 'Sign in again.',
      403 => 'Your account is not allowed to do this.',
      413 => 'The receipt is too large. Compress it and upload again.',
      400 || 404 when said.isNotEmpty => said,
      _ => 'That did not work. Try again.',
    });
  }

  List<PaymentSubmission> _payments(Object? v) => [
        for (final p in (v as List? ?? const []))
          PaymentSubmission.fromMap(Map<String, dynamic>.from(p as Map)),
      ];

  @override
  Future<String> submit({
    required String invoice,
    required num amountPkr,
    required String paidOn,
    required String method,
    String reference = '',
    String account = '',
    String remarks = '',
    String receiptName = '',
    String receiptDataUri = '',
  }) async {
    final m = await _call('/admin/payments/submit', body: {
      'invoice': invoice,
      'amountPkr': money2(amountPkr),
      'paidOn': paidOn,
      'method': method,
      'reference': reference,
      'account': account,
      'remarks': remarks,
      if (receiptDataUri.isNotEmpty) 'receiptName': receiptName,
      if (receiptDataUri.isNotEmpty) 'receiptDataUri': receiptDataUri,
    });
    return _s(m['id']);
  }

  @override
  Future<({List<PaymentSubmission> payments, bool canVerify})> list(
      {String invoice = '', bool open = false}) async {
    final m = await _call('/admin/payments', query: {
      if (invoice.isNotEmpty) 'invoice': invoice,
      if (open) 'open': '1',
    });
    return (
      payments: _payments(m['payments']),
      canVerify: m['canVerify'] == true
    );
  }

  @override
  Future<({String dataUri, String name, String mime})> receipt(
      String id) async {
    final m = await _call('/admin/payments/receipt', query: {'id': id});
    return (dataUri: _s(m['dataUri']), name: _s(m['name']), mime: _s(m['mime']));
  }

  @override
  Future<void> evidence(String id,
          {required String receiptName, required String receiptDataUri}) =>
      _call('/admin/payments/evidence', body: {
        'id': id,
        'receiptName': receiptName,
        'receiptDataUri': receiptDataUri,
      });

  @override
  Future<({bool verified, bool needsPosting})> decide(String id, String action,
      {String note = ''}) async {
    final m = await _call('/admin/payments/decide',
        body: {'id': id, 'action': action, 'note': note});
    return (
      verified: m['verified'] == true,
      needsPosting: m['needsPosting'] == true
    );
  }

  @override
  Future<
      ({
        TransactionStatus status,
        List<PaymentSubmission> payments,
        bool canVerify
      })> status(String invoice) async {
    final m =
        await _call('/admin/transaction-status', query: {'invoice': invoice});
    return (
      status: TransactionStatus.fromMap(
          Map<String, dynamic>.from(m['status'] as Map)),
      payments: _payments(m['payments']),
      canVerify: (m['can'] as Map?)?['verify'] == true,
    );
  }

  @override
  Future<void> reconcile(String invoice, String action, {String note = ''}) =>
      _call('/admin/transaction-reconcile',
          body: {'invoice': invoice, 'action': action, 'note': note});
}

final paymentApiProvider =
    Provider<PaymentApi>((ref) => const HttpPaymentApi());
