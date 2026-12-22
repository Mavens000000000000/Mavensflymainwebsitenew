// Owner, 2026-12-19 evening: invoice banate waqt air ticket add,
// saare passengers aur fares likhe hue, lekin Save/Add par
// "Write the fare of passenger 1." aa raha tha. Aur passengers add
// karne ke baad kisi passenger ko edit, nikalna ya delete karne ka
// option nahi tha.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/traveller_lists.dart';
import 'package:mavensfly/features/admin/invoice_service_form.dart';

import 'support/test_output.dart';

final _airports = parseAirports(
  File('assets/data/airports.txt').readAsStringSync(),
);

const _register = [
  RegisterTraveller(
    key: 't1',
    name: 'Test Traveller One',
    passportNumber: 'ZZ0000001',
    account: 'Gill Travel',
  ),
  RegisterTraveller(
    key: 't2',
    name: 'Test Traveller Two',
    passportNumber: 'ZZ0000002',
    account: 'Gill Travel',
  ),
  RegisterTraveller(
    key: 't3',
    name: 'Test Traveller Three',
    passportNumber: 'ZZ0000003',
    account: 'Gill Travel',
  ),
  RegisterTraveller(
    key: 't4',
    name: 'Fatima Noor',
    passportNumber: 'AB1234567',
    account: 'Gill Travel',
  ),
  RegisterTraveller(
    key: 't5',
    name: 'Ali Noor',
    passportNumber: 'CD7654321',
    account: 'Gill Travel',
  ),
];

class _Travellers implements TravellerListApi {
  @override
  Future<List<TravellerAccount>> accounts() async => const [
    TravellerAccount(id: 'AG1', name: 'Gill Travel', type: 'agent'),
  ];

  @override
  Future<List<ListedTraveller>> travellers(String accountId) async => const [];

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<List<InvoiceItem>?> Function() _open(
  WidgetTester t,
  InvoiceService service, {
  void Function(List<InvoiceItem>?)? onLines,
}) {
  List<InvoiceItem>? lines;
  t.view.physicalSize = const Size(1200, 1900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  return () async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          travellerListApiProvider.overrideWithValue(_Travellers()),
          travellerRegisterLoaderProvider.overrideWithValue(
            () async => _register,
          ),
        ],
        child: RepaintBoundary(
          key: const ValueKey('shot'),
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => FilledButton(
                  onPressed: () async {
                    lines = await showInvoiceServiceForm(
                      ctx,
                      service,
                      airports: _airports,
                      customerName: 'Gill Travel',
                    );
                    onLines?.call(lines);
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    return lines;
  };
}

Future<void> _pick(WidgetTester t, int count) async {
  await t.ensureVisible(find.byKey(const ValueKey('svc-pick-travellers')));
  await t.tap(find.byKey(const ValueKey('svc-pick-travellers')));
  await t.pumpAndSettle();
  for (var i = 1; i <= count; i++) {
    await t.tap(find.byKey(ValueKey('register-row-t$i')));
    await t.pumpAndSettle();
  }
  await t.tap(find.byKey(const ValueKey('register-use')));
  await t.pumpAndSettle();
}

Future<void> _fare(WidgetTester t, int i, String value) async {
  final field = find.descendant(
    of: find.byKey(ValueKey('svc-fare-$i')),
    matching: find.byType(TextField),
  );
  await t.ensureVisible(field);
  await t.enterText(field, value);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'picked passengers: fares entered save, no passenger-1 fare error',
    (t) async {
      List<InvoiceItem>? lines;
      await _open(t, InvoiceService.airTicket, onLines: (l) => lines = l)();
      await t.enterText(
        find.byKey(const ValueKey('svc-airline')),
        'Airblue (PA)',
      );
      await t.enterText(find.byKey(const ValueKey('svc-from')), 'LHE Lahore');
      await t.enterText(find.byKey(const ValueKey('svc-to')), 'JED Jeddah');
      await _pick(t, 5);
      // The owner's screenshot values, in the formats people type.
      await _fare(t, 0, '1371');
      await _fare(t, 1, '305');
      await _fare(t, 2, '1,371');
      await _fare(t, 3, '115,115');
      await _fare(t, 4, '115115');
      expect(find.text('Write the fare of passenger 1.'), findsNothing);
      await t.ensureVisible(find.byKey(const ValueKey('svc-add')));
      await t.tap(find.byKey(const ValueKey('svc-add')));
      await t.pumpAndSettle();
      expect(find.text('Write the fare of passenger 1.'), findsNothing);
      expect(lines, hasLength(5));
      expect(
        [for (final l in lines!) l.unitPkr],
        [1371, 305, 1371, 115115, 115115],
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('passenger rows: edit in place and remove, totals follow', (
    t,
  ) async {
    List<InvoiceItem>? lines;
    await _open(t, InvoiceService.airTicket, onLines: (l) => lines = l)();
    await t.enterText(find.byKey(const ValueKey('svc-from')), 'LHE Lahore');
    await t.enterText(find.byKey(const ValueKey('svc-to')), 'JED Jeddah');
    await _pick(t, 3);
    await _fare(t, 0, '100,000');
    await _fare(t, 1, '90,000');
    await _fare(t, 2, '80,000');
    expect(find.text('Total PKR 270,000'), findsOneWidget);

    // Edit passenger 2 in place: name and fare.
    await t.ensureVisible(find.byKey(const ValueKey('svc-edit-passenger-1')));
    await t.tap(find.byKey(const ValueKey('svc-edit-passenger-1')));
    await t.pumpAndSettle();
    await t.enterText(
      find.byKey(const ValueKey('svc-passenger-1')),
      'Test Traveller T.',
    );
    await _fare(t, 1, '95,000');
    expect(find.text('Total PKR 275,000'), findsOneWidget);

    // Screenshot: clear edit/remove on every passenger row.
    final boundary = t.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')),
    );
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = testOutputDir('vendor-cost-fix-2026-12-19');
      File(
        '${dir.path}/passenger-edit-remove-after.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
    });

    // Remove passenger 2; the rest keep their own fares.
    await t.ensureVisible(find.byKey(const ValueKey('svc-remove-passenger-1')));
    await t.tap(find.byKey(const ValueKey('svc-remove-passenger-1')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('svc-passenger-2')), findsNothing);
    expect(find.text('Total PKR 180,000'), findsOneWidget);
    await t.ensureVisible(find.byKey(const ValueKey('svc-add')));
    await t.tap(find.byKey(const ValueKey('svc-add')));
    await t.pumpAndSettle();
    expect([for (final l in lines!) l.unitPkr], [100000, 80000]);
    expect(lines!.first.title, contains('Test Traveller One'));
    expect(lines!.last.title, contains('Test Traveller Three'));
    expect(t.takeException(), isNull);
  });

  testWidgets('empty fare still blocks, naming the right passenger', (t) async {
    await _open(t, InvoiceService.airTicket)();
    await t.enterText(find.byKey(const ValueKey('svc-from')), 'LHE Lahore');
    await t.enterText(find.byKey(const ValueKey('svc-to')), 'JED Jeddah');
    await _pick(t, 3);
    await _fare(t, 0, '100,000');
    await _fare(t, 2, '80,000');
    await t.ensureVisible(find.byKey(const ValueKey('svc-add')));
    await t.tap(find.byKey(const ValueKey('svc-add')));
    await t.pumpAndSettle();
    expect(find.text('Write the fare of passenger 2.'), findsOneWidget);
    // The last passenger cannot be removed.
    await t.tap(find.byKey(const ValueKey('svc-remove-passenger-2')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('svc-remove-passenger-1')));
    await t.pumpAndSettle();
    final remove = t.widget<IconButton>(
      find.byKey(const ValueKey('svc-remove-passenger-0')),
    );
    expect(remove.onPressed, isNull);
    expect(t.takeException(), isNull);
  });

  for (final service in [
    InvoiceService.visa,
    InvoiceService.hotel,
    InvoiceService.umrahPackage,
    InvoiceService.transport,
  ]) {
    testWidgets('${service.label}: a picked traveller can be removed', (
      t,
    ) async {
      await _open(t, service)();
      await _pick(t, 2);
      expect(find.byKey(const ValueKey('svc-remove-name-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('svc-remove-name-1')), findsOneWidget);
      await t.ensureVisible(find.byKey(const ValueKey('svc-remove-name-0')));
      await t.tap(find.byKey(const ValueKey('svc-remove-name-0')));
      await t.pumpAndSettle();
      final names = t
          .widget<TextField>(
            find.byKey(
              ValueKey(
                service == InvoiceService.transport
                    ? 'svc-passengers'
                    : 'svc-names',
              ),
            ),
          )
          .controller!
          .text;
      expect(names, contains('Test Traveller Two'));
      expect(names, isNot(contains('Test Traveller One')));
      expect(t.takeException(), isNull);
    });
  }
}
