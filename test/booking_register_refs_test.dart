// Booking CRM: a traveller picked from the Traveller Register into a
// service's Travellers box keeps the register record they came from
// (plan P2.1), so the booking's invoice links that same record. The box
// itself stays names only (vouchers print it).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_spec.dart';
import 'package:mavensfly/data/traveller_lists.dart';
import 'package:mavensfly/features/admin/booking_service_form.dart';
import 'package:mavensfly/features/admin/traveller_register.dart';

import 'traveller_register_fixtures.dart';

Future<void> _host(
    WidgetTester t, FakeRegister reg, Widget Function() child) async {
  t.view.physicalSize = const Size(1280, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [travellerRegisterLoaderProvider.overrideWithValue(reg.call)],
    child: MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: Column(children: [child()])),
      ),
    ),
  ));
  await t.pumpAndSettle();
}

Future<void> _pick(WidgetTester t, List<String> keys) async {
  await t.tap(find.byKey(const ValueKey('travellers-from-register')));
  await t.pumpAndSettle();
  expect(find.byKey(const ValueKey('traveller-register')), findsOneWidget);
  for (final k in keys) {
    await t.tap(find.byKey(ValueKey('register-row-$k')));
    await t.pump();
  }
  await t.tap(find.byKey(const ValueKey('register-use')));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('the Travellers box picks from the one register: a traveller '
      'held for the same service cannot be ticked; the name goes in once, '
      'and the caller is given the record', (t) async {
    final reg = FakeRegister(const [kAli, kBilal, kOmar]);
    final names = TextEditingController(text: 'Omar Farooq');
    List<RegisterTraveller>? got;
    await _host(
        t,
        reg,
        () => RegisterNamesButton(
            names: names,
            pickFor: 'Visa of MF-BKG-1',
            serviceKey: 'visa',
            booking: 'MF-BKG-1',
            account: 'Al Noor Travels',
            onPicked: (p) => got = p));
    await t.tap(find.byKey(const ValueKey('travellers-from-register')));
    await t.pumpAndSettle();
    // Bilal's visa is on another invoice: red, and no tick.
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
    await t.pumpAndSettle();
    // Omar was named already: once each.
    expect(names.text, 'Omar Farooq\nAli Raza');
    expect([for (final p in got!) p.key], ['P:AB1000001', 'L:l9']);
    // The record for the visa is the imported visa row.
    expect(got!.first.toPilgrim(serviceKey: 'visa', booking: 'MF-BKG-1').ref,
        'row:r1');
    expect(reg.queries.single.pick, isTrue);
  });

  testWidgets('the quick Add booking form keeps who was picked while their '
      'name is in the box', (t) async {
    final reg = FakeRegister(const [kAli, kSara]);
    final inputs = BookingFieldInputs(kVisaSpec);
    addTearDown(inputs.dispose);
    await _host(
        t,
        reg,
        () => Column(children: inputs.widgets(() {})));
    await _pick(t, ['P:AB1000001', 'P:AB1000002']);
    expect(inputs.values()['travellers'], 'Ali Raza\nSara Raza');
    // The first one's passport fills the visa's own boxes, as before.
    expect(inputs.values()['passportNumber'], 'AB1000001');
    expect([for (final p in inputs.pickedTravellers()) '${p.name}/${p.ref}'],
        ['Ali Raza/row:r1', 'Sara Raza/row:r2']);
    // Sara taken out of the box: she is not put on the booking.
    final box = find.descendant(
        of: find.byWidgetPredicate((w) =>
            w is TextField && w.decoration?.labelText == 'Travellers'),
        matching: find.byType(EditableText));
    await t.enterText(box, 'Ali Raza');
    await t.pump();
    expect([for (final p in inputs.pickedTravellers()) p.name], ['Ali Raza']);
  });
}
