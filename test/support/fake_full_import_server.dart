// The server of the CEO's Full detail import for widget tests: it answers
// as the contract of 22 Dec says ("The CEO's import"), worked out from the
// tables it is sent, so a choice on the screen really changes what comes
// back. Every answer goes through JSON, as over the wire. Every name,
// passport and account is made up.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:mavensfly/core/utils/export/xlsx.dart';
import 'package:mavensfly/core/utils/format.dart';
import 'package:mavensfly/data/fx_api.dart' show fxRateText;
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/posting_full_import.dart';
import 'package:mavensfly/data/service_posting.dart';

// ── The files ──────────────────────────────────────────────────────────

const hotelHeadings = [
  'Guest name', 'Hotel', 'City', 'Check-in', 'Check-out', 'Rooms', 'Guests',
  'Room type', 'Confirmation number', 'Agent account', 'Selling rate',
  'Selling currency', 'Selling ROE', 'Selling basis', 'Nights',
  'Selling total (check)', 'Vendor account', 'Cost rate', 'Cost currency',
  'Cost ROE', 'Cost basis', 'Cost total (check)', 'Bill ref', 'ROE reason',
  'Description', 'Note', //
];
const visaHeadings = [
  'Passenger name', 'Passport number', 'Visa type', 'Gender', 'Travel date',
  'Return date', 'Agent account', 'Selling rate', 'Selling currency',
  'Selling ROE', 'Selling total (check)', 'Vendor account', 'Cost rate',
  'Cost currency', 'Cost ROE', 'Cost total (check)', 'Bill ref',
  'Visa number', 'ROE reason', 'Description', 'Note', //
];

/// One hotel row of the sheet; what is not said is as in the design.
List<String> hotelLine(int n, String name,
    {String agent = 'Sample Tours',
    String rate = '470',
    String currency = 'SAR',
    String roe = '',
    String basis = 'Per room per night',
    String total = '',
    String rooms = '2',
    String vendor = 'Sample Hotels Group',
    String cost = '400',
    String costCurrency = 'SAR',
    String reason = '',
    String hotel = 'Sample Tower Makkah'}) {
  final given = {
    'Guest name': name, 'Hotel': hotel, 'City': 'Makkah',
    'Check-in': '2027-01-10', 'Check-out': '2027-01-14', 'Rooms': rooms,
    'Guests': '4', 'Room type': 'Double',
    'Confirmation number': 'HCN${'$n'.padLeft(5, '0')}',
    'Agent account': agent, 'Selling rate': rate,
    'Selling currency': currency, 'Selling ROE': roe, 'Selling basis': basis,
    'Selling total (check)': total, 'Vendor account': vendor,
    'Cost rate': cost, 'Cost currency': cost.isEmpty ? '' : costCurrency,
    'Bill ref': 'B-${117 + n}', 'ROE reason': reason, //
  };
  return [for (final h in hotelHeadings) given[h] ?? ''];
}

List<String> visaLine(int n,
    {String? name,
    String agent = 'Sample Tours',
    String rate = '45000',
    String currency = 'PKR',
    String roe = '',
    String vendor = 'Demo Visa Services',
    String cost = '35000'}) {
  final given = {
    'Passenger name': name ?? 'Test Visitor $n',
    'Passport number': 'ZZ${'$n'.padLeft(7, '0')}', 'Visa type': 'Umrah',
    'Gender': n.isEven ? 'Female' : 'Male', 'Travel date': '2027-01-10',
    'Return date': '2027-01-24', 'Agent account': agent, 'Selling rate': rate,
    'Selling currency': currency, 'Selling ROE': roe, 'Vendor account': vendor,
    'Cost rate': cost, 'Cost currency': cost.isEmpty ? '' : 'PKR', //
  };
  return [for (final h in visaHeadings) given[h] ?? ''];
}

const _ordinals = [
  'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine',
  'Ten', 'Eleven', 'Twelve', //
];

/// The twelve hotel rows of the design: one of each kind among them.
List<List<String>> designHotels() => [
      for (final (i, n) in _ordinals.indexed)
        switch (n) {
          'Two' => hotelLine(i + 1, 'Traveller $n', total: '3800'),
          'Three' => hotelLine(i + 1, 'Traveller $n', basis: 'room/night'),
          'Four' || 'Twelve' =>
            hotelLine(i + 1, 'Traveller $n', agent: 'Demo Travels'),
          'Five' =>
            hotelLine(i + 1, 'Traveller $n', rate: '125', currency: 'USD'),
          _ => hotelLine(i + 1, 'Traveller $n'),
        },
    ];

/// The thirty visas: ten of them for a name that has no account.
List<List<String>> designVisas() => [
      for (var n = 1; n <= 30; n++)
        visaLine(n, agent: n <= 20 ? 'Sample Tours' : 'Demo Travels'),
    ];

/// The headings and the example row of the services nobody filled in.
const _blank = {
  'Ticket': ['Passenger name', 'Passport number', 'PNR', 'Ticket number'],
  'Transport': ['Passenger name', 'Date', 'Time', 'Pickup', 'Drop-off'],
  'Umrah & Hajj': ['Pilgrim name', 'Passport number', 'Package'],
  'Tour': ['Traveller name', 'Passport number', 'Destination'],
};
const _example = 'Muhammad Ali (example)';

/// "full-detail-dec.xlsx": a real workbook, written by the console's own
/// writer. [examples]: the four other tabs, as the template left them.
Uint8List fullDetailWorkbook(
        {List<List<String>>? hotels,
        List<List<String>>? visas,
        List<XlsxSheet> more = const [],
        bool examples = true}) =>
    buildXlsxBook([
      if (hotels != null)
        XlsxSheet(name: 'Hotel', headers: hotelHeadings, rows: hotels,
            types: inferTypes(hotelHeadings, hotels)),
      if (visas != null)
        XlsxSheet(name: 'Visa', headers: visaHeadings, rows: visas,
            types: inferTypes(visaHeadings, visas)),
      if (examples)
        for (final e in _blank.entries)
          XlsxSheet(name: e.key, headers: e.value, rows: [
            [_example, for (var i = 1; i < e.value.length; i++) 'x'],
          ]),
      ...more,
    ]);

// ── The server ─────────────────────────────────────────────────────────

/// An account as the books hold it.
typedef FakeParty = ({String name, String code, String type});

/// What the Posting Center holds of a guest already.
typedef FakeStored = ({
  String state,
  String invoice,
  String by,
  String account,
  String day
});

/// A booking that is there already and that a row of the file may be. With an
/// [invoice] it is posted, and a sheet adds nothing to it.
typedef FakeTwin = ({
  String id,
  int line,
  String source,
  String what,
  String invoice,
  List<(String, String)> adds
});

const _services = {
  'visa': 'visa', 'ticket': 'ticket', 'hotel': 'hotel',
  'transport': 'transport', 'umrah & hajj': 'umrah', 'tour': 'tour', //
};
const _keys = {
  'Guest name': 'name', 'Passenger name': 'name', 'Pilgrim name': 'name',
  'Traveller name': 'name', 'Hotel': 'hotel', 'City': 'city',
  'Check-in': 'checkIn', 'Check-out': 'checkOut', 'Rooms': 'rooms',
  'Guests': 'guests', 'Room type': 'roomType',
  'Confirmation number': 'confirmationNumber',
  'Passport number': 'passportNumber', 'Visa type': 'visaType',
  'Gender': 'gender', 'Travel date': 'travelDate',
  'Return date': 'returnDate', 'Description': 'description', 'Note': 'note',
  'Date': 'date', 'Time': 'time', 'Pickup': 'pickup', 'Drop-off': 'dropoff',
  'Package': 'package', 'Destination': 'destination', //
};
const _known = {
  'Agent account', 'Vendor account', 'Selling rate', 'Selling currency',
  'Selling ROE', 'Selling basis', 'Selling total (check)', 'Cost rate',
  'Cost currency', 'Cost ROE', 'Cost basis', 'Cost total (check)', 'Bill ref',
  'ROE reason', 'Nights', 'Visa number', 'PNR', 'Ticket number', //
};
const _columns = {
  'hotel': [
    ('name', 'Guest name', 'text'), ('hotel', 'Hotel', 'text'),
    ('checkIn', 'Check-in', 'date'), ('checkOut', 'Check-out', 'date'),
    ('confirmationNumber', 'Confirmation number', 'text'),
    ('nights', 'Nights', 'int'), ('rooms', 'Rooms', 'int'),
    ('guests', 'Guests', 'int'), //
  ],
  'visa': [
    ('name', 'Passenger name', 'text'),
    ('passportNumber', 'Passport number', 'passport'),
    ('visaType', 'Visa type', 'text'), ('gender', 'Gender', 'gender'),
    ('travelDate', 'Travel date', 'date'), //
  ],
  'transport': [
    ('name', 'Passenger name', 'text'), ('date', 'Date', 'date'),
    ('time', 'Time', 'text'), ('pickup', 'Pickup', 'text'),
    ('dropoff', 'Drop-off', 'text'), //
  ],
};

const _whichCurrency = 'Say which currency the rates of this tab are in.';

num _r2(num v) => money2(v);
String _keyOf(String sheet) => sheet.trim().toLowerCase();
num? _figure(String s) => num.tryParse(s.replaceAll(',', '').trim());

class FakeFullImportServer implements FullImportApi {
  /// The accounts in the books.
  final parties = <String, FakeParty>{
    'AG7': (name: 'Test Tours One', code: 'AG-0007', type: 'agent'),
    'AG9': (name: 'Test Travels Two', code: 'AG-0009', type: 'agent'),
    'CU1': (name: 'Test Customer One', code: 'CU-0001', type: 'customer'),
    'VN3': (name: 'Test Vendor One', code: 'VN-0003', type: 'vendor'),
    'VN9': (name: 'Test Vendor Two', code: 'VN-0009', type: 'vendor'),
  };

  /// What was chosen before for a name of a sheet, by whom and when.
  final memory = <String, (String id, String by, String at)>{
    'sample tours': ('AG7', 'Hotel Desk', '2026-12-22'),
    'sample hotels group': ('VN3', 'CEO', '2026-12-20'),
    'demo visa services': ('VN9', 'CEO', '2026-12-20'),
  };

  final stored = <String, FakeStored>{
    'Traveller Six': (state: 'imported', invoice: '', by: 'Hotel Desk',
        account: 'Demo Travels', day: '22 Dec'),
    'Traveller Seven': (state: 'posted', invoice: 'MF-INV-20261222-0003',
        by: 'Hotel Desk', account: 'Test Tours One', day: '22 Dec'),
  };

  /// By the guest of a row: the bookings it may be, the best first. Only a
  /// person can say which one it is, or that it is a new one.
  final twins = <String, List<FakeTwin>>{};

  /// It says of a row that completes one of the team, too, which that is, and
  /// takes a "no, a new one". A server from before does neither.
  bool saysWhich = false;

  /// Today's Daily ROE. There is none for dollars.
  Map<String, num> daily = {'SAR': 77};

  /// The requests, by their mode, and the last one as it went out.
  final calls = <String>[];
  Map<String, dynamic> body = const {};
  List<Map<String, String>> added = [];

  /// What the next answers wait for, or why they are refused.
  Completer<void>? hold, holdRun, holdParty;
  String? refuse, refuseTemplate, refuseParty;

  /// The next press: no answer comes, though it is all done; or breaks
  /// before anything is.
  bool loseAnswer = false, breakRun = false;

  /// It stores the rows, breaks off before it posts, and says so.
  bool stopRun = false;

  /// Services whose group does not post, and why.
  Map<String, String> fails = {};
  int _invoice = 10;

  PostingBoard board() => PostingBoard(
        service: 'hotel',
        fields: const [],
        template: const [],
        rows: const [],
        agents: accounts('agent'),
        customers: accounts('customer'),
        vendors: accounts('vendor'),
        batches: const [],
        services: const ['visa', 'hotel'],
        canImport: true,
        canPost: true,
        canFullImport: true,
      );

  List<PostingAgent> accounts(String type) => [
        for (final p in parties.entries)
          if (p.value.type == type)
            PostingAgent(p.key, p.value.name, code: p.value.code),
      ];

  Future<PostingAgent> addParty(
      {required String type,
      required String name,
      String phone = '',
      String city = ''}) async {
    added.add({'type': type, 'name': name, 'phone': phone, 'city': city});
    await holdParty?.future;
    if (refuseParty case final why?) throw PostingFailure(why);
    final code = '${const {
      'vendor': 'VN', 'customer': 'CU', //
    }[type] ?? 'AG'}-0012';
    parties['P12'] = (name: name, code: code, type: type);
    return PostingAgent('P12', name, code: code);
  }

  @override
  Future<List<FullImportTemplateTab>> template() async {
    calls.add('template');
    if (refuseTemplate case final why?) throw PostingFailure(why);
    return templateTabs(_wire({
      'ok': true,
      'tabs': [
        for (final t in {
          'Visa': visaHeadings, 'Ticket': _blank['Ticket']!,
          'Hotel': hotelHeadings, 'Transport': _blank['Transport']!,
          'Umrah & Hajj': _blank['Umrah & Hajj']!, 'Tour': _blank['Tour']!, //
        }.entries)
          {
            'name': t.key,
            'service': _services[t.key.toLowerCase()],
            'table': [
              t.value,
              [
                _example,
                for (final h in t.value.skip(1))
                  h == 'Selling rate' ? '470' : (h == 'Check-in' ? '2027-01-10' : ''),
              ],
            ],
          },
      ],
    }));
  }

  Map<String, dynamic> _wire(Map<String, dynamic> m) =>
      json.decode(json.encode(m)) as Map<String, dynamic>;

  @override
  Future<FullImportCheck> check(
      FullImportFile file, FullImportChoices choices) async {
    calls.add('check');
    body = _wire(fullImportBody('check', file, choices));
    await hold?.future;
    if (refuse case final why?) throw PostingFailure(why);
    return FullImportCheck.fromJson(_wire(answer(body)));
  }

  @override
  Future<FullImportDone> run(FullImportFile file, FullImportChoices choices,
      {required bool post, required String digest}) async {
    calls.add(post ? 'post' : 'import');
    body = _wire(fullImportBody(post ? 'post' : 'import', file, choices,
        digest: digest));
    await holdRun?.future;
    if (breakRun) throw fullImportRefusal(500, const {}, wrote: true);
    final now = answer(body);
    if (post && now['digest'] != digest) {
      throw fullImportRefusal(
          409,
          _wire({
            'error': 'Something changed since the check. Look again.',
            'check': now,
          }),
          wrote: true);
    }
    if (stopRun) {
      store(now, post: false);
      throw fullImportRefusal(500, const {
        'error': 'The import stopped halfway, and nothing was posted. Import '
            'the same file again: no row comes in twice.',
      }, wrote: true);
    }
    final done = store(now, post: post);
    if (loseAnswer) {
      throw const PostingFailure(
          'Could not reach the server. Check your connection and try again.',
          unanswered: true);
    }
    return FullImportDone.fromJson(_wire(done));
  }

  // ── Working it out ─────────────────────────────────────────────────

  /// The answer of a check to the request [m], as it goes over the wire.
  Map<String, dynamic> answer(Map<String, dynamic> m) {
    final read = <Map>[], skipped = <Map>[], unread = <Map>[], notes = <Map>[];
    final tabs = <Map<String, dynamic>>[];
    final agents = <String, Map<String, dynamic>>{};
    final vendors = <String, Map<String, dynamic>>{};
    final reasons = <String, Map<String, dynamic>>{};
    for (final t in (m['tabs'] as List).cast<Map<String, dynamic>>()) {
      final tab = t['name'] as String;
      final table = [
        for (final r in t['table'] as List) [for (final c in r as List) '$c'],
      ];
      final service = _services[tab.toLowerCase()];
      if (service == null) {
        skipped.add({'tab': tab, 'why': 'its name is no service'});
        continue;
      }
      final head = table.isEmpty ? const <String>[] : table.first;
      final lines = [
        for (var i = 1; i < table.length; i++)
          if (table[i].first != _example)
            (
              i + 1,
              {
                for (var c = 0; c < head.length; c++)
                  head[c]: c < table[i].length ? table[i][c] : '',
              },
            ),
      ];
      if (lines.isEmpty) {
        skipped.add({
          'tab': tab,
          'why': table.length < 2 ? 'no rows' : 'example row only',
        });
        continue;
      }
      read.add({'tab': tab, 'service': service, 'rows': lines.length});
      for (final h in head) {
        if (_known.contains(h) || _keys.containsKey(h)) continue;
        unread.add({
          'tab': tab, 'column': h,
          'hint': h == 'Rate' && !head.contains('Selling rate')
              ? 'Did you mean "Selling rate"?' : '', //
        });
      }
      final how = (m['settings'] as Map)[tab] as Map;
      final seen = <String>{};
      final rows = [
        for (final (line, cells) in lines)
          _row(m, tab, service, line, cells, how, agents, vendors, reasons, seen),
      ];
      // How a basis was read is said once for the tab, too.
      for (final n in {for (final r in rows) ...r['notes'] as List<String>}) {
        if (n.contains('" read as ')) notes.add({'tab': tab, 'text': n});
      }
      final asks = rows.any((r) => (r['why'] as List).contains(_whichCurrency));
      final used = {
        for (final r in rows)
          for (final side in ['selling', 'cost'])
            if (r[side] case {'currency': final String c}) c,
      };
      tabs.add({
        'tab': tab, 'service': service,
        // The one that was chosen, or the only one there is.
        'currency': how['currency'] != ''
            ? how['currency']
            : !asks && used.length == 1 ? used.single : '',
        'currencyAsk': asks,
        'columns': [
          for (final (key, label, type) in _columns[service] ??
              [('name', 'Name', 'text')])
            {'key': key, 'label': label, 'type': type},
        ],
        'rows': rows, //
      });
    }
    final all = [
      for (final t in tabs)
        for (final r in t['rows'] as List)
          {...(r as Map<String, dynamic>), 'service': t['service']},
    ];
    final ready = [for (final r in all) if (r['status'] == 'ready') r];
    Map<String, dynamic> sum(Iterable<Map> rows) => {
          'rows': rows.length,
          'bills': rows.where((r) => r['cost'] != null).length,
          'sellingPkr': _total(rows, 'selling'),
          'costPkr': _total(rows, 'cost'),
        };
    int invoices(Iterable<Map> rows) => _groups(rows).values
        .fold<int>(0, (a, g) => a + (g.length / _perInvoice).ceil());
    List<Map> by(
        String key, String name, Map<String, dynamic> Function(List<Map>) more) {
      final out = <String, List<Map>>{};
      for (final r in ready) {
        if ('${r[key]}'.isNotEmpty) (out['${r[key]}'] ??= []).add(r);
      }
      return [
        for (final e in out.entries)
          {...sum(e.value), name: e.key, ...more(e.value)},
      ];
    }

    int left(String s) => all.where((r) => r['status'] == s).length;
    return {
      'ok': true, 'mode': 'check',
      'digest': json.encode([
        for (final r in ready)
          [r['id'], r['agentId'], r['vendorId'],
            (r['selling'] as Map)['amountPkr'], (r['selling'] as Map)['roe'],
            (r['cost'] as Map?)?['amountPkr']],
        // What was answered is in it, and of which bookings a new one was said.
        for (final r in all)
          if (r['like'] case final Map like)
            [r['line'], like['answer'], if (like['answer'] == 'new')
              for (final t in [like, ...?like['others'] as List?])
                (t as Map)['id']],
      ]).hashCode.toRadixString(16),
      'file': {
        'source': m['source'], 'size': m['size'], 'read': read,
        'skipped': skipped, 'unread': unread, 'notes': notes, //
      },
      'agents': agents.values.toList(),
      'vendors': vendors.values.toList(),
      'reasons': [for (final r in reasons.values) {...r}..remove('of')],
      'totals': {
        ...sum(ready),
        'invoices': invoices(ready),
        'services': by('service', 'service', (rows) => {
              'label': kPostingServices[rows.first['service']],
              'sellingFx': _fx(rows, 'selling'), 'costFx': _fx(rows, 'cost'), //
            }),
        'agents': by('agentId', 'id', (rows) => {
              'name': rows.first['agentName'], 'invoices': invoices(rows), //
            }),
        'vendors': [
          for (final v in by('vendorId', 'id', (rows) => {
                'name': rows.first['vendorName'], 'costFx': _fx(rows, 'cost'), //
              }))
            {...v}..remove('sellingPkr'),
        ],
        'left': {
          'rows': all.length - ready.length,
          for (final s in const [
            'error', 'held', 'noAccount', 'setAside', 'posted', 'twice', //
          ])
            s: left(s),
        },
      },
      'tabs': tabs, //
    };
  }

  /// One invoice takes this many rows at most.
  static const _perInvoice = 200;

  static Map<String, List<Map>> _groups(Iterable<Map> rows) {
    final out = <String, List<Map>>{};
    for (final r in rows) {
      (out['${r['service']}|${r['agentId']}'] ??= []).add(r);
    }
    return out;
  }

  static num _total(Iterable<Map> rows, String side) => _r2(rows.fold<num>(
      0, (a, r) => a + ((r[side] as Map?)?['amountPkr'] as num? ?? 0)));

  static List<Map> _fx(Iterable<Map> rows, String side) {
    final out = <String, Map<String, dynamic>>{};
    for (final r in rows) {
      final p = r[side] as Map?;
      if (p == null || p['currency'] == 'PKR') continue;
      final to = out['${p['currency']}|${p['roe']}'] ??= {
        'currency': p['currency'], 'amount': 0, 'roe': p['roe'], //
      };
      to['amount'] = _r2((to['amount'] as num) + (p['amountFx'] as num));
    }
    return out.values.toList();
  }

  /// The account of a name, and the line it takes in the answer's list.
  Map<String, dynamic>? _account(Map m, String what, String sheet, String tab,
      Map<String, Map<String, dynamic>> list,
      {required bool vendor, required bool counts}) {
    if (sheet.isEmpty) {
      final id = '${(m[vendor ? 'tabVendor' : 'tabAgent'] as Map)[tab] ?? ''}';
      return id.isEmpty ? null : {'id': id, 'name': parties[id]!.name};
    }
    final key = _keyOf(sheet);
    // A row nothing is done with asks for no account.
    if (!counts) return list[key];
    final line = list.putIfAbsent(key, () {
      final chosen = (m[what] as Map)[key] as String?;
      final (String id, String how, String by, String at) = chosen != null
          ? (chosen, chosen.isEmpty ? 'none' : 'chosen', '', '')
          : switch (parties.entries.where((p) =>
              (p.value.type == 'vendor') == vendor &&
              (_keyOf(p.value.code) == key || _keyOf(p.value.name) == key))) {
              final hit when hit.isNotEmpty => (
                  hit.first.key,
                  _keyOf(hit.first.value.code) == key ? 'code' : 'name', '', '',
                ),
              _ => memory[key] == null
                  ? ('', '', '', '')
                  : (memory[key]!.$1, 'remembered', memory[key]!.$2,
                      memory[key]!.$3),
            };
      return {
        'sheet': sheet, 'key': key, 'tabs': <String>[], 'rows': 0, 'id': id,
        'name': parties[id]?.name ?? '', 'code': parties[id]?.code ?? '',
        'how': how, 'by': by, 'at': at, //
      };
    });
    line['rows'] = (line['rows'] as int) + 1;
    final tabs = line['tabs'] as List<String>;
    if (!tabs.contains(tab)) tabs.add(tab);
    return line;
  }

  Map<String, dynamic> _row(
      Map m, String tab, String service, int line, Map<String, String> cells,
      Map how, Map<String, Map<String, dynamic>> agents,
      Map<String, Map<String, dynamic>> vendors,
      Map<String, Map<String, dynamic>> reasons, Set<String> seen) {
    final fields = <String, dynamic>{
      for (final e in cells.entries)
        ?_keys[e.key]: e.value,
    };
    final from = DateTime.tryParse('${fields['checkIn'] ?? ''}');
    final to = DateTime.tryParse('${fields['checkOut'] ?? ''}');
    final nights = from == null || to == null ? 0 : to.difference(from).inDays;
    if (service == 'hotel') fields['nights'] = nights;
    final name = '${fields['name'] ?? ''}';
    final errors = <String>[], held = <String>[], notes = <String>[];
    if (name.isEmpty) errors.add('Guest name is missing.');
    if (service == 'hotel' && nights < 0) {
      errors.add('Check-out is before check-in.');
    }
    var asks = false;
    Map<String, dynamic>? side(String what) {
      String cell(String h) => (cells['$what $h'] ?? '').trim();
      final rate = _figure(cell('rate'));
      if (rate == null) {
        if (what == 'Selling') errors.add('Selling rate is missing.');
        return null;
      }
      final written = [cell('currency'), '${how['currency']}']
          .firstWhere((c) => c.isNotEmpty, orElse: () => '');
      final currency = written.isEmpty ? 'PKR' : written;
      asks |= written.isEmpty && rate < 5000;
      final typed = _figure(cell('ROE'));
      final today = daily[currency];
      final roe = currency == 'PKR' ? 1 : typed ?? today;
      if (roe == null) {
        errors.add('There is no $currency to PKR rate for 2026-12-22. Add it '
            'in Daily ROE Management, or enter an approved rate for this '
            'transaction.');
        return null;
      }
      final changed = currency != 'PKR' &&
          typed != null && today != null && typed != today;
      var reason = cells['ROE reason'] ?? '';
      if (changed && reason.isEmpty) {
        final key = '$currency|${fxRateText(typed)}';
        reason = '${(m['roeReasons'] as Map)[key] ?? ''}';
        final ask = reasons[key] ??= {
          'key': key, 'currency': currency, 'roe': fxRateText(typed),
          'daily': fxRateText(today), 'rows': 0, 'reason': reason,
          'of': <String>{}, //
        };
        if ((ask['of'] as Set).add('$tab|$line')) {
          ask['rows'] = (ask['rows'] as int) + 1;
        }
        if (reason.length < 3) {
          held.add('Say why the rate was changed: $currency ${fxRateText(typed)}, '
              'today\'s Daily ROE is ${fxRateText(today)}.');
        }
      }
      final said = cell('basis').isEmpty && what == 'Cost'
          ? (cells['Selling basis'] ?? '') : cell('basis');
      var mode = service != 'hotel'
          ? HotelRateMode.total
          : said == 'room/night'
              ? HotelRateMode.perRoomNight
              : hotelModeOfLabel(said) ?? HotelRateMode.total;
      if (said == 'room/night' && what == 'Selling') {
        notes.add('Basis "room/night" read as Per room per night.');
      }
      final rooms = int.tryParse('${fields['rooms'] ?? ''}') ?? 0;
      final persons = int.tryParse('${fields['guests'] ?? ''}') ?? 0;
      if (service == 'hotel' && said.isEmpty) {
        notes.add('No basis written: $currency ${money(rate)} is read as the '
            'price of the whole stay.');
      }
      if (mode == HotelRateMode.perRoomNight && rooms == 0) {
        held.add('Rooms not stated — needed to price per room per night');
      }
      var used = rate;
      final worked = hotelModeTotal(mode, rate,
          persons: persons, rooms: rooms, nights: nights);
      final total = _figure(cell('total (check)'));
      if (total != null && total != worked) {
        if (how['strictTotals'] == true) {
          errors.add('$what total on the sheet is $currency ${money(total)}, '
              'and the working gives $currency ${money(worked)}.');
        } else {
          notes.add("Priced at the sheet's total $currency ${money(total)} "
              '(the working gives $currency ${money(worked)})');
          mode = HotelRateMode.total;
          used = total;
        }
      }
      final unit = _r2(used * roe);
      final fx = hotelModeTotal(mode, used,
          persons: persons, rooms: rooms, nights: nights);
      final qty = used == 0 ? 0 : (fx / used).round();
      final pkr = _r2(qty * unit);
      final then = currency == 'PKR'
          ? '' : ' at ${fxRateText(roe)} = PKR ${money(pkr)}';
      if (pkr > 0 && pkr < 1000) {
        final thing = what == 'Cost' ? 'cost' : 'price';
        notes.add(daily.containsValue(rate)
            ? '$what rate ${fxRateText(rate)} is the rate of exchange. Is it '
                'really the $thing?'
            : 'PKR ${money(pkr)} is a very small $thing. Is it right?');
      }
      return {
        if (service == 'hotel') ...{
          'basis': mode.name, 'rooms': rooms, 'nights': nights,
          'persons': persons, 'qty': qty, 'unitPkr': unit, //
        },
        'rate': used, 'currency': currency, 'roe': roe,
        // Nothing is said of a changed rate before somebody says why.
        if (currency == 'PKR' || changed && reason.length < 3) ...{
          'roeSource': '', 'roeDate': '', 'roeReason': '', //
        } else ...{
          'roeSource': changed ? 'typed' : 'daily',
          'roeDate': '2026-12-22', 'roeReason': reason, //
        },
        'amountFx': fx, 'amountPkr': pkr,
        'words': service == 'hotel'
            ? hotelModeCalculation(mode, currency, used,
                persons: persons, rooms: rooms, nights: nights, then: then)
            : '$currency ${money(used)}$then', //
      };
    }

    final selling = side('Selling'), cost = side('Cost');
    final agentSheet = (cells['Agent account'] ?? '').trim();
    final vendorSheet = (cells['Vendor account'] ?? '').trim();
    if (vendorSheet.isNotEmpty && cost == null) {
      errors.add('Write the vendor cost, or take the vendor off.');
    }
    if (asks) held.insert(0, _whichCurrency);
    var had = stored[name];
    // What it may be, and what was said about it.
    final may = twins[name] ??
        [
          if (saysWhich && had?.state == 'imported')
            (id: 'st-$name', line: 7, source: 'hotel-dec.xlsx',
                what: '$name, ${fields['hotel']}, 10 Jan 2027', invoice: '',
                adds: const <(String, String)>[]),
        ];
    final said = '${((m['answers'] as Map?)?[tab] as Map?)?['$line'] ??
        (twins.containsKey(name) ? '' : 'fill')}';
    final it = said == 'fill'
        ? may.firstOrNull : may.where((t) => t.id == said).firstOrNull;
    final like = may.isEmpty ? null : _like(may, said == 'new' ? said
        : it == null ? '' : it == may.first ? 'fill' : it.id);
    final unsaid = like?['answer'] == '';
    // One booking is one row of the file, whoever says it of two; nothing is
    // asked about the second one then.
    final again = it != null && twins.containsKey(name) &&
        !seen.add('booking ${it.id}');
    if (said == 'new') had = null;
    if (it != null && twins.containsKey(name)) {
      had = (state: it.invoice.isEmpty ? 'imported' : 'posted',
          invoice: it.invoice, by: 'Hotel Desk', account: '', day: '22 Dec');
    }
    final done = again
        ? 'twice'
        : had?.state == 'posted'
        ? 'posted'
        : had?.state == 'rejected' && how['includeSetAside'] != true
            ? 'setAside'
            : seen.add('$name|${fields['confirmationNumber']}') &&
                    it?.source != m['source']
                ? '' : 'twice';
    final agent = _account(m, 'agents', agentSheet, tab, agents,
        vendor: false, counts: done.isEmpty);
    final vendor = cost == null && vendorSheet.isEmpty
        ? null
        : _account(m, 'vendors', vendorSheet, tab, vendors,
            vendor: true, counts: done.isEmpty);
    String missing(String sheet, String what) => sheet.isEmpty
        ? 'No $what account is named on the row or chosen for the tab.'
        : 'No $what account is chosen for "$sheet".';
    final lost = [
      if ('${agent?['id'] ?? ''}'.isEmpty) missing(agentSheet, 'agent'),
      if (cost != null && '${vendor?['id'] ?? ''}'.isEmpty)
        missing(vendorSheet, 'vendor'),
    ];
    final (status, why) = switch (done) {
      'posted' => (done, ['Already imported and posted (${had!.invoice}).']),
      'setAside' => (done, ['Set aside on ${had!.day} by ${had.by}.']),
      'twice' => (done, ['This row is in the file twice.']),
      _ when errors.isNotEmpty => ('error', {...errors}.toList()),
      _ when unsaid => ('held', ['${like!['words']}', ...lost, ...{...held}]),
      _ when lost.isNotEmpty => ('noAccount', [...lost, ...{...held}]),
      _ when held.isNotEmpty => ('held', {...held}.toList()),
      _ => ('ready', const <String>[]),
    };
    // Nothing is said of the prices of a row nothing is done with.
    final open = done.isEmpty;
    return {
      'line': line, 'id': '$tab-$line-$name', 'status': status, 'why': why,
      'notes': open ? notes : const <String>[],
      'fields': {
        for (final e in fields.entries)
          if (e.key != 'description' && !const ['', '0', 0].contains(e.value))
            e.key: const ['rooms', 'guests'].contains(e.key)
                ? int.tryParse('${e.value}') ?? e.value : e.value,
        if (done != 'posted' && done != 'setAside' && agentSheet.isNotEmpty)
          'agent': agentSheet,
        if (open && selling != null && selling['amountPkr'] != 0)
          'salePkr': selling['amountPkr'],
      },
      'agentSheet': agentSheet,
      'agentId': agent?['id'] ?? '', 'agentName': agent?['name'] ?? '',
      'vendorSheet': vendorSheet,
      'vendorId': !open || cost == null ? '' : vendor?['id'] ?? '',
      'vendorName': !open || cost == null ? '' : vendor?['name'] ?? '',
      'selling': open ? selling : null, 'cost': open ? cost : null,
      'completes': !open || errors.isNotEmpty || had == null
          ? ''
          : 'Completes a row imported on ${had.day} by ${had.by}'
              '${had.state == 'rejected' ? '; it was set aside there' : ''}'
              '${had.account.isEmpty || had.account == agent?['name']
                  ? '' : '; allocated there to ${had.account}'}.',
      'invoice': had?.state == 'posted' ? had!.invoice : '',
      'like': ?(again ? null : like), //
    };
  }

  /// The question whether a row is one of [may], with the [answer] to it.
  static Map<String, dynamic> _like(List<FakeTwin> may, String answer) {
    String row(FakeTwin t) => 'row ${t.line} of ${t.source} (${t.what})'
        '${t.invoice.isEmpty ? '' : ', posted on ${t.invoice}'}';
    Map<String, dynamic> one(FakeTwin t) => {
          'id': t.id, 'line': t.line, 'source': t.source,
          'name': t.what.split(',').first, 'invoice': t.invoice,
          'adds': [
            for (final (label, value) in t.adds)
              {'key': label, 'label': label, 'value': value},
          ],
          'words': row(t), //
        };
    return {
      ...one(may.first),
      'words': 'Looks like the booking of ${may.map(row).join(' or ')}. '
          '${may.length > 1 ? 'Which one is it, or is it a new one?'
              : '${may.first.adds.isEmpty ? 'The same one' : 'Fill it in'}, '
                  'or a new one?'}',
      'answer': answer,
      if (may.length > 1) 'others': [for (final t in may.skip(1)) one(t)], //
    };
  }

  /// Stores what [now] calls ready, and with [post] raises the invoices.
  Map<String, dynamic> store(Map<String, dynamic> now, {required bool post}) {
    final groups = <(String, String), List<Map>>{};
    final left = <Map>[];
    var imported = 0, completed = 0;
    for (final t in now['tabs'] as List) {
      for (final r in (t as Map)['rows'] as List) {
        final row = r as Map;
        // One whose currency or whose reason nobody said is not stored.
        final keeps = post
            ? row['status'] == 'ready'
            : const ['ready', 'held', 'noAccount'].contains(row['status']) &&
                (row['like'] as Map?)?['answer'] != '' &&
                !(row['why'] as List).any((w) =>
                    w == _whichCurrency || '$w'.startsWith('Say why the rate'));
        if (!keeps) {
          left.add({
            'tab': t['tab'], 'line': row['line'],
            'name': (row['fields'] as Map)['name'], 'status': row['status'],
            'why': (row['why'] as List).join(' '), //
          });
          continue;
        }
        '${row['completes']}'.isEmpty ? imported++ : completed++;
        (groups[('${t['service']}', '${row['agentName']}')] ??= []).add(row);
      }
    }
    final postings = <Map>[], failed = <Map>[];
    for (final e in groups.entries) {
      final (service, agent) = e.key;
      if (fails[service] case final why? when post) {
        failed.add({
          'service': service, 'agent': agent, 'rows': e.value.length,
          'reason': why, //
        });
        continue;
      }
      for (var from = 0; from < e.value.length; from += _perInvoice) {
        final rows = e.value.skip(from).take(_perInvoice).toList();
        final invoice = 'MF-INV-20261222-00${++_invoice}';
        for (final r in rows) {
          stored['${(r['fields'] as Map)['name']}'] = (
            state: post ? 'posted' : 'imported', invoice: post ? invoice : '',
            by: 'CEO', account: agent, day: '22 Dec', //
          );
        }
        if (!post) continue;
        postings.add({
          'ref': 'MF-PST-20261222-00$_invoice', 'invoice': invoice,
          'agent': agent, 'service': service,
          'label': kPostingServices[service], 'rows': rows.length,
          'totalPkr': _total(rows, 'selling'),
          'bills': rows.where((r) => r['cost'] != null).length,
          'costPkr': _total(rows, 'cost'), //
        });
      }
    }
    return {
      'ok': true, 'mode': post ? 'post' : 'import',
      'batch': 'B20261222081500K7QD', 'imported': imported,
      'completed': completed, 'postings': postings, 'left': left,
      'failed': failed, //
    };
  }
}
