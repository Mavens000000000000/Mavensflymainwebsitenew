// The campaign form's passport slots — one per selected traveller.
//
// The owner's instruction: on the Saudi promo page, the ticket form
// offers the option "to attach passports as per total selected number
// of visas with small heading of gender". The slots must therefore
// FOLLOW the traveller count, carry the gender heading, and exist ONLY
// where the campaign turns them on — the ordinary flights form must be
// byte-for-byte what it was.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/flights/flight_inquiry_section.dart';

Widget _host(Widget child) => ProviderScope(
      child: MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

void main() {
  testWidgets('campaign form renders one slot per traveller, with the '
      'gender heading', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
        _host(const FlightInquirySection(collectPassports: true)));
    await tester.pumpAndSettle();

    // Default pax is 1 adult — exactly one slot, NAMED as the adult.
    expect(find.text('ATTACH PASSPORTS — OPTIONAL'), findsOneWidget);
    expect(find.text('PASSENGER 1 · ADULT'), findsOneWidget);
    expect(find.textContaining('PASSENGER 2'), findsNothing);
    expect(find.text('Gender'), findsOneWidget);
    expect(find.text('Male'), findsOneWidget);
    expect(find.text('Female'), findsOneWidget);

    // Raise adults to 3: the slots follow the steppers. The stepper's
    // buttons are hand-built InkWells whose only stable identity is the
    // accessibility label — which is also the thing worth pinning.
    final addAdult = find.bySemanticsLabel('Add one adults');
    expect(addAdult, findsOneWidget);
    await tester.tap(addAdult);
    await tester.pump();
    await tester.tap(addAdult);
    await tester.pumpAndSettle();
    expect(find.text('PASSENGER 3 · ADULT'), findsOneWidget);
    expect(find.text('Gender'), findsNWidgets(3));

    // Add an infant: the fourth slot says WHOSE passport it wants —
    // "1 adult + 1 infant" as two anonymous numbers was the exact
    // confusion the owner screenshotted.
    final addInfant = find.bySemanticsLabel('Add one infants');
    await tester.tap(addInfant);
    await tester.pumpAndSettle();
    expect(find.text('PASSENGER 4 · INFANT'), findsOneWidget);

    // Every slot is OPTIONAL: nothing about it participates in form
    // validation, so an empty slot cannot block a submission.
    expect(find.text('Attach passport'), findsNWidgets(4));
  });

  testWidgets(
      'PHONE layout: travellers card sits right above the slots, and '
      'adding an infant visibly adds its slot', (tester) async {
    // 390px — the width of the owner's own screenshots. The complaint
    // was literal: "where is open of infant child" — the counters were
    // a screen away from the slots they control.
    tester.view.physicalSize = const Size(390, 3400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
        _host(const FlightInquirySection(collectPassports: true)));
    await tester.pumpAndSettle();

    // The compact TRAVELLERS card exists, with all three counters.
    expect(find.text('TRAVELLERS'), findsOneWidget);
    expect(find.text('Adults'), findsOneWidget);
    expect(find.text('Children'), findsOneWidget);
    expect(find.text('Infants'), findsOneWidget);

    // The passport panel comes BEFORE the travel class picker in the
    // vertical order — counters, slots, then class.
    final panelY = tester
        .getTopLeft(find.text('ATTACH PASSPORTS — OPTIONAL'))
        .dy;
    final travellersY = tester.getTopLeft(find.text('TRAVELLERS')).dy;
    final classY = tester.getTopLeft(find.text('TRAVEL CLASS')).dy;
    expect(travellersY < panelY, isTrue,
        reason: 'counters must sit directly above the slots they create');
    expect(panelY < classY, isTrue,
        reason: 'the class picker must not separate counters from slots');

    // Tapping + on Infants grows a typed slot, at phone width.
    await tester.tap(find.bySemanticsLabel('Add one infants'));
    await tester.pumpAndSettle();
    expect(find.text('PASSENGER 2 · INFANT'), findsOneWidget);

    // And none of it overflows a 390px phone.
    expect(tester.takeException(), isNull);
  });

  testWidgets('the ordinary flights form has NO passport slots',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(const FlightInquirySection()));
    await tester.pumpAndSettle();

    expect(find.text('ATTACH PASSPORTS — OPTIONAL'), findsNothing);
    expect(find.textContaining('PASSENGER 1'), findsNothing);
  });
}
