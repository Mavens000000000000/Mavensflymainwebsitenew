// A manager can give a lead to somebody as soon as the leads are on the
// screen. On 24 Dec 2026 "Assign staff" and "Reassign" offered nobody but
// "Unassign" until another screen of the console had loaded the staff list:
// both windows read a list nobody watched, and such a list is never loaded.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/data/lead_ownership.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/permissions.dart';
import 'package:mavensfly/features/admin/admin_leads.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/lead_ownership_widgets.dart';

import 'support/console_look.dart';

const _ceo = StaffMember(
  email: 'ceo@example.test',
  name: 'Company Owner',
  department: Department.superAdmin,
);
const _sana = StaffMember(
  email: 'sana@example.test',
  name: 'Sana Malik',
  department: Department.sales,
);
const _hamza = StaffMember(
  email: 'hamza@example.test',
  name: 'Hamza Iqbal',
  department: Department.sales,
);

/// Leads are none of this person's options: a lead given to them would be in
/// nobody's list.
const _nida = StaffMember(
  email: 'nida@example.test',
  name: 'Nida Akram',
  department: Department.hr,
);

/// Works the bookings that are confirmed; the console of Operations has no
/// Website Leads.
const _omar = StaffMember(
  email: 'omar@example.test',
  name: 'Omar Desk',
  department: Department.operations,
);
const _left = StaffMember(
  email: 'left@example.test',
  name: 'Left Last Year',
  department: Department.sales,
  enabled: false,
);
const _staff = [_ceo, _sana, _hamza, _nida, _left];

Lead _lead({String owner = ''}) {
  final m = {
    'requestRef': 'MF-REQ-20261224-0001',
    'name': 'Bilal Aslam',
    'phone': '0300 1112223',
    'service': 'hotels',
    'message': 'Hotel in Makkah, 5 nights.',
    'dept': 'sales',
    'status': 'new',
    'handledBy': owner,
    'handledByName': owner.isEmpty ? '' : 'Hamza Iqbal',
    'createdAt': '2026-12-23T22:55:10.412Z',
  };
  return Lead(
    id: 'L1',
    kind: LeadKind.inquiry,
    name: 'Bilal Aslam',
    phone: '0300 1112223',
    summary: 'Hotel in Makkah, 5 nights.',
    dept: 'sales',
    status: LeadStatus.byId('new'),
    createdAt: DateTime.parse('2026-12-23T22:55:10.412Z').toLocal(),
    raw: m,
  );
}

/// A booking made on the website: a lead of the same list, kept elsewhere.
Lead _booking() => Lead(
  id: 'B1',
  kind: LeadKind.booking,
  name: 'Nadia Rehman',
  phone: '0300 1112224',
  summary: 'Economy Umrah',
  dept: 'umrah',
  status: LeadStatus.byId('new'),
  createdAt: DateTime.parse('2026-12-23T22:55:10.412Z').toLocal(),
  raw: const {},
);

class _Repo extends AdminRepo {
  _Repo() : super(_ceo);
  final given = <String>[];

  @override
  Future<void> bulkAssignLeads(
    List<Lead> leads, {
    String? dept,
    String? staffEmail,
    String? staffName,
  }) async => given.add('${leads.length} to $staffEmail, $staffName');
}

class _Api implements LeadOwnershipApi {
  final given = <String>[];

  @override
  Future<void> claim(Lead lead) async => given.add('claim');
  @override
  Future<void> release(Lead lead, {String reason = ''}) async =>
      given.add('release');
  @override
  Future<void> reassign(
    Lead lead, {
    required String to,
    required String reason,
  }) async => given.add('to $to: $reason');
}

final _repo = _Repo();
final _api = _Api();

Future<void> _wait(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _show(
  WidgetTester t,
  Widget home, {
  required Stream<List<StaffMember>> Function() staff,
  Lead? lead,
  Size size = const Size(1366, 900),
}) async {
  _repo.given.clear();
  _api.given.clear();
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
        staffListProvider.overrideWith((ref) => staff()),
        leadsProvider.overrideWith((ref) => AsyncValue.data([lead ?? _lead()])),
        leadNotesProvider.overrideWith(
          (ref, key) => Stream.value(const <LeadNote>[]),
        ),
        adminRepoProvider.overrideWithValue(_repo),
        leadOwnershipApiProvider.overrideWithValue(_api),
      ],
      child: MaterialApp(
        scaffoldMessengerKey: rootMessengerKey,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        builder: consoleLookBuilder,
        home: Scaffold(body: home),
      ),
    ),
  );
  await _wait(t);
}

/// Ticks the one lead of the list and presses "Assign staff".
Future<void> _assignStaff(WidgetTester t) async {
  // The table remembers its ticks from one visit to the next.
  final tick = find.byType(Checkbox).last;
  if (t.widget<Checkbox>(tick).value != true) {
    await t.ensureVisible(tick);
    await t.tap(tick);
  }
  await _wait(t);
  await t.ensureVisible(find.text('Assign staff'));
  await t.tap(find.text('Assign staff'));
  await _wait(t);
}

/// Opens "Reassign" in the window of a lead that Hamza holds.
Future<void> _reassign(WidgetTester t) async {
  await t.ensureVisible(find.byKey(const ValueKey('lead-reassign')));
  await t.tap(find.byKey(const ValueKey('lead-reassign')));
  await _wait(t);
}

void main() {
  test('why a lead cannot go to somebody, in the words of the window', () {
    final inquiry = _lead();
    final booking = _booking();
    const transport = StaffMember(
      email: 'tooba@example.test',
      name: 'Tooba Anwar',
      department: Department.transport,
      permsConfigured: true,
    );
    expect(cannotHandle(_sana, [inquiry, booking]), isNull);
    expect(cannotHandle(_ceo, [inquiry, booking]), isNull);
    expect(cannotHandle(_nida, [inquiry]), 'Cannot handle leads');
    // Transport may work an inquiry, not a booking of the website.
    expect(cannotHandle(transport, [inquiry]), isNull);
    expect(
      cannotHandle(transport, [inquiry, booking]),
      'Cannot handle website bookings',
    );
  });

  group('every department, an inquiry and a booking of the website:', () {
    // Able is who both finds the lead (Website Leads is in the login's menu)
    // and may work it (the database takes a call logged on it). Asked of the
    // real rules in the emulator on 24 Dec 2026.
    const able = (inquiry: null, booking: null);
    const inquiriesOnly = (
      inquiry: null,
      booking: 'Cannot handle website bookings',
    );
    const none = (
      inquiry: 'Cannot handle leads',
      booking: 'Cannot handle leads',
    );
    const saved = <Department, ({String? inquiry, String? booking})>{
      Department.superAdmin: able,
      Department.sales: able,
      Department.umrah: able,
      Department.visas: able,
      Department.hotels: able,
      Department.ticketing: able,
      Department.tours: able,
      Department.groupTickets: inquiriesOnly,
      Department.transport: inquiriesOnly,
      // May work a booking, but has no Website Leads to find it in.
      Department.operations: none,
      // Reads leads to raise an invoice, and changes none.
      Department.accounts: none,
      Department.digitalMarketing: none,
      Department.hr: none,
    };
    // Made before the permissions existed and never saved since: the database
    // lets such a login work whatever its console shows it.
    final never = {
      ...saved,
      Department.groupTickets: able,
      Department.transport: able,
      Department.accounts: able,
    };

    for (final (how, table, configured, perms) in [
      ('saved with its defaults', saved, true, defaultPermsFor),
      ('saved with nothing ticked', saved, true, (Department d) => null),
      ('never saved', never, false, (Department d) => null),
    ]) {
      test(how, () {
        expect(table.keys, unorderedEquals(Department.values));
        final said = {
          for (final d in Department.values)
            d: () {
              final s = StaffMember(
                email: '${d.id}@example.test',
                name: d.label,
                department: d,
                perms: perms(d) ?? const {},
                permsConfigured: configured,
              );
              return (
                inquiry: cannotHandle(s, [_lead()]),
                booking: cannotHandle(s, [_booking()]),
              );
            }(),
        };
        expect(said, table);
      });
    }
  });

  testWidgets('Assign staff, the first press after the leads opened, offers '
      'the people, and gives the lead', (t) async {
    await _show(
      t,
      const AdminLeadsSection(),
      staff: () => Stream.value(_staff),
    );
    await _assignStaff(t);
    expect(find.text('Sana Malik · Sales Department'), findsOneWidget);
    expect(find.text('Hamza Iqbal · Sales Department'), findsOneWidget);
    expect(find.text('— Unassign —'), findsOneWidget);
    expect(find.textContaining('Left Last Year'), findsNothing);
    await t.tap(find.text('Sana Malik · Sales Department'));
    await _wait(t);
    expect(_repo.given, ['1 to sana@example.test, Sana Malik']);
    expect(find.text('1 lead assigned to Sana Malik.'), findsOneWidget);
  });

  testWidgets('somebody who cannot work leads is shown, says so, and cannot be '
      'chosen', (t) async {
    await _show(
      t,
      const AdminLeadsSection(),
      staff: () => Stream.value(_staff),
    );
    await _assignStaff(t);
    final nida = find.textContaining('Nida Akram');
    expect(nida, findsOneWidget);
    expect(find.text('Cannot handle leads'), findsOneWidget);
    await t.tap(nida, warnIfMissed: false);
    await _wait(t);
    expect(_repo.given, isEmpty);
    expect(find.text('Sana Malik · Sales Department'), findsOneWidget);
  });

  testWidgets('a booking of the website cannot go to Operations, whose console '
      'has no Website Leads', (t) async {
    await _show(
      t,
      const AdminLeadsSection(),
      lead: _booking(),
      staff: () => Stream.value(const [..._staff, _omar]),
    );
    await _assignStaff(t);
    final omar = find.textContaining('Omar Desk');
    await t.tap(omar, warnIfMissed: false);
    await _wait(t);
    expect(_repo.given, isEmpty);
    expect(omar, findsOneWidget);
    expect(
      find.descendant(
        of: find.ancestor(of: omar, matching: find.byType(SimpleDialogOption)),
        matching: find.text('Cannot handle leads'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('names that take their time come into the open window', (
    t,
  ) async {
    final names = StreamController<List<StaffMember>>();
    // Not waited for: a stream nobody listened to never says it is closed.
    addTearDown(() => unawaited(names.close()));
    await _show(t, const AdminLeadsSection(), staff: () => names.stream);
    await _assignStaff(t);
    expect(find.textContaining('Loading the names…'), findsOneWidget);
    names.add(_staff);
    await _wait(t);
    expect(find.textContaining('Loading the names…'), findsNothing);
    expect(find.text('Sana Malik · Sales Department'), findsOneWidget);
  });

  for (final (what, answer) in [
    // The CEO's page holds no staff record; without a line the database
    // library answers from its empty store.
    ('nobody', const <StaffMember>[]),
    // A Manager's page holds the Manager's own record, and only that one.
    ('only the one who looks', const [_ceo]),
  ]) {
    testWidgets('a list that answers with $what: the window says that the '
        'names are missing, and they come by themselves', (t) async {
      final names = StreamController<List<StaffMember>>();
      addTearDown(() => unawaited(names.close()));
      await _show(t, const AdminLeadsSection(), staff: () => names.stream);
      await _assignStaff(t);
      names.add(answer);
      await _wait(t);
      expect(find.textContaining('check the connection'), findsOneWidget);
      expect(find.text('— Unassign —'), findsOneWidget);
      names.add(_staff);
      await _wait(t);
      expect(find.textContaining('check the connection'), findsNothing);
      expect(find.text('Sana Malik · Sales Department'), findsOneWidget);
    });
  }

  for (final (what, size) in [
    ('laptop', const Size(1366, 900)),
    ('phone', const Size(390, 844)),
  ]) {
    testWidgets('names that arrive do not push "Unassign" from under the '
        'finger, $what', (t) async {
      final names = StreamController<List<StaffMember>>();
      addTearDown(() => unawaited(names.close()));
      await _show(
        t,
        const AdminLeadsSection(),
        staff: () => names.stream,
        size: size,
      );
      await _assignStaff(t);
      final finger = t.getCenter(find.text('— Unassign —'));
      names.add([
        for (var i = 10; i < 25; i++)
          StaffMember(
            email: 'p$i@example.test',
            name: 'Person $i',
            department: Department.sales,
          ),
      ]);
      await _wait(t);
      expect(t.getCenter(find.text('— Unassign —')), finger);
      await t.tapAt(finger);
      await _wait(t);
      expect(_repo.given, ['1 to , null']);
    });
  }

  testWidgets('names that cannot be read: the window says why', (t) async {
    await _show(
      t,
      const AdminLeadsSection(),
      staff: () => Stream.error(StateError('No connection.')),
    );
    await _assignStaff(t);
    expect(find.textContaining('The names could not be read.'), findsOneWidget);
    expect(find.text('— Unassign —'), findsOneWidget);
  });

  for (final (what, size) in [
    ('laptop', const Size(1366, 900)),
    ('phone', const Size(390, 844)),
  ]) {
    testWidgets('Reassign in the lead\'s window offers the people at the first '
        'press, $what', (t) async {
      await _show(
        t,
        LeadDetailDialog(lead: _lead(owner: 'hamza@example.test')),
        staff: () => Stream.value(_staff),
        size: size,
      );
      await _reassign(t);
      await t.tap(find.byKey(const ValueKey('lead-reassign-to')));
      await _wait(t);
      expect(find.textContaining('Sana Malik'), findsWidgets);
      // Not the one who has it, nobody who left.
      expect(find.textContaining('Hamza Iqbal · '), findsNothing);
      expect(find.textContaining('Left Last Year'), findsNothing);
      await t.tap(find.textContaining('Sana Malik').last);
      await _wait(t);
      await t.enterText(
        find.byKey(const ValueKey('lead-reason')),
        'Hamza is away',
      );
      await t.tap(find.widgetWithText(FilledButton, 'Reassign'));
      await _wait(t);
      expect(_api.given, ['to sana@example.test: Hamza is away']);
    });
  }

  for (final (what, size) in [
    ('360', const Size(360, 740)),
    ('390', const Size(390, 844)),
    ('laptop', const Size(1366, 900)),
  ]) {
    testWidgets('Reassign: why somebody is grey can be read whole, $what', (
      t,
    ) async {
      await _show(
        t,
        LeadDetailDialog(lead: _lead(owner: 'hamza@example.test')),
        staff: () => Stream.value(const [
          ..._staff,
          StaffMember(
            email: 'abdul@example.test',
            name: 'Abdul Rehman Siddiqui Chaudhry',
            department: Department.digitalMarketing,
          ),
        ]),
        size: size,
      );
      await _reassign(t);
      await t.tap(find.byKey(const ValueKey('lead-reassign-to')));
      await _wait(t);
      final why = find.textContaining('Cannot handle leads');
      expect(why, findsNWidgets(2));
      for (final e in why.evaluate()) {
        final line = t.renderObject<RenderParagraph>(
          find.descendant(
            of: find.byWidget(e.widget),
            matching: find.byType(RichText),
          ),
        );
        expect(
          line.didExceedMaxLines,
          isFalse,
          reason: '"${line.text.toPlainText()}" is cut off',
        );
      }
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Reassign: a chosen person who is switched off meanwhile is no '
      'longer the choice; what was typed stays', (t) async {
    final names = StreamController<List<StaffMember>>();
    addTearDown(() => unawaited(names.close()));
    await _show(
      t,
      LeadDetailDialog(lead: _lead(owner: 'hamza@example.test')),
      staff: () => names.stream,
    );
    names.add(_staff);
    await _wait(t);
    await _reassign(t);
    await t.tap(find.byKey(const ValueKey('lead-reassign-to')));
    await _wait(t);
    await t.tap(find.textContaining('Sana Malik').last);
    await _wait(t);
    await t.enterText(
      find.byKey(const ValueKey('lead-reason')),
      'Hamza is away',
    );
    names.add([
      for (final s in _staff)
        if (s != _sana) s,
    ]);
    await _wait(t);
    expect(t.takeException(), isNull);
    // Nobody else's name stands in the box in her place.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('lead-reassign-to')),
        matching: find.textContaining(' · '),
      ),
      findsNothing,
    );
    await t.tap(find.widgetWithText(FilledButton, 'Reassign'));
    await _wait(t);
    expect(_api.given, isEmpty);
    expect(find.text('Choose who takes the lead.'), findsOneWidget);
    expect(find.text('Hamza is away'), findsOneWidget);
  });
}
