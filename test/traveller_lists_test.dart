// Traveller lists under an account: reading an uploaded CSV or Excel,
// the list with its Posted tags, and ticking names into a booking.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/export/xlsx.dart';
import 'package:mavensfly/core/utils/export/xlsx_read.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/pilgrims.dart';
import 'package:mavensfly/data/traveller_lists.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/booking_repo.dart'
    show BookingSaveRefused;
import 'package:mavensfly/features/admin/pilgrims_panel.dart';
import 'package:mavensfly/features/admin/traveller_lists.dart';

const _cash = TravellerAccount(id: 'cash', name: 'Cash sale', type: 'cash');
const _agent =
    TravellerAccount(id: 'AG1', name: 'Al Noor Travels', type: 'agent');

class _FakeApi implements TravellerListApi {
  final lists = <String, List<ListedTraveller>>{
    'cash': [],
    'AG1': [
      const ListedTraveller(
          id: 't1',
          name: 'Ali Raza',
          passportNumber: 'AB1234567',
          passportExpiry: '2031-04-18',
          nationality: 'Pakistani',
          posted: [
            TravellerPosting(
                booking: 'MF-BKG-1',
                componentId: 'c1',
                service: 'Air ticket',
                invoice: 'MF-INV-OLD'),
          ]),
      const ListedTraveller(
          id: 't2', name: 'Sara Raza', passportNumber: 'CD7654321'),
      const ListedTraveller(id: 't3', name: 'Omar Raza'),
    ],
  };
  final imports = <({String account, String source, List<TravellerDraft> rows})>[];
  final posts = <({List<String> ids, String booking, String componentId, String service})>[];
  final removed = <String>[];
  Object? failPost;

  @override
  Future<List<TravellerAccount>> accounts() async => const [_cash, _agent];

  @override
  Future<List<ListedTraveller>> travellers(String accountId) async =>
      [...lists[accountId]!];

  @override
  Future<({int added, int skipped})> importRows(String accountId,
      {required String source, required List<TravellerDraft> rows}) async {
    imports.add((account: accountId, source: source, rows: rows));
    lists[accountId]!.addAll([
      for (var i = 0; i < rows.length; i++)
        ListedTraveller(
            id: 'n$i',
            name: rows[i].name,
            passportNumber: rows[i].passportNumber,
            passportExpiry: rows[i].passportExpiry),
    ]);
    return (added: rows.length, skipped: 1);
  }

  @override
  Future<String> post(List<String> ids,
      {required String booking,
      String componentId = '',
      String service = ''}) async {
    if (failPost != null) throw failPost!;
    posts.add(
        (ids: ids, booking: booking, componentId: componentId, service: service));
    return 'MF-INV-7';
  }

  @override
  Future<({int removed, int kept})> remove(List<String> ids) async {
    removed.addAll(ids);
    for (final l in lists.values) {
      l.removeWhere((t) => ids.contains(t.id));
    }
    return (removed: ids.length, kept: 0);
  }
}

class _FakeWriter implements PilgrimWriter {
  final imports = <({String number, List<Pilgrim> travellers, String componentId, String from})>[];
  Object? fail;

  @override
  Future<void> save(String bookingNumber,
      {required List<Pilgrim> base, required List<Pilgrim> next}) async {}

  @override
  Future<int> importInto(String bookingNumber,
      {required List<Pilgrim> travellers,
      String componentId = '',
      String from = ''}) async {
    if (fail != null) throw fail!;
    imports.add((
      number: bookingNumber,
      travellers: travellers,
      componentId: componentId,
      from: from
    ));
    return travellers.length;
  }
}

const _flight = BookingComponent(id: 'c1', kind: 'flight');
final _booking = ConfirmedBooking(
  number: 'MF-BKG-1',
  customerName: 'Al Noor Travels',
  invoiceNumber: 'MF-INV-7',
  travelStartAt: DateTime.utc(2027, 1, 10),
  components: const [_flight],
);

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump();
}

Future<({_FakeApi api, _FakeWriter writer})> _pump(
    WidgetTester t, Widget Function(BuildContext, WidgetRef) body,
    {double width = 1144,
    bool dark = false,
    PickedTravellerFile? file}) async {
  t.view.physicalSize = Size(width, 1400);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  if (dark) {
    setConsoleBrightness(true);
    addTearDown(() => setConsoleBrightness(false));
  }
  final api = _FakeApi();
  final writer = _FakeWriter();
  await t.pumpWidget(ProviderScope(
    overrides: [
      travellerListApiProvider.overrideWithValue(api),
      pilgrimWriterProvider.overrideWithValue(writer),
      myBookingsProvider.overrideWithValue([_booking]),
      travellerFilePickerProvider.overrideWithValue(() async => file),
    ],
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(body: Consumer(builder: (c, ref, _) => body(c, ref))),
    ),
  ));
  await _settle(t);
  return (api: api, writer: writer);
}

Future<void> _choose(WidgetTester t, String label) async {
  await t.tap(find.byKey(const ValueKey('traveller-account')));
  await _settle(t);
  await t.tap(find.text(label).last);
  await _settle(t);
}

Uint8List _csv(String s) => Uint8List.fromList(utf8.encode(s));

Uint8List _zip(Map<String, String> parts) {
  final a = Archive();
  parts.forEach((path, xml) {
    final b = utf8.encode(xml);
    a.addFile(ArchiveFile(path, b.length, b));
  });
  return Uint8List.fromList(ZipEncoder().encode(a));
}

void main() {
  group('dates as a sheet writes them', () {
    test('every common form becomes year-month-day', () {
      expect(sheetDate(''), '');
      expect(sheetDate('2031-04-18'), '2031-04-18');
      expect(sheetDate('2031/4/8'), '2031-04-08');
      expect(sheetDate('2031-04-18T00:00:00'), '2031-04-18');
      // Day first, as written in Pakistan.
      expect(sheetDate('18/04/2031'), '2031-04-18');
      expect(sheetDate('03-04-2031'), '2031-04-03');
      expect(sheetDate('18.04.31'), '2031-04-18');
      expect(sheetDate('9/2/84'), '1984-02-09');
      expect(sheetDate('18 Apr 2031'), '2031-04-18');
      expect(sheetDate('18-April-2031'), '2031-04-18');
      // An Excel date cell.
      expect(sheetDate('47956'), '2031-04-18');
    });

    test('what is not a date is refused, never guessed', () {
      for (final bad in ['30/02/2031', '2031-13-01', 'soon', '18 Xyz 2031']) {
        expect(sheetDate(bad), isNull, reason: bad);
      }
    });
  });

  group('reading an uploaded list', () {
    test('columns are found by their names, in any order', () {
      final s = parseTravellerSheet([
        ['Sr', 'Passport No.', 'Full Name', 'Date of Expiry', 'DOB', 'Nationality'],
        ['1', 'ab 1234567', ' Ali Raza ', '18/04/2031', '09-02-1984', 'Pakistani'],
        ['2', '', 'Sara Raza', '', '', ''],
      ]);
      expect(s.problems, isEmpty);
      expect(s.rows.map((r) => r.toJson()), [
        {
          'name': 'Ali Raza',
          'passportNumber': 'AB1234567',
          'passportExpiry': '2031-04-18',
          'dateOfBirth': '1984-02-09',
          'nationality': 'Pakistani',
        },
        {
          'name': 'Sara Raza',
          'passportNumber': '',
          'passportExpiry': '',
          'dateOfBirth': '',
          'nationality': '',
        },
      ]);
    });

    test('given name and surname columns are joined', () {
      final s = parseTravellerSheet([
        ['Given Name', 'Surname', 'Passport'],
        ['Ali', 'Raza', 'AB1'],
      ]);
      expect(s.rows.single.name, 'Ali Raza');
    });

    test('a bad row is left out and named by its row in the file', () {
      final s = parseTravellerSheet([
        ['Name', 'Passport number', 'Passport expiry'],
        ['Ali Raza', 'AB1', '2031-04-18'],
        ['', 'ZZ9', ''],
        ['Sara Raza', 'CD2', 'next year'],
        ['Ali R.', 'ab1', ''],
        ['Omar Raza', '', ''],
        ['omar raza', '', ''],
      ]);
      expect(s.rows.map((r) => r.name), ['Ali Raza', 'Omar Raza']);
      expect(s.problems, [
        'Row 3 has no name.',
        'Row 4 (Sara Raza): the passport expiry "next year" is not a date.',
        'Row 5 (Ali R.) is in the file twice.',
        'Row 7 (omar raza) is in the file twice.',
      ]);
    });

    test('a file without a Name column is refused whole', () {
      final s = parseTravellerSheet([
        ['Ali Raza', 'AB1'],
        ['Sara Raza', 'CD2'],
      ]);
      expect(s.rows, isEmpty);
      expect(s.problems.single, contains('"Name"'));
      expect(parseTravellerSheet(const []).problems, ['The file is empty.']);
    });

    test('a CSV, with Excel\'s byte-order mark, commas inside quotes, '
        'semicolons or tabs', () {
      expect(
          travellerFileTable(
              'a.csv', _csv('\uFEFFName,Passport number\r\n"Raza, Ali",AB1\r\n')),
          [
            ['Name', 'Passport number'],
            ['Raza, Ali', 'AB1'],
          ]);
      expect(travellerFileTable('a.csv', _csv('Name;Passport\nAli Raza;AB1\n')),
          [
            ['Name', 'Passport'],
            ['Ali Raza', 'AB1'],
          ]);
      expect(travellerFileTable('a.txt', _csv('Name\tPassport\nAli Raza\tAB1')),
          [
            ['Name', 'Passport'],
            ['Ali Raza', 'AB1'],
          ]);
    });

    test('a real .xlsx is read back cell for cell', () {
      final bytes = buildXlsx(const XlsxSheet(
        name: 'Travellers',
        headers: kTravellerSheetHeaders,
        rows: [
          ['Ali & Sons <Raza>', 'AB1234567', '2031-04-18', '', 'Pakistani'],
          ['Sara Raza', '', '', '1990-01-05', ''],
        ],
      ));
      final table = travellerFileTable('group.xlsx', bytes);
      expect(table.first, kTravellerSheetHeaders);
      final s = parseTravellerSheet(table);
      expect(s.problems, isEmpty);
      expect(s.rows.map((r) => r.name), ['Ali & Sons <Raza>', 'Sara Raza']);
      expect(s.rows.first.passportNumber, 'AB1234567');
      expect(s.rows.first.passportExpiry, '2031-04-18');
      expect(s.rows.first.nationality, 'Pakistani');
      expect(s.rows.last.dateOfBirth, '1990-01-05');
    });

    test('shared strings, gaps between cells, numbers and date cells', () {
      // What Excel itself writes, which this app's own writer does not.
      const sheet = '<worksheet><sheetData>'
          '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="C1" t="s"><v>1</v></c>'
          '<c r="D1" t="inlineStr"><is><t>Passport expiry</t></is></c></row>'
          '<row r="2"><c r="A2" t="s"><v>2</v></c><c r="B2" s="3"/>'
          '<c r="C2"><v>1.2345678E7</v></c><c r="D2" s="2"><v>47956</v></c></row>'
          '<row r="3"></row></sheetData></worksheet>';
      const shared = '<sst><si><t>Name</t></si><si><t>Passport number</t></si>'
          '<si><r><t>Ali </t></r><r><t xml:space="preserve">Raza &amp; Co</t></r></si></sst>';
      final bytes = _zip(
          {'xl/worksheets/sheet1.xml': sheet, 'xl/sharedStrings.xml': shared});
      expect(readXlsxRows(bytes), [
        ['Name', '', 'Passport number', 'Passport expiry'],
        ['Ali Raza & Co', '', '12345678', '47956'],
      ]);
      final s = parseTravellerSheet(readXlsxRows(bytes));
      expect(s.rows.single.passportNumber, '12345678');
      expect(s.rows.single.passportExpiry, '2031-04-18');
    });

    test('an old .xls and a broken file are refused in plain words', () {
      expect(
          () => travellerFileTable(
              'old.xls', Uint8List.fromList([0xD0, 0xCF, 0x11, 0xE0])),
          throwsA(isA<TravellerListFailure>().having(
              (e) => e.message, 'message', contains('Old .xls files'))));
      expect(
          () => travellerFileTable(
              'bad.xlsx', Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, 9, 9])),
          throwsA(isA<TravellerListFailure>()));
    });
  });

  group('putting names on a booking', () {
    test('a traveller already on the booking is not added twice', () {
      const stored = [
        Pilgrim(name: 'Ali Raza', passportNumber: 'AB1', room: '1'),
        Pilgrim(name: 'Omar Raza'),
      ];
      final merged = mergePilgrims(stored, const [
        Pilgrim(name: 'ALI R.', passportNumber: 'AB1'),
        Pilgrim(name: 'omar raza', passportNumber: 'XY9'),
        Pilgrim(name: 'Sara Raza', passportNumber: 'CD2'),
      ]);
      // Changed on purpose (phase 2, P2.1): a name alone never makes two
      // people one when either has a passport, so the Omar with passport
      // XY9 is kept beside the Omar typed with none.
      expect(merged.map((p) => p.name),
          ['Ali Raza', 'Omar Raza', 'omar raza', 'Sara Raza']);
      // What was typed on the booking stays as it was.
      expect(merged.first.room, '1');
    });

    test('P4 inverted: two people of one name are both kept', () {
      const ali1 = Pilgrim(name: 'Ali Raza', passportNumber: 'AB1111111');
      const ali2 = Pilgrim(name: 'Ali Raza'); // a second Ali, no passport
      const ali3 = Pilgrim(name: 'Ali Raza', passportNumber: 'ZZ9999999');
      final merged = mergePilgrims([ali1], [ali2, ali3]);
      expect([for (final p in merged) '${p.name}/${p.passportNumber}'],
          ['Ali Raza/AB1111111', 'Ali Raza/', 'Ali Raza/ZZ9999999']);
      // Two typed with neither a passport nor a record are one name.
      expect(mergePilgrims(const [Pilgrim(name: 'Omar Raza')],
              const [Pilgrim(name: ' omar  raza ')]),
          hasLength(1));
    });

    test('the same register record is one person; one typed without a '
        'record takes it', () {
      const typed = Pilgrim(name: 'Sara Raza', passportNumber: 'CD2', room: '4');
      const listed = Pilgrim(
          name: 'Sara R.', passportNumber: 'cd 2', ref: 'list:t2', key: 'P:CD2');
      final merged = mergePilgrims(const [typed], const [listed]);
      expect(merged, hasLength(1));
      expect(merged.single.room, '4');
      expect(merged.single.ref, 'list:t2');
      expect(merged.single.key, 'P:CD2');
      // By record, whatever the name says.
      expect(
          mergePilgrims(const [Pilgrim(name: 'Omar', ref: 'list:t3')],
              const [Pilgrim(name: 'Omar Raza', ref: 'list:t3')]),
          hasLength(1));
    });

    test('a list entry on a booking keeps its record; an old map has none',
        () {
      const t = ListedTraveller(
          id: 'abc123listid', name: 'Ayesha Khan', passportNumber: 'ab 1234567');
      final p = t.toPilgrim();
      expect(p.ref, 'list:abc123listid');
      expect(p.key, 'P:AB1234567');
      final m = p.toMap();
      expect(m['ref'], 'list:abc123listid');
      expect(Pilgrim.fromMap(m).ref, 'list:abc123listid');
      expect(Pilgrim.fromMap(m).key, 'P:AB1234567');
      // No passport: the entry is the person.
      expect(const ListedTraveller(id: 't3', name: 'Omar Raza').toPilgrim().key,
          'L:t3');
      // A register person handed on as a list entry keeps its ref as is.
      expect(const ListedTraveller(id: 'row:r1', name: 'X').toPilgrim().ref,
          'row:r1');
      // A pilgrim saved before records were kept reads and writes as before.
      const old = {
        'name': 'Ali Raza',
        'passportNumber': 'AB1',
        'visa': 'issued',
        'ticket': 'notIssued',
      };
      expect(Pilgrim.fromMap(old).ref, '');
      expect(Pilgrim.fromMap(old).toMap(), old);
    });

    test('planTravellerImport keeps each traveller\'s record (P3 inverted)',
        () {
      final fresh = ConfirmedBooking(
          number: 'MF-BKG-1',
          customerName: 'Al Noor Travels',
          components: const [BookingComponent(id: 'c1', kind: 'visa')]);
      const t = ListedTraveller(
          id: 'abc123listid', name: 'Ayesha Khan', passportNumber: 'AB1234567');
      final plan =
          planTravellerImport(fresh, [t.toPilgrim()], componentId: 'c1');
      final pilgrims = plan.data['pilgrims'] as List;
      expect((pilgrims.single as Map)['ref'], 'list:abc123listid');
      // The service keeps names only, for its voucher.
      final comps = plan.data['components'] as List;
      expect((comps.first as Map)['fields'], {'travellers': 'Ayesha Khan'});
    });

    test('a register person on a booking takes the record for its service',
        () {
      const ali = RegisterTraveller(
        key: 'P:AB1000001',
        name: 'Ali Raza',
        passportNumber: 'AB1000001',
        records: [
          RegisterRecord(
              ref: 'row:r1', source: 'sheet', serviceKey: 'visa',
              state: 'Unposted'),
          RegisterRecord(ref: 'list:l1', source: 'list', state: 'Unposted'),
        ],
      );
      expect(ali.toPilgrim(serviceKey: 'visa').ref, 'row:r1');
      expect(ali.toPilgrim(serviceKey: 'hotel').ref, 'list:l1');
      // The booking's whole list: the saved-list entry.
      expect(ali.toPilgrim().ref, 'list:l1');
      expect(ali.toPilgrim().key, 'P:AB1000001');
    });

    test('onto a service: its names, the booking list, nothing else lost',
        () {
      final fresh = ConfirmedBooking(
        number: 'MF-BKG-1',
        customerName: 'Al Noor Travels',
        travelStartAt: DateTime.utc(2027, 1, 10),
        components: const [
          BookingComponent(
              id: 'c1',
              kind: 'flight',
              supplierRef: 'PNR9',
              fields: {'airline': 'Saudia', 'travellers': 'Ali Raza'}),
          BookingComponent(id: 'c2', kind: 'hotel'),
          BookingComponent(
              id: 'c3', kind: 'visa', status: ComponentStatus.cancelled),
        ],
        pilgrims: const [Pilgrim(name: 'Ali Raza', passportNumber: 'AB1')],
      );
      const picked = [
        Pilgrim(name: 'Ali Raza', passportNumber: 'AB1'),
        Pilgrim(name: 'Sara Raza', passportNumber: 'CD2'),
      ];
      final p = planTravellerImport(fresh, picked, componentId: 'c1');
      expect(p.refusal, isNull);
      expect(p.onto, 'Air ticket');
      expect(p.added, 1);
      expect((p.data['pilgrims'] as List).map((m) => m['name']),
          ['Ali Raza', 'Sara Raza']);
      final comps = p.data['components'] as List;
      expect(comps, hasLength(3));
      expect(comps[0]['fields'],
          {'airline': 'Saudia', 'travellers': 'Ali Raza\nSara Raza'});
      expect(comps[0]['supplierRef'], 'PNR9');
      expect(comps[1]['fields'], isEmpty);

      // The booking's own list only: the services are not rewritten.
      final list = planTravellerImport(fresh, picked);
      expect(list.onto, 'the traveller list');
      expect(list.data.keys, ['pilgrims', 'updatedAt']);

      expect(planTravellerImport(fresh, picked, componentId: 'gone').refusal,
          'This service is no longer on the booking. Nothing was saved.');
      expect(planTravellerImport(fresh, picked, componentId: 'c3').refusal,
          'This service is no longer on the booking. Nothing was saved.');
      expect(
          planTravellerImport(
                  fresh.copyWith(stage: BookingStage.cancelled), picked)
              .refusal,
          'This booking was cancelled. Nothing was saved.');
    });

    test('names are added to a service once each, keeping what was typed', () {
      expect(mergeTravellerNames('Ali Raza\nSara Raza\n', ['sara raza', 'Omar Raza']),
          'Ali Raza\nSara Raza\nOmar Raza');
      expect(mergeTravellerNames(null, ['Ali Raza']), 'Ali Raza');
    });
  });

  for (final dark in [false, true]) {
    for (final w in [390.0, 820.0, 1280.0]) {
      testWidgets(
          'the lists at W ${w.toInt()}${dark ? ' at night' : ''}: account, '
          'travellers and their Posted tags, nothing overflows', (t) async {
        final f = await _pump(
            t, (_, _) => const TravellerListDialog(canManage: true),
            width: w, dark: dark);
        expect(t.takeException(), isNull);
        expect(find.text('Choose the account whose travellers you want.'),
            findsOneWidget);
        expect(find.byKey(const ValueKey('traveller-import-file')), findsNothing);
        await _choose(t, 'Al Noor Travels · Travel agent');
        expect(t.takeException(), isNull);
        expect(find.text('Ali Raza'), findsOneWidget);
        expect(
            find.text('Passport AB1234567, expires 2031-04-18 · Pakistani'),
            findsOneWidget);
        // The invoice is the booking's own today, not the one stored
        // when the tag was made.
        expect(
            find.text('MF-BKG-1 · Air ticket · Invoice MF-INV-7 · '
                'Al Noor Travels'),
            findsOneWidget);
        expect(find.text('1 of 3 posted'), findsOneWidget);
        expect(find.textContaining(RegExp('^not posted\$', caseSensitive: false)),
            findsNWidgets(2));
        // A posted traveller cannot be taken off; the others can.
        expect(find.byKey(const ValueKey('traveller-remove-t1')), findsNothing);
        await t.tap(find.byKey(const ValueKey('traveller-unposted-only')));
        await _settle(t);
        expect(find.text('Ali Raza'), findsNothing);
        await t.tap(find.byKey(const ValueKey('traveller-remove-t3')));
        await _settle(t);
        expect(f.api.removed, ['t3']);
        expect(find.text('Omar Raza'), findsNothing);
        expect(find.text('Sara Raza'), findsOneWidget);
      });
    }
  }

  testWidgets('uploading a file: checked first, then added under the account',
      (t) async {
    final f = await _pump(
        t, (_, _) => const TravellerListDialog(canManage: true),
        file: (
          name: 'group.csv',
          bytes: _csv('Name,Passport number,Passport expiry\n'
              'Hamza Raza,EF111,18/04/2031\n'
              'Bad Date,GH222,soon\n'
              'Noor Raza,,\n'),
        ));
    await _choose(t, 'Cash sale');
    expect(find.textContaining('No travellers under Cash sale yet'),
        findsOneWidget);
    await t.tap(find.byKey(const ValueKey('traveller-import-file')));
    await _settle(t);
    expect(
        find.text('group.csv: 2 travellers ready to add under Cash sale. A '
            'traveller already on this list is not added twice.'),
        findsOneWidget);
    expect(find.text('Hamza Raza · EF111 · expires 2031-04-18'), findsOneWidget);
    expect(
        find.text('Row 3 (Bad Date): the passport expiry "soon" is not a date.'),
        findsOneWidget);
    expect(f.api.imports, isEmpty);
    await t.tap(find.byKey(const ValueKey('traveller-preview-add')));
    await _settle(t);
    expect(f.api.imports.single.account, 'cash');
    expect(f.api.imports.single.source, 'group.csv');
    expect(f.api.imports.single.rows.map((r) => r.name),
        ['Hamza Raza', 'Noor Raza']);
    expect(find.text('2 added under Cash sale, 1 already on the list'),
        findsOneWidget);
    expect(find.text('Hamza Raza'), findsOneWidget);
  });

  testWidgets('a file with nothing usable cannot be added', (t) async {
    final f = await _pump(
        t, (_, _) => const TravellerListDialog(canManage: true),
        file: (name: 'x.csv', bytes: _csv('Ali Raza,AB1\n')));
    await _choose(t, 'Cash sale');
    await t.tap(find.byKey(const ValueKey('traveller-import-file')));
    await _settle(t);
    final add = t.widget<FilledButton>(
        find.byKey(const ValueKey('traveller-preview-add')));
    expect(add.onPressed, isNull);
    expect(f.api.imports, isEmpty);
  });

  testWidgets('a view-only login has no upload and no remove', (t) async {
    await _pump(t, (_, _) => const TravellerListDialog(canManage: false));
    await _choose(t, 'Al Noor Travels · Travel agent');
    expect(find.byKey(const ValueKey('traveller-import-file')), findsNothing);
    expect(find.byKey(const ValueKey('traveller-remove-t2')), findsNothing);
  });

  testWidgets('a service: tick names, they are held for the booking, then '
      'go on the service and the booking with their records', (t) async {
    final f = await _pump(
        t,
        (c, ref) => TextButton(
            onPressed: () =>
                importFromTravellerList(c, ref, _booking, component: _flight),
            child: const Text('go')));
    await t.tap(find.text('go'));
    await _settle(t);
    // The booking's customer is the agent, so its list opens by itself.
    expect(find.text('Sara Raza'), findsOneWidget);
    expect(find.text('Already on Air ticket of MF-BKG-1.'), findsOneWidget);
    expect(find.text('Tick travellers to add'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('traveller-tick-t2')));
    await t.tap(find.byKey(const ValueKey('traveller-tick-t3')));
    await _settle(t);
    await t.tap(find.text('Add 2 to Air ticket of MF-BKG-1'));
    await _settle(t);
    final w = f.writer.imports.single;
    expect(w.number, 'MF-BKG-1');
    expect(w.componentId, 'c1');
    expect(w.from, 'Al Noor Travels');
    expect(w.travellers.map((p) => '${p.name}/${p.passportNumber}'),
        ['Sara Raza/CD7654321', 'Omar Raza/']);
    // Each keeps the record it came from (P1 inverted).
    expect(w.travellers.map((p) => p.ref), ['list:t2', 'list:t3']);
    expect(w.travellers.map((p) => p.key), ['P:CD7654321', 'L:t3']);
    final p = f.api.posts.single;
    expect(p.ids, ['t2', 't3']);
    expect(p.booking, 'MF-BKG-1');
    expect(p.componentId, 'c1');
    expect(p.service, 'Air ticket');
    // Changed on purpose (owner decision D3): held for the booking, not
    // "Posted".
    expect(
        find.text('2 travellers added to Air ticket from Al Noor Travels. '
            'Held for this booking (Selected in Draft) until its invoice is '
            'saved.'),
        findsOneWidget);
  });

  testWidgets('the booking\'s own traveller list: tick all shown', (t) async {
    final f = await _pump(
        t,
        (c, ref) => TextButton(
            onPressed: () => importFromTravellerList(c, ref, _booking),
            child: const Text('go')));
    await t.tap(find.text('go'));
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('traveller-tick-all')));
    await _settle(t);
    await t.tap(find.text('Add 3 to booking MF-BKG-1'));
    await _settle(t);
    expect(f.writer.imports.single.componentId, '');
    expect(f.api.posts.single.service, 'Traveller list');
    expect(f.api.posts.single.ids, ['t1', 't2', 't3']);
  });

  // Changed on purpose (phase 2, P2.1): the server holds the travellers
  // for the booking first; the booking's list is written only after.
  testWidgets('a booking that refuses the list keeps the hold and says so',
      (t) async {
    final f = await _pump(
        t,
        (c, ref) => TextButton(
            onPressed: () => importFromTravellerList(c, ref, _booking),
            child: const Text('go')));
    f.writer.fail =
        const BookingSaveRefused('This booking was cancelled. Nothing was saved.');
    await t.tap(find.text('go'));
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('traveller-tick-t2')));
    await _settle(t);
    await t.tap(find.text('Add 1 to booking MF-BKG-1'));
    await _settle(t);
    expect(f.api.posts, hasLength(1));
    expect(f.writer.imports, isEmpty);
    expect(
        find.text('Held for this booking, but not added to it. This booking '
            'was cancelled. Nothing was saved.'),
        findsOneWidget);
  });

  testWidgets('a traveller someone else holds is named, and nothing is added',
      (t) async {
    final f = await _pump(
        t,
        (c, ref) => TextButton(
            onPressed: () => importFromTravellerList(c, ref, _booking),
            child: const Text('go')));
    f.api.failPost = const TravellerListFailure(
        'Sara Raza is already on booking MF-BKG-2 for Karwan Travels '
        '(Air ticket). Nothing was tagged.');
    await t.tap(find.text('go'));
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('traveller-tick-t2')));
    await _settle(t);
    await t.tap(find.text('Add 1 to booking MF-BKG-1'));
    await _settle(t);
    expect(f.writer.imports, isEmpty);
    expect(
        find.text('Nothing was added to this booking. Sara Raza is already on '
            'booking MF-BKG-2 for Karwan Travels (Air ticket). Nothing was '
            'tagged.'),
        findsOneWidget);
  });
}
