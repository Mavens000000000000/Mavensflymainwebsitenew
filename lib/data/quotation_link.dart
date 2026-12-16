/// One quotation and what came from it, as the server reads it from the
/// records (`functions/quotation-link.js`): the badges on the list, the
/// detail page, the vendor costs Operations enters and the conversion
/// figures. What a login may not see is simply absent.
library;

import 'server_status.dart';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';
import 'payment_submissions.dart';

const kCostCurrencies = ['PKR', 'SAR', 'USD'];

String _s(Object? v) => v == null ? '' : '$v';
int _i(Object? v) => (v as num?)?.toInt() ?? 0;
num _amt(Object? v) => (v as num?) ?? 0;
Map<String, dynamic> _m(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : const {};
List<Map<String, dynamic>> _l(Object? v) =>
    [for (final x in (v as List? ?? const [])) _m(x)];

/// The badge kinds, in the order they are shown, and their headings.
const kQuotationBadgeKinds = <String, String>{
  'invoice': 'Invoice',
  'payment': 'Payment',
  'posting': 'Accounts',
  'vendor': 'Vendor cost',
  'operations': 'Operations',
  'reconciliation': 'Reconciliation',
};

/// The badges of one quotation row. A kind the login may not see is
/// not in [badges].
class QuotationBadges {
  const QuotationBadges(this.badges, {this.invoiceNumber = ''});

  factory QuotationBadges.fromMap(Map<String, dynamic> m) => QuotationBadges({
        for (final e in m.entries)
          if (e.key != 'invoiceNumber') e.key: _s(e.value),
      }, invoiceNumber: _s(m['invoiceNumber']));

  final Map<String, String> badges;
  final String invoiceNumber;

  String? operator [](String kind) => badges[kind];
}

/// A vendor Operations may enter a cost against, with what it supplies.
typedef QuotationVendor = ({String id, String name, List<String> services});

class QuotationLineRef {
  const QuotationLineRef(this.key, this.category, this.title,
      [this.service = '']);
  final String key;
  final String category;
  final String title;

  /// The one service this line is costed as, when the server names it.
  final String service;
}

class QuotationCost {
  const QuotationCost({
    required this.id,
    required this.lineKey,
    required this.lineTitle,
    required this.vendorId,
    required this.vendorName,
    required this.service,
    required this.currency,
    required this.amount,
    required this.rate,
    required this.amountPkr,
    required this.status,
    this.reference = '',
    this.note = '',
    this.enteredBy = '',
    this.enteredAt = '',
    this.postedRef = '',
    this.postedBy = '',
  });

  factory QuotationCost.fromMap(Map<String, dynamic> m) => QuotationCost(
        id: _s(m['id']),
        lineKey: _s(m['lineKey']),
        lineTitle: _s(m['lineTitle']),
        vendorId: _s(m['vendorId']),
        vendorName: _s(m['vendorName']),
        service: _s(m['service']),
        currency: _s(m['currency']),
        amount: _amt(m['amount']),
        rate: (m['rate'] as num?)?.toDouble() ?? 1,
        amountPkr: _amt(m['amountPkr']),
        status: _s(m['status']),
        reference: _s(m['reference']),
        note: _s(m['note']),
        enteredBy: _s(m['enteredBy']),
        enteredAt: _s(m['enteredAt']),
        postedRef: _s(m['postedRef']),
        postedBy: _s(m['postedBy']),
      );

  final String id;
  final String lineKey;
  final String lineTitle;
  final String vendorId;
  final String vendorName;
  final String service;
  final String currency;
  final num amount;
  final double rate;
  final num amountPkr;

  /// entered, posted or withdrawn.
  final String status;
  final String reference;
  final String note;
  final String enteredBy;
  final String enteredAt;
  final String postedRef;
  final String postedBy;

  String get statusLabel => switch (status) {
        'posted' => 'Cost posted',
        'withdrawn' => 'Withdrawn',
        _ => 'Cost entered',
      };

  /// What goes into the vendor bill so the server can find it.
  String get billNote =>
      [id, if (reference.isNotEmpty) reference, if (note.isNotEmpty) note]
          .join(' ');
}

typedef VendorSum = ({
  String vendor,
  num enteredPkr,
  num postedPkr,
  int entries
});
typedef TimelineEvent = ({
  String at,
  String what,
  String by,
  String dept,
  String ref,
  String note
});
typedef LinkedInvoice = ({
  String number,
  String createdAt,
  String createdBy,
  TransactionStatus status
});
typedef BookingService = ({
  String category,
  String service,
  String checkIn,
  String checkOut,
  String confirmationNo
});
typedef SentEmail = ({String at, String kind, String number, String to, String by});

class LinkedBooking {
  const LinkedBooking({
    required this.number,
    this.status = '',
    this.paymentStatus = '',
    this.voucherStatus = '',
    this.lastVoucherNo = '',
    this.takeOff = '',
    this.returnDate = '',
    this.confirmationDate = '',
    this.services = const [],
  });
  final String number;
  final String status;
  final String paymentStatus;
  final String voucherStatus;
  final String lastVoucherNo;
  final String takeOff;
  final String returnDate;
  final String confirmationDate;
  final List<BookingService> services;
}

class QuotationDetail {
  const QuotationDetail({
    required this.number,
    required this.badges,
    this.status = '',
    this.customer = '',
    this.type = '',
    this.clientType = '',
    this.date = '',
    this.preparedBy = '',
    this.revision = 0,
    this.netTotalPkr = 0,
    this.totalPax = 0,
    this.agent = '',
    this.agentCode = '',
    this.lines = const [],
    this.invoices = const [],
    this.payments = const [],
    this.costs,
    this.vendors,
    this.profit,
    this.booking,
    this.emails = const [],
    this.timeline = const [],
    this.canEnterCost = false,
    this.canPostCost = false,
    this.canInvoice = false,
    this.showsMoney = true,
  });

  factory QuotationDetail.fromMap(Map<String, dynamic> m) {
    final q = _m(m['quotation']);
    final b = m['booking'] == null ? null : _m(m['booking']);
    final can = _m(m['can']);
    return QuotationDetail(
      number: _s(q['number']),
      status: _s(q['status']),
      customer: _s(q['customer']),
      type: _s(q['type']),
      clientType: _s(q['clientType']),
      date: _s(q['date']),
      preparedBy: _s(q['preparedBy']),
      revision: _i(q['revision']),
      netTotalPkr: _amt(q['netTotalPkr']),
      totalPax: _i(q['totalPax']),
      agent: _s(q['agent']),
      agentCode: _s(q['agentCode']),
      badges: QuotationBadges.fromMap(_m(m['badges'])),
      lines: [
        for (final l in _l(m['lines']))
          QuotationLineRef(_s(l['key']), _s(l['category']), _s(l['title']),
              _s(l['service'])),
      ],
      invoices: [
        for (final i in _l(m['invoices']))
          (
            number: _s(i['number']),
            createdAt: _s(i['createdAt']),
            createdBy: _s(i['createdBy']),
            status: TransactionStatus.fromMap(_m(i['status'])),
          ),
      ],
      payments: [
        for (final p in _l(m['payments'])) PaymentSubmission.fromMap(p),
      ],
      costs: m['costs'] is List
          ? [for (final c in _l(m['costs'])) QuotationCost.fromMap(c)]
          : null,
      vendors: m['vendors'] is List
          ? [
              for (final v in _l(m['vendors']))
                (
                  vendor: _s(v['vendor']),
                  enteredPkr: _amt(v['enteredPkr']),
                  postedPkr: _amt(v['postedPkr']),
                  entries: _i(v['entries']),
                ),
            ]
          : null,
      profit:
          m['profit'] is Map ? QuotationProfit.fromMap(_m(m['profit'])) : null,
      booking: b == null
          ? null
          : LinkedBooking(
              number: _s(b['number']),
              status: _s(b['status']),
              paymentStatus: _s(b['paymentStatus']),
              voucherStatus: _s(b['voucherStatus']),
              lastVoucherNo: _s(b['lastVoucherNo']),
              takeOff: _s(b['takeOff']),
              returnDate: _s(b['returnDate']),
              confirmationDate: _s(b['confirmationDate']),
              services: [
                for (final s in _l(b['services']))
                  (
                    category: _s(s['category']),
                    service: _s(s['service']),
                    checkIn: _s(s['checkIn']),
                    checkOut: _s(s['checkOut']),
                    confirmationNo: _s(s['confirmationNo']),
                  ),
              ],
            ),
      emails: [
        for (final e in _l(m['emails']))
          (
            at: _s(e['at']),
            kind: _s(e['kind']),
            number: _s(e['number']),
            to: _s(e['to']),
            by: _s(e['by']),
          ),
      ],
      timeline: [
        for (final e in _l(m['timeline']))
          (
            at: _s(e['at']),
            what: _s(e['what']),
            by: _s(e['by']),
            dept: _s(e['dept']),
            ref: _s(e['ref']),
            note: _s(e['note']),
          ),
      ],
      canEnterCost: can['enterCost'] == true,
      canPostCost: can['postCost'] == true,
      canInvoice: can['invoice'] == true,
      showsMoney: can['money'] != false,
    );
  }

  final String number;
  final String status;
  final String customer;
  final String type;
  final String clientType;
  final String date;
  final String preparedBy;

  /// How many times it was changed after leaving Draft. Each earlier
  /// version is kept on the server.
  final int revision;
  final num netTotalPkr;
  final int totalPax;
  final String agent;
  final String agentCode;
  final QuotationBadges badges;
  final List<QuotationLineRef> lines;
  final List<LinkedInvoice> invoices;
  final List<PaymentSubmission> payments;

  /// Null for a login that may not see vendor costs.
  final List<QuotationCost>? costs;
  final List<VendorSum>? vendors;

  /// Null for a login that may not see the margin.
  final QuotationProfit? profit;
  final LinkedBooking? booking;
  final List<SentEmail> emails;
  final List<TimelineEvent> timeline;
  final bool canEnterCost;
  final bool canPostCost;
  final bool canInvoice;

  /// False for a desk that is not shown what the customer pays.
  final bool showsMoney;

  /// The invoice that stands for this quotation: the first one that is
  /// not cancelled.
  LinkedInvoice? get invoice {
    for (final i in invoices) {
      if (i.status.badges['invoice'] != 'Cancelled') return i;
    }
    return invoices.isEmpty ? null : invoices.first;
  }
}

/// What a quotation earned: invoiced against posted vendor cost.
class QuotationProfit {
  const QuotationProfit({
    this.invoicedPkr = 0,
    this.collectedPkr = 0,
    this.postedCostPkr = 0,
    this.waitingCostPkr = 0,
    this.profitPkr = 0,
    this.expectedProfitPkr = 0,
    this.marginPct,
    this.state = '',
  });

  factory QuotationProfit.fromMap(Map<String, dynamic> m) => QuotationProfit(
        invoicedPkr: _amt(m['invoicedPkr']),
        collectedPkr: _amt(m['collectedPkr']),
        postedCostPkr: _amt(m['postedCostPkr']),
        waitingCostPkr: _amt(m['waitingCostPkr']),
        profitPkr: _amt(m['profitPkr']),
        expectedProfitPkr: _amt(m['expectedProfitPkr']),
        marginPct:
            m['marginPct'] is num ? (m['marginPct'] as num).toDouble() : null,
        state: _s(m['state']),
      );

  final num invoicedPkr;
  final num collectedPkr;
  final num postedCostPkr;

  /// Entered by Operations, not posted by Accounts yet.
  final num waitingCostPkr;
  final num profitPkr;
  final num expectedProfitPkr;

  /// Null when nothing is invoiced.
  final double? marginPct;
  final String state;

  String get marginLabel {
    final m = marginPct;
    if (m == null) return '—';
    return '${m % 1 == 0 ? m.toStringAsFixed(0) : m.toStringAsFixed(1)}%';
  }
}

typedef QuotationProfitRow = ({
  String number,
  String customer,
  String date,
  String preparedBy,
  String invoiceNumber,
  QuotationProfit profit
});

typedef QuotationWorkRow = ({
  String number,
  String customer,
  String type,
  String date,
  String takeOff,
  String preparedBy,
  String invoiceNumber,
  QuotationBadges badges,
  List<QuotationWorkLine> lines,
  List<QuotationCost> otherCosts,
});

/// One line of a confirmed quotation with the vendor costs on it.
typedef QuotationWorkLine = ({QuotationLineRef ref, List<QuotationCost> costs});

/// Conversion of one service type, or of B2B / B2C.
typedef ConversionSplitRow = ({
  String name,
  int quotations,
  int confirmed,
  num confirmedPkr,
  int conversionPct,
});

ConversionSplitRow _split(Map<String, dynamic> m) => (
      name: _s(m['name']),
      quotations: _i(m['quotations']),
      confirmed: _i(m['confirmed']),
      confirmedPkr: _amt(m['confirmedPkr']),
      conversionPct: _i(m['conversionPct']),
    );

/// The by-service and by-client figures of the last performance answer.
class QuotationConversionSplit {
  const QuotationConversionSplit(
      {this.byService = const [],
      this.byClient = const [],
      this.people = const [],
      this.types = const []});
  final List<ConversionSplitRow> byService;
  final List<ConversionSplitRow> byClient;

  /// The employees and service types with a quotation in the period.
  final List<String> people;
  final List<String> types;

  static QuotationConversionSplit last = const QuotationConversionSplit();
}

class QuotationPerfRow {
  const QuotationPerfRow({
    required this.name,
    this.quotations = 0,
    this.sent = 0,
    this.confirmed = 0,
    this.lost = 0,
    this.invoiced = 0,
    this.quotedPkr = 0,
    this.confirmedPkr = 0,
    this.invoicedPkr = 0,
    this.collectedPkr = 0,
    this.conversionPct = 0,
  });

  factory QuotationPerfRow.fromMap(Map<String, dynamic> m) => QuotationPerfRow(
        name: _s(m['name']),
        quotations: _i(m['quotations']),
        sent: _i(m['sent']),
        confirmed: _i(m['confirmed']),
        lost: _i(m['lost']),
        invoiced: _i(m['invoiced']),
        quotedPkr: _amt(m['quotedPkr']),
        confirmedPkr: _amt(m['confirmedPkr']),
        invoicedPkr: _amt(m['invoicedPkr']),
        collectedPkr: _amt(m['collectedPkr']),
        conversionPct: (m['conversionPct'] as num?)?.toDouble() ?? 0,
      );

  final String name;
  final int quotations;
  final int sent;
  final int confirmed;
  final int lost;
  final int invoiced;
  final num quotedPkr;
  final num confirmedPkr;
  final num invoicedPkr;
  final num collectedPkr;
  final double conversionPct;
}

class QuotationLinkFailure implements Exception {
  const QuotationLinkFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class QuotationLinkApi {
  Future<Map<String, QuotationBadges>> badges(List<String> numbers);
  Future<QuotationDetail> detail(String number);
  Future<List<QuotationVendor>> vendors();
  Future<String> saveCost({
    required String quotation,
    required String lineKey,
    required String vendorId,
    required String service,
    required String currency,
    required num amount,
    double rate = 1,
    String reference = '',
    String note = '',
  });

  /// The confirmed quotations Operations and Accounts work on.
  Future<List<QuotationWorkRow>> work();

  /// withdraw or posted. `posted` answers needsPosting when the ledger
  /// does not hold the vendor bill yet.
  Future<({bool posted, bool needsPosting})> costAction(
      String id, String action);
  Future<({List<QuotationPerfRow> rows, bool everyone})> performance(
      {String from = '',
      String to = '',
      String by = '',
      String type = '',
      String client = ''});

  /// Confirmed quotations with what each earned, and the total.
  /// [people] are the salespeople with a quotation in the period.
  Future<
      ({
        List<QuotationProfitRow> rows,
        QuotationProfit total,
        List<String> people
      })> profit({String from = '', String to = '', String by = ''});
}

/// Carries a confirmation number typed on a booking to its invoice
/// line and its quotation. Best effort: the booking itself is saved.
Future<void> syncHotelConfirmation(String bookingNumber) async {
  try {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (token == null) return;
    await http
        .post(Uri.parse('$kApiBase/admin/hcn-sync'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: json.encode({'booking': bookingNumber}))
        .timeout(const Duration(seconds: 30));
  } catch (_) {}
}

class HttpQuotationLinkApi implements QuotationLinkApi {
  const HttpQuotationLinkApi();

  Future<Map<String, dynamic>> _call(String path,
      {Map<String, String>? query, Object? body}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const QuotationLinkFailure('Sign in again.');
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
      throw const QuotationLinkFailure(
          'Could not reach the server. Check your connection and try again.');
    }
    var map = const <String, dynamic>{};
    try {
      map = _m(json.decode(r.body));
    } catch (_) {}
    if (r.statusCode == 200 && map['ok'] == true) return map;
    final said = '${map['error'] ?? ''}';
    noteGatewayStatus(r.statusCode);
    throw QuotationLinkFailure(switch (r.statusCode) {
      401 => 'Sign in again.',
      403 => 'Your account is not allowed to do this.',
      400 || 404 || 409 when said.isNotEmpty => said,
      _ => 'That did not work. Try again.',
    });
  }

  /// Older invoices that name their quotation only in the note:
  /// counts them, and stores the link when [apply] is set.
  Future<({int found, int linked, int skipped})> linkOlderInvoices(
      {bool apply = false}) async {
    final m = await _call('/admin/quotation-backfill', body: {'apply': apply});
    return (
      found: (m['found'] as List? ?? const []).length,
      linked: _i(m['linked']),
      skipped: (m['skipped'] as List? ?? const []).length,
    );
  }

  @override
  Future<Map<String, QuotationBadges>> badges(List<String> numbers) async {
    final out = <String, QuotationBadges>{};
    for (var i = 0; i < numbers.length; i += 100) {
      final end = i + 100 > numbers.length ? numbers.length : i + 100;
      final m = await _call('/admin/quotation-badges',
          query: {'numbers': numbers.sublist(i, end).join(',')});
      for (final e in _m(m['badges']).entries) {
        out[e.key] = QuotationBadges.fromMap(_m(e.value));
      }
    }
    return out;
  }

  @override
  Future<QuotationDetail> detail(String number) async =>
      QuotationDetail.fromMap(
          await _call('/admin/quotation-detail', query: {'number': number}));

  @override
  Future<List<QuotationVendor>> vendors() async => [
        for (final v in _l((await _call('/admin/quotation-vendors'))['vendors']))
          (
            id: _s(v['id']),
            name: _s(v['name']),
            services: [
              for (final x in (v['services'] as List?) ?? const []) '$x',
            ],
          ),
      ];

  @override
  Future<String> saveCost({
    required String quotation,
    required String lineKey,
    required String vendorId,
    required String service,
    required String currency,
    required num amount,
    double rate = 1,
    String reference = '',
    String note = '',
  }) async =>
      _s((await _call('/admin/quotation-costs/save', body: {
        'quotation': quotation,
        'lineKey': lineKey,
        'vendorId': vendorId,
        'service': service,
        'currency': currency,
        'amount': amount,
        'rate': rate,
        'reference': reference,
        'note': note,
      }))['id']);

  @override
  Future<List<QuotationWorkRow>> work() async => [
        for (final r in _l((await _call('/admin/quotation-work'))['rows']))
          (
            number: _s(r['number']),
            customer: _s(r['customer']),
            type: _s(r['type']),
            date: _s(r['date']),
            takeOff: _s(r['takeOff']),
            preparedBy: _s(r['preparedBy']),
            invoiceNumber: _s(r['invoiceNumber']),
            badges: QuotationBadges.fromMap(_m(r['badges'])),
            lines: [
              for (final l in _l(r['lines']))
                (
                  ref: QuotationLineRef(_s(l['key']), _s(l['category']),
                      _s(l['title']), _s(l['service'])),
                  costs: [
                    for (final c in _l(l['costs'])) QuotationCost.fromMap(c)
                  ],
                ),
            ],
            otherCosts: [
              for (final c in _l(r['otherCosts'])) QuotationCost.fromMap(c)
            ],
          ),
      ];

  @override
  Future<({bool posted, bool needsPosting})> costAction(
      String id, String action) async {
    final m = await _call('/admin/quotation-costs/action',
        body: {'id': id, 'action': action});
    return (posted: m['posted'] == true, needsPosting: m['needsPosting'] == true);
  }

  @override
  Future<({List<QuotationPerfRow> rows, bool everyone})> performance(
      {String from = '',
      String to = '',
      String by = '',
      String type = '',
      String client = ''}) async {
    final m = await _call('/admin/quotation-performance', query: {
      if (from.isNotEmpty) 'from': from,
      if (to.isNotEmpty) 'to': to,
      if (by.isNotEmpty) 'by': by,
      if (type.isNotEmpty) 'type': type,
      if (client.isNotEmpty) 'client': client,
    });
    QuotationConversionSplit.last = QuotationConversionSplit(
      byService: [for (final r in _l(m['byType'])) _split(r)],
      byClient: [for (final r in _l(m['byClient'])) _split(r)],
      people: [for (final x in (m['people'] as List? ?? const [])) '$x'],
      types: [for (final x in (m['types'] as List? ?? const [])) '$x'],
    );
    return (
      rows: [for (final r in _l(m['rows'])) QuotationPerfRow.fromMap(r)],
      everyone: m['everyone'] == true,
    );
  }

  @override
  Future<
      ({
        List<QuotationProfitRow> rows,
        QuotationProfit total,
        List<String> people
      })> profit({String from = '', String to = '', String by = ''}) async {
    final m = await _call('/admin/quotation-profit', query: {
      if (from.isNotEmpty) 'from': from,
      if (to.isNotEmpty) 'to': to,
      if (by.isNotEmpty) 'by': by,
    });
    return (
      rows: [
        for (final r in _l(m['rows']))
          (
            number: _s(r['number']),
            customer: _s(r['customer']),
            date: _s(r['date']),
            preparedBy: _s(r['preparedBy']),
            invoiceNumber: _s(r['invoiceNumber']),
            profit: QuotationProfit.fromMap(r),
          ),
      ],
      total: QuotationProfit.fromMap(_m(m['total'])),
      people: [for (final p in (m['people'] as List? ?? const [])) '$p'],
    );
  }
}

final quotationLinkApiProvider =
    Provider<QuotationLinkApi>((ref) => const HttpQuotationLinkApi());

/// Confirmed quotation lines still waiting for a supplier and cost,
/// for whoever enters vendor costs. 0 when the list cannot be read.
final costLinesWaitingProvider = FutureProvider.autoDispose<int>((ref) async {
  try {
    final rows = await ref.read(quotationLinkApiProvider).work();
    return rows.fold<int>(
        0, (a, r) => a + r.lines.where((l) => l.costs.isEmpty).length);
  } catch (_) {
    return 0;
  }
});
