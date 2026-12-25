/// Service imports and bulk posting to an agent's account: a sheet of
/// visa travellers, tickets, hotel stays or transfers is imported,
/// allocated to a travel agent and posted by Accounts. The API server
/// keeps the rows (`functions/service-posting.js`).
library;

import 'server_status.dart';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';

const kPostingServices = <String, String>{
  'visa': 'Visa',
  'ticket': 'Ticket',
  'hotel': 'Hotel',
  'transport': 'Transport',
  'umrah': 'Umrah & Hajj',
  'tour': 'Tour',
};

class PostingField {
  const PostingField(this.key, this.label, this.type, this.required,
      {this.need = false});

  /// Not asked for at import: a reminder to fill it in later. It never
  /// holds a posting back (owner decision, 17 Dec).
  final bool need;
  final String key;
  final String label;
  final String type;
  final bool required;
}

class PostingAgent {
  const PostingAgent(this.id, this.name, {this.code = ''});
  final String id;
  final String name;

  /// The account's code (AG-0001, VN-0001, CU-0001); '' when not given.
  final String code;

  /// What a picker shows and searches: the code, then the name.
  String get label => code.isEmpty ? name : '$code · $name';
}

/// Where a vendor is, offered when one is added.
const kVendorLocations = [
  'Makkah', 'Madinah', 'Jeddah', 'Riyadh', 'Pakistan', 'UAE', 'Other', //
];

/// Adds a vendor or a direct customer from inside a posting.
typedef PostingPartyCreator = Future<PostingAgent> Function(
    {required String type, required String name, String phone, String city});

Future<PostingAgent> createPostingParty(
    {required String type,
    required String name,
    String phone = '',
    String city = ''}) async {
  final m = await const HttpServicePostingApi()._call('/admin/posting/party',
      body: {'type': type, 'name': name, 'phone': phone, 'city': city});
  return PostingAgent('${m['id']}', '${m['name']}', code: '${m['code'] ?? ''}');
}

/// An imported traveller no invoice holds yet, as the invoice editor
/// offers it.
class ImportedTraveller {
  const ImportedTraveller({
    required this.id,
    required this.source,
    required this.service,
    required this.serviceLabel,
    required this.name,
    required this.passport,
    required this.nationality,
    required this.type,
    required this.batch,
    required this.importedAt,
    required this.account,
    required this.status,
    required this.salePkr,
    required this.title,
    required this.details,
    this.note = '',
  });

  factory ImportedTraveller.fromMap(Map<String, dynamic> m) =>
      ImportedTraveller(
        id: '${m['id'] ?? ''}',
        source: '${m['source'] ?? ''}',
        service: '${m['service'] ?? ''}',
        serviceLabel: '${m['serviceLabel'] ?? ''}',
        name: '${m['name'] ?? ''}',
        passport: '${m['passport'] ?? ''}',
        nationality: '${m['nationality'] ?? ''}',
        type: '${m['type'] ?? ''}',
        batch: '${m['batch'] ?? ''}',
        importedAt: '${m['importedAt'] ?? ''}',
        account: '${m['account'] ?? ''}',
        status: '${m['status'] ?? ''}',
        note: '${m['note'] ?? ''}',
        salePkr: (m['salePkr'] as num?) ?? 0,
        title: '${m['title'] ?? ''}',
        details: [
          for (final d in (m['details'] as List? ?? const []))
            if (d is Map) (label: '${d['l'] ?? ''}', value: '${d['v'] ?? ''}'),
        ],
      );

  final String id, source, service, serviceLabel, name, passport, nationality;
  final String type, batch, importedAt, account, status, note, title;
  final num salePkr;
  final List<({String label, String value})> details;
}

/// Every imported traveller still free to be invoiced.
Future<List<ImportedTraveller>> fetchEligibleTravellers() async {
  final m =
      await const HttpServicePostingApi()._call('/admin/posting/eligible');
  return [
    for (final t in (m['travellers'] as List? ?? const []))
      if (t is Map) ImportedTraveller.fromMap(Map<String, dynamic>.from(t)),
  ];
}

/// Makes [ids] the imported travellers of invoice [number]; any it held
/// before and no longer lists are freed. Throws when one was taken by
/// another invoice in the meantime.
Future<void> linkInvoiceTravellers({
  required String number,
  required List<String> ids,
  required String partyType,
  String agentId = '',
  String agentName = '',
  String customerName = '',
  String service = '',
  Map<String, num> amounts = const {},

  /// Held for an invoice waiting for discount approval, not yet saved.
  bool reserve = false,
}) =>
    const HttpServicePostingApi()._call('/admin/posting/link-invoice', body: {
      'number': number,
      'kind': reserve ? 'draft' : 'invoice',
      'ids': ids,
      'partyType': partyType,
      'agentId': agentId,
      'agentName': agentName,
      'customerName': customerName,
      'service': service,
      'amounts': amounts,
    });

/// One imported row with its four separate statuses.
class PostingRow {
  const PostingRow({
    required this.id,
    required this.line,
    required this.fields,
    required this.errors,
    required this.state,
    required this.agentId,
    required this.agentName,
    required this.importedAt,
    required this.source,
    required this.postingRef,
    required this.invoice,
    required this.postedBy,
    required this.postedAt,
    required this.paidPkr,
    required this.importStatus,
    required this.allocation,
    required this.posting,
    required this.payment,
    required this.block,
    this.reversals = const [],
    this.edits = const [],
    this.invoiceTotalPkr = 0,
    this.allocatedBy = '',
    this.allocatedAt = '',
    this.reasons = const [],
    this.missing = const [],
    this.postError = '',
    this.costVendorId = '',
    this.costVendor = '',
    this.costPkr = 0,
    this.importedBy = '',
    this.travelDeparture = '',
    this.travelReturn = '',
    this.description = '',
  });

  /// Every reason it is not posted yet, as the badges word them.
  final List<String> reasons;

  /// Details still empty (nationality, passport expiry…). A reminder:
  /// posting does not wait on them.
  final List<String> missing;

  /// Why the last posting attempt failed on the server; '' when none.
  final String postError;
  final String costVendorId;
  final String costVendor;
  final num costPkr;
  final String importedBy;

  /// Travelling dates as Visa Travel Tracking reads them.
  final String travelDeparture;
  final String travelReturn;

  /// Extra information written at posting, shown on the invoice.
  final String description;
  bool get hasTravelDeparture =>
      travelDeparture.isNotEmpty || text('travelDate').isNotEmpty;
  bool get hasTravelReturn =>
      travelReturn.isNotEmpty || text('returnDate').isNotEmpty;

  /// Either date missing: tracking cannot count the visa whole, so
  /// the row carries the big red alert (owner, 21 Dec).
  bool get missingTravelDates => !hasTravelDeparture || !hasTravelReturn;
  bool get travelDatesIncomplete => hasTravelDeparture != hasTravelReturn;

  final String id;
  final int line;
  final Map<String, dynamic> fields;
  final List<String> errors;
  final String state;
  final String agentId;
  final String agentName;
  final String importedAt;
  final String source;
  final String postingRef;
  final String invoice;
  final String postedBy;
  final String postedAt;
  final num paidPkr;
  final String importStatus;
  final String allocation;
  final String posting;
  final String payment;

  /// Why it cannot be posted yet; '' when it can (or already is).
  final String block;

  /// Earlier postings of this row that were reversed.
  final List<PostingReversal> reversals;

  /// Corrections made after posting: who, when, what changed.
  final List<PostingEdit> edits;

  /// The whole invoice this row sits on, and who allocated the row.
  final num invoiceTotalPkr;
  final String allocatedBy;
  final String allocatedAt;

  bool get failed => state != 'imported';
  bool get posted => invoice.isNotEmpty;
  bool get ready => !failed && !posted && block.isEmpty;
  String get ticketStatus => text('status').isEmpty ? 'issued' : text('status');
  bool get voidRefund => ticketStatus == 'void' || ticketStatus == 'refund';
  num get farePkr => (fields['farePkr'] as num?) ?? 0;
  num get taxesPkr => (fields['taxesPkr'] as num?) ?? 0;
  num get importedCostPkr => (fields['costPkr'] as num?) ?? 0;
  num get airlineRefundPkr => (fields['airlineRefundPkr'] as num?) ?? 0;
  num get refundToCustomerPkr =>
      (fields['refundToCustomerPkr'] as num?) ?? 0;
  bool get sellingPending => !voidRefund && salePkr <= 0 && importedCostPkr > 0;
  num get salePkr => (fields['salePkr'] as num?) ?? 0;
  String text(String key) => '${fields[key] ?? ''}';

  factory PostingRow.fromJson(Map<String, dynamic> m) {
    final p = m['posting'] is Map
        ? Map<String, dynamic>.from(m['posting'] as Map)
        : const <String, dynamic>{};
    final s = Map<String, dynamic>.from(m['status'] as Map? ?? const {});
    return PostingRow(
      id: '${m['id']}',
      line: (m['line'] as num?)?.toInt() ?? 0,
      fields: Map<String, dynamic>.from(m['fields'] as Map? ?? const {}),
      errors: [for (final e in (m['errors'] as List? ?? const [])) '$e'],
      state: '${m['state'] ?? 'imported'}',
      agentId: '${m['agentId'] ?? ''}',
      agentName: '${m['agentName'] ?? ''}',
      importedAt: '${m['importedAt'] ?? ''}',
      source: '${m['source'] ?? ''}',
      postingRef: '${p['ref'] ?? ''}',
      description: '${p['description'] ?? ''}',
      invoice: '${p['invoice'] ?? ''}',
      postedBy: '${p['by'] ?? ''}',
      postedAt: '${p['at'] ?? ''}',
      paidPkr: (m['paidPkr'] as num?) ?? 0,
      importStatus: '${s['import'] ?? ''}',
      allocation: '${s['allocation'] ?? ''}',
      posting: '${s['posting'] ?? ''}',
      payment: '${s['payment'] ?? ''}',
      block: '${m['block'] ?? ''}',
      reasons: [for (final e in (m['reasons'] as List? ?? const [])) '$e'],
      missing: [for (final e in (m['missing'] as List? ?? const [])) '$e'],
      postError: '${m['postError'] ?? ''}',
      costVendorId: m['cost'] is Map ? '${m['cost']['vendorId'] ?? ''}' : '',
      costVendor: m['cost'] is Map ? '${m['cost']['vendorName'] ?? ''}' : '',
      costPkr: m['cost'] is Map
          ? (m['cost']['costPkr'] as num?) ?? 0
          : 0,
      importedBy: '${m['importedBy'] ?? ''}',
      travelDeparture: m['travel'] is Map
          ? '${m['travel']['departure'] ?? ''}'
          : '',
      travelReturn:
          m['travel'] is Map ? '${m['travel']['return'] ?? ''}' : '',
      reversals: [
        for (final x in (m['reversals'] as List? ?? const []))
          PostingReversal.fromJson(Map<String, dynamic>.from(x as Map)),
      ],
      edits: [
        for (final x in (m['edits'] as List? ?? const []))
          PostingEdit.fromJson(Map<String, dynamic>.from(x as Map)),
      ],
      invoiceTotalPkr: (m['invoiceTotalPkr'] as num?) ?? 0,
      allocatedBy: '${m['allocatedBy'] ?? ''}',
      allocatedAt: '${m['allocatedAt'] ?? ''}',
    );
  }
}

/// One reversed posting: which invoice, who, when and why.
class PostingReversal {
  const PostingReversal(this.invoice, this.agent, this.rows, this.totalPkr,
      this.by, this.at, this.reason);
  final String invoice;
  final String agent;
  final int rows;
  final num totalPkr;
  final String by;
  final String at;
  final String reason;

  factory PostingReversal.fromJson(Map<String, dynamic> m) => PostingReversal(
      '${m['invoice'] ?? ''}',
      '${m['agentName'] ?? ''}',
      (m['rows'] as num?)?.toInt() ?? 0,
      (m['totalPkr'] as num?) ?? 0,
      '${m['byName'] ?? m['by'] ?? ''}',
      '${m['at'] ?? ''}',
      '${m['reason'] ?? ''}');
}

/// One correction to a posted entry: who, when, what changed, and the
/// account and amount before and after.
class PostingEdit {
  const PostingEdit({
    required this.by,
    required this.at,
    required this.reason,
    required this.changed,
    required this.fromAgent,
    required this.toAgent,
    required this.fromAmountPkr,
    required this.toAmountPkr,
    required this.fromInvoice,
    required this.toInvoice,
  });
  final String by;
  final String at;
  final String reason;
  final List<String> changed;
  final String fromAgent;
  final String toAgent;
  final num fromAmountPkr;
  final num toAmountPkr;
  final String fromInvoice;
  final String toInvoice;

  factory PostingEdit.fromJson(Map<String, dynamic> m) => PostingEdit(
        by: '${m['by'] ?? ''}',
        at: '${m['at'] ?? ''}',
        reason: '${m['reason'] ?? ''}',
        changed: [for (final e in (m['changed'] as List? ?? const [])) '$e'],
        fromAgent: '${m['fromAgent'] ?? ''}',
        toAgent: '${m['toAgent'] ?? ''}',
        fromAmountPkr: (m['fromAmountPkr'] as num?) ?? 0,
        toAmountPkr: (m['toAmountPkr'] as num?) ?? 0,
        fromInvoice: '${m['fromInvoice'] ?? ''}',
        toInvoice: '${m['toInvoice'] ?? ''}',
      );
}

class PostingBatch {
  const PostingBatch(this.source, this.by, this.at, this.total, this.valid,
      this.invalid, this.duplicates);
  final String source;
  final String by;
  final String at;
  final num total;
  final int valid;
  final int invalid;
  final int duplicates;
}

class PostingBoard {
  const PostingBoard({
    required this.service,
    required this.fields,
    required this.template,
    required this.rows,
    required this.agents,
    required this.batches,
    required this.services,
    required this.canImport,
    required this.canPost,
    this.canDelete = false,
    this.ceoAmounts = false,
    this.reversals = const [],
    this.vendors = const [],
    this.customers = const [],
  });

  /// Delete (owner, 22 Dec): only the CEO removes traveller rows from
  /// the Posting Center; everyone else can only set a row aside.
  final bool canDelete;

  /// CEO ticket import: cost/selling/refund amounts (owner, 25 Dec).
  final bool ceoAmounts;

  /// Direct customers (B2C / cash sale); empty for a login that may
  /// not post.
  final List<PostingAgent> customers;

  /// Vendors to cost against; empty for a login that may not post.
  final List<PostingAgent> vendors;
  final List<PostingReversal> reversals;
  final String service;
  final List<PostingField> fields;
  final List<List<String>> template;
  final List<PostingRow> rows;
  final List<PostingAgent> agents;
  final List<PostingBatch> batches;
  final List<String> services;
  final bool canImport;
  final bool canPost;

  /// The same sheet for a login that imports and allocates and leaves the
  /// posting to Accounts, whatever the server would let it do: nothing to
  /// post, to reverse or to cost.
  PostingBoard get withoutPosting => PostingBoard(
      service: service,
      fields: fields,
      template: template,
      rows: rows,
      agents: agents,
      batches: batches,
      services: services,
      canImport: canImport,
      canPost: false,
      canDelete: canDelete,
      ceoAmounts: ceoAmounts,
      reversals: reversals,
      customers: customers);
}

/// One row of a checked sheet, before it is stored.
class PreviewRow {
  const PreviewRow(this.line, this.fields, this.errors, this.already,
      this.agentName);
  final int line;
  final Map<String, dynamic> fields;
  final List<String> errors;
  final String already;
  final String agentName;
}

class ImportResult {
  const ImportResult(this.total, this.valid, this.invalid, this.duplicates,
      this.rows);
  final num total;
  final int valid;
  final int invalid;
  final int duplicates;
  final List<PreviewRow> rows;
}

class PostingDone {
  const PostingDone(this.ref, this.invoice, this.agent, this.rows,
      this.totalPkr);
  final String ref;
  final String invoice;
  final String agent;
  final int rows;
  final num totalPkr;
}

/// What one press of Post did: what posted, what was already posted,
/// what was held back and why, and what failed on the server.
class PostingOutcome {
  const PostingOutcome(
      {required this.postings,
      required this.already,
      this.blocked = const [],
      this.failed = const []});
  final List<PostingDone> postings;
  final int already;
  final List<({String name, String reason})> blocked;
  final List<String> failed;
}

/// Counts of imported rows, for one service or for all of them.
class PostingCount {
  const PostingCount(
      {this.total = 0,
      this.posted = 0,
      this.unposted = 0,
      this.ready = 0,
      this.incomplete = 0,
      this.noAgent = 0,
      this.noRate = 0,
      this.noVendor = 0,
      this.noCost,
      this.invalid = 0,
      this.failed = 0});
  final num total, posted, unposted, ready, incomplete;

  /// [noVendor]: unposted rows with no vendor chosen (the "Vendor not
  /// entered" badge).
  final int noAgent, noRate, noVendor, invalid, failed;

  /// Unposted rows with no cost amount, vendor chosen or not; null when
  /// the server is older and does not count them.
  final int? noCost;

  factory PostingCount.fromJson(Object? v) {
    final m = v is Map ? v : const {};
    int i(String k) => (m[k] as num?)?.toInt() ?? 0;
    final noCost = m['noCost'];
    return PostingCount(
        total: i('total'),
        posted: i('posted'),
        unposted: i('unposted'),
        ready: i('ready'),
        incomplete: i('incomplete'),
        noAgent: i('noAgent'),
        noRate: i('noRate'),
        noVendor: i('noVendor'),
        noCost: noCost is num ? noCost.toInt() : null,
        invalid: i('invalid'),
        failed: i('failed'));
  }
}

class PostingSummary {
  const PostingSummary(
      {required this.all, required this.services, required this.labels});
  final PostingCount all;
  final Map<String, PostingCount> services;
  final Map<String, String> labels;
}

/// Live counters for dashboards; refreshed by invalidating.
final postingSummaryProvider = FutureProvider.autoDispose<PostingSummary>(
    (ref) => ref.watch(servicePostingApiProvider).summary());

class PostingFailure implements Exception {
  const PostingFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// One posted row whose line is no longer on its invoice (or whose
/// invoice is cancelled): stuck "Posted" to an account that no longer
/// holds it, until Accounts approves putting it back to Unposted.
class StuckRow {
  const StuckRow({
    required this.id,
    required this.name,
    required this.passport,
    required this.agentName,
    required this.amountPkr,
    required this.invoice,
    required this.paidPkr,
    required this.reason,
    this.invoiceStatus = '',
    this.reasonCode = '',
  });
  final String id, name, passport, agentName, invoice, reason;
  final String invoiceStatus, reasonCode;
  final num amountPkr, paidPkr;

  factory StuckRow.fromJson(Map<String, dynamic> m) => StuckRow(
        id: '${m['id'] ?? ''}',
        name: '${m['name'] ?? ''}',
        passport: '${m['passport'] ?? ''}',
        agentName: '${m['agentName'] ?? ''}',
        amountPkr: (m['amountPkr'] as num?) ?? 0,
        invoice: '${m['invoice'] ?? ''}',
        paidPkr: (m['paidPkr'] as num?) ?? 0,
        reason: '${m['reason'] ?? ''}',
        invoiceStatus: '${m['invoiceStatus'] ?? ''}',
        reasonCode: '${m['reasonCode'] ?? ''}',
      );
}

abstract class ServicePostingApi {
  Future<PostingBoard> board(String service);
  Future<ImportResult> import(String service, String source,
      List<List<String>> table,
      {required bool dryRun});
  Future<List<String>> update(String id, Map<String, String> fields);
  Future<({int done, int skipped})> allocate(List<String> ids, String agentId,
      {bool reject = false});

  /// Delete (owner, 22 Dec): removes the rows for good from the Posting
  /// Center (the server keeps a copy in its bin). CEO only. Posted rows
  /// are never removed: [posted] counts those among [ids] that stayed.
  Future<({int done, int skipped, int posted})> delete(List<String> ids);
  Future<PostingOutcome> post(List<String> ids,
      {String agentId = '',
      Map<String, num> rates = const {},
      Map<String, ({String vendorId, num costPkr})> costs = const {},
      Map<String, PostingFx> rateFx = const {},
      Map<String, PostingFx> costFx = const {},
      String departure = '',
      String returnDate = '',
      String description = ''});

  /// The Unposted Entries Center's counters.
  Future<PostingSummary> summary();

  /// Reverses the whole posting of [invoice]; returns the rows put back.
  Future<int> reverse(String invoice, String reason);

  /// Corrects one posted entry: details, selling rate, vendor cost or
  /// the account itself. The invoice, sale voucher, vendor bill and
  /// the entry move together on the server. [cost] null with
  /// [clearCost] takes the vendor cost off; omitting both keeps it.
  Future<({String invoice, String agentName, num amountPkr, bool moved})>
      editPosted(String id,
          {required String agentId,
          required Map<String, String> fields,
          ({String vendorId, num costPkr})? cost,
          bool clearCost = false,
          String reason = ''});

  /// The reconcile preview: rows certainly stuck, and rows whose
  /// line cannot be identified for certain (check manually). Read
  /// only — nothing changes until [reconcileStuck] is approved.
  Future<({List<StuckRow> stuck, List<StuckRow> manual})> stuckRows(
      String service);

  /// Puts the approved stuck rows back to Unposted — account
  /// cleared, selling amount retained. Returns how many went back.
  Future<int> reconcileStuck(List<String> ids);

  /// Sort out one manual-check row inside the card (owner, 22 Dec):
  /// 'confirm' it is posted correctly (leaves manual check until the
  /// invoice changes) or 'unpost' it back to Unposted.
  Future<({String name, String agentName, String invoice})> manualResolve(
          String id, String action) =>
      throw const PostingFailure('Not available here.');
}

/// A price typed in another currency and the ROE it was turned at.
typedef PostingFx = ({String currency, String amount, String rate});

int _i(Object? v) => (v as num?)?.toInt() ?? 0;
num _amt(Object? v) => (v as num?) ?? 0;

class HttpServicePostingApi implements ServicePostingApi {
  const HttpServicePostingApi();

  Future<Map<String, dynamic>> _call(String path,
      {Map<String, String>? query, Object? body}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const PostingFailure('Sign in again.');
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
          .timeout(const Duration(seconds: 60));
    } catch (_) {
      noteServerUnreachable();
      throw const PostingFailure(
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
    throw PostingFailure(switch (r.statusCode) {
      401 => 'Sign in again.',
      403 when said.isNotEmpty && said != 'not authorised' => said,
      403 => 'Your login is not allowed to do this.',
      404 => 'This needs the latest server. Ask for the API to be deployed.',
      413 => 'The file is too large. Split it and upload each part.',
      400 || 409 when said.isNotEmpty => said,
      _ => 'That did not work. Try again.',
    });
  }

  @override
  Future<PostingBoard> board(String service) async {
    final m = await _call('/admin/posting/rows', query: {'service': service});
    return PostingBoard(
      service: service,
      fields: [
        for (final f in (m['fields'] as List? ?? const []))
          PostingField('${f['key']}', '${f['label']}', '${f['type']}',
              f['required'] == true,
              need: f['need'] == true),
      ],
      template: [
        for (final r in (m['template'] as List? ?? const []))
          [for (final c in r as List) '$c'],
      ],
      rows: [
        for (final r in (m['rows'] as List? ?? const []))
          PostingRow.fromJson(Map<String, dynamic>.from(r as Map)),
      ],
      agents: [
        for (final a in (m['agents'] as List? ?? const []))
          PostingAgent('${a['id']}', '${a['name']}',
              code: '${a['code'] ?? ''}'),
      ],
      customers: [
        for (final a in (m['customers'] as List? ?? const []))
          PostingAgent('${a['id']}', '${a['name']}',
              code: '${a['code'] ?? ''}'),
      ],
      batches: [
        for (final b in (m['batches'] as List? ?? const []))
          PostingBatch('${b['source'] ?? ''}', '${b['byName'] ?? b['by'] ?? ''}',
              '${b['at'] ?? ''}', _i(b['total']), _i(b['valid']),
              _i(b['invalid']), _i(b['duplicates'])),
      ],
      services: [for (final s in (m['services'] as List? ?? const [])) '$s'],
      canImport: m['canImport'] == true,
      canPost: m['canPost'] == true,
      canDelete: m['canDelete'] == true,
      ceoAmounts: m['ceoAmounts'] == true,
      vendors: [
        for (final a in (m['vendors'] as List? ?? const []))
          PostingAgent('${a['id']}', '${a['name']}',
              code: '${a['code'] ?? ''}'),
      ],
      reversals: [
        for (final x in (m['reversals'] as List? ?? const []))
          PostingReversal.fromJson(Map<String, dynamic>.from(x as Map)),
      ],
    );
  }

  @override
  Future<ImportResult> import(String service, String source,
      List<List<String>> table,
      {required bool dryRun}) async {
    final m = await _call('/admin/posting/import', body: {
      'service': service,
      'source': source,
      'table': table,
      'dryRun': dryRun,
    });
    final c = Map<String, dynamic>.from(m['count'] as Map? ?? const {});
    return ImportResult(
        _i(c['total']), _i(c['valid']), _i(c['invalid']), _i(c['duplicates']), [
      for (final r in (m['rows'] as List? ?? const []))
        PreviewRow(
            _i(r['line']),
            Map<String, dynamic>.from(r['fields'] as Map? ?? const {}),
            [for (final e in (r['errors'] as List? ?? const [])) '$e'],
            '${r['already'] ?? ''}',
            '${r['agentName'] ?? ''}'),
    ]);
  }

  @override
  Future<List<String>> update(String id, Map<String, String> fields) async {
    final m = await _call('/admin/posting/update',
        body: {'id': id, 'fields': fields});
    return [for (final e in (m['errors'] as List? ?? const [])) '$e'];
  }

  @override
  Future<({int done, int skipped})> allocate(List<String> ids, String agentId,
      {bool reject = false}) async {
    final m = await _call('/admin/posting/allocate',
        body: {'ids': ids, 'agentId': agentId, if (reject) 'reject': true});
    return (done: _i(m['done']), skipped: _i(m['skipped']));
  }

  @override
  Future<({int done, int skipped, int posted})> delete(
      List<String> ids) async {
    final m = await _call('/admin/posting/delete', body: {'ids': ids});
    return (
      done: _i(m['done']),
      skipped: _i(m['skipped']),
      posted: _i(m['posted'])
    );
  }

  @override
  Future<PostingOutcome> post(List<String> ids,
      {String agentId = '',
      Map<String, num> rates = const {},
      Map<String, ({String vendorId, num costPkr})> costs = const {},
      Map<String, PostingFx> rateFx = const {},
      Map<String, PostingFx> costFx = const {},
      String departure = '',
      String returnDate = '',
      String description = ''}) async {
    Map<String, Object> fx(Map<String, PostingFx> m) => {
          for (final e in m.entries)
            e.key: {
              'currency': e.value.currency,
              'amount': e.value.amount,
              'rate': e.value.rate,
            },
        };
    final m = await _call('/admin/posting/post', body: {
      'ids': ids,
      if (rateFx.isNotEmpty || costFx.isNotEmpty)
        'fx': {'rates': fx(rateFx), 'costs': fx(costFx)},
      if (departure.isNotEmpty || returnDate.isNotEmpty)
        'travel': {'departure': departure, 'return': returnDate},
      if (description.trim().isNotEmpty)
        'description': description.trim(),
      if (agentId.isNotEmpty) 'agentId': agentId,
      if (rates.isNotEmpty) 'rates': rates,
      if (costs.isNotEmpty)
        'costs': {
          for (final e in costs.entries)
            e.key: {'vendorId': e.value.vendorId, 'costPkr': e.value.costPkr},
        },
    });
    return PostingOutcome(
      postings: [
        for (final p in (m['postings'] as List? ?? const []))
          PostingDone('${p['ref']}', '${p['invoice']}', '${p['agent']}',
              _i(p['rows']), _amt(p['totalPkr'])),
      ],
      already: _i(m['already']),
      blocked: [
        for (final b in (m['blocked'] as List? ?? const []))
          (name: '${b['name'] ?? ''}', reason: '${b['reason'] ?? ''}'),
      ],
      failed: [
        for (final b in (m['failed'] as List? ?? const [])) '${b['reason']}',
      ],
    );
  }

  @override
  Future<PostingSummary> summary() async {
    final m = await _call('/admin/posting/summary');
    final labels = Map<String, dynamic>.from(m['labels'] as Map? ?? const {});
    final services =
        Map<String, dynamic>.from(m['services'] as Map? ?? const {});
    return PostingSummary(
      all: PostingCount.fromJson(m['all']),
      services: {
        for (final k in labels.keys)
          k: PostingCount.fromJson(services[k]),
      },
      labels: {for (final e in labels.entries) e.key: '${e.value}'},
    );
  }

  @override
  Future<int> reverse(String invoice, String reason) async {
    final m = await _call('/admin/posting/reverse',
        body: {'invoice': invoice, 'reason': reason});
    return _i(m['rows']);
  }

  @override
  Future<({String invoice, String agentName, num amountPkr, bool moved})>
      editPosted(String id,
          {required String agentId,
          required Map<String, String> fields,
          ({String vendorId, num costPkr})? cost,
          bool clearCost = false,
          String reason = ''}) async {
    final m = await _call('/admin/posting/edit-posted', body: {
      'id': id,
      'agentId': agentId,
      'fields': fields,
      if (clearCost)
        'cost': null
      else if (cost != null)
        'cost': {'vendorId': cost.vendorId, 'costPkr': cost.costPkr},
      if (reason.isNotEmpty) 'reason': reason,
    });
    return (
      invoice: '${m['invoice'] ?? ''}',
      agentName: '${m['agentName'] ?? ''}',
      amountPkr: _amt(m['amountPkr']),
      moved: m['moved'] == true,
    );
  }

  @override
  Future<({List<StuckRow> stuck, List<StuckRow> manual})> stuckRows(
      String service) async {
    final m = await _call('/admin/posting/stuck-rows',
        query: {'service': service});
    List<StuckRow> rows(String key) => [
          for (final r in (m[key] as List? ?? const []))
            StuckRow.fromJson(Map<String, dynamic>.from(r as Map)),
        ];
    return (stuck: rows('stuck'), manual: rows('manual'));
  }

  @override
  Future<int> reconcileStuck(List<String> ids) async {
    final m = await _call('/admin/posting/reconcile', body: {'ids': ids});
    return _i(m['unposted']);
  }

  @override
  Future<({String name, String agentName, String invoice})> manualResolve(
      String id, String action) async {
    final m = await _call('/admin/posting/manual-resolve',
        body: {'id': id, 'action': action});
    return (
      name: '${m['name'] ?? ''}',
      agentName: '${m['agentName'] ?? ''}',
      invoice: '${m['invoice'] ?? ''}',
    );
  }
}

final servicePostingApiProvider =
    Provider<ServicePostingApi>((ref) => const HttpServicePostingApi());
