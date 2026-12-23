// The Posting Center server for the lists and the import. What it answers
// is JSON as the real one writes it (the column lists, the notes, a price
// with its sum, the accounts of a sheet), and goes through the console's
// own reading of it.
//
// Every name, hotel, account and number is made up.
import 'dart:convert';
import 'dart:io';

import 'package:mavensfly/data/service_posting.dart';

import 'fake_posting_server.dart';

typedef Json = Map<String, dynamic>;

Json _col(String key, String label, String type) =>
    {'key': key, 'label': label, 'type': type};

/// The hotel service of 22 December: every field it reads, its template
/// and what the lists show.
final kHotelFieldsJson = [
  {..._col('name', 'Guest name', 'text'), 'required': true},
  {..._col('hotel', 'Hotel', 'text'), 'required': true},
  {..._col('city', 'City', 'text'), 'need': true},
  {..._col('checkIn', 'Check-in', 'date'), 'need': true},
  {..._col('checkOut', 'Check-out', 'date'), 'need': true},
  _col('rooms', 'Rooms', 'int'),
  _col('guests', 'Guests', 'int'),
  _col('roomType', 'Room type', 'text'),
  _col('confirmationNumber', 'Confirmation number', 'text'),
  _col('agent', 'Agent', 'text'),
  _col('salePkr', 'Sale amount (PKR)', 'money'),
  _col('note', 'Note', 'text'),
];
final kHotelColumns = {
  'table': [
    _col('name', 'Guest name', 'text'),
    _col('hotel', 'Hotel', 'text'),
    _col('checkIn', 'Check-in', 'date'),
    _col('checkOut', 'Check-out', 'date'),
    _col('confirmationNumber', 'Confirmation number', 'text'),
  ],
  'wide': [
    _col('name', 'Guest name', 'text'),
    _col('hotel', 'Hotel', 'text'),
    _col('city', 'City', 'text'),
    _col('checkIn', 'Check-in', 'date'),
    _col('checkOut', 'Check-out', 'date'),
    _col('nights', 'Nights', 'int'),
    _col('rooms', 'Rooms', 'int'),
    _col('guests', 'Guests', 'int'),
    _col('roomType', 'Room type', 'text'),
    _col('confirmationNumber', 'Confirmation number', 'text'),
  ],
  'line': [
    _col('hotel', 'Hotel', 'text'),
    _col('checkIn', 'Check-in', 'date'),
    _col('checkOut', 'Check-out', 'date'),
    _col('nights', 'Nights', 'int'),
    _col('rooms', 'Rooms', 'int'),
    _col('guests', 'Guests', 'int'),
  ],
};

/// The hotel template, from the file the server is held to.
final List<List<String>> kHotelTemplate = () {
  final sheets = jsonDecode(File('tool/rules/fixtures/posting-templates.json')
      .readAsStringSync()) as Json;
  final hotel = (sheets['templates'] as Json)['hotel'] as Json;
  return [
    for (final row in ['headings', 'example'])
      List<String>.from(hotel[row] as List),
  ];
}();

/// SAR 470 a room a night for 2 rooms and 4 nights, as the server works it
/// out; [rate] of the selling or the vendor's side.
Json perRoomNight(num rate, {num roe = 77, int rooms = 2, int nights = 4}) {
  String n(num v) => v.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  final qty = rooms * nights, unit = rate * roe;
  return {
    'basis': 'perRoomNight', 'rate': rate, 'currency': 'SAR', 'roe': roe,
    'roeSource': 'daily', 'roeDate': '2026-12-22', 'roeReason': '',
    'rooms': rooms, 'nights': nights, 'persons': 4, 'qty': qty,
    'unitPkr': unit, 'amountFx': rate * qty, 'amountPkr': unit * qty,
    'words': 'SAR ${n(rate)} × $rooms rooms × $nights nights = '
        'SAR ${n(rate * qty)} at $roe = PKR ${n(unit * qty)}',
  };
}

/// One hotel row as `/admin/posting/rows` sends it.
Json stay(int line, String name,
    {String hotel = 'Sample Tower Makkah',
    String city = 'Makkah',
    String checkIn = '2027-01-10',
    String checkOut = '2027-01-14',
    int nights = 4,
    int rooms = 2,
    int guests = 4,
    String hcn = '',
    (String, String) agent = ('AG7', 'Test Tours One'),
    Json? pricing,
    num sale = 0,
    Json? cost,
    List<String> notes = const [],
    List<String> errors = const [],
    String invoice = '',
    String payment = 'Payment Pending'}) {
  final failed = errors.isNotEmpty, posted = invoice.isNotEmpty;
  final rupees = pricing == null ? sale : pricing['amountPkr'] as num;
  final reasons = failed
      ? ['Validation required']
      : [
          if (!posted && agent.$1.isEmpty) 'Agent not selected',
          if (!posted && rupees <= 0) 'Rate required',
        ];
  return {
    'id': 'h$line', 'service': 'hotel', 'batch': 'B20261222070500ABCD',
    'line': line, 'travel': {'departure': '', 'return': '', 'returned': ''},
    'fields': {
      'name': name, 'hotel': hotel, 'city': city, 'checkIn': checkIn,
      'checkOut': checkOut, 'nights': nights, 'rooms': rooms,
      'guests': guests, 'roomType': 'Double',
      'confirmationNumber': hcn.isEmpty ? 'HCN0000$line' : hcn,
      'agent': 'Sample Tours', 'salePkr': rupees, 'note': '',
    },
    'errors': errors, 'notes': notes, 'pricing': pricing,
    'pricedAt': pricing == null ? null : {
      'currency': 'SAR', 'amount': pricing['amountFx'], 'rate': pricing['roe'],
    },
    'description': '', 'state': failed ? 'failed' : 'imported',
    'agentId': failed ? '' : agent.$1, 'agentName': failed ? '' : agent.$2,
    'allocatedBy': '', 'allocatedAt': '',
    'importedBy': 'hotel.desk@example.test',
    'importedAt': '2026-12-22T07:05:00.000Z', 'source': 'hotel-group.xlsx',
    'posting': !posted ? null : {
      'ref': 'MF-PST-20261222-0003', 'invoice': invoice, 'amountPkr': rupees,
      'by': 'Test Accounts', 'at': '2026-12-22T08:10:00.000Z',
      'description': '',
    },
    'reversals': <Json>[], 'edits': <Json>[],
    'missing': [if (city.isEmpty) 'City'], 'reasons': reasons,
    'postError': '', 'cost': cost, 'paidPkr': 0,
    'invoiceTotalPkr': posted ? rupees : 0,
    'status': {
      'import': failed ? 'Failed' : 'Imported',
      'allocation': failed
          ? '' : agent.$1.isEmpty ? 'Not Allocated' : 'Allocated',
      'posting': failed
          ? '' : posted ? 'Posted to Agent Account'
              : 'Not Posted to Agent Account',
      'payment': posted ? payment : '',
    },
    'block': reasons.join('. '), 'linkCheck': '',
  };
}

/// The hotel screen of the design's picture (part E.1), and one stay that
/// is posted with its vendor bill.
List<Json> hotelScreenRows() => [
      stay(2, 'Traveller One', city: ''),
      stay(3, 'Traveller Two', checkIn: '2027-01-14', checkOut: '2027-01-20',
          nights: 6, hotel: 'Sample Plaza Madinah', city: 'Madinah'),
      stay(4, 'Traveller Three', guests: 0,
          notes: const ['Guests "2 adults" not read; fill in later.']),
      stay(5, 'Traveller Four', pricing: perRoomNight(470)),
      stay(6, 'Traveller Five', checkIn: '2027-01-14', checkOut: '2027-01-10',
          nights: 0, errors: const ['Check-out is before check-in.']),
      stay(7, 'Traveller Six', agent: ('', '')),
      stay(8, 'Traveller Seven', pricing: perRoomNight(470),
          invoice: 'MF-INV-20261222-0003',
          cost: {
            'vendorId': 'VN3', 'vendorName': 'Test Vendor One',
            'costPkr': 246400, 'bill': 'MF-INV-20261222-0003-COST-1',
            'fx': {'currency': 'SAR', 'amount': 3200, 'rate': 77},
            'pricing': perRoomNight(400),
          }),
    ];

Json _accountJson(String sheet, int rows,
        {String id = '', String name = '', String code = '', String how = '',
        String by = '', String at = ''}) =>
    {
      'sheet': sheet, 'key': sheet.toLowerCase(), 'rows': rows, 'agentId': id,
      'agentName': name, 'code': code, 'how': how, 'by': by, 'at': at,
    };

/// The check of `hotel-group.xlsx` in the design's picture (part E.1): 16
/// rows, 13 valid, 2 with problems, 1 already imported.
Json hotelCheckAnswer() {
  Json row(int line, String name,
      {String agent = 'Sample Tours',
      String checkIn = '2027-01-10',
      String checkOut = '2027-01-14',
      int nights = 4,
      int guests = 4,
      String hotel = 'Sample Tower Makkah',
      List<String> errors = const [],
      String already = '',
      List<String> notes = const []}) =>
      {
        'line': line,
        'fields': {
          'name': name, 'hotel': hotel, 'city': 'Makkah', 'checkIn': checkIn,
          'checkOut': checkOut, 'nights': nights, 'rooms': 2,
          'guests': guests, 'roomType': '', 'confirmationNumber': '',
          'agent': agent, 'salePkr': 77, 'note': '',
        },
        'errors': errors, 'already': already, 'notes': notes,
        'agentName': agent == 'Sample Tours' ? 'Test Tours One' : '',
      };
  return {
    'ok': true, 'dryRun': true,
    'count': {'total': 16, 'valid': 13, 'invalid': 2, 'duplicates': 1},
    'accounts': [
      _accountJson('Sample Tours', 13, id: 'AG7', name: 'Test Tours One',
          code: 'AG-0007', how: 'remembered', by: 'Hotel Desk',
          at: '2026-12-22T06:40:00.000Z'),
      _accountJson('Demo Travels', 3),
    ],
    'unread': ['Vendor', 'Cost (SAR)'],
    'notes': [
      'Check-in read day-first: 10/01/2027 = 10 Jan 2027. Not right? Cancel '
          'and fix the sheet.',
      'Check-out read day-first: 14/01/2027 = 14 Jan 2027. Not right? Cancel '
          'and fix the sheet.',
      'Sale amount is 77 on all 16 rows. Is this a price?',
    ],
    'columns': kHotelColumns['table'],
    'rows': [
      row(2, 'Traveller One'),
      row(3, 'Traveller Two', checkIn: '2027-01-14', checkOut: '2027-01-20',
          nights: 6, hotel: 'Sample Plaza Madinah'),
      row(4, 'Sample Tours', notes: const [
        "Guest name is an agent's name. Is this the traveller?",
      ]),
      row(5, 'Traveller Four', agent: 'Demo Travels'),
      row(6, 'Traveller Five', checkIn: '2027-01-14', checkOut: '2027-01-10',
          nights: 0, errors: const ['Check-out is before check-in.']),
      row(7, 'Traveller Six',
          already: 'Already imported and posted (MF-INV-20261222-0003).'),
      row(8, 'Traveller Seven', guests: 0, notes: const [
        'Guests "2 adults" not read; fill in later.',
      ]),
      row(9, 'Traveller Eight', agent: 'Demo Travels'),
      row(10, 'Traveller Nine', agent: 'Demo Travels', errors: const [
        'Check-out "after Umrah" is not a date.',
      ], checkOut: 'after Umrah', nights: 0),
      for (var i = 11; i <= 17; i++) row(i, 'Traveller ${_numbers[i - 11]}'),
    ],
  };
}

/// The check of a sheet that knows more of bookings which are there: line
/// 2 is good; 3 and 4 know more of one, 5 may be one of two, 6 is the same
/// with nothing to add, and whatever follows is good.
Json likeCheckAnswer({int of = 5}) {
  const hcn = {'key': 'confirmationNumber', 'label': 'Confirmation number',
    'value': 'HCNTEST1'};
  const room = {'key': 'roomType', 'label': 'Room type', 'value': 'Double'};
  Json like(int line, {List<Json> adds = const [], Json? other}) {
    const who = '(Traveller One, Sample Tower Makkah)';
    final row = 'row $line of stays-dec.xlsx $who';
    return {
      'id': 'there-$line', 'line': line, 'source': 'stays-dec.xlsx',
      'name': 'Traveller One', 'invoice': '', 'answer': '',
      'words': 'Looks like the booking of $row'
          '${other == null ? '' : ' or ${other['words']}'}. '
          '${other != null ? 'Which one is it, or is it a new one?'
              : '${adds.isEmpty ? 'The same one' : 'Fill it in'}, or a new '
                  'one?'}',
      'adds': adds,
      if (other != null) 'others': [other],
    };
  }

  const twoWho = '(Traveller One, Sample Plaza Madinah)';
  final a = hotelCheckAnswer();
  final rows = [
    for (final r in (a['rows'] as List).cast<Json>().take(of))
      {...r, 'errors': const [], 'notes': const [], 'already': ''},
  ];
  final likes = {
    3: like(4, adds: [hcn]), 4: like(7, adds: [hcn, room]),
    5: like(8, adds: [hcn], other: {
      ...like(9, adds: [room]), 'words': 'row 9 of stays-dec.xlsx $twoWho',
    }),
    6: like(12),
  };
  for (final r in rows) {
    final l = likes[r['line']];
    if (l != null) r.addAll({'like': l, 'already': l['words']});
  }
  return {
    ...a, 'accounts': const [], 'notes': const [], 'unread': const [],
    'count': {'total': of, 'valid': of - 4, 'invalid': 0, 'duplicates': 4,
      'asked': 4},
    'rows': rows,
  };
}

const _numbers = ['Ten', 'Eleven', 'Twelve', 'Thirteen', 'Fourteen',
  'Fifteen', 'Sixteen'];

class FakeImportServer extends FakePostingServer {
  FakeImportServer({List<Json>? stays, Json? answer})
      : stays = stays ?? hotelScreenRows(),
        answer = answer ?? hotelCheckAnswer(),
        super({});

  /// The hotel rows, and what a check of a sheet answers.
  List<Json> stays;
  Json answer;

  /// Fields, template and columns the board is sent with. No columns: a
  /// server from before they were.
  Json? columns = kHotelColumns;
  List<Json> hotelFields = kHotelFieldsJson;
  List<List<String>> template = kHotelTemplate;

  List<Json> imports = [
    {'id': 'B20261222070500ABCD', 'service': 'hotel',
      'source': 'hotel-group.xlsx', 'by': 'hotel.desk@example.test',
      'byName': 'Hotel Desk', 'at': '2026-12-22T07:05:00.000Z', 'total': 7,
      'valid': 6, 'invalid': 1, 'duplicates': 0},
  ];

  /// Why the sheet is refused, and why a check or an import fails.
  String? refuse;
  PostingFailure? failCheck, failImport;

  /// What was stored: the accounts sent with each import, and what was
  /// answered about its lines.
  final stored = <Map<String, String>>[];
  final storedLines = <Map<int, String>>[];

  /// Lines that would not be a good booking when filled in, with why, and
  /// lines whose booking is gone when the import comes; and a server that
  /// asks but takes no answer yet.
  Map<int, String> noFill = {}, gone = {};
  bool deaf = false;

  /// [r] with the answer [said] to its question, counted in [count].
  void _answer(Json r, String said, Json count) {
    final like = r['like'] as Json, line = r['line'] as int;
    final others = [for (final o in like['others'] ?? const []) o as Json];
    void add(String key, int n) => count[key] = (count[key] as int? ?? 0) + n;
    if (deaf || said.isEmpty) return;
    if (said != 'new' && noFill.containsKey(line)) {
      like['words'] = '${like['words']} It cannot be filled in: ${noFill[line]}';
      r['already'] = like['words'];
      return;
    }
    // The one that was shown first is "fill", also when it came by its id.
    like['answer'] = said == like['id'] ? 'fill' : said;
    add('asked', -1);
    if (said == 'new') {
      r['already'] = '';
      add('duplicates', -1);
      add('valid', 1);
      return;
    }
    final to = others.where((o) => o['id'] == said).firstOrNull ?? like;
    final adds = to['adds'] as List;
    r['already'] = adds.isEmpty
        ? 'Already imported.'
        : 'Fills in row ${to['line']} of ${to['source']}.';
    add('filled', 1);
  }

  static const _parties = {
    'AG7': ('Test Tours One', 'AG-0007'),
    'AG8': ('Test Tours Two', 'AG-0008'),
    'CU1': ('Test Customer', 'CU-0001'),
  };
  static List<Json> _list(String prefix) => [
        for (final p in _parties.entries)
          if (p.key.startsWith(prefix))
            {'id': p.key, 'name': p.value.$1, 'code': p.value.$2},
      ];

  /// Through text and back, as over the wire.
  static Json _wire(Json m) => jsonDecode(jsonEncode(m)) as Json;

  @override
  Future<PostingBoard> board(String service) async {
    if (service != 'hotel') return super.board(service);
    boards++;
    return HttpServicePostingApi.boardOf(service, _wire({
      'ok': true, 'service': 'hotel', 'label': 'Hotel',
      'fields': hotelFields, 'template': template,
      if (columns != null) 'columns': columns,
      'rows': [
        for (final r in stays)
          // Vendor and cost are Accounts' to see.
          canPost ? r : {...r, 'cost': null},
      ],
      'agents': _list('AG'),
      'customers': canPost ? _list('CU') : const <Json>[],
      'vendors': !canPost ? const <Json>[] : const [
        {'id': 'VN3', 'name': 'Test Vendor One', 'code': 'VN-0003'},
        {'id': 'VN9', 'name': 'Test Vendor Two', 'code': 'VN-0009'},
      ],
      'batches': imports, 'reversals': const <Json>[],
      'services': const ['visa', 'hotel'],
      'canImport': canImport, 'canPost': canPost, 'canSetDates': true,
      'canDelete': canDelete,
    }));
  }

  @override
  Future<PostingSummary> summary() async {
    final open = stays.where((r) => r['posting'] == null);
    int n(String why) =>
        open.where((r) => (r['reasons'] as List).contains(why)).length;
    final hotel = PostingCount(
        total: stays.length,
        posted: stays.length - open.length,
        unposted: open.length,
        ready: open.where((r) => (r['reasons'] as List).isEmpty).length,
        noAgent: n('Agent not selected'),
        noRate: n('Rate required'),
        invalid: n('Validation required'));
    return PostingSummary(
        all: hotel,
        services: {'hotel': hotel},
        labels: const {'visa': 'Visa', 'hotel': 'Hotel'});
  }

  /// As the server: a name takes the account chosen for it, "" is
  /// "No account"; only a real import stores and remembers.
  @override
  Future<ImportResult> import(String service, String source,
      List<List<String>> table,
      {required bool dryRun, Map<String, String> accounts = const {}}) async {
    calls.add('${dryRun ? 'check' : 'store'} $source, ${table.length - 1} '
        'rows${accounts.isEmpty ? '' : ', $accounts'}');
    sheets.add((service: service, source: source, stored: !dryRun));
    await holdImport?.future;
    if (refuse case final why?) throw PostingFailure(why);
    if ((dryRun ? failCheck : failImport) case final why?) throw why;
    final said = _wire(answer);
    if (said['accounts'] case final List<dynamic> all) {
      for (final a in all.cast<Json>()) {
        final id = accounts[a['key']];
        if (id == null) continue;
        final to = _parties[id];
        a.addAll({'agentId': id, 'agentName': to?.$1 ?? '',
          'code': to?.$2 ?? '', 'how': id.isEmpty ? 'none' : 'chosen',
          'by': '', 'at': ''});
        for (final r in (said['rows'] as List).cast<Json>()) {
          final sheet = '${(r['fields'] as Json)['agent']}';
          if (sheet.trim().toLowerCase() == a['key']) {
            r['agentName'] = to?.$1 ?? '';
          }
        }
      }
    }
    final answered_ = lines;
    lines = const {};
    for (final r in (said['rows'] as List).cast<Json>()) {
      if (r['like'] != null) {
        _answer(r, answered_[r['line']] ?? '', said['count'] as Json);
      }
    }
    if (!dryRun) {
      said['left'] = [
        for (final e in gone.entries)
          if ((answered_[e.key] ?? 'new') != 'new')
            {'id': answered_[e.key], 'line': e.key, 'why': e.value},
      ];
      stored.add(Map.of(accounts));
      storedLines.add(answered_);
      imports = [
        {...imports.first, 'id': 'B20261222081500EFGH', 'source': source,
          'at': '2026-12-22T08:15:00.000Z', ...said['count'] as Json},
        ...imports,
      ];
    }
    return HttpServicePostingApi.importOf(said);
  }
}
