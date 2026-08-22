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

  group('one decision, two documents, one function', () {
    // The recurring defect in this codebase is a second copy of a
    // shared decision that is free to drift. The mirror is only safe
    // because exactly ONE function produces both documents, taking the
    // key from the routing side, and every write site calls it.
    final src = File('lib/features/admin/admin_marketing.dart')
        .readAsStringSync();
    final model =
        File('lib/data/models/marketing_page.dart').readAsStringSync();

    test('campaignDocuments takes the key from the ROUTING document',
        () {
      // Not from the page: the fan-out reads the routing copy, so the
      // routing copy is the authority and the page carries a mirror.
      final body = model.substring(model.indexOf('campaignDocuments({'));
      expect(body.contains("p['serviceKey'] = routing.serviceKey;"),
          isTrue);
    });

    test('the editor and Duplicate both go through it', () {
      expect('campaignDocuments('.allMatches(src).length, 2,
          reason: 'both write sites — Save and Duplicate — must build '
              'their pair with the one function');
    });

    test('no MarketingPage in the admin is given a serviceKey by hand',
        () {
      // The page's mirror is written by campaignDocuments and nowhere
      // else. Two exceptions, both legitimate:
      //   CampaignRouting(serviceKey: …) builds the ROUTING side, which
      //   is the authority the pair is derived from;
      //   the seed button writes a page with no routing document at
      //   all, so there is no second copy to disagree with.
      final byHand = [
        for (final m in RegExp('serviceKey: ').allMatches(src))
          src.substring(m.start, m.end + 24)
      ]
          .where((x) => !x.startsWith("serviceKey: 'flight'"))
          .where((x) => !src.substring(0, src.indexOf(x))
              .endsWith('CampaignRouting('))
          .toList();
      expect(byHand, isEmpty, reason: byHand.join(' | '));
      // …and not through the map either. campaignDocuments is the one
      // place that stamps this key onto a page document.
      expect(src.contains("['serviceKey']"), isFalse);
    });

    test('every campaignRouting WRITE uses the pair', () {
      // A routing document written from anywhere else is a service key
      // the page never learned about. Reads (the list's joined stream,
      // Duplicate's source lookup) are not writes.
      final writes = RegExp(r"set\(db\.collection\('campaignRouting'\)")
          .allMatches(src)
          .toList();
      expect(writes.length, 2,
          reason: 'expected exactly the Save and Duplicate writes');
      for (final m in writes) {
        expect(src.substring(m.end, m.end + 200).contains('docs.routing'),
            isTrue,
            reason: 'routing written without campaignDocuments at '
                'offset ${m.start}');
      }
    });

    test('both documents are written in ONE batch, at both sites', () {
      for (final anchor in ['set(ref, pageMap', 'set(target, docs.page']) {
        final page = src.indexOf(anchor);
        expect(page, greaterThan(-1), reason: '$anchor moved');
        final batch = src.lastIndexOf('db.batch()', page);
        final commit = src.indexOf('batch.commit()', page);
        expect(batch, greaterThan(-1));
        expect(commit, greaterThan(page));
        final window = src.substring(batch, commit);
        expect(window.contains("collection('campaignRouting')"), isTrue,
            reason: 'the routing document must land in the SAME commit '
                'as the page ($anchor), or a campaign can go live '
                'showing a hotel form while its requests still route '
                'as flights');
      }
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
