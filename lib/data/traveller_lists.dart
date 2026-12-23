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
      this.nationality = ''});

  final String name;
  final String passportNumber;
  final String passportExpiry;
  final String dateOfBirth;
  final String nationality;

  Map<String, dynamic> toJson() => {
        'name': name,
        'passportNumber': passportNumber,
        'passportExpiry': passportExpiry,
        'dateOfBirth': dateOfBirth,
        'nationality': nationality,
      };
}

class ListedTraveller extends TravellerDraft {
  const ListedTraveller(
      {required this.id,
      required super.name,
      super.passportNumber,
      super.passportExpiry,
      super.dateOfBirth,
      super.nationality,
      this.source = '',
      this.posted = const []});

  factory ListedTraveller.fromMap(Map<String, dynamic> m) => ListedTraveller(
        id: '${m['id'] ?? ''}',
        name: '${m['name'] ?? ''}',
        passportNumber: '${m['passportNumber'] ?? ''}',
        passportExpiry: '${m['passportExpiry'] ?? ''}',
        dateOfBirth: '${m['dateOfBirth'] ?? ''}',
        nationality: '${m['nationality'] ?? ''}',
        source: '${m['source'] ?? ''}',
        posted: [
          for (final p in (m['posted'] as List? ?? const []))
            if (p is Map) TravellerPosting.fromMap(Map<String, dynamic>.from(p)),
        ],
      );

  final String id;

  /// The file it came from.
  final String source;
  final List<TravellerPosting> posted;

  bool get isPosted => posted.isNotEmpty;

  /// The register record this entry is: its own id is a saved-list
  /// entry's (`list:…`); one handed on by the register is a ref already.
  String get ref => id.isEmpty
      ? ''
      : id.startsWith('list:') || id.startsWith('row:')
          ? id
          : 'list:$id';

  /// The traveller on a booking, keeping the record they came from, so
  /// the booking's invoice links the same record (nothing is copied).
  Pilgrim toPilgrim() {
    final pp =
        passportNumber.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    final r = ref;
    return Pilgrim(
        name: name,
        passportNumber: passportNumber,
        passportExpiry: passportExpiry,
        ref: r,
        key: pp.isNotEmpty
            ? 'P:$pp'
            : r.startsWith('list:')
                ? 'L:${r.substring(5)}'
                : r.startsWith('row:')
                    ? 'R:${r.substring(4)}'
                    : '');
  }
}

// ── Reading an uploaded file ───────────────────────────────────────────

const kTravellerSheetHeaders = [
  'Name', 'Passport number', 'Passport expiry', 'Date of birth', 'Nationality', //
];
const kTravellerSheetExample = [
  'Ali Raza', 'AB1234567', '2031-04-18', '1984-02-09', 'Pakistani', //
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
          nationality: cell(row, 'nationality')));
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
      // Someone else holds the traveller: the server names who.
      400 || 409 when said.isNotEmpty => said,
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
  Future<({int removed, int kept})> remove(List<String> ids) async {
    final m = await _call('/admin/travellers/remove', body: {'ids': ids});
    return (
      removed: (m['removed'] as num?)?.toInt() ?? 0,
      kept: (m['kept'] as num?)?.toInt() ?? 0,
    );
  }
}

/// The seven words a traveller's state is said in, in the order a
/// traveller moves through them. The server works the word out from
/// what is stored (`functions/traveller-register.js`); it is never
/// stored itself.
const kTravellerStates = [
  'Imported',
  'Unposted',
  'Selected in Draft',
  'Allocated to Invoice',
  'Posted to Agent',
  'Posted to B2C Customer',
  'Cancelled or Reversed',
];

/// The states in which an invoice (or a booking) holds the record.
const kHoldingStates = {
  'Selected in Draft',
  'Allocated to Invoice',
  'Posted to Agent',
  'Posted to B2C Customer',
};

/// The service a posting service, an invoice category or a line's
/// words are about: `visa`, `ticket`, `hotel`, `transport`, `umrah`,
/// `tour` or `other`. The same words as the server's `serviceKeyOf`.
String serviceKeyOf(String x) {
  final s = x.trim().toLowerCase();
  if (s.isEmpty) return 'other';
  const keys = {'visa', 'ticket', 'hotel', 'transport', 'umrah', 'tour'};
  if (keys.contains(s)) return s;
  const depts = {
    'visas': 'visa',
    'ticketing': 'ticket',
    'grouptickets': 'ticket',
    'hotels': 'hotel',
    'tours': 'tour',
    'sales': 'other',
    'other': 'other',
  };
  final d = depts[s];
  if (d != null) return d;
  // Words: a visa or a ticket is that whatever else the line says
  // ("Umrah visa", "Group tickets"); otherwise the first service named.
  if (s.contains('visa')) return 'visa';
  if (RegExp(r'ticket|flight|\bair\b').hasMatch(s)) return 'ticket';
  final at = <String, int>{};
  void find(String key, RegExp re) {
    final m = re.firstMatch(s);
    if (m != null) at[key] = m.start;
  }

  find('hotel', RegExp(r'hotel'));
  find('umrah', RegExp(r'umrah|hajj|package'));
  find('transport', RegExp(r'transport|transfer'));
  find('tour', RegExp(r'\btours?\b|ziyarat'));
  if (at.isEmpty) return 'other';
  return (at.entries.toList()..sort((a, b) => a.value.compareTo(b.value)))
      .first
      .key;
}

/// One record behind a register traveller: a row of an imported sheet
/// (`row:…`) or a saved-list entry (`list:…`), with its own state.
class RegisterRecord {
  const RegisterRecord({
    required this.ref,
    this.source = '',
    this.service = '',
    this.serviceKey = '',
    this.importRef = '',
    this.file = '',
    this.account = '',
    this.accountType = '',
    this.agentCode = '',
    this.state = '',
    this.invoice = '',
    this.booking = '',
    this.partyName = '',
    this.partyType = '',
    this.postedAt = '',
    this.postingRef = '',
    this.reason = '',
    this.at = '',
    this.salePkr = 0,
    this.listAccountId = '',
  });

  factory RegisterRecord.fromMap(Map<String, dynamic> m) {
    String s(String k) => '${m[k] ?? ''}';
    return RegisterRecord(
        salePkr: (m['salePkr'] as num?) ?? 0,
        listAccountId: s('listAccountId'),
        ref: s('ref'),
        source: s('source'),
        service: s('service'),
        serviceKey: s('serviceKey'),
        importRef: s('importRef'),
        file: s('file'),
        account: s('account'),
        accountType: s('accountType'),
        agentCode: s('agentCode'),
        state: s('state'),
        invoice: s('invoice'),
        booking: s('booking'),
        partyName: s('partyName'),
        partyType: s('partyType'),
        postedAt: s('postedAt'),
        postingRef: s('postingRef'),
        reason: s('reason'),
        at: s('at'));
  }

  /// `row:…` or `list:…`: what an invoice line links.
  final String ref;

  /// `sheet` or `list`.
  final String source;
  final String service;
  final String serviceKey;

  /// The import's reference (its batch) and the file it came from.
  final String importRef;
  final String file;

  /// The agent or customer the record is under, with the agent's code.
  final String account;
  final String accountType;
  final String agentCode;

  /// One of [kTravellerStates].
  final String state;
  final String invoice;
  final String booking;

  /// Who the invoice is for (agent or B2C customer) and which.
  final String partyName;
  final String partyType;
  final String postedAt;
  final String postingRef;

  /// Why it was cancelled or reversed, and when the state began.
  final String reason;
  final String at;

  /// What the imported sheet sells it for, in rupees (0 when it says
  /// nothing, and for a saved-list entry).
  final num salePkr;

  /// The account whose saved list the entry is in; '' for a sheet row.
  /// Kept when an invoice files the entry under the party it bills.
  final String listAccountId;

  /// An invoice or a booking holds this record.
  bool get holding =>
      kHoldingStates.contains(state) &&
      (invoice.isNotEmpty || booking.isNotEmpty);

  /// The service this record is for, as a key.
  String get serviceWord =>
      serviceKey.isNotEmpty ? serviceKey : serviceKeyOf(service);

  /// The agent or customer, with the agent's code when it is theirs.
  String get party {
    final who = partyName.isNotEmpty ? partyName : account;
    final own = partyName.isEmpty || partyName == account;
    return agentCode.isNotEmpty && who.isNotEmpty && own
        ? '$who ($agentCode)'
        : who;
  }

  /// Held by an invoice or booking other than [invoice] / [booking].
  bool heldElsewhere({String invoice = '', String booking = ''}) {
    if (!holding) return false;
    if (this.invoice.isNotEmpty) return this.invoice != invoice;
    return this.booking != booking;
  }
}

/// The records of one person an invoice can bill for [serviceKey], as
/// the server decides (traveller-allocation.js link()): a sheet row no
/// other invoice holds (a row holds one invoice whatever the service),
/// and a saved-list entry no other invoice or booking holds for that
/// same service (an entry holds one invoice a service). Never a record
/// someone else holds: a person with none cannot be billed here.
List<RegisterRecord> usableRecords(
    List<RegisterRecord> records, String serviceKey,
    {String invoice = '', String booking = ''}) {
  final out = <RegisterRecord>[];
  final seen = <String>{};
  for (final r in records) {
    if (r.ref.isEmpty || seen.contains(r.ref)) continue;
    // A saved-list entry is one record a hold: every hold on it counts.
    final same = [
      for (final x in records)
        if (x.ref == r.ref) x,
    ];
    final usable = r.ref.startsWith('list:')
        ? !same.any((x) =>
            x.heldElsewhere(invoice: invoice, booking: booking) &&
            x.serviceKey == serviceKey)
        : !same.any((x) => x.heldElsewhere(invoice: invoice, booking: booking));
    if (usable) {
      seen.add(r.ref);
      out.add(r);
    }
  }
  return out;
}

/// The record a use for [serviceKey] takes from [records]: the record
/// for that service, else a saved-list entry (it serves any service),
/// else the first record free to bill ([usableRecords], the server's own
/// rule). Never one another invoice or booking holds: '' when none is
/// free.
String recordFor(List<RegisterRecord> records, String serviceKey,
    {String invoice = '', String booking = ''}) {
  final free =
      usableRecords(records, serviceKey, invoice: invoice, booking: booking);
  for (final r in free) {
    if (r.serviceKey == serviceKey) return r.ref;
  }
  for (final r in free) {
    if (r.ref.startsWith('list:')) return r.ref;
  }
  return free.isEmpty ? '' : free.first.ref;
}

/// Why a person cannot be ticked for an invoice of one service: the
/// record that holds them, and whether it holds them for that same
/// service (owner decision D1: Accounts may allow a second invoice with
/// a reason, when the person has a record free to bill) or holds their
/// only record (a sheet row on another invoice, whatever the service).
typedef RegisterBlock = ({RegisterRecord held, bool sameService, bool canAllow});

/// One person in the Traveller Register, with where they came from
/// and how far they have got.
class RegisterTraveller {
  const RegisterTraveller(
      {required this.key,
      required this.name,
      this.passportNumber = '',
      this.passportExpiry = '',
      this.nationality = '',
      this.account = '',
      this.accountType = '',
      this.services = const [],
      this.batches = const [],
      this.invoices = const [],
      this.bookings = const [],
      this.status = 'Saved',
      this.sources = const [],
      this.records = const [],
      this.warning = '',
      this.addedAt = ''});

  factory RegisterTraveller.fromMap(Map<String, dynamic> m) {
    List<String> l(String k) =>
        [for (final x in (m[k] as List? ?? const [])) '$x'];
    return RegisterTraveller(
        key: '${m['key'] ?? ''}',
        name: '${m['name'] ?? ''}',
        passportNumber: '${m['passportNumber'] ?? ''}',
        passportExpiry: '${m['passportExpiry'] ?? ''}',
        nationality: '${m['nationality'] ?? ''}',
        account: '${m['account'] ?? ''}',
        accountType: '${m['accountType'] ?? ''}',
        services: l('services'),
        batches: l('batches'),
        invoices: l('invoices'),
        bookings: l('bookings'),
        status: '${m['status'] ?? 'Saved'}',
        sources: l('sources'),
        records: [
          for (final r in (m['records'] as List? ?? const []))
            if (r is Map) RegisterRecord.fromMap(Map<String, dynamic>.from(r)),
        ],
        warning: '${m['warning'] ?? ''}',
        addedAt: '${m['addedAt'] ?? ''}');
  }

  /// Every record behind this person; empty from an older server.
  final List<RegisterRecord> records;

  /// The server's warning when an invoice holds them, e.g. "On
  /// MF-INV-… for Al Noor Travels".
  final String warning;
  final String addedAt;

  /// A record an invoice (or booking) other than [invoice] / [booking]
  /// holds; null when none does.
  RegisterRecord? heldElsewhere({String invoice = '', String booking = ''}) {
    for (final r in records) {
      if (r.heldElsewhere(invoice: invoice, booking: booking)) return r;
    }
    return null;
  }

  /// A record that stops this person being billed for [serviceKey]
  /// here, as the server decides; null when nothing does. Held for the
  /// same service by another invoice or booking (owner decision D1;
  /// the service compared as stored, so a booking tag that names no
  /// service holds none), or every record they have held elsewhere.
  /// Another service on a record free to bill is allowed.
  RegisterRecord? blockedFor(String serviceKey,
          {String invoice = '', String booking = ''}) =>
      blockFor(serviceKey, invoice: invoice, booking: booking)?.held;

  /// [blockedFor], saying whether the hold is for the same service and
  /// whether Accounts could allow a second invoice (a record is free).
  RegisterBlock? blockFor(String serviceKey,
      {String invoice = '', String booking = ''}) {
    if (records.isEmpty) return null;
    final free =
        usableRecords(records, serviceKey, invoice: invoice, booking: booking);
    for (final r in records) {
      if (r.serviceKey.isNotEmpty &&
          r.serviceKey == serviceKey &&
          r.heldElsewhere(invoice: invoice, booking: booking)) {
        return (held: r, sameService: true, canAllow: free.isNotEmpty);
      }
    }
    if (free.isNotEmpty) return null;
    for (final r in records) {
      if (r.heldElsewhere(invoice: invoice, booking: booking)) {
        return (held: r, sameService: false, canAllow: false);
      }
    }
    return null;
  }

  /// The warning to show beside them, in words; '' when nobody else
  /// holds them.
  String warningFor({String invoice = '', String booking = ''}) {
    final r = heldElsewhere(invoice: invoice, booking: booking);
    if (r == null) return '';
    if (warning.isNotEmpty) return warning;
    final on = r.invoice.isNotEmpty ? r.invoice : 'booking ${r.booking}';
    final party = r.party;
    return 'Already on $on${party.isEmpty ? '' : ' for $party'} '
        '(${r.state})';
  }

  /// The record that says where they stand now: the newest live one,
  /// else the newest of all.
  RegisterRecord? get current {
    RegisterRecord? best;
    for (final r in records) {
      if (best == null ||
          (r.holding && !best.holding) ||
          (r.holding == best.holding && r.at.compareTo(best.at) > 0)) {
        best = r;
      }
    }
    return best;
  }

  final String key;
  final String name;
  final String passportNumber;
  final String passportExpiry;
  final String nationality;
  final String account;
  final String accountType;
  final List<String> services;
  final List<String> batches;
  final List<String> invoices;
  final List<String> bookings;

  /// One of [kTravellerStates]; an older server says Saved, Imported,
  /// Agent linked or Posted.
  final String status;
  final List<String> sources;

  /// The person as a list entry. Its id is one of their records
  /// (`row:…` / `list:…`), never the register key, which no invoice
  /// can link; '' when an older server sent no records.
  ListedTraveller toListed() => ListedTraveller(
      id: records.isEmpty ? '' : records.first.ref,
      name: name,
      passportNumber: passportNumber,
      passportExpiry: passportExpiry,
      nationality: nationality);

  /// The person on a booking ([booking]), with the record a use for
  /// [serviceKey] takes ([recordFor]; '' for the booking's whole list).
  Pilgrim toPilgrim({String serviceKey = '', String booking = ''}) => Pilgrim(
      name: name,
      passportNumber: passportNumber,
      passportExpiry: passportExpiry,
      ref: recordFor(records, serviceKey, booking: booking),
      key: key);
}

/// The register line of a traveller just typed: by passport, else by
/// the saved-list entry the import made, which is the one entry with
/// that name in that account's list (the server keys an entry on the
/// account and the name). Never another account's person of the same
/// name.
RegisterTraveller? typedTravellerIn(
  Iterable<RegisterTraveller> lines, {
  required String name,
  String passport = '',
  String accountId = '',
}) {
  String norm(String x) => x.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  final pp = passport.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
  for (final t in lines) {
    if (pp.isNotEmpty) {
      if (t.key == 'P:$pp') return t;
      continue;
    }
    if (norm(t.name) != norm(name) || t.key.startsWith('P:')) continue;
    if (t.records.any((r) =>
        r.ref.startsWith('list:') && r.listAccountId == accountId)) {
      return t;
    }
  }
  return null;
}

/// What the register is asked for: a search, filters and a page.
class RegisterQuery {
  const RegisterQuery(
      {this.q = '',
      this.status = '',
      this.service = '',
      this.account = '',
      this.limit = 100,
      this.after = '',
      this.pick = false});

  /// Name, passport, traveller id, import reference, file, agent name
  /// or code, invoice, booking or status.
  final String q;
  final String status;
  final String service;
  final String account;
  final int limit;

  /// Where the next page starts ([RegisterPage.next]).
  final String after;

  /// Chosen for an invoice: the whole register is searched (owner
  /// decision D2), whatever desk asks.
  final bool pick;

  /// The first page with no search and no filter.
  bool get isFirst =>
      q.isEmpty &&
      status.isEmpty &&
      service.isEmpty &&
      account.isEmpty &&
      after.isEmpty;

  Map<String, String> get params => {
        if (q.trim().isNotEmpty) 'q': q.trim(),
        if (status.isNotEmpty) 'status': status,
        if (service.isNotEmpty) 'service': service,
        if (account.isNotEmpty) 'account': account,
        'limit': '$limit',
        if (after.isNotEmpty) 'after': after,
        if (pick) 'pick': '1',
      };

  RegisterQuery copyWith(
          {String? q,
          String? status,
          String? service,
          String? account,
          String? after}) =>
      RegisterQuery(
          q: q ?? this.q,
          status: status ?? this.status,
          service: service ?? this.service,
          account: account ?? this.account,
          limit: limit,
          after: after ?? this.after,
          pick: pick);

  @override
  bool operator ==(Object other) =>
      other is RegisterQuery &&
      other.q == q &&
      other.status == status &&
      other.service == service &&
      other.account == account &&
      other.limit == limit &&
      other.after == after &&
      other.pick == pick;

  @override
  int get hashCode => Object.hash(q, status, service, account, limit, after, pick);
}

/// One page of the register.
class RegisterPage {
  const RegisterPage(
      {this.travellers = const [],
      this.total = 0,
      this.next = '',
      this.searched = true});

  factory RegisterPage.fromMap(Map<String, dynamic> m) {
    final list = [
      for (final t in (m['travellers'] as List? ?? const []))
        if (t is Map) RegisterTraveller.fromMap(Map<String, dynamic>.from(t)),
    ];
    return RegisterPage(
        travellers: list,
        total: (m['total'] as num?)?.toInt() ?? list.length,
        next: '${m['next'] ?? ''}',
        // An older server sends the whole register and no total: the
        // search is then done here, as before.
        searched: m.containsKey('total'));
  }

  final List<RegisterTraveller> travellers;
  final int total;
  final String next;

  /// The server searched and filtered; false from an older server.
  final bool searched;
}

typedef RegisterLoader = Future<RegisterPage> Function(RegisterQuery query);

/// The search an older server cannot do, done on the list it sent.
List<RegisterTraveller> searchRegister(
    List<RegisterTraveller> all, RegisterQuery query) {
  final q = query.q.trim().toLowerCase();
  return [
    for (final t in all)
      if ((query.status.isEmpty || t.status == query.status) &&
          (query.service.isEmpty ||
              t.services.any((s) => serviceKeyOf(s) == query.service) ||
              t.records.any((r) => r.serviceWord == query.service)) &&
          (query.account.isEmpty || t.account == query.account) &&
          (q.isEmpty ||
              [
                t.name,
                t.passportNumber,
                t.key,
                t.account,
                t.status,
                ...t.batches,
                ...t.invoices,
                ...t.bookings,
                for (final r in t.records) ...[
                  r.ref,
                  r.importRef,
                  r.file,
                  r.account,
                  r.agentCode,
                  r.partyName,
                  r.invoice,
                  r.booking,
                  r.state,
                ],
              ].any((s) => s.toLowerCase().contains(q))))
        t,
  ];
}

/// Loads a page of the Traveller Register from the server.
final travellerRegisterLoaderProvider =
    Provider<RegisterLoader>((ref) => (query) async {
          final m = await const HttpTravellerListApi()
              ._call('/admin/traveller-register', query: query.params);
          return RegisterPage.fromMap(m);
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
