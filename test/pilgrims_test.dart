// The pilgrim list of a booking: its checks, its exports, the panel on
// the booking page and the editor.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/pilgrims.dart';
import 'package:mavensfly/data/traveller_lists.dart';
import 'package:mavensfly/features/admin/booking_repo.dart'
    show BookingSaveRefused;
import 'package:mavensfly/features/admin/pilgrims_panel.dart';

import 'traveller_register_fixtures.dart';

class _FakeWriter implements PilgrimWriter {
  final saves = <({String number, List<Pilgrim> base, List<Pilgrim> next})>[];
  Completer<void>? gate;
  Object? fail;

  @override
  Future<void> save(String bookingNumber,
      {required List<Pilgrim> base, required List<Pilgrim> next}) async {
    if (gate != null) await gate!.future;
    if (fail != null) throw fail!;
    saves.add((number: bookingNumber, base: base, next: next));
  }

  @override
  Future<int> importInto(String bookingNumber,
          {required List<Pilgrim> travellers,
          String componentId = '',
          String from = ''}) async =>
      travellers.length;
}

final _today = DateTime.utc(2026, 12, 9);
final _travel = DateTime.utc(2027, 1, 10);

const _ali = Pilgrim(
    name: 'Ali Raza',
    passportNumber: 'AB1234567',
    passportExpiry: '2031-04-18',
    visa: PilgrimVisa.issued,
    ticket: PilgrimTicket.issued,
    room: '1');
const _sara = Pilgrim(
    name: 'Sara Raza',
    passportNumber: 'CD7654321',
    passportExpiry: '2027-03-01',
    visa: PilgrimVisa.applied,
    room: '1');
const _omar = Pilgrim(name: 'Omar Raza');

ConfirmedBooking _booking(List<Pilgrim> pilgrims,
        {String kind = 'umrah', String travellers = ''}) =>
    ConfirmedBooking(
      number: 'MF-BKG-261209-100102',
      customerName: 'Bilal Hussain',
      travelStartAt: _travel,
      components: [
        BookingComponent(
            id: 'c1',
            kind: kind,
            fields: {if (travellers.isNotEmpty) 'travellers': travellers}),
      ],
      pilgrims: pilgrims,
    );

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump();
}

Future<_FakeWriter> _pump(WidgetTester t, ConfirmedBooking b,
    {double width = 1144,
    bool dark = false,
    bool canManage = true,
    FakeRegister? reg}) async {
  t.view.physicalSize = Size(width, 2400);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  if (dark) {
    setConsoleBrightness(true);
    addTearDown(() => setConsoleBrightness(false));
  }
  final writer = _FakeWriter();
  await t.pumpWidget(ProviderScope(
    overrides: [
      pilgrimWriterProvider.overrideWithValue(writer),
      if (reg != null) travellerRegisterLoaderProvider.overrideWithValue(reg.call),
    ],
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(
        body: SingleChildScrollView(
          child: PilgrimsPanel(booking: b, canManage: canManage, now: _today),
        ),
      ),
    ),
  ));
  await _settle(t);
  return writer;
}

void main() {
  group('the list itself', () {
    test('a stored list is read, and rubbish is dropped, not thrown on', () {
      final list = pilgrimsFromRaw([
        _ali.toMap(),
        {'name': '  '},
        'not a map',
        {'name': 'Zed', 'visa': 'nonsense', 'ticket': 7},
      ]);
      expect(list.map((p) => p.name), ['Ali Raza', 'Zed']);
      expect(list[0].visa, PilgrimVisa.issued);
      expect(list[0].room, '1');
      expect(list[1].visa, PilgrimVisa.notApplied);
      expect(list[1].ticket, PilgrimTicket.notIssued);
      expect(pilgrimsFromRaw(null), isEmpty);
      expect(pilgrimsFromRaw({'name': 'x'}), isEmpty);
    });

    test('a booking reads its pilgrims and never writes them in toMap', () {
      final b = ConfirmedBooking.fromMap('MF-BKG-1', {
        'customerName': 'A',
        'pilgrims': [_ali.toMap(), _sara.toMap()],
      });
      expect(b.pilgrims.map((p) => p.name), ['Ali Raza', 'Sara Raza']);
      expect(b.toMap().containsKey('pilgrims'), isFalse);
      expect(b.copyWith(customerName: 'B').pilgrims, hasLength(2));
      // A broken value must not break the shared booking stream.
      expect(
          ConfirmedBooking.fromMap('MF-BKG-2', {'pilgrims': 'oops'}).pilgrims,
          isEmpty);
    });

    test('passport dates are strict year-month-day', () {
      expect(parsePilgrimDate('2031-04-18'), DateTime.utc(2031, 4, 18));
      for (final bad in ['', '18-04-2031', '2031-4-18', '2031-02-30', 'x']) {
        expect(parsePilgrimDate(bad), isNull, reason: bad);
      }
    });

    test('the six-month passport rule counts from the day of travel', () {
      String? w(String expiry, {DateTime? travel}) => passportWarning(
          Pilgrim(name: 'P', passportExpiry: expiry),
          travelStart: travel,
          today: _today);
      expect(w('2031-04-18', travel: _travel), isNull);
      // Travel 10 Jan 2027: six months is 10 Jul 2027.
      expect(w('2027-07-10', travel: _travel), isNull);
      expect(w('2027-07-09', travel: _travel),
          'Passport expires within 6 months of travel');
      expect(w('2027-01-09', travel: _travel),
          'Passport expires before travel');
      expect(w('2026-12-08'), 'Passport has expired');
      expect(w('2027-03-01'), 'Passport expires within 6 months');
      expect(w(''), isNull);
    });

    test('the summary counts what is done and what is missing', () {
      final s = PilgrimSummary([_ali, _sara, _omar],
          travelStart: _travel, today: _today);
      expect(s.total, 3);
      expect(s.visasIssued, 1);
      expect(s.ticketsIssued, 1);
      expect(s.noPassport, 1);
      expect(s.passportProblems, 1);
      expect(s.noRoom, 1);
      expect(s.ready, isFalse);
      expect(PilgrimSummary([_ali], travelStart: _travel, today: _today).ready,
          isTrue);
      expect(PilgrimSummary(const [], today: _today).ready, isFalse);
      // A rejected visa is counted, and is never "issued".
      final r = PilgrimSummary(
          [const Pilgrim(name: 'Zara', visa: PilgrimVisa.rejected)],
          today: _today);
      expect([r.visasRejected, r.visasIssued], [1, 0]);
      expect(PilgrimVisa.byId('docsReceived').label, 'Docs received');
    });

    test('the rooming list keeps room mates together, unassigned last', () {
      expect(
          roomingListRows([
            _omar,
            const Pilgrim(name: 'Hina', room: '10'),
            _sara,
            const Pilgrim(name: 'Zain', room: '2'),
            _ali,
          ]),
          [
            ['1', '2', 'Sara Raza', 'CD7654321'],
            ['1', '2', 'Ali Raza', 'AB1234567'],
            ['2', '1', 'Zain', ''],
            ['10', '1', 'Hina', ''],
            ['Not assigned', '1', 'Omar Raza', ''],
          ]);
      expect(kRoomingListHeaders, hasLength(4));
    });

    test('the manifest is one numbered row per pilgrim', () {
      expect(manifestRows([_ali, _omar]), [
        ['1', 'Ali Raza', 'AB1234567', '2031-04-18', 'Issued', 'Issued', '1'],
        ['2', 'Omar Raza', '', '', 'Not applied', 'Not issued', ''],
      ]);
      expect(kManifestHeaders, hasLength(7));
    });

    test('names typed on the package come over once each', () {
      expect(
          namesFromTravellersText(
              ['Ali Raza\n Sara Raza \n\n', null, 'ali raza\nOmar Raza']),
          ['Ali Raza', 'Sara Raza', 'Omar Raza']);
    });

  });

  for (final dark in [false, true]) {
    for (final w in [390.0, 820.0, 1144.0]) {
      testWidgets(
          'the panel at W ${w.toInt()}${dark ? ' at night' : ''}: counts, '
          'rows and warnings, nothing overflows', (t) async {
        await _pump(t, _booking(const [_ali, _sara, _omar]),
            width: w, dark: dark);
        expect(t.takeException(), isNull);
        expect(find.text('TRAVELLERS (3)'), findsOneWidget);
        expect(find.text('Visas issued 1 of 3'), findsOneWidget);
        expect(find.text('Tickets issued 1 of 3'), findsOneWidget);
        expect(find.text('1 without a passport number'), findsOneWidget);
        expect(find.text('1 without a room'), findsOneWidget);
        expect(find.text('1. Ali Raza'), findsOneWidget);
        expect(
            find.text('Passport AB1234567, expires 2031-04-18 · Visa: Issued '
                '· Ticket: Issued · Room 1'),
            findsOneWidget);
        expect(
            find.text('No passport number · Visa: Not applied · Ticket: Not '
                'issued · No room'),
            findsOneWidget);
        expect(find.text('Passport expires within 6 months of travel'),
            findsOneWidget);
        expect(find.text('Rooming list'), findsOneWidget);
        expect(find.text('Manifest'), findsOneWidget);
        expect(find.text('Edit list'), findsOneWidget);
        // The editor at the same width.
        await t.tap(find.text('Edit list'));
        await _settle(t);
        expect(t.takeException(), isNull);
        expect(find.text('Traveller list'), findsOneWidget);
        expect(find.text('TRAVELLER 3'), findsOneWidget);
      });
    }
  }

  testWidgets('an empty list explains itself; a view-only login cannot edit',
      (t) async {
    await _pump(t, _booking(const []), canManage: false);
    expect(find.text('TRAVELLERS (0)'), findsOneWidget);
    expect(find.textContaining('No travellers listed yet.'), findsOneWidget);
    expect(find.text('Add travellers'), findsNothing);
    expect(find.text('Rooming list'), findsNothing);
  });

  testWidgets('the names on the package start the list, and a save hands '
      'the writer the old and the new list', (t) async {
    final b = _booking(const [], travellers: 'Ali Raza\nSara Raza');
    final writer = await _pump(t, b);
    await t.tap(find.text('Add travellers'));
    await _settle(t);
    await t.tap(find.text('Start with the 2 names on the package'));
    await t.pump();
    expect(find.text('TRAVELLER 2'), findsOneWidget);
    await t.enterText(
        find.byKey(const ValueKey('pilgrim-passport-0')), 'ab1234567');
    await t.enterText(
        find.byKey(const ValueKey('pilgrim-expiry-0')), '2031-04-18');
    await t.enterText(find.byKey(const ValueKey('pilgrim-room-0')), '1');
    await t.tap(find.byKey(const ValueKey('pilgrims-add')));
    await t.pump();
    // A row left blank is not saved and is not an error.
    expect(find.text('TRAVELLER 3'), findsOneWidget);
    await t.tap(find.text('Save list'));
    await _settle(t);
    final save = writer.saves.single;
    expect(save.number, 'MF-BKG-261209-100102');
    expect(save.base, isEmpty);
    expect(save.next.map((p) => p.name), ['Ali Raza', 'Sara Raza']);
    expect(save.next[0].passportNumber, 'AB1234567');
    expect(save.next[0].passportExpiry, '2031-04-18');
    expect(save.next[0].room, '1');
    expect(find.byType(PilgrimsEditor), findsNothing);
    expect(find.text('Traveller list saved, 2 on the list'), findsOneWidget);
  });

  test('a pilgrim keeps the register record it came from; an old one has '
      'none and reads as before', () {
    const p = Pilgrim(
        name: 'Ali Raza', passportNumber: 'AB1', ref: 'row:r1', key: 'P:AB1');
    final back = pilgrimsFromRaw([p.toMap()]).single;
    expect(back.ref, 'row:r1');
    expect(back.key, 'P:AB1');
    expect(_ali.toMap().containsKey('ref'), isFalse);
    expect(pilgrimsFromRaw([_ali.toMap()]).single.toMap(), _ali.toMap());
    expect(p.withRecord(ref: 'list:l1', key: 'P:AB1').ref, 'list:l1');
  });

  testWidgets('Pick from Traveller Register keeps each traveller\'s record; '
      'a second person of the same name is kept, and one another invoice '
      'holds cannot be ticked', (t) async {
    final reg = FakeRegister(const [kAli, kOmar, kBilal]);
    final writer = await _pump(
        t, _booking(const [Pilgrim(name: 'Ali Raza', room: '2')]),
        reg: reg);
    await t.tap(find.text('Edit list'));
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('pilgrims-from-register')));
    await _settle(t);
    expect(find.byKey(const ValueKey('traveller-register')), findsOneWidget);
    // Bilal's only record is on another invoice: named, not tickable.
    expect(
        t
            .widget<Checkbox>(
                find.byKey(const ValueKey('register-tick-P:AB1000004')))
            .onChanged,
        isNull);
    expect(find.byKey(const ValueKey('register-warning-P:AB1000004')),
        findsOneWidget);
    await t.tap(find.byKey(const ValueKey('register-row-P:AB1000001')));
    await t.tap(find.byKey(const ValueKey('register-row-L:l9')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('register-use')));
    await _settle(t);
    expect(find.text('TRAVELLER 3'), findsOneWidget);
    await t.tap(find.text('Save list'));
    await _settle(t);
    final next = writer.saves.single.next;
    expect([for (final p in next) '${p.name}/${p.passportNumber}/${p.ref}'], [
      'Ali Raza//',
      'Ali Raza/AB1000001/list:l1',
      'Omar Farooq//list:l9',
    ]);
    expect(next[1].key, 'P:AB1000001');
    expect(next[2].key, 'L:l9');
    // The register was asked once, in pick mode.
    expect(reg.loads, 1);
    expect(reg.queries.single.pick, isTrue);
  });

  testWidgets('the record stays with a traveller through edits, and one typed '
      'before is linked when picked', (t) async {
    final reg = FakeRegister(const [kSara]);
    final writer = await _pump(
        t,
        _booking(const [
          Pilgrim(name: 'Sara Raza', passportNumber: 'AB1000002', room: '3'),
          Pilgrim(
              name: 'Omar Farooq', ref: 'list:l9', key: 'L:l9', room: '1'),
        ]),
        reg: reg);
    await t.tap(find.text('Edit list'));
    await _settle(t);
    await t.enterText(find.byKey(const ValueKey('pilgrim-room-1')), '5');
    await t.tap(find.byKey(const ValueKey('pilgrims-from-register')));
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('register-row-P:AB1000002')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('register-use')));
    await _settle(t);
    // Sara was typed with her passport: she is linked, not added again.
    expect(find.text('TRAVELLER 3'), findsNothing);
    await t.tap(find.text('Save list'));
    await _settle(t);
    final next = writer.saves.single.next;
    expect([for (final p in next) '${p.name}/${p.room}/${p.ref}/${p.key}'], [
      'Sara Raza/3/row:r2/P:AB1000002',
      'Omar Farooq/5/list:l9/L:l9',
    ]);
  });

  testWidgets('nothing is saved with a missing name, a wrong date or the '
      'same passport twice', (t) async {
    final writer = await _pump(t, _booking(const [_ali, _sara]));
    await t.tap(find.text('Edit list'));
    await _settle(t);
    Future<void> press() async {
      await t.tap(find.text('Save list'));
      await _settle(t);
    }

    await t.enterText(find.byKey(const ValueKey('pilgrim-name-1')), '');
    await press();
    expect(find.text('Row 2 needs a name.'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('pilgrim-name-1')), 'Sara');
    await t.enterText(
        find.byKey(const ValueKey('pilgrim-expiry-1')), '01-03-2027');
    await press();
    expect(
        find.text('Row 2: write the passport expiry as year-month-day, for '
            'example 2031-04-18.'),
        findsOneWidget);
    await t.enterText(
        find.byKey(const ValueKey('pilgrim-expiry-1')), '2027-03-01');
    await t.enterText(
        find.byKey(const ValueKey('pilgrim-passport-1')), 'ab1234567');
    await press();
    expect(find.text('Row 2: passport AB1234567 is on the list twice.'),
        findsOneWidget);
    expect(writer.saves, isEmpty);
    expect(find.byType(PilgrimsEditor), findsOneWidget);
  });

  testWidgets('removing a pilgrim, and a refusal that stays in the dialog',
      (t) async {
    final writer = await _pump(t, _booking(const [_ali, _sara, _omar]));
    writer
      ..gate = Completer<void>()
      ..fail = const BookingSaveRefused(
          'Someone else changed the traveller list while it was open. '
          'Nothing was saved. Close it and open it again.');
    await t.tap(find.text('Edit list'));
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('pilgrim-remove-2')));
    await t.pump();
    expect(find.text('TRAVELLER 3'), findsNothing);
    await t.tap(find.text('Save list'));
    await t.pump();
    expect(find.text('Saving…'), findsOneWidget);
    expect(
        t
            .widget<FilledButton>(find.byKey(const ValueKey('pilgrims-save')))
            .onPressed,
        isNull);
    writer.gate!.complete();
    await _settle(t);
    expect(find.textContaining('Someone else changed the traveller list'),
        findsOneWidget);
    expect(find.byType(PilgrimsEditor), findsOneWidget);
    // Now it goes through, with the base the editor opened on.
    writer
      ..gate = null
      ..fail = null;
    await t.tap(find.text('Save list'));
    await _settle(t);
    expect(writer.saves.single.base, hasLength(3));
    expect(writer.saves.single.next.map((p) => p.name),
        ['Ali Raza', 'Sara Raza']);
  });
}
