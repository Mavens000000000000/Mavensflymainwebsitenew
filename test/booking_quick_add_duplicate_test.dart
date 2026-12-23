/// A copy in "Add booking" no longer carries the driver (design 1.7, S8,
/// lead decision L6).
///
/// `Duplicate` (a row of the run of work), `Save & Duplicate` and
/// `Save & New` start the next booking from one just saved. A driver
/// belongs to ONE trip: copied, it would show the next customer's
/// transfer as assigned, keep it out of the no-driver alert and print on
/// its voucher. The airport, terminal, flight number and flight time
/// stay, because the next booking of a group usually shares the flight.
/// Everything else is as it was: `Duplicate` and `Save & New` empty the
/// operator reference, `Save & Duplicate` keeps it (lead decision L6).
///
/// ── HOW A SAVE LANDS HERE ──────────────────────────────────────────────
///
/// All three are offered only after a save, and the form saves through
/// `FirebaseFirestore.instance`. So this file stands in for the two
/// platform calls that save makes, at the channel the Firebase plugins
/// use on a device: `initializeCore` answers with one app, and
/// `writeBatchCommit` records what it was sent and answers "done".
/// Nothing leaves the test process, and the form runs exactly as it
/// ships. If a plugin upgrade renames either channel, the save fails,
/// the form says so and every test below fails on it.
///
/// ── THE RUN OF WORK, IN A DEBUG BUILD ──────────────────────────────────
///
/// After the first save, the wide form lists what was saved in a
/// `ListView`, inside the `AlertDialog`, whose `IntrinsicWidth` asks it
/// for an intrinsic width. A release build answers 0 (the check is an
/// assert); a debug build, which a test is, throws. The `Duplicate` test
/// turns on the framework's own "checking intrinsics" switch so the list
/// answers as it does in release, and turns it off again afterwards.
/// That is the form's behaviour, not this test's (reported with the
/// stream; outside its change).
library;

import 'package:mavensfly/features/admin/widgets/vendor_field.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_quick_add.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart';

const _me = StaffMember(
  email: 'sales.desk@example.test',
  name: 'Sales Desk',
  department: Department.sales,
  perms: {'bookings.view': true, 'bookings.update': true},
  permsConfigured: true,
);

// ── The two platform calls ─────────────────────────────────────────────

const _core =
    'dev.flutter.pigeon.firebase_core_platform_interface.FirebaseCoreHostApi';
const _firestore = 'dev.flutter.pigeon.cloud_firestore_platform_interface.'
    'FirebaseFirestoreHostApi';

/// The default app, as `initializeCore` reports it.
class _App {
  const _App();
}

/// Its options: an API key, an app id, a sender id and a project id.
class _Options {
  const _Options();
}

/// Writes [_App] and [_Options] as the core plugin's messages carry
/// them: a type byte, then the fields in order.
class _CoreCodec extends StandardMessageCodec {
  const _CoreCodec();

  @override
  void writeValue(WriteBuffer buffer, Object? value) {
    if (value is _App) {
      buffer.putUint8(130);
      writeValue(buffer, <Object?>[
        defaultFirebaseAppName,
        const _Options(),
        null,
        <String, Object?>{},
      ]);
    } else if (value is _Options) {
      buffer.putUint8(129);
      writeValue(buffer, <Object?>[
        'test-api-key',
        'test-app',
        'test-sender',
        'test-project',
        ...List<Object?>.filled(11, null),
      ]);
    } else {
      super.writeValue(buffer, value);
    }
  }
}

/// Reads any plugin message: a value of the plugin's own types comes
/// back as its list of fields.
class _AnyCodec extends StandardMessageCodec {
  const _AnyCodec();

  @override
  Object? readValueOfType(int type, ReadBuffer buffer) =>
      type >= 128 ? readValue(buffer) : super.readValueOfType(type, buffer);
}

/// Every batch the form committed, decoded, oldest first.
final _commits = <Object?>[];

/// The maps inside [v], at any depth.
Iterable<Map<Object?, Object?>> _maps(Object? v) sync* {
  if (v is Map) {
    yield v;
    for (final x in v.values) {
      yield* _maps(x);
    }
  } else if (v is List) {
    for (final x in v) {
      yield* _maps(x);
    }
  }
}

/// The transport line of the booking in commit [i].
Map<Object?, Object?> _savedLine(int i) =>
    _maps(_commits[i]).singleWhere((m) => m['kind'] == 'transport');

Map<Object?, Object?> _savedFields(int i) =>
    _savedLine(i)['fields']! as Map<Object?, Object?>;

// ── The form ───────────────────────────────────────────────────────────

Finder _box(String label) => find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.labelText == label);

String _text(WidgetTester t, String label) =>
    t.widget<TextField>(_box(label)).controller!.text;

/// A transfer for Muhammad Abdullah Khan, with its driver and its
/// flight.
const _typed = {
  'Customer name *': 'Muhammad Abdullah Khan',
  'Supplier / vendor': 'Al Rayyan Transport',
  'Operator reference': 'ART-5521',
  'Vehicle *': 'GMC Yukon XL',
  'Route *': 'JED Airport - Makkah',
  'Driver contact': '+92 312 0000000',
  'Driver name': 'Naveed Akhtar',
  'Airport': 'JED',
  'Terminal': '1',
  'Flight number': 'SV 9739',
  'Flight time': '15:30',
};

const _flight = ['Airport', 'Terminal', 'Flight number', 'Flight time'];

Future<void> _openTransportForm(WidgetTester t, Size window) =>
    _openForm(t, window, 'Transport', _typed);

Future<void> _openForm(WidgetTester t, Size window, String service,
    Map<String, String> typed) async {
  t.view.physicalSize = window;
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_me)),
      // The supplier box searches the Vendor Master; a typed name
      // is still saved as typed.
      vendorNamesProvider.overrideWith((ref) async => <VendorName>[]),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: Consumer(builder: (context, ref, _) {
          ref.watch(staffSelfProvider);
          return TextButton(
            onPressed: () => showNewBooking(context, ref),
            child: const Text('open'),
          );
        }),
      ),
    ),
  ));
  await t.pumpAndSettle();
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
  await t.ensureVisible(find.text(service));
  await t.tap(find.text(service));
  await t.pumpAndSettle();
  for (final e in typed.entries) {
    await t.enterText(_box(e.key), e.value);
  }
  await t.enterText(
      find.descendant(
          of: find.byType(MoneyField), matching: find.byType(TextField)),
      '150000');
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler(
        '$_core.initializeCore',
        (_) async => const _CoreCodec().encodeMessage(<Object?>[
              <Object?>[const _App()],
            ]));
    messenger.setMockMessageHandler('$_firestore.writeBatchCommit',
        (message) async {
      _commits.add(const _AnyCodec().decodeMessage(message));
      return const StandardMessageCodec().encodeMessage(<Object?>[null]);
    });
    await Firebase.initializeApp();
  });

  setUp(_commits.clear);

  testWidgets('Save & Duplicate keeps the flight and every other answer, '
      'and drops the driver', (t) async {
    // Under 1080 wide: the form alone, no run of work beside it.
    await _openTransportForm(t, const Size(1000, 1000));

    await t.tap(find.text('Save & Duplicate'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(_commits, hasLength(1), reason: 'the booking was saved');
    expect(find.textContaining('Could not save'), findsNothing);
    expect(find.textContaining(RegExp(r'^MF-BKG-\d{6}-\d+ saved \d\d:\d\d$')),
        findsOneWidget);

    // What was saved is the booking as typed, driver included.
    final saved = _savedFields(0);
    expect(saved['driverName'], 'Naveed Akhtar');
    expect(saved['driverContact'], '+92 312 0000000');

    // The copy left in the form: no driver, the flight kept.
    expect(_text(t, 'Driver name'), isEmpty);
    expect(_text(t, 'Driver contact'), isEmpty);
    for (final label in _flight) {
      expect(_text(t, label), _typed[label], reason: label);
    }
    // Everything else stays typed, as Save & Duplicate always has: the
    // customer and the operator reference included (design 4.2 and lead
    // decision L6 change only the driver).
    for (final label in [
      'Customer name *',
      'Supplier / vendor',
      'Operator reference',
      'Vehicle *',
      'Route *',
    ]) {
      expect(_text(t, label), _typed[label], reason: label);
    }

    // Saved as the next booking, the copy has no driver at all.
    await t.enterText(_box('Customer name *'), 'Ayesha Siddiqui');
    await t.tap(find.text('Save & Duplicate'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(_commits, hasLength(2));
    final copy = _savedFields(1);
    expect(copy.containsKey('driverName'), isFalse);
    expect(copy.containsKey('driverContact'), isFalse);
    expect(copy['airport'], 'JED');
    expect(copy['terminal'], '1');
    expect(copy['flightNo'], 'SV 9739');
    expect(copy['flightTime'], '15:30');
    // And the reference, as Save & Duplicate always kept it.
    expect(_savedLine(1)['supplierRef'], 'ART-5521');
  });

  testWidgets('Save & New leaves no driver for the next customer, and '
      'every other answer as before', (t) async {
    // Under 1080 wide: the form alone, no run of work beside it.
    await _openTransportForm(t, const Size(1000, 1000));

    await t.tap(find.text('Save & New'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(_commits, hasLength(1), reason: 'the booking was saved');
    expect(_savedFields(0)['driverName'], 'Naveed Akhtar');
    expect(_savedFields(0)['driverContact'], '+92 312 0000000');

    // The next customer's form has no driver (lead decision L6).
    expect(_text(t, 'Driver name'), isEmpty);
    expect(_text(t, 'Driver contact'), isEmpty);
    // The rest as Save & New has always left it: the customer, the
    // supplier and the reference emptied; the service's own answers and
    // the flight kept.
    for (final label in [
      'Customer name *',
      'Supplier / vendor',
      'Operator reference',
    ]) {
      expect(_text(t, label), isEmpty, reason: label);
    }
    for (final label in ['Vehicle *', 'Route *', ..._flight]) {
      expect(_text(t, label), _typed[label], reason: label);
    }

    // Saved as the next booking, it has no driver at all.
    await t.enterText(_box('Customer name *'), 'Ayesha Siddiqui');
    await t.enterText(
        find.descendant(
            of: find.byType(MoneyField), matching: find.byType(TextField)),
        '90000');
    await t.pumpAndSettle();
    await t.tap(find.text('Save & New'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(_commits, hasLength(2));
    final next = _savedFields(1);
    expect(next.containsKey('driverName'), isFalse);
    expect(next.containsKey('driverContact'), isFalse);
    expect(next['vehicle'], 'GMC Yukon XL');
    expect(next['airport'], 'JED');
    expect(next['flightNo'], 'SV 9739');
    expect(_savedLine(1)['supplierRef'], '');
  });

  // Audit 29, BOOKINGS-E3: the next customer's visa was saved with the
  // last customer's passport and visa number.
  testWidgets('Save & New on a visa keeps type, country and nationality, '
      'and nothing that belongs to one person', (t) async {
    const ofOne = {
      'Passport number *': 'ZZ1000001',
      'Passport expiry *': '2031-04-18',
      'Visa number': 'ZZV-777',
      'Return date': '2027-01-20',
      'Travellers': 'Test Traveller One',
      'Documents still missing': 'Photograph',
    };
    await _openForm(t, const Size(1000, 1400), 'Visa', {
      'Customer name *': 'Test Traveller One',
      'Visa country *': 'Saudi Arabia',
      'Nationality *': 'Pakistani',
      ...ofOne,
    });
    final type = find.ancestor(
        of: find.text('Visa type *'),
        matching: find.byType(DropdownButtonFormField<String>));
    await t.ensureVisible(type);
    await t.tap(type);
    await t.pumpAndSettle();
    await t.tap(find.text('Umrah').last);
    await t.pumpAndSettle();
    Future<void> saveAndNew() async {
      await t.tap(find.text('Save & New'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }

    await saveAndNew();
    expect(_commits, hasLength(1), reason: 'the booking was saved');
    for (final label in ofOne.keys) {
      expect(_text(t, label), isEmpty, reason: label);
    }
    expect(_text(t, 'Visa country *'), 'Saudi Arabia');
    expect(_text(t, 'Nationality *'), 'Pakistani');

    // The next one is not saved before his own passport is there.
    await t.enterText(_box('Customer name *'), 'Test Traveller Two');
    await t.enterText(
        find.descendant(
            of: find.byType(MoneyField), matching: find.byType(TextField)),
        '45000');
    await t.pumpAndSettle();
    await saveAndNew();
    expect(find.text('Visa still needs: Passport number, Passport expiry.'),
        findsOneWidget);
    expect(_commits, hasLength(1));
    await t.enterText(_box('Passport number *'), 'ZZ1000002');
    await t.enterText(_box('Passport expiry *'), '2032-05-19');
    await saveAndNew();
    expect(_commits, hasLength(2));
    final next = _maps(_commits[1])
        .firstWhere((m) => m['kind'] == 'visa')['fields']! as Map;
    expect(next['passportNumber'], 'ZZ1000002');
    expect(next['visaType'], 'Umrah');
    expect(next['nationality'], 'Pakistani');
    for (final key in ['visaNumber', 'returnDate', 'travellers']) {
      expect('${next[key] ?? ''}', isEmpty, reason: key);
    }
  });

  testWidgets('Duplicate refills the flight, and leaves the driver, the '
      'customer and the operator reference empty', (t) async {
    // 1080 wide or more: the run of work, with its Duplicate button.
    await _openTransportForm(t, const Size(1600, 1000));
    // The run of work in a debug build (see the header).
    RenderObject.debugCheckingIntrinsics = true;
    addTearDown(() => RenderObject.debugCheckingIntrinsics = false);

    await t.tap(find.text('Save & New'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(_commits, hasLength(1), reason: 'the booking was saved');
    expect(_savedFields(0)['driverName'], 'Naveed Akhtar');
    expect(_savedFields(0)['driverContact'], '+92 312 0000000');
    expect(find.textContaining('ADDED IN THIS SITTING · 1'), findsOneWidget);

    // Whatever the boxes hold now, the copy is made from the booking.
    await t.enterText(_box('Customer name *'), 'Someone Else');
    await t.enterText(_box('Operator reference'), 'X-1');
    await t.enterText(_box('Driver name'), 'Another Driver');
    await t.enterText(_box('Airport'), 'LHE');
    await t.pumpAndSettle();

    await t.tap(find.byTooltip('Use this one as the starting point'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);

    expect(_text(t, 'Driver name'), isEmpty);
    expect(_text(t, 'Driver contact'), isEmpty);
    for (final label in _flight) {
      expect(_text(t, label), _typed[label], reason: label);
    }
    // A reference belongs to one booking, and the customer is the one
    // thing a copy is for changing; both still come back empty.
    expect(_text(t, 'Customer name *'), isEmpty);
    expect(_text(t, 'Operator reference'), isEmpty);
    for (final label in ['Supplier / vendor', 'Vehicle *', 'Route *']) {
      expect(_text(t, label), _typed[label], reason: label);
    }

    await t.enterText(_box('Customer name *'), 'Ayesha Siddiqui');
    await t.tap(find.text('Save & New'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(_commits, hasLength(2));
    final line = _savedLine(1);
    final copy = _savedFields(1);
    expect(copy.containsKey('driverName'), isFalse);
    expect(copy.containsKey('driverContact'), isFalse);
    expect(copy['airport'], 'JED');
    expect(copy['flightNo'], 'SV 9739');
    expect(line['supplierRef'], '');
    expect(line['supplierName'], 'Al Rayyan Transport');
  });
}
