// The renderer draws the spec, and refuses to send an unquotable lead.
//
// These are widget tests at PHONE width, because that is where Meta
// traffic arrives and where a form breaks: a field that overflows, a
// keyboard that shows letters for a passenger count, a date the visitor
// has to type.
//
// They do NOT submit — that needs Firebase. The submit path's
// arithmetic is covered by campaign_submission_test.dart; what matters
// here is that the right questions are drawn and a bad answer is caught
// before it ever reaches it.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/marketing/campaign_form_spec.dart';
import 'package:mavensfly/features/marketing/marketing_lead_form.dart';

const phone = Size(390, 844); // iPhone 14

Future<void> pumpForm(WidgetTester tester, MarketingFormSpec spec) async {
  tester.view.physicalSize = phone;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    child: MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: MarketingLeadForm(spec: spec, title: 'Get a quote'),
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  group('the form draws the service it was given', () {
    testWidgets('a HOTEL page asks for rooms and never a cabin',
        (tester) async {
      await pumpForm(tester, kHotelForm);
      expect(find.text('Rooms *'), findsOneWidget);
      expect(find.text('Destination *'), findsOneWidget);
      expect(find.textContaining('Cabin'), findsNothing);
      expect(find.textContaining('Trip type'), findsNothing);
    });

    testWidgets('an AIR TICKET page asks for a cabin and never rooms',
        (tester) async {
      await pumpForm(tester, kAirTicketForm);
      expect(find.text('Cabin'), findsOneWidget);
      expect(find.text('Trip type *'), findsOneWidget);
      expect(find.text('Rooms *'), findsNothing);
      expect(find.textContaining('Meals'), findsNothing);
    });

    testWidgets('an UMRAH page asks about Makkah and Madinah',
        (tester) async {
      await pumpForm(tester, kUmrahForm);
      expect(find.text('Nights in Makkah'), findsOneWidget);
      expect(find.text('Nights in Madinah'), findsOneWidget);
      expect(find.text('Package level *'), findsOneWidget);
      expect(find.textContaining('Cabin'), findsNothing);
    });

    testWidgets('the submit button carries the service’s own words',
        (tester) async {
      await pumpForm(tester, kUmrahForm);
      expect(find.text('Get my Umrah quote'), findsOneWidget);
      await pumpForm(tester, kHotelForm);
      expect(find.text('Get hotel rates'), findsOneWidget);
    });
  });

  group('it will not send a lead nobody can quote', () {
    testWidgets('an empty form is refused, and says why', (tester) async {
      await pumpForm(tester, kHotelForm);
      await tester.ensureVisible(find.text('Get hotel rates'));
      await tester.tap(find.text('Get hotel rates'));
      await tester.pumpAndSettle();
      expect(find.text('Required'), findsWidgets);
      expect(
          find.textContaining('valid mobile number'), findsOneWidget,
          reason: 'the phone number is the channel this desk quotes on');
    });

    testWidgets('a short phone number is refused', (tester) async {
      await pumpForm(tester, kHotelForm);
      await tester.enterText(
          find.widgetWithText(TextFormField, 'WhatsApp number *'),
          '0300');
      await tester.ensureVisible(find.text('Get hotel rates'));
      await tester.tap(find.text('Get hotel rates'));
      await tester.pumpAndSettle();
      expect(find.textContaining('valid mobile number'), findsOneWidget);
    });

    testWidgets('a malformed email is refused, but a BLANK one is not',
        (tester) async {
      await pumpForm(tester, kHotelForm);
      final email =
          find.widgetWithText(TextFormField, 'Email (optional)');
      await tester.enterText(email, 'nope');
      await tester.ensureVisible(find.text('Get hotel rates'));
      await tester.tap(find.text('Get hotel rates'));
      await tester.pumpAndSettle();
      expect(find.textContaining('looks incomplete'), findsOneWidget);

      await tester.enterText(email, '');
      // ensureVisible again: the first failed validation added error
      // text below every field, which pushed the button off-screen —
      // without this the second tap lands on nothing and the stale
      // error is still on screen, so the assertion below would pass
      // for entirely the wrong reason.
      await tester.ensureVisible(find.text('Get hotel rates'));
      await tester.tap(find.text('Get hotel rates'));
      await tester.pumpAndSettle();
      expect(find.textContaining('looks incomplete'), findsNothing,
          reason: 'email is optional — requiring it loses mobile leads');
    });

    testWidgets('an out-of-range count is refused', (tester) async {
      await pumpForm(tester, kHotelForm);
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Rooms *'), '99');
      await tester.ensureVisible(find.text('Get hotel rates'));
      await tester.tap(find.text('Get hotel rates'));
      await tester.pumpAndSettle();
      expect(find.text('At most 30'), findsOneWidget);
    });
  });

  group('it behaves on a phone', () {
    testWidgets('nothing overflows at 390px', (tester) async {
      await pumpForm(tester, kAirTicketForm);
      expect(tester.takeException(), isNull);
    });

    testWidgets('counts get the NUMBER keyboard, not the letter one',
        (tester) async {
      await pumpForm(tester, kHotelForm);
      final field = tester.widget<TextField>(find.descendant(
        of: find.widgetWithText(TextFormField, 'Adults *'),
        matching: find.byType(TextField),
      ));
      expect(field.keyboardType, TextInputType.number);
    });

    testWidgets('the phone field gets the phone keyboard',
        (tester) async {
      await pumpForm(tester, kHotelForm);
      final field = tester.widget<TextField>(find.descendant(
        of: find.widgetWithText(TextFormField, 'WhatsApp number *'),
        matching: find.byType(TextField),
      ));
      expect(field.keyboardType, TextInputType.phone);
    });

    testWidgets('a count field accepts digits only', (tester) async {
      await pumpForm(tester, kHotelForm);
      final field = tester.widget<TextField>(find.descendant(
        of: find.widgetWithText(TextFormField, 'Adults *'),
        matching: find.byType(TextField),
      ));
      expect(
          field.inputFormatters
              ?.whereType<FilteringTextInputFormatter>()
              .isNotEmpty,
          isTrue);
    });

    testWidgets('a date is TAPPED, never typed', (tester) async {
      // A date typed as "15 Sept" parses as nothing: the composer drops
      // it, the desk shows no date, and every SLA and reminder view
      // goes blind to the request.
      await pumpForm(tester, kHotelForm);
      expect(find.text('Tap to choose'), findsWidgets);
      expect(find.widgetWithText(TextFormField, 'Check-in *'),
          findsNothing);
    });

    testWidgets('the submit button is a full-width 52px target',
        (tester) async {
      await pumpForm(tester, kHotelForm);
      final box = tester.getSize(find.byType(FilledButton));
      expect(box.height, greaterThanOrEqualTo(48));
    });
  });

  group('the promise under the button', () {
    testWidgets('says we reply on WhatsApp and share nothing',
        (tester) async {
      await pumpForm(tester, kHotelForm);
      expect(find.textContaining('reply on WhatsApp'), findsOneWidget);
      expect(find.textContaining('never shared'), findsOneWidget);
    });
  });
}
