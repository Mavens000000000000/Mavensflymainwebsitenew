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
import 'fx_api.dart' show fxRateText;
import 'hotel_pricing.dart' show HotelPrice, HotelPricing;
import 'pricing_basis.dart' show nightsOf;
import 'visa_travel.dart' show TravelSeen, travelSeenJson, ymdDate;

export 'visa_travel.dart' show TravelSeen;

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

/// The columns of a service's lists, as the server names them: [table]
/// for the main list and the check of a sheet, [wide] for View More,
/// [line] for a row's second line in the posting window. Empty from a
/// server that does not send them yet.
///
/// They are not the template's: a longer template must not make a longer
/// table. `nights` is one of them for a hotel, and is no field (nobody
/// types it), so it is not in [PostingBoard.fields].
class PostingColumns {
  const PostingColumns(
      {this.table = const [], this.wide = const [], this.line = const []});

  factory PostingColumns.fromJson(Object? v) {
    final m = v is Map ? v : const {};
    return PostingColumns(
        table: listOf(m['table']),
        wide: listOf(m['wide']),
        line: listOf(m['line']));
  }

  static List<PostingField> listOf(Object? v) => [
        for (final c in (v is List ? v : const []))
          if (c is Map && '${c['key'] ?? ''}'.isNotEmpty)
            PostingField('${c['key']}', '${c['label'] ?? c['key']}',
                '${c['type'] ?? 'text'}', false),
      ];

  final List<PostingField> table, wide, line;
}

/// The nights of a hotel stay in the [fields] of a row: check-out less
/// check-in. The server keeps the same number on the row
/// (`fields.nights`); it is worked out from the two dates here, so it can
/// never stand beside dates it does not belong to. Null when a date is
/// missing or is none, when they are the wrong way round (an error of the
/// row, not a stay of 0 nights), and for a row that is no hotel stay.
int? stayNights(Map<String, dynamic> fields) {
  final from = ymdDate('${fields['checkIn'] ?? ''}');
  final to = ymdDate('${fields['checkOut'] ?? ''}');
  return from == null || to == null || to.isBefore(from)
      ? null
      : nightsOf(from, to);
}

/// "4 nights", "1 night".
String nightsWords(int n) => '$n night${n == 1 ? '' : 's'}';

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
    this.linkCheck = '',
    this.linkInvoice = '',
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
        linkCheck: '${m['linkCheck'] ?? ''}',
        linkInvoice: '${m['linkInvoice'] ?? ''}',
      );

  final String id, source, service, serviceLabel, name, passport, nationality;
  final String type, batch, importedAt, account, status, note, title;
  final num salePkr;
  final List<({String label, String value})> details;

  /// The name is on an invoice already, [linkInvoice], and nothing but a
  /// person can tell whether it is the same traveller: the whole sentence
  /// about it, '' when there is nothing to ask.
  final String linkCheck;
  final String linkInvoice;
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

  /// Those of [ids] that a person said are not the one of the same name on
  /// another invoice ([ImportedTraveller.linkCheck]).
  Iterable<String> different = const [],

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
      if (different.isNotEmpty) 'different': [...different],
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
    this.notes = const [],
    this.costBill = '',
    this.postError = '',
    this.costVendorId = '',
    this.costVendor = '',
    this.costPkr = 0,
    this.costFx,
    this.costPricing,
    this.importedBy = '',
    this.travelDeparture = '',
    this.travelReturn = '',
    this.travelReturned = '',
    this.description = '',
    this.pricedAt,
    this.pricing,
    this.linkCheck = '',
    this.history = const [],
    this.unread = const {},
  });

  /// What the sheet says where a whole number belongs, by field: "2 rooms"
  /// for `rooms`. The count is 0 until somebody types one; for the rooms of
  /// a stay the row waits for that.
  final Map<String, String> unread;

  /// What people said about it, oldest first: "A different booking from
  /// row 4 of visa-dec.xlsx (…)", with who and when.
  final List<({String at, String by, String words})> history;

  /// Every reason it is not posted yet, as the badges word them.
  final List<String> reasons;

  /// Details still empty (nationality, passport expiry…). A reminder:
  /// posting does not wait on them.
  final List<String> missing;

  /// What the sheet said and the import could not take, in whole
  /// sentences (`Guests "2 adults" not read; fill in later.`). Shown in
  /// amber; never a reason to hold the row back.
  final List<String> notes;

  /// A hotel row's price and its vendor cost with their sums, in the
  /// server's words ("SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77 =
  /// PKR 289,520"); the rate alone while its rooms or guests are missing.
  /// '' when there is none, or when it does not come to the row's rupees
  /// any more.
  String get saleWords => pricing?.wordsOf(salePkr) ?? '';
  String get costWords => costPricing?.wordsOf(costPkr) ?? '';

  /// The vendor bill the posting raised, '' for none.
  final String costBill;

  /// Why the last posting attempt failed on the server; '' when none.
  final String postError;
  final String costVendorId;
  final String costVendor;
  final num costPkr;

  /// The price in another currency the vendor cost comes from; null when
  /// it was entered in rupees.
  final PostingFx? costFx;

  /// How the cost of a hotel stay is worked out (per room per night, SAR
  /// 400 at 77…); null when it is a plain amount.
  final HotelPricing? costPricing;
  final String importedBy;

  /// Travelling dates as Visa Travel Tracking reads them.
  final String travelDeparture;
  final String travelReturn;

  /// The day the passenger was confirmed back; '' until then.
  final String travelReturned;

  /// Extra information written at posting, shown on the invoice. On an
  /// entry that came back Unposted: what the old invoice said, for the
  /// next one.
  final String description;

  /// The price in another currency the selling rate comes from; null
  /// when it was priced in rupees.
  final PostingFx? pricedAt;

  /// The same for the selling rate of a hotel stay ([costPricing]). Null
  /// also from a server that does not send it yet.
  final HotelPricing? pricing;

  /// Why a person has to look at it before it is posted: a traveller of
  /// the same name is on an invoice already. '' for nothing.
  final String linkCheck;
  bool get hasTravelDeparture => shown('travelDate').isNotEmpty;
  bool get hasTravelReturn => shown('returnDate').isNotEmpty;

  /// Either date missing: tracking cannot count the visa whole, so
  /// the row carries the big red alert (owner, 21 Dec). Not once the
  /// passenger is back: there is nothing left to count.
  bool get missingTravelDates =>
      travelReturned.isEmpty && (!hasTravelDeparture || !hasTravelReturn);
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

  /// Set aside by hand: kept, and not posted while it is.
  bool get setAside => state == 'rejected';
  bool get posted => invoice.isNotEmpty;

  /// Added on its invoice in Invoices & Receipts, not posted from here:
  /// its account, rate and details are changed there, and it is taken off
  /// there. The server refuses both for such a row.
  bool get viaInvoice =>
      posted && postingRef.startsWith('Posted via invoice');

  /// What brought it back to Unposted, null when nothing did. Only the
  /// last thing that happened to it counts: one that came back, was posted
  /// again and then reversed by hand did not come back by itself.
  PostingReversal? get wentBack {
    final last = reversals.lastOrNull;
    return last != null && last.reason.contains('back to Unposted')
        ? last
        : null;
  }

  /// Taken off its invoice or account, so it came back Unposted by
  /// itself, or [putBack] there, and waits for the right account. Not one
  /// set aside since.
  bool get cameBack => !posted && !setAside && wentBack != null;

  /// Put back by a person in the manual-check card.
  bool get putBack =>
      cameBack && wentBack!.reason.startsWith('Sorted out by ');
  bool get ready => !failed && !posted && block.isEmpty;
  num get salePkr => (fields['salePkr'] as num?) ?? 0;
  String text(String key) => '${fields[key] ?? ''}';

  /// What the list and the windows show for [key]: its [text], for a
  /// visa's two dates the ones tracking reads, wherever they were typed,
  /// and for a hotel's nights what its two dates come to. A count nobody
  /// wrote is stored as 0; that is a blank, not a fact.
  String shown(String key) => switch (key) {
        'travelDate' when travelDeparture.isNotEmpty => travelDeparture,
        'returnDate' when travelReturn.isNotEmpty => travelReturn,
        'nights' when isStay => '${nights ?? ''}',
        'salePkr' => text(key),
        _ => fields[key] == 0 ? '' : text(key),
      };

  /// The [notes] that still ask for something: one about a value of
  /// [fields] that was not read or not taken is done once somebody
  /// filled it in, one about a hotel's nights once both dates are there.
  List<String> openNotes(List<PostingField> fields) => [
        for (final n in notes)
          if (isStay && n.startsWith('Nights ')
              ? nights == null
              : !n.contains(RegExp('not (read|taken)')) ||
                  !fields.any((f) => f.key == 'salePkr'
                      ? n.startsWith('Sale ') && salePkr > 0
                      : n.startsWith('${f.label} ') &&
                          shown(f.key).isNotEmpty))
            n,
      ];

  /// A hotel row: it has a check-in and a check-out. The nights of an
  /// Umrah package are typed.
  bool get isStay =>
      fields.containsKey('checkIn') || fields.containsKey('checkOut');
  int? get nights => stayNights(fields);

  /// This row as a save just left it, to show until the list is read
  /// again. A sum is kept only beside the facts and the amount it was
  /// worked out for: a save that changes them says the new one.
  PostingRow saved({
    Map<String, dynamic> fields = const {},
    String? state,
    List<String>? errors,
    String? agentId,
    String? agentName,
    String? invoice,
    TravelSeen? dates,
    ({PostingFx? fx})? pricedAt,
    String? description,
    ({String vendorId, String vendor, num pkr, PostingFx? fx})? cost,
    ({HotelPricing? sum})? pricing,
    ({HotelPricing? sum})? costPricing,
  }) =>
      PostingRow(
        id: id,
        line: line,
        fields: {
          ...this.fields,
          ...fields,
          if (dates != null) ...{
            'travelDate': dates.departure,
            'returnDate': dates.returnDate,
          },
        },
        // One that passed its checks has none any more.
        errors: errors ?? (state == 'imported' ? const [] : this.errors),
        state: state ?? this.state,
        agentId: agentId ?? this.agentId,
        agentName: agentName ?? this.agentName,
        importedAt: importedAt,
        source: source,
        postingRef: postingRef,
        invoice: invoice ?? this.invoice,
        postedBy: postedBy,
        postedAt: postedAt,
        paidPkr: paidPkr,
        importStatus: importStatus,
        allocation: allocation,
        posting: posting,
        payment: payment,
        block: block,
        reversals: reversals,
        edits: edits,
        invoiceTotalPkr: invoiceTotalPkr,
        allocatedBy: allocatedBy,
        allocatedAt: allocatedAt,
        reasons: reasons,
        missing: missing,
        notes: notes,
        costBill: cost == null ? costBill : '',
        postError: postError,
        costVendorId: cost?.vendorId ?? costVendorId,
        costVendor: cost?.vendor ?? costVendor,
        costPkr: cost?.pkr ?? costPkr,
        costFx: cost == null ? costFx : cost.fx,
        costPricing: costPricing != null
            ? costPricing.sum
            : cost == null && fields.isEmpty
                ? this.costPricing
                : null,
        importedBy: importedBy,
        travelDeparture: dates?.departure ?? travelDeparture,
        travelReturn: dates?.returnDate ?? travelReturn,
        travelReturned: travelReturned,
        description: description ?? this.description,
        pricedAt: pricedAt == null ? this.pricedAt : pricedAt.fx,
        pricing: pricing != null
            ? pricing.sum
            : pricedAt == null && fields.isEmpty
                ? this.pricing
                : null,
        linkCheck: linkCheck,
        history: history,
        // A number was typed for it: what the sheet said is done with.
        unread: {
          for (final e in unread.entries)
            if ((num.tryParse('${fields[e.key] ?? ''}') ?? 0) <= 0)
              e.key: e.value,
        },
      );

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
      description: '${p['description'] ?? m['description'] ?? ''}',
      pricedAt: _fxOf(m['pricedAt']),
      pricing: HotelPricing.fromJson(m['pricing']),
      linkCheck: '${m['linkCheck'] ?? ''}',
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
      notes: [for (final e in (m['notes'] as List? ?? const [])) '$e'],
      costBill: m['cost'] is Map ? '${m['cost']['bill'] ?? ''}' : '',
      postError: '${m['postError'] ?? ''}',
      costVendorId: m['cost'] is Map ? '${m['cost']['vendorId'] ?? ''}' : '',
      costVendor: m['cost'] is Map ? '${m['cost']['vendorName'] ?? ''}' : '',
      costPkr: m['cost'] is Map
          ? (m['cost']['costPkr'] as num?) ?? 0
          : 0,
      costFx: m['cost'] is Map ? _fxOf(m['cost']['fx']) : null,
      costPricing: m['cost'] is Map
          ? HotelPricing.fromJson(m['cost']['pricing'])
          : null,
      importedBy: '${m['importedBy'] ?? ''}',
      travelDeparture: m['travel'] is Map
          ? '${m['travel']['departure'] ?? ''}'
          : '',
      travelReturn:
          m['travel'] is Map ? '${m['travel']['return'] ?? ''}' : '',
      travelReturned:
          m['travel'] is Map ? '${m['travel']['returned'] ?? ''}' : '',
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
      history: [
        for (final x in (m['history'] is List ? m['history'] as List : const []))
          if (x is Map)
            (
              at: '${x['at'] ?? ''}',
              by: '${x['by'] ?? ''}',
              words: '${x['words'] ?? ''}',
            ),
      ],
      unread: {
        if (m['unread'] case final Map all)
          for (final e in all.entries) '${e.key}': '${e.value}',
      },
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
      this.invalid, this.duplicates,
      {this.id = '', this.asked = 0});

  /// Among [duplicates]: rows that were not stored, because nobody said
  /// whether they are new. 0 from a server that does not tell them apart.
  final int asked;

  /// The number of the import (B…), as the activity list names it.
  final String id;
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
    this.canSetDates = false,
    this.canDelete = false,
    this.canFullImport = false,
    this.reversals = const [],
    this.vendors = const [],
    this.customers = const [],
    this.columns = const PostingColumns(),
  });

  /// What the lists of this service show.
  final PostingColumns columns;

  /// Delete (owner, 22 Dec): only the CEO removes traveller rows from
  /// the Posting Center; everyone else can only set a row aside.
  final bool canDelete;

  /// The Full detail import, every service from one file: the CEO alone.
  final bool canFullImport;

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

  /// May set a posted visa's travelling dates, if nothing else on it.
  final bool canSetDates;

  /// This list with each of [now] in the place of the row it was.
  PostingBoard withRows(List<PostingRow> now) => PostingBoard(
        service: service,
        fields: fields,
        template: template,
        rows: [
          if ({for (final r in now) r.id: r} case final by)
            for (final r in rows) by[r.id] ?? r,
        ],
        agents: agents,
        batches: batches,
        canFullImport: canFullImport,
        services: services,
        canImport: canImport,
        canPost: canPost,
        canSetDates: canSetDates,
        canDelete: canDelete,
        reversals: reversals,
        vendors: vendors,
        customers: customers,
        columns: columns,
      );

  /// The same sheet for a login that imports and allocates and leaves the
  /// posting to Accounts, whatever the server would let it do: nothing to
  /// post, to reverse or to cost, and no import that posts. The travelling
  /// dates of a posted visa stay his to set, where the server lets him.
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
        canSetDates: canSetDates,
        canDelete: canDelete,
        reversals: reversals,
        customers: customers,
        columns: columns,
      );
}

/// One row of a checked sheet, before it is stored.
class PreviewRow {
  const PreviewRow(this.line, this.fields, this.errors, this.already,
      this.agentName,
      {this.notes = const [], this.like});

  /// The booking it may be, which is there already, with the question
  /// about it; null when there is nothing to ask.
  final SheetTwin? like;

  /// The booking somebody said it is, as the server took it.
  SheetTwin? get fills => like?.of(like!.answer);
  final int line;
  final Map<String, dynamic> fields;
  final List<String> errors;
  final String already;
  final String agentName;

  /// What looks wrong and stops nothing, in whole sentences.
  final List<String> notes;
}

/// The account an agent name of the sheet means.
class SheetAccount {
  const SheetAccount(
      {required this.sheet,
      required this.key,
      this.rows = 0,
      this.agentId = '',
      this.agentName = '',
      this.code = '',
      this.how = '',
      this.by = '',
      this.at = ''});

  factory SheetAccount.fromJson(Map<String, dynamic> m) => SheetAccount(
      sheet: '${m['sheet'] ?? ''}',
      key: '${m['key'] ?? keyOf('${m['sheet'] ?? ''}')}',
      rows: _i(m['rows']),
      agentId: '${m['agentId'] ?? ''}',
      agentName: '${m['agentName'] ?? ''}',
      code: '${m['code'] ?? ''}',
      how: '${m['how'] ?? ''}',
      by: '${m['by'] ?? ''}',
      at: '${m['at'] ?? ''}');

  /// How a name of the sheet is asked for and remembered: trimmed, in
  /// small letters.
  static String keyOf(String sheet) => sheet.trim().toLowerCase();

  /// The name as the sheet writes it, its [keyOf], and how many rows
  /// carry it.
  final String sheet, key;
  final int rows;

  /// The account; '' when no account is known, or none was chosen.
  final String agentId, agentName, code;

  /// How it was found: "code", "name", "remembered" (somebody chose it
  /// for this name before), "chosen" (just now), "none" (just now:
  /// allocate later), or '' when no account matches the name.
  final String how;

  /// Who made a remembered choice, and when.
  final String by, at;

  /// No account matches the name and nobody said what to do about it.
  bool get unknown => agentId.isEmpty && how != 'none';
}

/// A booking that is there already and that a row of a sheet may be: the
/// sheet knows more of it, or writes it otherwise.
class SheetTwin {
  const SheetTwin(
      {required this.id,
      required this.line,
      this.source = '',
      this.words = '',
      this.adds = const [],
      this.answer = '',
      this.others = const []});

  static SheetTwin? fromJson(Object? v) {
    if (v is! Map) return null;
    List<Map> maps(Object? all) =>
        [for (final x in (all is List ? all : const [])) if (x is Map) x];
    return SheetTwin(
        id: '${v['id'] ?? ''}',
        line: _i(v['line']),
        source: '${v['source'] ?? ''}',
        words: '${v['words'] ?? ''}',
        adds: [
          for (final a in maps(v['adds']))
            (label: '${a['label'] ?? ''}', value: '${a['value'] ?? ''}'),
        ],
        answer: '${v['answer'] ?? ''}',
        others: [for (final o in maps(v['others'])) ?fromJson(o)]);
  }

  /// The two answers that are no row's id: it is this one, as the server
  /// says it; or it is a new booking. This one is sent by its id: another
  /// row may have come in since, and be the better guess by then.
  static const fill = 'fill', isNew = 'new';

  /// The row that is there: its number in the sheet it came from.
  final String id, source;
  final int line;

  /// The question in whole; of one of the [others], which row it is.
  final String words;

  /// [words] for a window: an invoice number starts a line, or a narrow
  /// column tears it at its dashes.
  String get question => words.replaceAll(RegExp(r' (?=MF-INV-)'), '\n');

  /// What that row would get from the sheet. Nothing for one that has it
  /// all, or that is on an invoice: a sheet changes no invoice.
  final List<({String label, String value})> adds;

  /// What a person said, as the server took it: [fill], [isNew] or the id
  /// of one of the [others]; '' while nobody did.
  final String answer;

  /// When more than one row may be it: the rest, the best first.
  final List<SheetTwin> others;

  /// The booking [answer] means, null for a new one and for no answer.
  SheetTwin? of(String answer) => answer == fill || answer == id
      ? this
      : others.where((o) => o.id == answer).firstOrNull;

  /// Every row that may be it, the best first.
  List<SheetTwin> get all => [this, ...others];

  /// "Row 4" for [t], one of [all], with its sheet when they come from more
  /// than one.
  String _rowOf(SheetTwin t) => 'Row ${t.line}'
      '${all.every((o) => o.source == source) ? '' : ' of ${t.source}'}'
      '${_whichOf(t)}';

  /// "row 4 of tickets-dec.xlsx" for [t], one of [all].
  String placeOf(SheetTwin t) => 'row ${t.line} of ${t.source}${_whichOf(t)}';

  /// Which one [t] is of two in the same row of two sheets of one name, as a
  /// desk calls them day after day: " (the second)" that the question names.
  String _whichOf(SheetTwin t) {
    bool same(SheetTwin o) => o.line == t.line && o.source == t.source;
    if (all.where(same).length < 2) return '';
    const nth = ['first', 'second', 'third', 'fourth', 'fifth'];
    final at = all.indexOf(t);
    return ' (the ${at < nth.length ? nth[at] : '${at + 1}th'})';
  }

  /// The button that says it is [t]: "Row 4" when there is more than one to
  /// choose from.
  String buttonOf(SheetTwin t) => others.isNotEmpty
      ? _rowOf(t)
      : t.adds.isEmpty
          ? 'The same one'
          : 'Fill it in';

  /// "It would get: Ticket number 1570000000001.", '' when [t] gets nothing.
  String gainOf(SheetTwin t) => t.adds.isEmpty
      ? ''
      : '${others.isEmpty ? 'It' : _rowOf(t)} would get: ${[
          for (final a in t.adds) '${a.label} ${a.value}',
        ].join(', ')}.';
}

class ImportResult {
  const ImportResult(this.total, this.valid, this.invalid, this.duplicates,
      this.rows,
      {this.left = const [],
      this.accounts = const [],
      this.unread = const [],
      this.notes = const [],
      this.columns = const []});
  final num total;
  final int valid;
  final int invalid;
  final int duplicates;
  final List<PreviewRow> rows;

  /// Rows that were to fill in a booking and did not, with why: it was
  /// posted or deleted between the check and the import.
  final List<({int line, String why})> left;

  bool _isLeft(PreviewRow r) => left.any((l) => l.line == r.line);

  /// The rows among [duplicates] that may be a booking which is there
  /// ([PreviewRow.like]): [asked] wait for an answer and are not stored
  /// without one, [filled] fill in what it lacks, and [same] are one that
  /// has it all.
  int get asked => rows.where((r) => r.like?.answer == '').length;
  int get filled =>
      rows.where((r) => (r.fills?.adds ?? []).isNotEmpty && !_isLeft(r)).length;
  int get same =>
      rows.where((r) => r.fills?.adds.isEmpty ?? false).length;

  /// Every agent name on the sheet with the account it means.
  final List<SheetAccount> accounts;

  /// The headings of the sheet no column was read from.
  final List<String> unread;

  /// What the check says about the whole sheet, in whole sentences: how
  /// its dates were read, an amount that looks like no price.
  final List<String> notes;

  /// What each row shows; empty from a server that does not say.
  final List<PostingField> columns;
}

class PostingDone {
  const PostingDone(this.ref, this.invoice, this.agent, this.rows,
      this.totalPkr, {this.costPkr = 0, this.datesRefused = const []});
  final String ref;
  final String invoice;
  final String agent;
  final int rows;
  final num totalPkr;

  /// The vendor bills raised with it, 0 when none was.
  final num costPkr;

  /// The visas posted without the travelling dates that were picked for
  /// them, and why.
  final List<({String name, String reason})> datesRefused;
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
  const PostingFailure(this.message,
      {this.unanswered = false, this.answer = const {}});

  /// The failure behind an answer that is no yes. [wrote]: the request
  /// stores something. A gateway that gave up waiting (500 and more) then
  /// leaves it open whether it was stored: no refusal, but no answer.
  factory PostingFailure.from(int status, Map<String, dynamic> answer,
      {bool wrote = false}) {
    final said = '${answer['error'] ?? ''}';
    return PostingFailure(
        switch (status) {
          401 => 'Sign in again.',
          403 when said.isNotEmpty && said != 'not authorised' => said,
          403 => 'Your login is not allowed to do this.',
          404 => 'This needs the latest server. Ask for the API to be deployed.',
          413 => 'The file is too large. Split it and upload each part.',
          400 || 409 when said.isNotEmpty => said,
          _ => 'That did not work. Try again.',
        },
        unanswered: wrote && status >= 500,
        answer: answer);
  }

  final String message;

  /// No answer came: the server may have done it all the same.
  final bool unanswered;

  /// What else the server said with its refusal.
  final Map<String, dynamic> answer;

  /// When a service was refused: those this login may open, in the order
  /// of their buttons. None from a server that does not say it.
  List<String> get services => [
        if (answer['services'] case final List all)
          for (final s in all)
            if (kPostingServices.containsKey(s)) '$s',
      ];

  /// When a save would have made a booking that is there already: the ids
  /// of those it is the same as. A person can say that it is another one
  /// ([AskedCalls.withAnswers]).
  List<String> get twins => [
        if (answer['twins'] case final List all)
          for (final t in all)
            if (t is Map) '${t['id']}',
      ];
  @override
  String toString() => message;
}

/// A line of the invoice that may be a posted entry's: its place on the
/// invoice and what it charges. [single]: it is for one entry, so it can
/// be said to be this one's; [named]: it carries the traveller's name.
typedef StuckLine = ({
  int line,
  String title,
  num amountPkr,
  bool single,
  bool named
});

/// One posted row whose line is no longer on its invoice (or whose
/// invoice is cancelled): stuck "Posted" to an account that no longer
/// holds it, until Accounts approves putting it back to Unposted. One
/// that [needsAccounts] has a vendor bill that is paid or in a closed
/// month, so it cannot be put back until Accounts has dealt with that.
/// One that is [notPosted] waits in the Unposted list, and has the name
/// of a traveller on [invoice]: a person says whether it is he.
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
    this.needsAccounts = false,
    this.notPosted = false,
    this.invoiceStatus = '',
    this.reasonCode = '',
    this.openLines = const [],
    this.bill = '',
    this.billPkr = 0,
    this.vendorName = '',
    this.billHold = '',
  });
  final String id, name, passport, agentName, invoice, reason;
  final String invoiceStatus, reasonCode;
  final num amountPkr, paidPkr;
  final bool needsAccounts, notPosted;

  /// The lines of the invoice nobody else is matched to: any of them may
  /// still charge for this traveller.
  final List<StuckLine> openLines;

  /// The vendor bill that is voided when the row goes back to Unposted,
  /// '' for none, and [billHold]: why it cannot be, in words.
  final String bill, vendorName, billHold;
  final num billPkr;

  factory StuckRow.fromJson(Map<String, dynamic> m) => StuckRow(
        id: '${m['id'] ?? ''}',
        name: '${m['name'] ?? ''}',
        passport: '${m['passport'] ?? ''}',
        agentName: '${m['agentName'] ?? ''}',
        amountPkr: (m['amountPkr'] as num?) ?? 0,
        invoice: '${m['invoice'] ?? ''}',
        paidPkr: (m['paidPkr'] as num?) ?? 0,
        reason: '${m['reason'] ?? ''}',
        needsAccounts: m['needsAccounts'] == true,
        notPosted: m['notPosted'] == true,
        invoiceStatus: '${m['invoiceStatus'] ?? ''}',
        reasonCode: '${m['reasonCode'] ?? ''}',
        openLines: [
          for (final l in (m['openLines'] as List? ?? const []))
            (
              line: _i(l['line']),
              title: '${l['title'] ?? ''}',
              amountPkr: _amt(l['amountPkr']),
              single: l['single'] == true,
              named: l['named'] == true,
            ),
        ],
        bill: '${m['bill'] ?? ''}',
        billPkr: _amt(m['billPkr']),
        vendorName: '${m['vendorName'] ?? ''}',
        billHold: '${m['billHold'] ?? ''}',
      );
}

abstract class ServicePostingApi {
  Future<PostingBoard> board(String service);

  /// Checks a sheet and, unless [dryRun], stores it. [accounts]: the
  /// account somebody chose for an agent name of the sheet
  /// ([SheetAccount.key]), '' for "No account — allocate later". The
  /// server remembers them once the sheet is stored, so what it found by
  /// itself is not sent back as a choice.
  Future<ImportResult> import(String service, String source,
      List<List<String>> table,
      {required bool dryRun, Map<String, String> accounts = const {}});

  /// Corrects a row that is not posted yet; [fields] are the ones that
  /// changed. [travelSeen]: the dates the window showed when opened.
  /// [pricedAt], when it changed: the price in another currency the rate
  /// comes from now, or none. [description], when it changed: kept for
  /// the next posting.
  Future<List<String>> update(String id, Map<String, String> fields,
      {TravelSeen? travelSeen,
      ({PostingFx? fx})? pricedAt,
      String? description});
  Future<({int done, int skipped})> allocate(List<String> ids, String agentId,
      {bool reject = false});

  /// Delete (owner, 22 Dec): removes the rows for good from the Posting
  /// Center (the server keeps a copy in its bin). CEO only. Posted rows
  /// are never removed: [posted] counts those among [ids] that stayed.
  Future<({int done, int skipped, int posted})> delete(List<String> ids);

  /// Posts [ids]. [departure] and [returnDate] fill the travelling dates a
  /// visa does not have yet; [datesOver] ("departure", "return") names
  /// those that go on every one of them, also where it has its own, and
  /// clear it when they are empty.
  Future<PostingOutcome> post(List<String> ids,
      {String agentId = '',
      Map<String, num> rates = const {},
      Map<String, ({String vendorId, num costPkr})> costs = const {},
      Map<String, PostingFx> rateFx = const {},
      Map<String, PostingFx> costFx = const {},
      String departure = '',
      String returnDate = '',
      List<String> datesOver = const [],
      String description = ''});

  /// The Unposted Entries Center's counters.
  Future<PostingSummary> summary();

  /// Reverses the whole posting of [invoice]; returns the rows put back.
  Future<int> reverse(String invoice, String reason);

  /// Corrects one posted entry: details, selling rate, vendor cost or
  /// the account itself. The invoice, sale voucher, vendor bill and
  /// the entry move together on the server. Only what changed is sent:
  /// [agentId] '' keeps the account it is on, [fields] are the ones
  /// that changed, and [cost] null with [clearCost] takes the vendor
  /// cost off; omitting both keeps it. [costFx] goes with [cost]: the
  /// price in another currency it comes from, null for one in rupees.
  /// [travelSeen]: the dates the window showed when it was opened.
  Future<PostedEdit> editPosted(String id,
      {required String agentId,
      required Map<String, String> fields,
      ({String vendorId, num costPkr})? cost,
      PostingFx? costFx,
      bool clearCost = false,
      String reason = '',
      TravelSeen? travelSeen});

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
  /// invoice changes), 'unpost' it back to Unposted, or 'line': [line] of
  /// the invoice is its own. [invoice]: the one the card shows.
  /// [notOnInvoice]: the clerk says that none of the open lines is this
  /// traveller's.
  Future<ManualResolved> manualResolve(String id, String action,
          {String invoice = '', bool notOnInvoice = false, StuckLine? line}) =>
      throw const PostingFailure('Not available here.');
}

/// What goes with a posting beside its rupees: how the price and the cost
/// of each hotel row were typed, and why a rate of exchange was changed.
class PostingWorkings {
  const PostingWorkings(
      {this.rates = const {},
      this.costs = const {},
      this.roeReasons = const {}});

  /// By row.
  final Map<String, HotelPrice> rates, costs;

  /// By currency and rate ([key]). One reason serves the sale and the
  /// cost.
  final Map<String, String> roeReasons;

  /// "SAR|78".
  static String key(String currency, num roe) =>
      '$currency|${fxRateText(roe)}';
}

/// A server that also takes how a price was worked out (22 Dec). Every
/// call still carries today's parts, the rupees and the price in another
/// currency, so one that does not know the new parts yet saves and posts
/// the same amounts.
abstract interface class PricedPostingApi implements ServicePostingApi {
  /// [ServicePostingApi.update] with the price of a hotel row: [pricing]
  /// is what was typed, or none to take it off; not sent it stays as it
  /// is. [roeReason]: why the ROE of [pricedAt] was changed.
  Future<List<String>> updatePriced(String id, Map<String, String> fields,
      {TravelSeen? travelSeen,
      ({PostingFx? fx})? pricedAt,
      String? description,
      ({HotelPrice? price})? pricing,
      String roeReason = ''});

  /// [ServicePostingApi.post] with the [workings] of the prices sent.
  Future<PostingOutcome> postPriced(List<String> ids, PostingWorkings workings,
      {String agentId = '',
      Map<String, num> rates = const {},
      Map<String, ({String vendorId, num costPkr})> costs = const {},
      Map<String, PostingFx> rateFx = const {},
      Map<String, PostingFx> costFx = const {},
      String departure = '',
      String returnDate = '',
      List<String> datesOver = const [],
      String description = ''});

  /// [ServicePostingApi.editPosted] with how the selling rate ([price])
  /// and the cost ([costPrice], which goes with [cost]) of a hotel stay
  /// were typed; null for one that was not changed.
  Future<PostedEdit> editPostedPriced(String id,
      {required String agentId,
      required Map<String, String> fields,
      ({String vendorId, num costPkr})? cost,
      PostingFx? costFx,
      bool clearCost = false,
      String reason = '',
      TravelSeen? travelSeen,
      HotelPrice? price,
      HotelPrice? costPrice,
      String roeReason = ''});
}

/// A server that asks about a request, and takes what a person answered
/// with the next one.
abstract class AskingPostingApi implements ServicePostingApi {
  /// These calls with the answers. [different]: the ids of the bookings
  /// that a row is not the same as, though it looks like it. [rows]: what
  /// each line of a sheet is ([SheetTwin.answer]).
  ServicePostingApi answered(
      {List<String> different = const [], Map<int, String> rows = const {}});
}

extension AskedCalls on ServicePostingApi {
  /// This server with what a person answered; one that asks nothing gets
  /// the same request as ever.
  ServicePostingApi withAnswers(
      {Iterable<String> different = const [],
      Map<int, String> rows = const {}}) {
    final api = this;
    return api is AskingPostingApi && (different.isNotEmpty || rows.isNotEmpty)
        ? api.answered(different: [...different], rows: rows)
        : api;
  }
}

/// The same calls on any server the windows are given: one that does not
/// take the new parts gets today's alone.
extension PricedCalls on ServicePostingApi {
  Future<List<String>> updatePriced(String id, Map<String, String> fields,
      {TravelSeen? travelSeen,
      ({PostingFx? fx})? pricedAt,
      String? description,
      ({HotelPrice? price})? pricing,
      String roeReason = ''}) {
    final api = this;
    return api is PricedPostingApi
        ? api.updatePriced(id, fields,
            travelSeen: travelSeen,
            pricedAt: pricedAt,
            description: description,
            pricing: pricing,
            roeReason: roeReason)
        : api.update(id, fields,
            travelSeen: travelSeen,
            pricedAt: pricedAt,
            description: description);
  }

  Future<PostingOutcome> postPriced(List<String> ids, PostingWorkings workings,
      {String agentId = '',
      Map<String, num> rates = const {},
      Map<String, ({String vendorId, num costPkr})> costs = const {},
      Map<String, PostingFx> rateFx = const {},
      Map<String, PostingFx> costFx = const {},
      String departure = '',
      String returnDate = '',
      List<String> datesOver = const [],
      String description = ''}) {
    final api = this;
    return api is PricedPostingApi
        ? api.postPriced(ids, workings,
            agentId: agentId,
            rates: rates,
            costs: costs,
            rateFx: rateFx,
            costFx: costFx,
            departure: departure,
            returnDate: returnDate,
            datesOver: datesOver,
            description: description)
        : api.post(ids,
            agentId: agentId,
            rates: rates,
            costs: costs,
            rateFx: rateFx,
            costFx: costFx,
            departure: departure,
            returnDate: returnDate,
            datesOver: datesOver,
            description: description);
  }

  Future<PostedEdit> editPostedPriced(String id,
      {required String agentId,
      required Map<String, String> fields,
      ({String vendorId, num costPkr})? cost,
      PostingFx? costFx,
      bool clearCost = false,
      String reason = '',
      TravelSeen? travelSeen,
      HotelPrice? price,
      HotelPrice? costPrice,
      String roeReason = ''}) {
    final api = this;
    return api is PricedPostingApi
        ? api.editPostedPriced(id,
            agentId: agentId,
            fields: fields,
            cost: cost,
            costFx: costFx,
            clearCost: clearCost,
            reason: reason,
            travelSeen: travelSeen,
            price: price,
            costPrice: costPrice,
            roeReason: roeReason)
        : api.editPosted(id,
            agentId: agentId,
            fields: fields,
            cost: cost,
            costFx: costFx,
            clearCost: clearCost,
            reason: reason,
            travelSeen: travelSeen);
  }
}

/// What a correction of a row sends. A key that is not there says that
/// nothing was said about it: the server keeps what it has.
Map<String, Object?> updateBody(String id, Map<String, String> fields,
        {TravelSeen? travelSeen,
        ({PostingFx? fx})? pricedAt,
        String? description,
        ({HotelPrice? price})? pricing,
        String roeReason = ''}) =>
    {
      'id': id,
      'fields': fields,
      if (travelSeen != null) 'travelSeen': travelSeenJson(travelSeen),
      if (pricedAt != null)
        'pricedAt': switch (pricedAt.fx) {
          // The reason is said also when there is none: without the key
          // the server takes this for a console that never asked for one.
          final fx? => {..._fxJson(fx), 'roeReason': roeReason},
          _ => null,
        },
      'description': ?description,
      if (pricing != null) 'pricing': pricing.price?.toJson(),
    };

/// What one press of Post sends.
Map<String, Object?> postBody(List<String> ids, PostingWorkings workings,
    {String agentId = '',
    Map<String, num> rates = const {},
    Map<String, ({String vendorId, num costPkr})> costs = const {},
    Map<String, PostingFx> rateFx = const {},
    Map<String, PostingFx> costFx = const {},
    String departure = '',
    String returnDate = '',
    List<String> datesOver = const [],
    String description = ''}) {
  Map<String, Object> fx(Map<String, PostingFx> m) =>
      {for (final e in m.entries) e.key: _fxJson(e.value)};
  Map<String, Object> typed(Map<String, HotelPrice> m) =>
      {for (final e in m.entries) e.key: e.value.toJson()};
  return {
    'ids': ids,
    if (rateFx.isNotEmpty || costFx.isNotEmpty)
      'fx': {'rates': fx(rateFx), 'costs': fx(costFx)},
    if (departure.isNotEmpty || returnDate.isNotEmpty || datesOver.isNotEmpty)
      'travel': {
        'departure': departure,
        'return': returnDate,
        'over': datesOver,
      },
    if (description.trim().isNotEmpty) 'description': description.trim(),
    if (agentId.isNotEmpty) 'agentId': agentId,
    if (rates.isNotEmpty) 'rates': rates,
    if (costs.isNotEmpty)
      'costs': {
        for (final e in costs.entries)
          e.key: {'vendorId': e.value.vendorId, 'costPkr': e.value.costPkr},
      },
    if (workings.rates.isNotEmpty || workings.costs.isNotEmpty)
      'pricing': {
        'rates': typed(workings.rates),
        'costs': typed(workings.costs),
      },
    // Said also when there is none: without it the server takes this for
    // a console from before the question, and asks nobody.
    'roeReasons': workings.roeReasons,
  };
}

/// What the correction of a posted entry sends.
Map<String, Object?> editPostedBody(String id,
        {required String agentId,
        required Map<String, String> fields,
        ({String vendorId, num costPkr})? cost,
        PostingFx? costFx,
        bool clearCost = false,
        String reason = '',
        TravelSeen? travelSeen,
        HotelPrice? price,
        HotelPrice? costPrice,
        String roeReason = ''}) =>
    {
      'id': id,
      if (agentId.isNotEmpty) 'agentId': agentId,
      'fields': fields,
      if (travelSeen != null) 'travelSeen': travelSeenJson(travelSeen),
      if (clearCost)
        'cost': null
      else if (cost != null) ...{
        'cost': {
          'vendorId': cost.vendorId,
          'costPkr': cost.costPkr,
          'pricing': ?costPrice?.toJson(),
        },
        // Said also when there is none: without it the server keeps the
        // currency the cost had.
        'costFx': costFx == null ? null : _fxJson(costFx),
      },
      if (reason.isNotEmpty) 'reason': reason,
      'pricing': ?price?.toJson(),
      // As in [updateBody]: "" is an answer, no key is none.
      'roeReason': roeReason,
    };

/// What the correction of a posted entry did: where the entry stands now,
/// the vendor bill it raised ([bill], for [vendorName]) and the one it
/// voided, '' for none.
typedef PostedEdit = ({
  String invoice,
  String agentName,
  num amountPkr,
  bool moved,
  String bill,
  num billPkr,
  String vendorName,
  String voidedBill
});

/// What the manual check did, with the entry's amount now and before.
typedef ManualResolved = ({
  String name,
  String agentName,
  String invoice,
  num amountPkr,
  num wasPkr
});

/// A price typed in another currency and the ROE it was turned at.
typedef PostingFx = ({String currency, String amount, String rate});

Map<String, String> _fxJson(PostingFx fx) =>
    {'currency': fx.currency, 'amount': fx.amount, 'rate': fx.rate};

PostingFx? _fxOf(Object? fx) => fx is Map
    ? (
        currency: '${fx['currency']}',
        amount: '${fx['amount']}',
        rate: '${fx['rate']}'
      )
    : null;

int _i(Object? v) => (v as num?)?.toInt() ?? 0;
num _amt(Object? v) => (v as num?) ?? 0;

class HttpServicePostingApi implements PricedPostingApi, AskingPostingApi {
  const HttpServicePostingApi() : answers = const {};
  const HttpServicePostingApi._(this.answers);

  /// What goes with every request that is sent through this one.
  final Map<String, Object> answers;

  @override
  HttpServicePostingApi answered(
          {List<String> different = const [],
          Map<int, String> rows = const {}}) =>
      HttpServicePostingApi._({
        if (different.isNotEmpty) 'different': different,
        if (rows.isNotEmpty)
          'answers': {for (final e in rows.entries) '${e.key}': e.value},
      });

  Future<Map<String, dynamic>> _call(String path,
      {Map<String, String>? query, Object? body}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const PostingFailure('Sign in again.');
    final uri = Uri.parse('$kApiBase$path').replace(queryParameters: query);
    http.Response r;
    try {
      final token = await user.getIdToken() ?? '';
      r = await (body == null
              ? http.get(uri, headers: {'Authorization': 'Bearer $token'})
              : http.post(uri,
                  headers: {
                    'Content-Type': 'application/json',
                    'Authorization': 'Bearer $token',
                  },
                  body: json.encode(
                      body is Map ? {...body, ...answers} : body)))
          .timeout(const Duration(seconds: 60));
    } catch (_) {
      noteServerUnreachable();
      throw const PostingFailure(
          'Could not reach the server. Check your connection and try again.',
          unanswered: true);
    }
    Map<String, dynamic> map = const {};
    try {
      final decoded = json.decode(r.body);
      if (decoded is Map) map = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    if (r.statusCode == 200 && map['ok'] == true) return map;
    noteGatewayStatus(r.statusCode);
    throw PostingFailure.from(r.statusCode, map, wrote: body != null);
  }

  @override
  Future<PostingBoard> board(String service) async => boardOf(service,
      await _call('/admin/posting/rows', query: {'service': service}));

  /// The answer to `/admin/posting/rows`.
  static PostingBoard boardOf(String service, Map<String, dynamic> m) {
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
              _i(b['invalid']), _i(b['duplicates']),
              id: '${b['id'] ?? ''}',
              asked: _i(b['asked'])),
      ],
      columns: PostingColumns.fromJson(m['columns']),
      services: [for (final s in (m['services'] as List? ?? const [])) '$s'],
      canImport: m['canImport'] == true,
      canPost: m['canPost'] == true,
      canSetDates: m['canSetDates'] == true,
      canDelete: m['canDelete'] == true,
      canFullImport: m['canFullImport'] == true,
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
      {required bool dryRun, Map<String, String> accounts = const {}}) async {
    final m = await _call('/admin/posting/import', body: {
      'service': service,
      'source': source,
      'table': table,
      'dryRun': dryRun,
      if (accounts.isNotEmpty) 'accounts': accounts,
    });
    return importOf(m);
  }

  /// The answer to `/admin/posting/import`, checked or stored.
  static ImportResult importOf(Map<String, dynamic> m) {
    List<String> words(Object? v) =>
        [for (final e in (v is List ? v : const [])) '$e'];
    final c = Map<String, dynamic>.from(m['count'] as Map? ?? const {});
    return ImportResult(
        _i(c['total']), _i(c['valid']), _i(c['invalid']), _i(c['duplicates']), [
      for (final r in (m['rows'] as List? ?? const []))
        PreviewRow(
            _i(r['line']),
            Map<String, dynamic>.from(r['fields'] as Map? ?? const {}),
            words(r['errors']),
            '${r['already'] ?? ''}',
            '${r['agentName'] ?? ''}',
            notes: words(r['notes']),
            like: SheetTwin.fromJson(r['like'])),
    ],
        left: [
          for (final l in (m['left'] as List? ?? const []).whereType<Map>())
            (line: _i(l['line']), why: '${l['why'] ?? ''}'),
        ],
        accounts: [
          for (final a in (m['accounts'] as List? ?? const []))
            if (a is Map) SheetAccount.fromJson(Map<String, dynamic>.from(a)),
        ],
        unread: words(m['unread']),
        notes: words(m['notes']),
        columns: PostingColumns.listOf(m['columns']));
  }

  @override
  Future<List<String>> update(String id, Map<String, String> fields,
          {TravelSeen? travelSeen,
          ({PostingFx? fx})? pricedAt,
          String? description}) =>
      updatePriced(id, fields,
          travelSeen: travelSeen,
          pricedAt: pricedAt,
          description: description);

  @override
  Future<List<String>> updatePriced(String id, Map<String, String> fields,
      {TravelSeen? travelSeen,
      ({PostingFx? fx})? pricedAt,
      String? description,
      ({HotelPrice? price})? pricing,
      String roeReason = ''}) async {
    final m = await _call('/admin/posting/update',
        body: updateBody(id, fields,
            travelSeen: travelSeen,
            pricedAt: pricedAt,
            description: description,
            pricing: pricing,
            roeReason: roeReason));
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
          List<String> datesOver = const [],
          String description = ''}) =>
      postPriced(ids, const PostingWorkings(),
          agentId: agentId,
          rates: rates,
          costs: costs,
          rateFx: rateFx,
          costFx: costFx,
          departure: departure,
          returnDate: returnDate,
          datesOver: datesOver,
          description: description);

  @override
  Future<PostingOutcome> postPriced(List<String> ids, PostingWorkings workings,
      {String agentId = '',
      Map<String, num> rates = const {},
      Map<String, ({String vendorId, num costPkr})> costs = const {},
      Map<String, PostingFx> rateFx = const {},
      Map<String, PostingFx> costFx = const {},
      String departure = '',
      String returnDate = '',
      List<String> datesOver = const [],
      String description = ''}) async {
    List<({String name, String reason})> named(Object? list) => [
          for (final x in (list as List? ?? const []))
            (name: '${x['name'] ?? ''}', reason: '${x['reason'] ?? ''}'),
        ];
    final m = await _call('/admin/posting/post',
        body: postBody(ids, workings,
            agentId: agentId,
            rates: rates,
            costs: costs,
            rateFx: rateFx,
            costFx: costFx,
            departure: departure,
            returnDate: returnDate,
            datesOver: datesOver,
            description: description));
    return PostingOutcome(
      postings: [
        for (final p in (m['postings'] as List? ?? const []))
          PostingDone('${p['ref']}', '${p['invoice']}', '${p['agent']}',
              _i(p['rows']), _amt(p['totalPkr']),
              costPkr: _amt(p['costPkr']),
              datesRefused: named(p['datesRefused'])),
      ],
      already: _i(m['already']),
      blocked: named(m['blocked']),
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
  Future<PostedEdit> editPosted(String id,
          {required String agentId,
          required Map<String, String> fields,
          ({String vendorId, num costPkr})? cost,
          PostingFx? costFx,
          bool clearCost = false,
          String reason = '',
          TravelSeen? travelSeen}) =>
      editPostedPriced(id,
          agentId: agentId,
          fields: fields,
          cost: cost,
          costFx: costFx,
          clearCost: clearCost,
          reason: reason,
          travelSeen: travelSeen);

  @override
  Future<PostedEdit> editPostedPriced(String id,
      {required String agentId,
      required Map<String, String> fields,
      ({String vendorId, num costPkr})? cost,
      PostingFx? costFx,
      bool clearCost = false,
      String reason = '',
      TravelSeen? travelSeen,
      HotelPrice? price,
      HotelPrice? costPrice,
      String roeReason = ''}) async {
    final m = await _call('/admin/posting/edit-posted',
        body: editPostedBody(id,
            agentId: agentId,
            fields: fields,
            cost: cost,
            costFx: costFx,
            clearCost: clearCost,
            reason: reason,
            travelSeen: travelSeen,
            price: price,
            costPrice: costPrice,
            roeReason: roeReason));
    return (
      invoice: '${m['invoice'] ?? ''}',
      agentName: '${m['agentName'] ?? ''}',
      amountPkr: _amt(m['amountPkr']),
      moved: m['moved'] == true,
      bill: '${m['bill'] ?? ''}',
      billPkr: _amt(m['billPkr']),
      vendorName: '${m['vendorName'] ?? ''}',
      voidedBill: '${m['voidedBill'] ?? ''}',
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
  Future<ManualResolved> manualResolve(String id, String action,
      {String invoice = '', bool notOnInvoice = false, StuckLine? line}) async {
    final m = await _call('/admin/posting/manual-resolve', body: {
      'id': id,
      'action': action,
      if (invoice.isNotEmpty) 'invoice': invoice,
      if (notOnInvoice) 'notOnInvoice': true,
      if (line != null)
        'line': {
          'line': line.line,
          'title': line.title,
          'amountPkr': line.amountPkr,
        },
    });
    return (
      name: '${m['name'] ?? ''}',
      agentName: '${m['agentName'] ?? ''}',
      invoice: '${m['invoice'] ?? ''}',
      amountPkr: _amt(m['amountPkr']),
      wasPkr: _amt(m['wasPkr'] ?? m['amountPkr']),
    );
  }
}

final servicePostingApiProvider =
    Provider<ServicePostingApi>((ref) => const HttpServicePostingApi());
