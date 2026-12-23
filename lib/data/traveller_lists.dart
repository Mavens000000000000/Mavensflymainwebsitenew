/// Traveller lists kept under an account (Cash sale, a customer or a
/// travel agent): uploaded once from CSV or Excel, then ticked into any
/// booking and service. The API server keeps them
/// (`functions/traveller-lists.js`).
library;

import 'server_status.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../core/utils/export/csv_import.dart';
import '../core/utils/export/xlsx_read.dart';
import 'api_base.dart';
import 'models/pilgrims.dart';

class TravellerAccount {
  const TravellerAccount(
      {required this.id, required this.name, required this.type});

  factory TravellerAccount.fromMap(Map<String, dynamic> m) => TravellerAccount(
      id: '${m['id'] ?? ''}',
      name: '${m['name'] ?? ''}',
      type: '${m['type'] ?? 'customer'}');

  final String id;
  final String name;

  /// `cash`, `customer` or `agent`.
  final String type;

  String get kindLabel => switch (type) {
        'cash' => 'Cash sale',
        'agent' => 'Travel agent',
        _ => 'Customer',
      };

  String get label => type == 'cash' ? name : '$name · $kindLabel';
}

/// One use of a traveller: the booking, the service and the invoice.
class TravellerPosting {
  const TravellerPosting(
      {required this.booking,
      this.componentId = '',
      this.service = '',
      this.invoice = '',
      this.by = '',
      this.at = ''});

  factory TravellerPosting.fromMap(Map<String, dynamic> m) => TravellerPosting(
      booking: '${m['booking'] ?? ''}',
      componentId: '${m['componentId'] ?? ''}',
      service: '${m['service'] ?? ''}',
      invoice: '${m['invoice'] ?? ''}',
      by: '${m['by'] ?? ''}',
      at: '${m['at'] ?? ''}');

  final String booking;
  final String componentId;
  final String service;
  final String invoice;
  final String by;
  final String at;
}

/// A row before it is saved.
class TravellerDraft {
  const TravellerDraft(
      {required this.name,
      this.passportNumber = '',
      this.passportExpiry = '',
      this.dateOfBirth = '',
      this.nationality = '',
      this.gender = ''});

  final String name;
  final String passportNumber;
  final String passportExpiry;
  final String dateOfBirth;
  final String nationality;

  /// `Male` / `Female`, empty when the register does not say.
  final String gender;

  Map<String, dynamic> toJson() => {
        'name': name,
        'passportNumber': passportNumber,
        'passportExpiry': passportExpiry,
        'dateOfBirth': dateOfBirth,
        'nationality': nationality,
        'gender': gender,
      };

  /// The traveller as one printed line: name, passport, gender and
  /// every other register fact held, so an invoice line and its
  /// vendor bill show the whole record, not the name alone.
  String get detailLine => [
        name,
        if (passportNumber.isNotEmpty) 'Passport $passportNumber',
        if (gender.isNotEmpty) gender,
        if (dateOfBirth.isNotEmpty) 'DOB $dateOfBirth',
        if (nationality.isNotEmpty) nationality,
        if (passportExpiry.isNotEmpty) 'Passport expiry $passportExpiry',
      ].join(' · ');
}

class ListedTraveller extends TravellerDraft {
  const ListedTraveller(
      {required this.id,
      required super.name,
      super.passportNumber,
      super.passportExpiry,
      super.dateOfBirth,
      super.nationality,
      super.gender,
      this.source = '',
      this.account = '',
      this.posted = const [],
      this.otherThan = ''});

  factory ListedTraveller.fromMap(Map<String, dynamic> m) => ListedTraveller(
        id: '${m['id'] ?? ''}',
        name: '${m['name'] ?? ''}',
        passportNumber: '${m['passportNumber'] ?? ''}',
        passportExpiry: '${m['passportExpiry'] ?? ''}',
        dateOfBirth: '${m['dateOfBirth'] ?? ''}',
        nationality: '${m['nationality'] ?? ''}',
        gender: '${m['gender'] ?? ''}',
        source: '${m['source'] ?? ''}',
        account: '${m['account'] ?? ''}',
        posted: [
          for (final p in (m['posted'] as List? ?? const []))
            if (p is Map) TravellerPosting.fromMap(Map<String, dynamic>.from(p)),
        ],
      );

  final String id;

  /// The file it came from.
  final String source;

  /// The agent or customer account the register keeps them under.
  final String account;
  final List<TravellerPosting> posted;

  /// The invoice that has this name already, once somebody said in the
  /// Traveller Register that he is a different person from the one on it.
  /// '' for one nobody was asked about.
  final String otherThan;

  bool get isPosted => posted.isNotEmpty;

  Pilgrim toPilgrim() => Pilgrim(
      name: name,
      passportNumber: passportNumber,
      passportExpiry: passportExpiry,
      gender: gender);
}

// ── Reading an uploaded file ───────────────────────────────────────────

const kTravellerSheetHeaders = [
  'Name', 'Passport number', 'Passport expiry', 'Date of birth', 'Nationality',
  'Gender', //
];
const kTravellerSheetExample = [
  'Ali Raza', 'AB1234567', '2031-04-18', '1984-02-09', 'Pakistani', 'Male', //
];

const _months = [
  'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
  'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
];

String? _ymd(int y, int m, int d) {
  if (y < 100) y += y < 50 ? 2000 : 1900;
  final date = DateTime.utc(y, m, d);
  if (date.year != y || date.month != m || date.day != d) return null;
  String two(int n) => n.toString().padLeft(2, '0');
  return '$y-${two(m)}-${two(d)}';
}

/// A date as a sheet writes it, as `yyyy-MM-dd`. Empty stays empty;
/// null means it could not be read. Day comes first in `18/04/2031`.
String? sheetDate(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return '';
  var m = RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?:[T ].*)?$')
      .firstMatch(s);
  if (m != null) return _ymd(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  m = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{2}|\d{4})$').firstMatch(s);
  if (m != null) return _ymd(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!));
  m = RegExp(r'^(\d{1,2})[-/ ]([A-Za-z]{3})[A-Za-z]*[-/ ,]+(\d{2}|\d{4})$')
      .firstMatch(s);
  if (m != null) {
    final mo = _months.indexOf(m[2]!.toLowerCase());
    return mo < 0 ? null : _ymd(int.parse(m[3]!), mo + 1, int.parse(m[1]!));
  }
  // An Excel date cell: days since 30 Dec 1899.
  final serial = double.tryParse(s);
  if (serial != null && serial >= 1 && serial < 110000) {
    final d = DateTime.utc(1899, 12, 30).add(Duration(days: serial.floor()));
    return _ymd(d.year, d.month, d.day);
  }
  return null;
}

const _columns = <String, List<String>>{
  'name': [
    'name', 'fullname', 'travellername', 'travelername', 'passengername',
    'pilgrimname', 'paxname', 'guestname', 'nameasperpassport',
    'nameasinpassport', 'names', //
  ],
  'given': ['givenname', 'givennames', 'firstname'],
  'surname': ['surname', 'lastname', 'familyname'],
  'passport': [
    'passportnumber', 'passportno', 'passport', 'ppno', 'passportnum',
    'ppnumber', //
  ],
  'expiry': [
    'passportexpiry', 'expiry', 'expirydate', 'dateofexpiry',
    'passportexpirydate', 'doe', 'expiredate', //
  ],
  'dob': ['dateofbirth', 'dob', 'birthdate'],
  'nationality': ['nationality', 'country'],
  'gender': ['gender', 'sex', 'malefemale', 'mf'],
};

class TravellerSheet {
  const TravellerSheet(this.rows, this.problems);
  final List<TravellerDraft> rows;

  /// Rows left out, each with its row number in the file and why.
  final List<String> problems;
}

/// Reads a table whose first row names the columns. A row with a
/// problem is left out and listed; nothing is guessed.
TravellerSheet parseTravellerSheet(List<List<String>> table) {
  if (table.isEmpty) {
    return const TravellerSheet([], ['The file is empty.']);
  }
  final at = <String, int>{};
  for (var i = 0; i < table.first.length; i++) {
    final h = table.first[i].toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    for (final e in _columns.entries) {
      if (e.value.contains(h)) at.putIfAbsent(e.key, () => i);
    }
  }
  if (!at.containsKey('name') && !at.containsKey('given')) {
    return const TravellerSheet([], [
      'The first row must name the columns, and one of them must be '
          '"Name". Start from the sample file.',
    ]);
  }
  String cell(List<String> row, String key) {
    final i = at[key];
    return i == null || i >= row.length ? '' : row[i].trim();
  }

  final rows = <TravellerDraft>[];
  final problems = <String>[];
  final seen = <String>{};
  for (var r = 1; r < table.length; r++) {
    final row = table[r];
    final n = r + 1;
    final name = at.containsKey('name')
        ? cell(row, 'name')
        : [cell(row, 'given'), cell(row, 'surname')]
            .where((s) => s.isNotEmpty)
            .join(' ');
    final passport =
        cell(row, 'passport').toUpperCase().replaceAll(RegExp(r'\s'), '');
    final expiry = sheetDate(cell(row, 'expiry'));
    final dob = sheetDate(cell(row, 'dob'));
    if (name.isEmpty) {
      problems.add('Row $n has no name.');
    } else if (expiry == null) {
      problems.add('Row $n ($name): the passport expiry '
          '"${cell(row, 'expiry')}" is not a date.');
    } else if (dob == null) {
      problems.add('Row $n ($name): the date of birth '
          '"${cell(row, 'dob')}" is not a date.');
    } else if (!seen
        .add(passport.isNotEmpty ? 'p:$passport' : 'n:${name.toLowerCase()}')) {
      problems.add('Row $n ($name) is in the file twice.');
    } else {
      rows.add(TravellerDraft(
          name: name,
          passportNumber: passport,
          passportExpiry: expiry,
          dateOfBirth: dob,
          nationality: cell(row, 'nationality'),
          gender: switch (cell(row, 'gender').toLowerCase()) {
            'male' || 'm' => 'Male',
            'female' || 'f' => 'Female',
            _ => '',
          }));
    }
  }
  return TravellerSheet(rows, problems);
}

/// The table inside an uploaded `.xlsx` or `.csv`. Throws
/// [TravellerListFailure] in plain words when it cannot be read.
List<List<String>> travellerFileTable(String filename, Uint8List bytes) {
  final lower = filename.toLowerCase();
  final isZip = bytes.length > 3 && bytes[0] == 0x50 && bytes[1] == 0x4B;
  if (isZip) {
    try {
      return readXlsxRows(bytes);
    } on FormatException {
      throw const TravellerListFailure(
          'This Excel file could not be read. Save it again as Excel '
          'Workbook (.xlsx) or CSV, then upload it.');
    }
  }
  if (lower.endsWith('.xls') ||
      (bytes.length > 1 && bytes[0] == 0xD0 && bytes[1] == 0xCF)) {
    throw const TravellerListFailure(
        'Old .xls files cannot be read. In Excel choose Save As, then '
        'Excel Workbook (.xlsx) or CSV, and upload that file.');
  }
  var content = utf8.decode(bytes, allowMalformed: true);
  if (content.isNotEmpty && content.codeUnitAt(0) == 0xFEFF) {
    content = content.substring(1);
  }
  final first = content.split('\n').first;
  if (!first.contains(',')) {
    for (final sep in ['\t', ';']) {
      if (first.contains(sep)) {
        return [
          for (final line in const LineSplitter().convert(content))
            if (line.trim().isNotEmpty) line.split(sep),
        ];
      }
    }
  }
  return parseCsv(content);
}

// ── The API ────────────────────────────────────────────────────────────

class TravellerListFailure implements Exception {
  const TravellerListFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class TravellerListApi {
  Future<List<TravellerAccount>> accounts();
  Future<List<ListedTraveller>> travellers(String accountId);

  Future<({int added, int skipped})> importRows(String accountId,
      {required String source, required List<TravellerDraft> rows});

  /// Tags [ids] as posted to [booking]; returns the booking's invoice
  /// number, empty when it has none yet.
  Future<String> post(List<String> ids,
      {required String booking, String componentId = '', String service = ''});

  /// Tags [travellers] as posted to the agent/customer account for
  /// the document they were used on (an invoice, its vendor bill, a
  /// booking or a voucher). Status and link only — no money moves.
  /// Idempotent: the same document never posts a traveller twice.
  Future<int> postUse(List<ListedTraveller> travellers,
      {String invoice = '',
      String booking = '',
      String service = '',
      String accountName = '',
      String accountType = ''});

  Future<({int removed, int kept})> remove(List<String> ids);
}

class HttpTravellerListApi implements TravellerListApi {
  const HttpTravellerListApi();

  Future<Map<String, dynamic>> _call(String path,
      {Map<String, String>? query, Object? body}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const TravellerListFailure('Sign in again.');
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
      throw const TravellerListFailure(
          'Could not reach the server. Check your connection and try '
          'again.');
    }
    Map<String, dynamic> map = const {};
    try {
      final decoded = json.decode(r.body);
      if (decoded is Map) map = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    if (r.statusCode == 200 && map['ok'] == true) return map;
    final said = '${map['error'] ?? ''}';
    noteGatewayStatus(r.statusCode);
    throw TravellerListFailure(switch (r.statusCode) {
      401 => 'Sign in again.',
      403 => 'Your account is not allowed to do this. Ask the CEO office '
          'for the bookings permission.',
      413 => 'The file is too large. Split it and upload each part.',
      400 when said.isNotEmpty => said,
      _ => 'That did not work. Try again.',
    });
  }

  @override
  Future<List<TravellerAccount>> accounts() async {
    final m = await _call('/admin/traveller-accounts');
    return [
      for (final a in (m['accounts'] as List? ?? const []))
        if (a is Map) TravellerAccount.fromMap(Map<String, dynamic>.from(a)),
    ];
  }

  @override
  Future<List<ListedTraveller>> travellers(String accountId) async {
    final m = await _call('/admin/travellers', query: {'account': accountId});
    return [
      for (final t in (m['travellers'] as List? ?? const []))
        if (t is Map) ListedTraveller.fromMap(Map<String, dynamic>.from(t)),
    ];
  }

  @override
  Future<({int added, int skipped})> importRows(String accountId,
      {required String source, required List<TravellerDraft> rows}) async {
    final m = await _call('/admin/travellers/import', body: {
      'accountId': accountId,
      'source': source,
      'rows': [for (final r in rows) r.toJson()],
    });
    return (
      added: (m['added'] as num?)?.toInt() ?? 0,
      skipped: (m['skipped'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<String> post(List<String> ids,
      {required String booking,
      String componentId = '',
      String service = ''}) async {
    final m = await _call('/admin/travellers/post', body: {
      'ids': ids,
      'booking': booking,
      'componentId': componentId,
      'service': service,
    });
    return '${m['invoice'] ?? ''}';
  }

  @override
  Future<int> postUse(List<ListedTraveller> travellers,
      {String invoice = '',
      String booking = '',
      String service = '',
      String accountName = '',
      String accountType = ''}) async {
    final m = await _call('/admin/travellers/post-use', body: {
      'travellers': [
        for (final t in travellers)
          {
            ...t.toJson(),
            'account': t.account,
            if (t.otherThan.isNotEmpty) 'otherThan': t.otherThan,
          },
      ],
      'invoice': invoice,
      'booking': booking,
      'service': service,
      'accountName': accountName,
      'accountType': accountType,
    });
    return (m['posted'] as num?)?.toInt() ?? 0;
  }

  @override
  Future<({int removed, int kept})> remove(List<String> ids) async {
    final m = await _call('/admin/travellers/remove', body: {'ids': ids});
    return (
      removed: (m['removed'] as num?)?.toInt() ?? 0,
      kept: (m['kept'] as num?)?.toInt() ?? 0,
    );
  }
}

/// One person in the Traveller Register, with where they came from
/// and how far they have got.
class RegisterTraveller {
  const RegisterTraveller(
      {required this.key,
      required this.name,
      this.passportNumber = '',
      this.passportExpiry = '',
      this.dateOfBirth = '',
      this.nationality = '',
      this.gender = '',
      this.account = '',
      this.accountType = '',
      this.services = const [],
      this.batches = const [],
      this.invoices = const [],
      this.bookings = const [],
      this.status = 'Saved',
      this.sources = const [],
      this.linkCheck = '',
      this.linkInvoice = ''});

  factory RegisterTraveller.fromMap(Map<String, dynamic> m) {
    List<String> l(String k) =>
        [for (final x in (m[k] as List? ?? const [])) '$x'];
    return RegisterTraveller(
        key: '${m['key'] ?? ''}',
        name: '${m['name'] ?? ''}',
        passportNumber: '${m['passportNumber'] ?? ''}',
        passportExpiry: '${m['passportExpiry'] ?? ''}',
        dateOfBirth: '${m['dateOfBirth'] ?? ''}',
        nationality: '${m['nationality'] ?? ''}',
        gender: '${m['gender'] ?? ''}',
        account: '${m['account'] ?? ''}',
        accountType: '${m['accountType'] ?? ''}',
        services: l('services'),
        batches: l('batches'),
        invoices: l('invoices'),
        bookings: l('bookings'),
        status: '${m['status'] ?? 'Saved'}',
        sources: l('sources'),
        linkCheck: '${m['linkCheck'] ?? ''}',
        linkInvoice: '${m['linkInvoice'] ?? ''}');
  }

  final String key;
  final String name;
  final String passportNumber;
  final String passportExpiry;
  final String dateOfBirth;
  final String nationality;
  final String gender;
  final String account;
  final String accountType;
  final List<String> services;
  final List<String> batches;
  final List<String> invoices;
  final List<String> bookings;

  /// Saved, Imported, Agent linked or Posted.
  final String status;
  final List<String> sources;

  /// The name is on an invoice already, [linkInvoice], and no passport number
  /// says whether it is the same person: the whole sentence about it, '' for
  /// nobody else.
  final String linkCheck;
  final String linkInvoice;

  ListedTraveller toListed({String otherThan = ''}) => ListedTraveller(
      id: key,
      name: name,
      passportNumber: passportNumber,
      passportExpiry: passportExpiry,
      dateOfBirth: dateOfBirth,
      nationality: nationality,
      gender: gender,
      account: account,
      otherThan: otherThan);
}

/// Loads the Traveller Register from the server.
final travellerRegisterLoaderProvider =
    Provider<Future<List<RegisterTraveller>> Function()>((ref) => () async {
          final m = await const HttpTravellerListApi()
              ._call('/admin/traveller-register');
          return [
            for (final t in (m['travellers'] as List? ?? const []))
              RegisterTraveller.fromMap(Map<String, dynamic>.from(t as Map)),
          ];
        });

/// One step of a traveller's history.
typedef TimelineEvent = ({String at, String kind, String title, String detail});

/// A traveller's history and where each thing stands now.
typedef TravellerTimeline = ({
  String name,
  String passportNumber,
  List<TimelineEvent> now,
  List<TimelineEvent> events
});

/// Loads one traveller's history by Traveller Register key.
Future<TravellerTimeline> fetchTravellerTimeline(String key) async {
  final m = await const HttpTravellerListApi()
      ._call('/admin/traveller-timeline', query: {'key': key});
  List<TimelineEvent> l(String k) => [
        for (final e in (m[k] as List? ?? const []))
          if (e is Map)
            (
              at: '${e['at'] ?? ''}',
              kind: '${e['kind'] ?? ''}',
              title: '${e['title'] ?? ''}',
              detail: '${e['detail'] ?? ''}',
            ),
      ];
  return (
    name: '${m['name'] ?? ''}',
    passportNumber: '${m['passportNumber'] ?? ''}',
    now: l('now'),
    events: l('events'),
  );
}

final travellerListApiProvider =
    Provider<TravellerListApi>((ref) => const HttpTravellerListApi());
