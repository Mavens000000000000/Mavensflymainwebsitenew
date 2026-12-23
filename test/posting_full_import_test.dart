// The CEO's Full detail import: what the console sends, what it makes of
// the answer, the words for a file it cannot use, and the two workbooks
// it writes (contract of 22 Dec, "The CEO's import").
//
// Every name, passport and account is made up.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/xlsx.dart';
import 'package:mavensfly/core/utils/export/xlsx_read.dart';
import 'package:mavensfly/data/posting_full_import.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/posting_full_import_screen.dart';

import 'support/excel_workbook.dart';
import 'support/fake_full_import_server.dart';

/// The answer of a check exactly as the contract prints it, with the
/// parts it leaves open filled in.
final _contract = json.decode(r'''
{ "ok": true, "mode": "check", "digest": "d1",
  "file": { "source": "full-detail-dec.xlsx", "size": 43012, "read": [ { "tab": "Hotel", "service": "hotel", "rows": 12 } ],
            "skipped": [ { "tab": "Ticket", "why": "example row only" } ],
            "unread": [ { "tab": "Hotel", "column": "Rate", "hint": "Did you mean \"Selling rate\"?" } ],
            "notes": [ { "tab": "Hotel", "text": "Basis \"room/night\" read as Per room per night." } ] },
  "agents":  [ { "sheet": "Sample Tours", "key": "sample tours", "tabs": ["Hotel"], "rows": 9, "id": "AG7", "name": "Test Tours One", "code": "AG-0007", "how": "remembered", "by": "Hotel Desk", "at": "2026-12-22" } ],
  "vendors": [ { "sheet": "Sample Hotels Group", "key": "sample hotels group", "tabs": [], "rows": 0, "id": "", "name": "", "code": "", "how": "", "by": "", "at": "" } ],
  "reasons": [ { "key": "SAR|78", "currency": "SAR", "roe": "78", "daily": "77", "rows": 4, "reason": "" } ],
  "totals": { "rows": 28, "invoices": 2, "bills": 28, "sellingPkr": 3219240, "costPkr": 2671200,
    "services": [ { "service": "hotel", "label": "Hotel", "rows": 8, "sellingPkr": 2319240, "costPkr": 1971200,
                    "sellingFx": [ { "currency": "SAR", "amount": 30120, "roe": 77 } ], "costFx": [ { "currency": "SAR", "amount": 25600, "roe": 77 } ] } ],
    "agents":  [ { "id": "AG7", "name": "Test Tours One", "rows": 28, "invoices": 2, "sellingPkr": 3219240, "bills": 28, "costPkr": 2671200 } ],
    "vendors": [ { "id": "VN3", "name": "Test Vendor One", "rows": 8, "bills": 8, "costPkr": 1971200, "costFx": [] } ],
    "left": { "rows": 14, "error": 1, "held": 0, "noAccount": 12, "setAside": 0, "posted": 1, "twice": 0 } },
  "tabs": [ { "tab": "Hotel", "service": "hotel", "currency": "", "currencyAsk": true,
    "columns": [ { "key": "name", "label": "Guest name", "type": "text" }, { "key": "hotel", "label": "Hotel", "type": "text" },
                 { "key": "checkIn", "label": "Check-in", "type": "date" }, { "key": "checkOut", "label": "Check-out", "type": "date" },
                 { "key": "nights", "label": "Nights", "type": "int" }, { "key": "rooms", "label": "Rooms", "type": "int" } ],
    "rows": [ { "line": 2, "id": "r1", "status": "ready", "why": [], "notes": [ "Basis read." ],
                "fields": { "name": "Traveller One", "hotel": "Sample Tower Makkah", "checkIn": "2027-01-10", "checkOut": "2027-01-14", "nights": 4, "rooms": 1 },
                "agentSheet": "Sample Tours", "agentId": "AG7", "agentName": "Test Tours One",
                "vendorSheet": "Sample Hotels Group", "vendorId": "VN3", "vendorName": "Test Vendor One",
                "selling": { "basis": "perRoomNight", "rate": 470, "currency": "SAR", "roe": 78.5, "roeSource": "typed", "roeDate": "2026-12-22", "roeReason": "",
                             "rooms": 2, "nights": 4, "persons": 4, "qty": 8, "unitPkr": 36895, "amountFx": 3760, "amountPkr": 295160,
                             "words": "SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 78.5 = PKR 295,160" },
                "cost": null, "completes": "Completes a row imported on 22 Dec by Hotel Desk; allocated there to Demo Travels.", "invoice": "" } ] } ] }
''') as Map<String, dynamic>;

FullImportFile _file({List<List<String>>? hotels, List<XlsxSheet> more = const []}) =>
    FullImportFile.read('full-detail-dec.xlsx',
        fullDetailWorkbook(hotels: hotels ?? designHotels(), more: more));

String _refused(String name, List<int> bytes) {
  try {
    FullImportFile.read(name, Uint8List.fromList(bytes));
  } on PostingFailure catch (e) {
    return e.message;
  }
  return 'it was read';
}

/// What a workbook holds, tab by tab, read back by the console's reader.
Map<String, List<List<String>>> _readBack(List<XlsxSheet> sheets) => {
      for (final t in readXlsxTabs(buildXlsxBook(sheets))) t.name: t.rows,
    };

void main() {
  test('the request goes out in the words of the contract', () {
    final file = _file(hotels: [
      hotelLine(1, 'Traveller One'),
    ]);
    final sent = json.decode(json.encode(fullImportBody(
        'post',
        file,
        const FullImportChoices(
          agents: {'demo travels': 'AG9', 'nobody': ''},
          vendors: {'sample hotels group': 'VN3'},
          tabAgent: {'Hotel': 'AG7'},
          settings: {
            'Hotel': FullImportSettings(currency: 'SAR', strictTotals: true),
          },
          roeReasons: {'SAR|78': 'Agreed with the agent'},
        ),
        digest: 'd1'))) as Map<String, dynamic>;
    expect(sent.keys, [
      'mode', 'source', 'size', 'tabs', 'settings', 'agents', 'vendors',
      'tabAgent', 'tabVendor', 'roeReasons', 'digest', //
    ]);
    expect(sent['mode'], 'post');
    expect(sent['source'], 'full-detail-dec.xlsx');
    expect(sent['size'], file.size);
    expect(sent['digest'], 'd1');
    expect(sent['agents'], {'demo travels': 'AG9', 'nobody': ''});
    expect(sent['vendors'], {'sample hotels group': 'VN3'});
    expect(sent['roeReasons'], {'SAR|78': 'Agreed with the agent'});
    expect(sent['settings']['Hotel'],
        {'currency': 'SAR', 'strictTotals': true, 'includeSetAside': false});
    expect(sent['settings']['Tour'],
        {'currency': '', 'strictTotals': false, 'includeSetAside': false});
    expect(sent['tabAgent'], {
      'Hotel': 'AG7', 'Ticket': '', 'Transport': '', 'Umrah & Hajj': '',
      'Tour': '', //
    });
    expect((sent['tabVendor'] as Map).values.toSet(), {''});
    final tabs = (sent['tabs'] as List).cast<Map>();
    expect([for (final t in tabs) t['name']],
        ['Hotel', 'Ticket', 'Transport', 'Umrah & Hajj', 'Tour']);
    expect(tabs.first.keys, ['name', 'table']);
    expect((tabs.first['table'] as List).first, hotelHeadings);
    final row = Map.fromIterables(
        hotelHeadings, ((tabs.first['table'] as List)[1] as List).cast<String>());
    expect(row['Guest name'], 'Traveller One');
    expect(row['Check-in'], '2027-01-10');
    expect(row['Selling rate'], '470');
  });

  test('what was said of a row that may be there already goes out by its tab '
      'and its line, and nothing of the kind before', () {
    final file = _file();
    Map<String, dynamic> sent(FullImportChoices c, [String mode = 'check']) =>
        json.decode(json.encode(fullImportBody(mode, file, c)))
            as Map<String, dynamic>;
    var c = const FullImportChoices();
    expect(sent(c), isNot(contains('answers')));
    expect(c.isEmpty, isTrue);
    c = c.answered('Hotel', 4, 'st1').answered('Hotel', 7, SheetTwin.isNew)
        .answered('Visa', 2, SheetTwin.isNew);
    expect(c.isEmpty, isFalse, reason: 'it is lost when he leaves');
    // With the press as with the check: they are in the digest.
    for (final mode in ['check', 'import', 'post']) {
      expect(sent(c, mode)['answers'], {
        'Hotel': {'4': 'st1', '7': 'new'},
        'Visa': {'2': 'new'},
      });
    }
    // Another answer takes the place of the first; '' takes it back.
    c = c.answered('Hotel', 4, SheetTwin.isNew).answered('Hotel', 7, '');
    expect(sent(c)['answers'], {
      'Hotel': {'4': 'new'},
      'Visa': {'2': 'new'},
    });
    c = c.answered('Hotel', 4, '').answered('Visa', 2, '');
    expect(sent(c), isNot(contains('answers')));
    expect(c.isEmpty, isTrue);
  });

  test('two that stand in the same row of two sheets of one name are told '
      'apart: a desk calls every sheet of the month the same', () {
    Map<String, dynamic> one(String id, int line,
            [String source = 'hotel-dec.xlsx']) =>
        {
          'id': id, 'line': line, 'source': source,
          'adds': [{'label': 'Room type', 'value': 'Double'}], //
        };
    List<String> called(List<Map<String, dynamic>> all,
        String Function(SheetTwin like, SheetTwin t) how) {
      final like = SheetTwin.fromJson({...all.first, 'others': all.sublist(1)})!;
      return [for (final t in like.all) how(like, t)];
    }

    final three = [one('a', 2), one('b', 2), one('c', 9)];
    expect(called(three, (like, t) => like.buttonOf(t)),
        ['Row 2 (the first)', 'Row 2 (the second)', 'Row 9']);
    expect(called(three, (like, t) => like.gainOf(t)).first,
        'Row 2 (the first) would get: Room type Double.');
    expect(called(three, (like, t) => like.placeOf(t)), [
      'row 2 of hotel-dec.xlsx (the first)',
      'row 2 of hotel-dec.xlsx (the second)', 'row 9 of hotel-dec.xlsx', //
    ]);
    expect(
        called([one('a', 9), one('b', 2), one('c', 2, 'old.xlsx'), one('d', 2)],
            (like, t) => like.buttonOf(t)),
        [
          'Row 9 of hotel-dec.xlsx', 'Row 2 of hotel-dec.xlsx (the second)',
          'Row 2 of old.xlsx', 'Row 2 of hotel-dec.xlsx (the fourth)', //
        ],
        reason: 'in the order the question names them');
    expect(called([one('a', 2)], (like, t) => like.placeOf(t)),
        ['row 2 of hotel-dec.xlsx']);
  });

  test('the question whether a row is there already is read as the contract '
      'prints it', () {
    // CONTRACT.md, "Fill it in" / "It is a new one" on the CEO's page.
    final c = FullImportCheck.fromJson(json.decode('''
{ "totals": { "left": { "rows": 4, "error": 1, "held": 2, "posted": 1 } },
  "tabs": [ { "tab": "Hotel", "service": "hotel", "rows": [
  { "line": 4, "id": "r4", "status": "held", "why": [ "Looks like it." ],
    "like": { "id": "st2", "line": 2, "source": "hotel-dec.xlsx", "name": "Test Guest One", "invoice": "MF-INV-20261222-0001",
      "words": "Looks like it.", "adds": [], "answer": "",
      "others": [ { "id": "st9", "line": 9, "source": "hotel-dec.xlsx", "name": "Test Guest One", "invoice": "", "words": "row 9 of hotel-dec.xlsx",
        "adds": [ { "key": "checkOut", "label": "Check-out", "value": "14 Jan 2027" } ] } ] } },
  { "line": 5, "status": "held", "why": [ "Rooms not stated" ] },
  { "line": 6, "status": "error", "why": [ "Selling rate is missing." ],
    "like": { "id": "st3", "line": 3, "words": "Looks like that.", "answer": "" } },
  { "line": 7, "status": "posted", "invoice": "MF-INV-20261222-0001",
    "like": { "id": "st4", "line": 5, "words": "Looks like this.", "answer": "fill" } } ] } ] }
''') as Map<String, dynamic>);
    final [asked, held, wrong, posted] = c.sheets.single.rows;
    final like = asked.like!;
    expect([like.id, like.line, like.source, like.words, like.answer],
        ['st2', 2, 'hotel-dec.xlsx', 'Looks like it.', '']);
    expect(like.adds, isEmpty);
    expect(like.others.single.id, 'st9');
    expect(like.others.single.adds,
        [(label: 'Check-out', value: '14 Jan 2027')]);
    expect([for (final r in [asked, held, wrong, posted]) r.asks],
        [true, false, true, false]);
    expect(held.like, isNull);
    expect(posted.like!.of(posted.like!.answer)!.id, 'st4');
    // One held back waits for an answer; the wrong one for its sheet.
    expect(c.left.words, '1 with an error, 1 held back, 1 to be answered, '
        '1 already posted');
  });

  test('the answer of a check is read to its last field', () {
    final c = FullImportCheck.fromJson(_contract);
    expect(c.digest, 'd1');
    expect(c.read, [(tab: 'Hotel', service: 'hotel', rows: 12)]);
    expect(c.skipped, [(tab: 'Ticket', why: 'example row only')]);
    expect(c.unread.single.hint, 'Did you mean "Selling rate"?');
    expect(c.notes.single.tab, 'Hotel');
    final a = c.agents.single;
    expect([a.sheet, a.key, a.rows, a.id, a.code, a.how, a.by, a.at, a.open], [
      'Sample Tours', 'sample tours', 9, 'AG7', 'AG-0007', 'remembered',
      'Hotel Desk', '2026-12-22', false, //
    ]);
    expect(c.vendors.single.open, isTrue);
    final why = c.reasons.single;
    expect([why.key, why.roe, why.daily, why.rows], ['SAR|78', '78', '77', 4]);
    expect([c.rows, c.invoices, c.bills, c.sellingPkr, c.costPkr],
        [28, 2, 28, 3219240, 2671200]);
    expect(c.byService.single.name, 'Hotel');
    expect(c.byService.single.sellingFx.single.amount, 30120);
    expect(c.byAgent.single.invoices, 2);
    expect(c.byVendor.single.bills, 8);
    expect(c.left.words, '1 with an error, 1 already posted, 12 without an account');
    final s = c.sheets.single;
    expect(s.currencyAsk, isTrue);
    final r = s.rows.single;
    expect(r.status, FullImportStatus.ready);
    expect(r.cost, isNull);
    expect(r.selling!.amountPkr, 295160);
    expect(r.selling!.roeKey, 'SAR|78.5');
    expect(r.completes, startsWith('Completes a row'));
    // One room is one room, and the days stand together.
    expect([for (final l in fullImportAbout(s, r)) l.replaceAll('\u00A0', ' ')],
        ['Sample Tower Makkah', '10 › 14 Jan 2027 · 4 nights · 1 room']);
    expect(fullImportRates(c), 'SAR at 78.5');
    expect(c.ready.length, 1);
  });

  test('an answer with holes in it, or with more than is known, still reads',
      () {
    final empty = FullImportCheck.fromJson(const {});
    expect([empty.rows, empty.sheets.length, empty.left.words], [0, 0, '']);
    final odd = FullImportCheck.fromJson(json.decode('''
      {"digest": 7, "agents": [{"sheet": "Sample Tours "}, {"sheet": "", "key": "", "rows": 5}, "x"],
       "totals": {"rows": "3", "left": null, "services": {}},
       "tabs": [{"tab": "Hotel", "rows": [
         {"line": "2", "status": "somethingNew", "why": "One reason.", "notes": null, "fields": null, "selling": "", "cost": {}}]}]}
    ''') as Map<String, dynamic>);
    expect(odd.digest, '7');
    expect(odd.rows, 3);
    // No key sent: the sheet's own name, as the contract makes it. Rows
    // without a name are asked for by their tab.
    expect([for (final a in odd.agents) a.key], ['sample tours']);
    final r = odd.sheets.single.rows.single;
    // A status of a newer server is never called ready.
    expect(r.status, FullImportStatus.held);
    expect(r.why, ['One reason.']);
    expect(r.selling, isNull);
    expect(r.cost!.amountPkr, 0);
    expect(FullImportDone.fromJson(const {}).posted, isFalse);
  });

  test('what a refusal is called, and when a press may have been done', () {
    PostingFailure said(int status, Map<String, dynamic> m, {bool wrote = false}) =>
        fullImportRefusal(status, m, wrote: wrote) as PostingFailure;
    expect(said(400, {'error': 'Choose a currency for the Hotel tab.'}).message,
        'Choose a currency for the Hotel tab.');
    expect(said(403, const {}).message, 'Only the CEO can use the Full detail import.');
    expect(said(403, const {'error': 'not authorised'}).message,
        'Only the CEO can use the Full detail import.');
    expect(said(404, const {}).message, contains('latest server'));
    expect(said(413, const {}).message, contains('too large'));
    const fault = {'error': 'TypeError: x', 'cause': 'unknown'};
    expect(said(500, fault).message, 'That did not work. Try again.');
    expect(said(500, fault, wrote: true).message,
        'That did not work. Try again.');
    expect(said(500, fault, wrote: true).unanswered, isTrue);
    // Where the import stopped it says itself, and that nothing was posted.
    const stopped = {'error': 'The import stopped halfway, and nothing was '
        'posted. Import the same file again: no row comes in twice.'};
    expect(said(500, stopped, wrote: true), isA<FullImportStopped>());
    expect(said(500, stopped, wrote: true).message, stopped['error']);
    expect(said(500, stopped, wrote: true).unanswered, isFalse);
    // A check writes nothing, so there it is only a mishap.
    expect(said(502, const {}).unanswered, isFalse);
    expect(said(502, const {}, wrote: true).unanswered, isTrue);
    expect(said(400, const {'error': 'No.'}, wrote: true).unanswered, isFalse);
    final changed = fullImportRefusal(
        409, {'error': 'Something changed since the check. Look again.', 'check': _contract},
        wrote: true);
    expect(changed, isA<FullImportChanged>());
    expect((changed as FullImportChanged).check.digest, 'd1');
    // A 409 without the fresh check is told in the server's words.
    expect(said(409, const {'error': 'The books are closed.'}).message,
        'The books are closed.');
  });

  test('a file that is no workbook is refused with what to do about it', () {
    expect(_refused('hotels.csv', utf8.encode('Guest name,Hotel\nA,B\n')),
        contains('A CSV file holds one list only'));
    expect(_refused('old.xls', [0xD0, 0xCF, 0x11, 0xE0, 1, 2]),
        contains('locked with a password'));
    expect(_refused('sheet.numbers', [0x50, 0x4B, 3, 4, 5]), contains('Export To'));
    expect(_refused('picture.png', [0x89, 0x50, 0x4E, 0x47, 9]),
        startsWith('This is not an Excel file.'));
    expect(_refused('broken.xlsx', [0x50, 0x4B, 3, 4, 5, 6]),
        contains('could not be read'));
    expect(_refused('empty.xlsx', const []), startsWith('This is not an Excel file.'));
    expect(
        _refused('blank.xlsx',
            fullDetailWorkbook(hotels: const [], examples: false)),
        'This file has no rows under its headings.');
  });

  test('a file as Excel itself writes it: every tab, the hidden one named', () {
    final f = FullImportFile.read('from-excel.xlsx', excelWorkbook());
    expect([for (final t in f.tabs) t.name], ['Visa', 'Hotel', 'Umrah & Hajj']);
    expect(f.hidden, ['Old rates']);
    // A row is called by the number it has in the margin of the sheet:
    // the empty rows between are not sent, and the headings of a tab may
    // stand further down.
    expect(f.tab('Hotel')!.table.length, 3);
    expect([for (final l in [1, 2, 3]) f.tab('Hotel')!.rowOf(l)], [1, 2, 5]);
    expect([for (final l in [1, 2]) f.tab('Visa')!.rowOf(l)], [3, 4]);
    expect(f.tab('Hotel')!.rowOf(9999), 9999);
    expect(f.tab('Umrah & Hajj')!.table, isEmpty);
  });

  test('Numbers names a tab after its table; two tables keep both names', () {
    List<String> names(List<String> tabs) => [
          for (final t in FullImportFile.read(
              'numbers.xlsx',
              buildXlsxBook([
                for (final n in tabs)
                  XlsxSheet(name: n, headers: const ['Guest name'], rows: const [
                    ['Traveller One'],
                  ]),
              ])).tabs)
            t.name,
        ];
    expect(names(['Hotel - Table 1', 'Umrah & Hajj - Table 1']),
        ['Hotel', 'Umrah & Hajj']);
    expect(names(['Hotel - Table 1', 'Hotel - Table 2']),
        ['Hotel - Table 1', 'Hotel - Table 2']);
    expect(names(['Visa']), ['Visa']);
  });

  test('the days of a stay, over a month and over a year', () {
    expect(fullImportDays('2027-01-10', '2027-01-14'), '10 › 14 Jan 2027');
    expect(fullImportDays('2027-01-30', '2027-02-02'), '30 Jan › 2 Feb 2027');
    expect(fullImportDays('2026-12-28', '2027-01-02'), '28 Dec 2026 › 2 Jan 2027');
    expect(fullImportDays('2027-01-10', ''), '10 Jan 2027');
    expect(fullImportDays('', ''), '');
    // A day the server could not read is shown as it stands.
    expect(fullImportDays('32/13/2027', '2027-01-14'), '32/13/2027 › 14 Jan 2027');
  });

  test('a transfer says its route, its day and its hour', () {
    const s = FullImportSheet(tab: 'Transport', service: 'transport', columns: [
      (key: 'name', label: 'Passenger name', type: 'text'),
      (key: 'date', label: 'Date', type: 'date'),
      (key: 'time', label: 'Time', type: 'text'),
      (key: 'pickup', label: 'Pickup', type: 'text'),
      (key: 'dropoff', label: 'Drop-off', type: 'text'),
    ]);
    const r = FullImportRow(line: 2, id: 'x', status: FullImportStatus.ready, fields: {
      'name': 'Traveller One', 'date': '2027-01-15', 'time': '14:30',
      'pickup': 'Jeddah Airport', 'dropoff': 'Makkah hotel', //
    });
    expect([for (final l in fullImportAbout(s, r)) l.replaceAll('\u00A0', ' ')],
        ['Jeddah Airport › Makkah hotel', '15 Jan 2027 · 14:30']);
  });

  test('the template has the six tabs of the server, and can be chosen back',
      () async {
    final server = FakeFullImportServer();
    final sheets = templateSheets(await server.template());
    final back = _readBack(sheets);
    expect(back.keys,
        ['Visa', 'Ticket', 'Hotel', 'Transport', 'Umrah & Hajj', 'Tour']);
    expect(back['Hotel']!.first, hotelHeadings);
    expect(back['Hotel']![1].first, contains('(example)'));
    // Nobody filled it in: the check says so and has nothing to post.
    final file = FullImportFile.read('template.xlsx', buildXlsxBook(sheets));
    final check = await server.check(file, const FullImportChoices());
    expect(check.rows, 0);
    expect(check.skipped.length, 6);
  });

  test('the result to keep: invoices, every row, and what was left out',
      () async {
    final server = FakeFullImportServer();
    final file = FullImportFile.read('full-detail-dec.xlsx',
        fullDetailWorkbook(hotels: designHotels(), visas: designVisas()));
    final check = await server.check(file, const FullImportChoices());
    server.fails['visa'] = 'December 2026 is closed.';
    final done = await server.run(file, const FullImportChoices(),
        post: true, digest: check.digest);
    final back = _readBack(resultSheets(file, check, done));
    expect(back.keys, ['Invoices', 'Rows posted', 'Left out']);
    final invoices = back['Invoices']!;
    expect(invoices.first.first, contains('Full detail import B'));
    final raised = invoices.singleWhere((r) => r.first == 'MF-INV-20261222-0011');
    expect(raised, containsAll(['Hotel', 'Test Tours One', '8', '2319240', '1971200']));
    expect(invoices.singleWhere((r) => r.first == 'Not posted').join(' '),
        contains('December 2026 is closed.'));
    final rows = back['Rows posted']!;
    expect(rows.first, contains('Selling working'));
    final one = rows.singleWhere((r) => r.contains('Traveller One'));
    expect(one, containsAll([
      'Hotel', '2', 'Sample Tower Makkah · HCN00001 · 10 › 14 Jan 2027 · '
          '4 nights · 2 rooms · 4 guests',
      'SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77 = PKR 289,520',
      '289520', 'Test Vendor One', '246400', 'MF-INV-20261222-0011', //
    ]));
    // The visas of the group that failed carry no invoice number.
    expect(rows.singleWhere((r) => r.contains('Test Visitor 1')).last, 'Not posted');
    final left = back['Left out']!;
    expect(left.length, 1 + 14);
    expect(left.singleWhere((r) => r.contains('Traveller Seven')).join(' '),
        allOf(contains('Already posted'), contains('MF-INV-20261222-0003')));
    // Pictures and copies of this page travel: no profit in any of it.
    expect(json.encode(back).toLowerCase(),
        allOf(isNot(contains('profit')), isNot(contains('margin'))));
  });

  test('stored only: nothing in the result says posted', () async {
    final server = FakeFullImportServer();
    final file = _file();
    final check = await server.check(file, const FullImportChoices());
    final done = await server.run(file, const FullImportChoices(),
        post: false, digest: check.digest);
    expect(done.posted, isFalse);
    expect(done.imported + done.completed, 10);
    final back = _readBack(resultSheets(file, check, done));
    expect(back.keys, ['Invoices', 'Rows imported', 'Left out']);
    expect(back['Rows imported']!.skip(1).map((r) => r.last).toSet(),
        {'Imported, not posted'});
  });
}
