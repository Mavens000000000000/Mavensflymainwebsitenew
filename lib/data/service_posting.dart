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

import '../core/utils/format.dart' show money2;
import 'api_base.dart';
import 'models/cms_models.dart' show InvoiceItem;
import 'traveller_lists.dart' show serviceKeyOf;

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

/// One register record an invoice takes: the record, the service it is
/// taken for and what the invoice bills for it.
typedef LinkLine = ({String ref, String serviceKey, num amountPkr});

/// The records [items] bill, each once per service, with its amount:
/// a line billing several travellers is shared equally among them, and
/// a record on several lines of one service gets the sum. A line whose
/// words name no service is taken for [serviceKey], the invoice's own.
/// [serviceOf]: the service of each line when the screen knows it (Add
/// entry's service type), not read from its words.
List<LinkLine> linkLinesOf(List<InvoiceItem> items,
    {String serviceKey = '', String Function(int line)? serviceOf}) {
  final sums = <(String, String), num>{};
  for (final (n, i) in items.indexed) {
    final refs = i.travellerRefs;
    if (refs.isEmpty) continue;
    var key = serviceOf?.call(n) ?? serviceKeyOf(i.heading);
    if (key == 'other' && serviceKey.isNotEmpty) key = serviceKey;
    final share = money2(i.totalPkr / refs.length);
    for (final r in refs) {
      sums.update((r, key), (v) => money2(v + share), ifAbsent: () => share);
    }
  }
  return [
    for (final e in sums.entries)
      (ref: e.key.$1, serviceKey: e.key.$2, amountPkr: e.value),
  ];
}

/// Makes the records of [lines] (or, from older callers, [ids]) the
/// imported travellers of invoice [number]; any it held before and no
/// longer lists are freed. Throws when one was taken by another invoice
/// in the meantime, naming the traveller, the invoice and its party.
Future<void> linkInvoiceTravellers({
  required String number,
  List<String> ids = const [],
  List<LinkLine> lines = const [],
  required String partyType,
  String agentId = '',
  String agentName = '',
  String customerName = '',
  String service = '',
  Map<String, num> amounts = const {},

  /// Held for an invoice waiting for discount approval, not yet saved.
  bool reserve = false,

  /// The booking the invoice is raised from: its own travellers are
  /// taken over from it (owner decision D3).
  String booking = '',

  /// Accounts letting one person stand on a second live invoice for the
  /// same service, and why (owner decision D1); kept on the link.
  String allowReason = '',
}) =>
    const HttpServicePostingApi()._call('/admin/posting/link-invoice',
        body: linkInvoiceBody(
            number: number,
            ids: ids,
            lines: lines,
            partyType: partyType,
            agentId: agentId,
            agentName: agentName,
            customerName: customerName,
            service: service,
            amounts: amounts,
            reserve: reserve,
            booking: booking,
            allowReason: allowReason));

/// The call that links an invoice's travellers: [linkInvoiceTravellers],
/// or a stand-in a test gives a screen.
typedef TravellerLinkCall = Future<void> Function({
  required String number,
  List<String> ids,
  List<LinkLine> lines,
  required String partyType,
  String agentId,
  String agentName,
  String customerName,
  String service,
  Map<String, num> amounts,
  bool reserve,
  String booking,
  String allowReason,
});

/// What [linkInvoiceTravellers] sends. A server from before lines could
/// bill several travellers reads `ids` and `amounts`: both are sent with
/// `lines`, the amounts summed per record so no line's total is lost.
Map<String, dynamic> linkInvoiceBody({
  required String number,
  List<String> ids = const [],
  List<LinkLine> lines = const [],
  required String partyType,
  String agentId = '',
  String agentName = '',
  String customerName = '',
  String service = '',
  Map<String, num> amounts = const {},
  bool reserve = false,
  String booking = '',
  String allowReason = '',
}) {
  final perRef = <String, num>{};
  if (lines.isEmpty) {
    perRef.addAll(amounts);
  } else {
    for (final l in lines) {
      perRef.update(l.ref, (v) => money2(v + l.amountPkr),
          ifAbsent: () => l.amountPkr);
    }
  }
  return {
    'number': number,
    'kind': reserve ? 'draft' : 'invoice',
    'ids': lines.isEmpty ? ids : perRef.keys.toList(),
    'lines': [
      for (final l in lines)
        {'ref': l.ref, 'serviceKey': l.serviceKey, 'amountPkr': l.amountPkr},
    ],
    'partyType': partyType,
    'agentId': agentId,
    'agentName': agentName,
    'customerName': customerName,
    'service': service,
    'amounts': perRef,
    if (booking.isNotEmpty) 'booking': booking,
    if (allowReason.trim().isNotEmpty) 'allowReason': allowReason.trim(),
  };
}

/// Frees every traveller a cancelled or deleted invoice still holds,
/// with [reason] kept on each. Answers how many were freed. The server
/// refuses an invoice posted from Posting Center: that one is reversed
/// there (owner decision D4).
Future<int> releaseInvoiceTravellers(
    {required String number, String reason = ''}) async {
  final m = await const HttpServicePostingApi()._call(
      '/admin/posting/release-invoice',
      body: {'number': number, 'reason': reason});
  return (m['freed'] as num?)?.toInt() ?? 0;
}

/// Called right after an invoice is cancelled or deleted: its travellers
/// are freed at once. Best effort: a failure leaves them to the
/// server's own sweep and never undoes the cancel. [release] is the
/// call itself, replaced in tests.
Future<void> afterInvoiceGone(String number,
    {required String reason,
    Future<int> Function({required String number, String reason})?
        release}) async {
  if (number.trim().isEmpty) return;
  try {
    await (release ?? invoiceTravellerRelease)(number: number, reason: reason);
  } catch (_) {}
}

/// The release call [afterInvoiceGone] makes; a test puts a fake here.
Future<int> Function({required String number, String reason})
    invoiceTravellerRelease = releaseInvoiceTravellers;

/// Owner decision D4: an invoice posted from Posting Center (it carries
/// the posting's own MF-PST reference) is corrected only by the reversal
/// there, which voids its sale and frees its travellers. Cancel and
/// Delete in Invoices & Receipts refuse it with this.
class PostedFromPostingCenter implements Exception {
  const PostedFromPostingCenter(this.number, this.ref);
  final String number;
  final String ref;

  String get message =>
      '$number was posted from Posting Center ($ref). Reverse it there '
      '(Posting Center › Reverse posting): its sale is voided and its '
      'travellers are freed. Nothing was changed here.';

  @override
  String toString() => message;
}

/// The Posting Center reference an invoice document carries ([data] as
/// stored); '' for an invoice made in the editor.
String postingCenterRefOf(Map<String, dynamic>? data) =>
    '${data?['postingRef'] ?? ''}'.trim();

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
    this.reasons = const [],
    this.missing = const [],
    this.postError = '',
    this.costVendorId = '',
    this.costVendor = '',
    this.costPkr = 0,
    this.importedBy = '',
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

  bool get failed => state != 'imported';
  bool get posted => invoice.isNotEmpty;
  bool get ready => !failed && !posted && block.isEmpty;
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
      reversals: [
        for (final x in (m['reversals'] as List? ?? const []))
          PostingReversal.fromJson(Map<String, dynamic>.from(x as Map)),
      ],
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
    this.reversals = const [],
    this.vendors = const [],
    this.customers = const [],
  });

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
  const PostingFailure(this.message, {this.status = 0, this.taken = const []});
  final String message;

  /// The server's answer (0 when it was not reached) and, for a 409 of
  /// the travellers' link, who is held and where.
  final int status;
  final List<Map<String, dynamic>> taken;

  /// A refusal Accounts may lift with a reason (owner decision D1): each
  /// traveller named is held for the same service through another record
  /// of theirs, through a saved-list entry, or is twice on this invoice.
  /// A sheet row another invoice holds, or a record gone, never is.
  bool get allowable =>
      status == 409 &&
      taken.isNotEmpty &&
      taken.every((t) =>
          t['samePerson'] == true ||
          ('${t['id'] ?? ''}'.startsWith('list:') &&
              ('${t['invoice'] ?? ''}'.isNotEmpty ||
                  '${t['booking'] ?? ''}'.isNotEmpty)));

  @override
  String toString() => message;
}

abstract class ServicePostingApi {
  Future<PostingBoard> board(String service);
  Future<ImportResult> import(String service, String source,
      List<List<String>> table,
      {required bool dryRun});
  Future<List<String>> update(String id, Map<String, String> fields);
  Future<({int done, int skipped})> allocate(List<String> ids, String agentId,
      {bool reject = false});
  Future<PostingOutcome> post(List<String> ids,
      {String agentId = '',
      Map<String, num> rates = const {},
      Map<String, ({String vendorId, num costPkr})> costs = const {},
      Map<String, PostingFx> rateFx = const {},
      Map<String, PostingFx> costFx = const {},
      String departure = '',
      String returnDate = ''});

  /// The Unposted Entries Center's counters.
  Future<PostingSummary> summary();

  /// Reverses the whole posting of [invoice]; returns the rows put back.
  Future<int> reverse(String invoice, String reason);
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
    throw PostingFailure(
        switch (r.statusCode) {
          401 => 'Sign in again.',
          403 when said.isNotEmpty && said != 'not authorised' => said,
          403 => 'Your login is not allowed to do this.',
          404 => 'This needs the latest server. Ask for the API to be deployed.',
          413 => 'The file is too large. Split it and upload each part.',
          400 || 409 when said.isNotEmpty => said,
          _ => 'That did not work. Try again.',
        },
        status: r.statusCode,
        taken: [
          for (final t in (map['taken'] as List? ?? const []))
            if (t is Map) Map<String, dynamic>.from(t),
        ]);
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
  Future<PostingOutcome> post(List<String> ids,
      {String agentId = '',
      Map<String, num> rates = const {},
      Map<String, ({String vendorId, num costPkr})> costs = const {},
      Map<String, PostingFx> rateFx = const {},
      Map<String, PostingFx> costFx = const {},
      String departure = '',
      String returnDate = ''}) async {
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
}

final servicePostingApiProvider =
    Provider<ServicePostingApi>((ref) => const HttpServicePostingApi());
