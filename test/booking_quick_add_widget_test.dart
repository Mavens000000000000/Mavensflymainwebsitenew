/// The Add booking form, actually rendered.
///
/// ── WHY THIS TEST EXISTS ───────────────────────────────────────────────
///
/// The form shipped to production with a `Spacer()` in
/// `AlertDialog.actions`. `actions` is an OverflowBar, not a Flex, and a
/// `Spacer` is an `Expanded` wearing a hat — so it threw at LAYOUT time,
/// which no compiler, analyzer or source-reading test can see. In a
/// release web build Flutter paints a thrown layout as a plain grey
/// rectangle, so the owner pressed "Add booking" and got a dialog
/// stretched off the screen with a grey box where the fields belonged.
///
/// Every other test of this form read the SOURCE. This one builds it.
/// `tester.takeException()` is the whole point: pumping the broken
/// version fails here, loudly, before anybody sees grey.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_quick_add.dart';

import 'support/contrast.dart';

const _me = StaffMember(
  email: 'sales@mavensflytravel.com',
  name: 'Sales desk',
  department: Department.sales,
);

Widget host({BookingPrefill prefill = const BookingPrefill()}) =>
    ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(_me)),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              // WATCH, exactly as the Booking CRM screen does. A
              // StreamProvider that nobody has watched is still loading
              // the first time `ref.read` asks it, and the form would
              // refuse on a permission the user actually holds.
              ref.watch(staffSelfProvider);
              return TextButton(
                onPressed: () =>
                    showNewBooking(context, ref, prefill: prefill),
                child: const Text('open'),
              );
            },
          ),
        ),
      ),
    );

Future<void> open(WidgetTester t, {Size? size}) async {
  if (size != null) {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
  }
  await t.pumpWidget(host());
  // The staff record arrives on a stream; the button reads it with
  // `ref.read`, so it has to have landed before the tap or the form
  // refuses on a permission it does hold.
  await t.pumpAndSettle();
  await t.tap(find.byType(TextButton).first);
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('the form lays out without throwing', (t) async {
    await open(t);
    // The one assertion that would have caught the grey box.
    expect(t.takeException(), isNull);
    expect(find.text('Add booking'), findsOneWidget);
    expect(find.text('Save & Open'), findsOneWidget);
  });

  testWidgets('it asks for the customer, the service and the price on ONE '
      'screen', (t) async {
    await open(t);
    expect(find.text('Customer name *'), findsOneWidget);
    expect(find.text('WhatsApp number'), findsOneWidget);
    expect(find.text('What was booked *'), findsOneWidget);
    expect(find.text('Selling price (PKR) *'), findsOneWidget);
    // And the air ticket's own fields, because it opens on a service.
    expect(find.text('Airline *'), findsOneWidget);
  });

  for (final night in [false, true]) {
    testWidgets('the chosen service is read on its chip'
        '${night ? ' at night' : ''}', (t) async {
      consoleBrightness.value = night;
      addTearDown(() => consoleBrightness.value = false);
      await open(t);
      final chosen = find.descendant(
          of: find.byWidgetPredicate((w) =>
              w is Semantics &&
              w.properties.selected == true &&
              w.properties.label != null),
          matching: find.byType(Text));
      expect(chosen, findsOneWidget);
      expect(contrastOf(t, chosen), greaterThanOrEqualTo(4.5));
    });
  }

  testWidgets('it never asks the desk what the booking cost', (t) async {
    await open(t);
    expect(find.textContaining('Cost'), findsNothing);
    expect(find.textContaining('Margin'), findsNothing);
    expect(find.textContaining('Profit'), findsNothing);
  });

  testWidgets('switching the service swaps the fields under it', (t) async {
    await open(t);
    expect(find.text('Airline *'), findsOneWidget);
    // The service is a row of chips under "What was booked" since the
    // layout restructure of 5 Dec (it was a dropdown, opened by tapping
    // its label). There is no menu to open any more: the Hotel chip is
    // on the form, exactly once, and one tap on it is the whole switch.
    expect(find.text('What was booked *'), findsOneWidget);
    final hotel = find.text('Hotel');
    expect(hotel, findsOneWidget);
    await t.ensureVisible(hotel);
    await t.pumpAndSettle();
    await t.tap(hotel);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Airline *'), findsNothing);
    expect(find.text('Hotel *'), findsOneWidget);
    expect(find.text('City *'), findsOneWidget);
  });

  testWidgets('saving with no name and no price is refused in words',
      (t) async {
    await open(t);
    await t.tap(find.text('Save & Open'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.textContaining('needs a customer name'), findsOneWidget);
    // Still open. A form that closes on a validation failure has thrown
    // away everything typed into it.
    expect(find.text('Add booking'), findsOneWidget);
  });

  testWidgets('it lays out on a laptop-height window too', (t) async {
    // The height that broke it in production was not the wide one.
    await open(t, size: const Size(1366, 720));
    expect(t.takeException(), isNull);
    expect(find.text('Save & Open'), findsOneWidget);
  });

  testWidgets('it offers the two ways to stay at the desk', (t) async {
    await open(t);
    // A data-entry station has to let you keep going. Both of these
    // leave the panel open; only Save & Open leaves it.
    expect(find.text('Save & New'), findsOneWidget);
    expect(find.text('Save & Duplicate'), findsOneWidget);
    expect(find.text('Save & Open'), findsOneWidget);
  });

  testWidgets('the wide layout shows the run of work beside the form',
      (t) async {
    await open(t, size: const Size(1600, 1000));
    expect(t.takeException(), isNull);
    expect(find.textContaining('ADDED IN THIS SITTING'), findsOneWidget);
    // L18, verbatim.
    expect(
        find.text('Bookings you save here stay listed, so you can check the '
            'run of work without closing the form. "Save & New" keeps the '
            "service's own answers, such as the vehicle and the route, and "
            'empties the rest; "Save & Duplicate" keeps every answer. '
            'Neither copies the driver.'),
        findsOneWidget);
  });

  testWidgets('the narrow layout drops it rather than squeezing it',
      (t) async {
    await open(t, size: const Size(900, 900));
    expect(t.takeException(), isNull);
    expect(find.textContaining('ADDED IN THIS SITTING'), findsNothing);
    // The form itself is still whole.
    expect(find.text('Customer name *'), findsOneWidget);
    expect(find.text('Save & New'), findsOneWidget);
  });
}
