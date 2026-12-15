/// The company service catalogue: what Sales may sell and at which
/// rates. The API server keeps it (`functions/service-catalogue.js`);
/// a selling desk receives published rates only.
library;

import 'server_status.dart';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';

const kRateCurrencies = ['PKR', 'SAR', 'USD', 'AED', 'EUR', 'GBP'];

const kRateAvailability = <String, String>{
  'available': 'Available',
  'limited': 'Limited',
  'onRequest': 'On request',
  'soldOut': 'Sold out',
};

/// The categories, in the order the owner listed them. The server sends
/// the same list; this copy lets the form open before the first load.
const kRateCategories = <(String, String)>[
  ('umrahVisa', 'Umrah Visa Packages'),
  ('umrahPackage', 'Umrah Packages'),
  ('hotelRates', 'Hotel Rates'),
  ('transportRates', 'Transport Rates'),
  ('makkahHotels', 'Makkah Hotels'),
  ('madinahHotels', 'Madinah Hotels'),
  ('ziyarat', 'Ziyarat Services'),
  ('intlHotels', 'International Hotel Reservations'),
  ('airTickets', 'Domestic and International Air Tickets'),
  ('groupTickets', 'Group Tickets'),
  ('airlineDeals', 'Airline Group Deals'),
  ('individualTicketing', 'Individual Ticketing'),
  ('intlTours', 'International Tours'),
  ('northernTours', 'Northern Areas Tours'),
  ('visitVisa', 'Visit Visa Services'),
  ('specialOffers', 'Special Offers'),
  ('promoPackages', 'Promotional Packages'),
  ('other', 'Other Travel Services'),
];

String rateCategoryLabel(String id) => kRateCategories
    .firstWhere((c) => c.$1 == id, orElse: () => (id, 'Other')).$2;

String _s(Object? v) => v == null ? '' : '$v';
Map<String, String> _strings(Object? v) => v is Map
    ? {
        for (final e in v.entries)
          if ('${e.value}'.trim().isNotEmpty) '${e.key}': '${e.value}',
      }
    : const {};

/// The fields of a group ticket or an offer, in the order shown.
const kOfferFields = <(String, String)>[
  ('airline', 'Airline'),
  ('sector', 'Sector / route'),
  ('departDate', 'Departure date'),
  ('returnDate', 'Return date'),
  ('seats', 'Seats available'),
  ('ticketDeadline', 'Ticketing deadline'),
  ('conditions', 'Booking conditions'),
];

/// Who the vendor is and who brought the offer. Not shown to Sales.
const kSourcingFields = <(String, String)>[
  ('vendorName', 'Vendor / supplier'),
  ('vendorSourcedBy', 'Vendor sourced by'),
  ('negotiatedBy', 'Offer negotiated by'),
  ('netCost', 'Net cost from vendor'),
  ('remarks', 'Internal remarks'),
];

/// Categories that carry the group ticket / offer fields.
const kOfferCategories = {
  'groupTickets', 'airlineDeals', 'specialOffers', 'promoPackages', //
};
List<String> _list(Object? v) =>
    v is List ? [for (final x in v) '$x'] : const [];

class RateLine {
  const RateLine(
      {required this.label,
      required this.amount,
      this.currency = 'PKR',
      this.unit = ''});

  final String label;
  final num amount;
  final String currency;
  final String unit;

  factory RateLine.fromMap(Map<String, dynamic> m) => RateLine(
      label: _s(m['label']),
      amount: (m['amount'] as num?) ?? 0,
      currency: _s(m['currency']).isEmpty ? 'PKR' : _s(m['currency']),
      unit: _s(m['unit']));

  Map<String, dynamic> toMap() =>
      {'label': label, 'amount': amount, 'currency': currency, 'unit': unit};

  /// `SAR 1,250 per night`.
  String get words {
    final whole = amount == amount.roundToDouble();
    final digits = whole ? amount.round().toString() : amount.toStringAsFixed(2);
    final parts = digits.split('.');
    final grouped = parts[0].replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
    final money = parts.length > 1 ? '$grouped.${parts[1]}' : grouped;
    return '$currency $money${unit.isEmpty ? '' : ' $unit'}';
  }
}

class RateFile {
  const RateFile(
      {required this.id,
      required this.name,
      required this.mime,
      required this.size,
      this.uploadedBy = '',
      this.uploadedAt = ''});

  final String id;
  final String name;
  final String mime;
  final int size;
  final String uploadedBy;
  final String uploadedAt;

  bool get isPdf => mime == 'application/pdf';

  factory RateFile.fromMap(Map<String, dynamic> m) => RateFile(
      id: _s(m['id']),
      name: _s(m['name']),
      mime: _s(m['mime']),
      size: (m['size'] as num?)?.toInt() ?? 0,
      uploadedBy: _s(m['uploadedBy']),
      uploadedAt: _s(m['uploadedAt']));
}

/// The content of a service: the published copy or a working copy.
class RateContent {
  const RateContent({
    required this.category,
    required this.name,
    this.destination = '',
    this.description = '',
    this.sellingDetails = '',
    this.rates = const [],
    this.validFrom = '',
    this.validTo = '',
    this.inclusions = const [],
    this.exclusions = const [],
    this.terms = '',
    this.instructions = '',
    this.availability = 'available',
    this.files = const [],
    this.offer = const {},
    this.sourcing = const {},
  });

  /// A group ticket or an offer in its own fields: airline, sector,
  /// departDate, returnDate, seats, ticketDeadline, conditions.
  final Map<String, String> offer;

  /// The vendor and who brought the offer: vendorName, vendorSourcedBy,
  /// negotiatedBy, netCost, remarks. Empty for a Sales login.
  final Map<String, String> sourcing;

  final String category;
  final String name;
  final String destination;
  final String description;
  final String sellingDetails;
  final List<RateLine> rates;
  final String validFrom;
  final String validTo;
  final List<String> inclusions;
  final List<String> exclusions;
  final String terms;
  final String instructions;
  final String availability;
  final List<RateFile> files;

  factory RateContent.fromMap(Map<String, dynamic> m) => RateContent(
        category: _s(m['category']),
        name: _s(m['name']),
        destination: _s(m['destination']),
        offer: _strings(m['offer']),
        sourcing: _strings(m['sourcing']),
        description: _s(m['description']),
        sellingDetails: _s(m['sellingDetails']),
        rates: [
          if (m['rates'] is List)
            for (final r in m['rates'] as List)
              RateLine.fromMap(Map<String, dynamic>.from(r as Map)),
        ],
        validFrom: _s(m['validFrom']),
        validTo: _s(m['validTo']),
        inclusions: _list(m['inclusions']),
        exclusions: _list(m['exclusions']),
        terms: _s(m['terms']),
        instructions: _s(m['instructions']),
        availability:
            _s(m['availability']).isEmpty ? 'available' : _s(m['availability']),
        files: [
          if (m['files'] is List)
            for (final f in m['files'] as List)
              RateFile.fromMap(Map<String, dynamic>.from(f as Map)),
        ],
      );

  Map<String, dynamic> toMap() => {
        'category': category,
        'name': name,
        'destination': destination,
        'offer': offer,
        'sourcing': sourcing,
        'description': description,
        'sellingDetails': sellingDetails,
        'rates': [for (final r in rates) r.toMap()],
        'validFrom': validFrom,
        'validTo': validTo,
        'inclusions': inclusions,
        'exclusions': exclusions,
        'terms': terms,
        'instructions': instructions,
        'availability': availability,
      };

  /// The lowest rate, for the card: `From SAR 1,250 per night`.
  RateLine? get fromRate {
    if (rates.isEmpty) return null;
    final first = rates.first.currency;
    final same = rates.where((r) => r.currency == first).toList()
      ..sort((a, b) => a.amount.compareTo(b.amount));
    return same.first;
  }

  String get validity => validFrom.isEmpty && validTo.isEmpty
      ? 'No end date'
      : validFrom.isEmpty
          ? 'Until $validTo'
          : validTo.isEmpty
              ? 'From $validFrom'
              : '$validFrom to $validTo';
}

/// A published service as a selling desk sees it.
class CatalogueItem {
  const CatalogueItem({
    required this.id,
    required this.content,
    this.version = 1,
    this.publishedAt = '',
    this.publishedBy = '',
    this.postedBy = '',
    this.sourceDept = '',
    this.state = 'current',
  });

  final String id;
  final RateContent content;
  final int version;
  final String publishedAt;
  final String publishedBy;
  final String postedBy;
  final String sourceDept;

  /// current, upcoming or expired.
  final String state;

  bool get sellable =>
      state == 'current' && content.availability != 'soldOut';

  factory CatalogueItem.fromMap(Map<String, dynamic> m) => CatalogueItem(
        id: _s(m['id']),
        content: RateContent.fromMap(m),
        version: (m['version'] as num?)?.toInt() ?? 1,
        publishedAt: _s(m['publishedAt']),
        publishedBy: _s(m['publishedBy']),
        postedBy: _s(m['postedBy']),
        sourceDept: _s(m['sourceDept']),
        state: _s(m['state']).isEmpty ? 'current' : _s(m['state']),
      );
}

class RateHistory {
  const RateHistory(this.what, this.by, this.at, this.note);
  final String what;
  final String by;
  final String at;
  final String note;
}

/// A service as a rate desk sees it: the published copy and the
/// working copy with its approval step.
class DeskItem {
  const DeskItem({
    required this.id,
    this.live,
    this.draft,
    this.draftStatus = 'none',
    this.returnNote = '',
    this.archived = false,
    this.version = 0,
    this.postedBy = '',
    this.sourceDept = '',
    this.updatedAt = '',
    this.updatedBy = '',
    this.history = const [],
  });

  final String id;
  final CatalogueItem? live;
  final RateContent? draft;

  /// none, draft, submitted, approved or returned.
  final String draftStatus;
  final String returnNote;
  final bool archived;
  final int version;
  final String postedBy;
  final String sourceDept;
  final String updatedAt;
  final String updatedBy;
  final List<RateHistory> history;

  RateContent get shown => draft ?? live!.content;

  /// One word for the list: what stage this service is at.
  String get stage => archived
      ? 'archived'
      : draftStatus != 'none'
          ? draftStatus
          : 'published';

  factory DeskItem.fromMap(Map<String, dynamic> m) => DeskItem(
        id: _s(m['id']),
        live: m['live'] is Map
            ? CatalogueItem.fromMap(Map<String, dynamic>.from(m['live'] as Map))
            : null,
        draft: m['draft'] is Map
            ? RateContent.fromMap(Map<String, dynamic>.from(m['draft'] as Map))
            : null,
        draftStatus: _s(m['draftStatus']).isEmpty ? 'none' : _s(m['draftStatus']),
        returnNote: _s(m['returnNote']),
        archived: m['archived'] == true,
        version: (m['version'] as num?)?.toInt() ?? 0,
        postedBy: _s(m['postedBy']),
        sourceDept: _s(m['sourceDept']),
        updatedAt: _s(m['updatedAt']),
        updatedBy: _s(m['updatedBy']),
        history: [
          if (m['history'] is List)
            for (final h in m['history'] as List)
              RateHistory(_s((h as Map)['what']), _s(h['by']), _s(h['at']),
                  _s(h['note'])),
        ],
      );
}

class RateVersion {
  const RateVersion(this.version, this.content, this.publishedAt,
      this.publishedBy, this.replacedAt);
  final int version;
  final RateContent content;
  final String publishedAt;
  final String publishedBy;
  final String replacedAt;
}

class Catalogue {
  const Catalogue(
      {this.items = const [],
      this.desk = const [],
      this.can = const {},
      this.today = ''});

  final List<CatalogueItem> items;
  final List<DeskItem> desk;
  final Map<String, bool> can;
  final String today;

  bool allowed(String perm) => can[perm] == true;

  /// Whether this login works on rates, not only reads them.
  bool get isDesk => can.entries
      .any((e) => e.value && e.key != 'rates.view');
}

const kStageLabels = <String, String>{
  'draft': 'Draft',
  'submitted': 'Waiting for approval',
  'approved': 'Approved, not published',
  'returned': 'Sent back',
  'published': 'Published',
  'archived': 'Archived',
};

/// The services whose words match [query] in [category] ('' = all).
List<CatalogueItem> filterCatalogue(List<CatalogueItem> items,
    {String query = '', String category = '', bool sellableOnly = false}) {
  final q = query.trim().toLowerCase();
  return [
    for (final i in items)
      if ((category.isEmpty || i.content.category == category) &&
          (!sellableOnly || i.sellable) &&
          (q.isEmpty ||
              i.content.name.toLowerCase().contains(q) ||
              i.content.destination.toLowerCase().contains(q) ||
              i.content.description.toLowerCase().contains(q) ||
              rateCategoryLabel(i.content.category).toLowerCase().contains(q) ||
              i.content.rates.any((r) => r.label.toLowerCase().contains(q))))
        i,
  ];
}

/// What goes to the customer on WhatsApp with the brochure.
String catalogueShareText(CatalogueItem i) {
  final c = i.content;
  final from = c.fromRate;
  return [
    'Assalam-o-Alaikum, here are the details of ${c.name} from MavensFLY '
        'Travel & Tours.',
    if (from != null) 'From ${from.words}.',
    if (c.validTo.isNotEmpty) 'Valid until ${c.validTo}.',
    'The brochure is attached as a PDF.',
  ].join(' ');
}

class CatalogueFailure implements Exception {
  const CatalogueFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class CatalogueApi {
  Future<Catalogue> load();
  Future<String> save(RateContent content, {String id = ''});
  Future<void> act(String id, String action, {String note = ''});
  Future<void> addFile(String id,
      {required String fileName, required String dataUri});
  Future<void> removeFile(String id, String fileId);
  Future<({String dataUri, String name, String mime})> file(
      String id, String fileId);
  Future<List<RateVersion>> versions(String id);
}

class HttpCatalogueApi implements CatalogueApi {
  const HttpCatalogueApi();

  Future<Map<String, dynamic>> _call(String path,
      {Map<String, String>? query, Object? body}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const CatalogueFailure('Sign in again.');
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
      throw const CatalogueFailure(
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
    throw CatalogueFailure(switch (r.statusCode) {
      401 => 'Sign in again.',
      403 => 'Your account is not allowed to do this. Ask the CEO office '
          'for the rates permission.',
      413 => 'The file is too large. Compress it and upload again.',
      400 || 404 when said.isNotEmpty => said,
      _ => 'That did not work. Try again.',
    });
  }

  @override
  Future<Catalogue> load() async {
    final m = await _call('/admin/catalogue');
    return Catalogue(
      today: _s(m['today']),
      can: {
        if (m['can'] is Map)
          for (final e in (m['can'] as Map).entries) '${e.key}': e.value == true,
      },
      items: [
        for (final i in (m['items'] as List? ?? const []))
          CatalogueItem.fromMap(Map<String, dynamic>.from(i as Map)),
      ],
      desk: [
        for (final i in (m['desk'] as List? ?? const []))
          DeskItem.fromMap(Map<String, dynamic>.from(i as Map)),
      ],
    );
  }

  @override
  Future<String> save(RateContent content, {String id = ''}) async {
    final m = await _call('/admin/catalogue/save',
        body: {...content.toMap(), if (id.isNotEmpty) 'id': id});
    return _s(m['id']);
  }

  @override
  Future<void> act(String id, String action, {String note = ''}) =>
      _call('/admin/catalogue/action',
          body: {'id': id, 'action': action, 'note': note});

  @override
  Future<void> addFile(String id,
          {required String fileName, required String dataUri}) =>
      _call('/admin/catalogue/file',
          body: {'id': id, 'fileName': fileName, 'dataUri': dataUri});

  @override
  Future<void> removeFile(String id, String fileId) =>
      _call('/admin/catalogue/file', body: {'id': id, 'removeFileId': fileId});

  @override
  Future<({String dataUri, String name, String mime})> file(
      String id, String fileId) async {
    final m = await _call('/admin/catalogue/file',
        query: {'id': id, 'fileId': fileId});
    return (dataUri: _s(m['dataUri']), name: _s(m['name']), mime: _s(m['mime']));
  }

  @override
  Future<List<RateVersion>> versions(String id) async {
    final m = await _call('/admin/catalogue/versions', query: {'id': id});
    return [
      for (final v in (m['versions'] as List? ?? const []))
        RateVersion(
            ((v as Map)['version'] as num?)?.toInt() ?? 0,
            RateContent.fromMap(Map<String, dynamic>.from(v['content'] as Map)),
            _s(v['publishedAt']),
            _s(v['publishedBy']),
            _s(v['replacedAt'])),
    ];
  }
}

final catalogueApiProvider =
    Provider<CatalogueApi>((ref) => const HttpCatalogueApi());
