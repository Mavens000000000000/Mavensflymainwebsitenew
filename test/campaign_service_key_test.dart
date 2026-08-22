// A campaign page must ask the question its own service implies.
//
// `serviceKey` has existed on `CampaignRouting` since campaign routing
// shipped — nine categories — but it only ever reached the VENDOR
// SHEET's columns. The public page mounted the flight itinerary form
// unconditionally, so an Umrah landing page asked its visitor for a
// cabin class and a trip type, and a hotel campaign had nowhere to say
// how many rooms.
//
// The key now has a PUBLIC mirror on the page document, because the
// page cannot read `campaignRouting/{slug}` — that document names the
// suppliers behind a promotional fare and is staff-only, deliberately.
// Two copies of one decision is the failure mode this codebase keeps
// producing, so the last group here pins the single place both are
// written.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/marketing_page.dart';
import 'package:mavensfly/features/flights/flight_inquiry_section.dart';
import 'package:mavensfly/features/marketing/campaign_screen.dart';
import 'package:mavensfly/features/marketing/marketing_lead_form.dart';

Future<List<String>> pumpPromo(
  WidgetTester tester, {
  required String serviceKey,
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(ProviderScope(
    child: MaterialApp(
      home: CampaignPageView(
        slug: 'a-campaign',
        content: saudiPromoSeed,
        campaign: saudiCampaignSeed,
        serviceKey: serviceKey,
      ),
    ),
  ));
  final errors = <String>[];
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    final e = tester.takeException();
    if (e != null) errors.add('frame $i: $e');
  }
  return errors
      .where((e) =>
          !e.contains('HTTP request failed') &&
          !e.contains('NetworkImage') &&
          !e.contains('SocketException') &&
          !e.contains('Failed host lookup') &&
          !e.contains('google_fonts'))
      .toList();
}

void main() {
  group('the page mounts the form its service implies', () {
    testWidgets('a HOTEL campaign asks for rooms, not a cabin',
        (tester) async {
      final errors = await pumpPromo(tester, serviceKey: 'hotel');
      expect(errors, isEmpty, reason: errors.join('\n---\n'));
      expect(find.byType(MarketingLeadForm), findsOneWidget);
      expect(find.byType(FlightInquirySection), findsNothing);
      expect(find.text('Rooms *'), findsOneWidget);
      expect(find.textContaining('Cabin'), findsNothing);
    });

    testWidgets('an UMRAH campaign asks about Makkah and Madinah',
        (tester) async {
      final errors = await pumpPromo(tester, serviceKey: 'umrah');
      expect(errors, isEmpty, reason: errors.join('\n---\n'));
      expect(find.text('Nights in Makkah'), findsOneWidget);
      expect(find.text('Package level *'), findsOneWidget);
      expect(find.byType(FlightInquirySection), findsNothing);
    });

    testWidgets('whitespace round an admin-typed key is tolerated',
        (tester) async {
      await pumpPromo(tester, serviceKey: '  hotel  ');
      expect(find.byType(MarketingLeadForm), findsOneWidget);
    });
  });

  group('the LIVE Saudia promo is not touched', () {
    // The flight form is richer than any generated one — multi-city
    // segments, a locked airline, optional passport slots. Swapping it
    // for a rendered spec would be a downgrade shipped as a feature,
    // and it is what /promo/saudi-promo-tickets serves today.
    testWidgets('serviceKey "flight" keeps the itinerary form',
        (tester) async {
      final errors = await pumpPromo(tester, serviceKey: 'flight');
      expect(errors, isEmpty, reason: errors.join('\n---\n'));
      expect(find.byType(FlightInquirySection), findsOneWidget);
      expect(find.byType(MarketingLeadForm), findsNothing);
    });

    testWidgets('and so does a page saved BEFORE the field existed',
        (tester) async {
      // Every campaign in Firestore right now has no serviceKey on its
      // page document. An empty value must render exactly what it
      // rendered yesterday — a silent form swap on a live paid-ads
      // page is not an acceptable migration.
      final errors = await pumpPromo(tester, serviceKey: '');
      expect(errors, isEmpty, reason: errors.join('\n---\n'));
      expect(find.byType(FlightInquirySection), findsOneWidget);
    });
  });

  group('a service with no form is told the truth', () {
    for (final unbuilt in ['visa', 'transport', 'tour', 'hajj', 'other']) {
      testWidgets('$unbuilt shows WhatsApp, never the wrong form',
          (tester) async {
        final errors = await pumpPromo(tester, serviceKey: unbuilt);
        expect(errors, isEmpty, reason: errors.join('\n---\n'));
        expect(find.byType(FlightInquirySection), findsNothing,
            reason: 'falling back to the flight form is the whole '
                'defect: it asks a $unbuilt visitor for a cabin class');
        expect(find.byType(MarketingLeadForm), findsNothing);
        expect(find.text('Message us on WhatsApp'), findsOneWidget);
      });
    }
  });

  group('the mirror survives a round trip', () {
    test('toMap writes it and fromMap reads it back', () {
      final m = const MarketingPage(
              slug: 's', internalName: 'n', serviceKey: 'hotel')
          .toMap();
      expect(m['serviceKey'], 'hotel');
      expect(MarketingPage.fromMap('s', m).serviceKey, 'hotel');
    });

    test('an empty key is OMITTED, never written as a blank', () {
      // Every save is merge:true. Writing '' would blank a key a newer
      // editor had already set — the classic merge-write regression.
      final m =
          const MarketingPage(slug: 's', internalName: 'n').toMap();
      expect(m.containsKey('serviceKey'), isFalse);
    });

    test('a legacy document reads as empty, not as a guess', () {
      expect(
          MarketingPage.fromMap('s', {'slug': 's'}).serviceKey, isEmpty);
    });
  });

  group('one decision, two documents, one line of code', () {
    // The recurring defect in this codebase is a second copy of a
    // shared decision that is free to drift. The mirror is only safe
    // because exactly one expression produces both copies, inside one
    // atomic batch. If that stops being true, this fails.
    final src = File('lib/features/admin/admin_marketing.dart')
        .readAsStringSync();

    test('the page mirror is derived from the routing value', () {
      expect(src.contains('serviceKey: _routing.serviceKey'), isTrue,
          reason: 'the public mirror must be the SAME value the '
              'routing document gets, not a second field the admin '
              'can set independently');
    });

    test('the editor never writes a serviceKey from anywhere else', () {
      final assignments = RegExp(r'serviceKey: (?!_routing\.serviceKey)')
          .allMatches(src)
          .length;
      expect(assignments, 0,
          reason: 'a second source for this value is how the page and '
              'the fan-out come to disagree about what a campaign '
              'sells');
    });

    test('both documents are written in ONE batch', () {
      // A non-atomic pair means a campaign can go live showing a hotel
      // form while its requests still route as flights, or vice versa.
      // Anchored on the PAGE write, not on the first batch in the file
      // — this screen has an earlier, unrelated one, and a guard that
      // reads the wrong block is a guard that cannot fail.
      final page = src.indexOf('set(ref, pageMap');
      expect(page, greaterThan(-1),
          reason: 'the page document write moved or was renamed');
      final batch = src.lastIndexOf('db.batch()', page);
      final commit = src.indexOf('batch.commit()', page);
      expect(batch, greaterThan(-1));
      expect(commit, greaterThan(page));
      final window = src.substring(batch, commit);
      expect(window.contains("collection('campaignRouting')"), isTrue,
          reason: 'the routing document must land in the SAME commit '
              'as the page, or a campaign can go live showing a hotel '
              'form while its requests still route as flights');
      expect(window.contains('_routing.toMap()'), isTrue);
    });
  });

  group('the renderer has exactly one form decision', () {
    final src = File('lib/features/marketing/campaign_screen.dart')
        .readAsStringSync();

    test('FlightInquirySection is mounted in one place only', () {
      // It used to be mounted unconditionally in the build method. A
      // second mount site would be a second answer to "which form?".
      // String is a Pattern, so this counts literal occurrences.
      expect('FlightInquirySection('.allMatches(src).length, 1);
    });

    test('and the section body calls the decision, not a form', () {
      expect(src.contains('child: _serviceForm(),'), isTrue);
    });
  });
}
