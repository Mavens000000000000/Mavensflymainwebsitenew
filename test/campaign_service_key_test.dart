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

  group('a service is never shown the wrong form', () {
    // Five of the six services that used to fall through to WhatsApp —
    // visa, transport, tour, hajj and group tickets — now have forms of
    // their own, built from their vendor sheet columns. The invariant
    // this group has always been about is unchanged and is asserted
    // both ways below: a visitor is shown their OWN questions, or none,
    // and never somebody else's.
    for (final built in [
      'visa', 'transport', 'tour', 'hajj', 'groupTicket',
    ]) {
      testWidgets('$built asks its own questions', (tester) async {
        final errors = await pumpPromo(tester, serviceKey: built);
        expect(errors, isEmpty, reason: errors.join('\n---\n'));
        expect(find.byType(FlightInquirySection), findsNothing,
            reason: 'falling back to the flight form is the whole '
                'defect: it asks a $built visitor for a cabin class');
        expect(find.byType(MarketingLeadForm), findsOneWidget);
      });
    }

    // `other` and `groundHandling` still have none, and still say so.
    // A wrong form loses the lead more quietly than no form does.
    for (final unbuilt in ['other', 'groundHandling']) {
      testWidgets('$unbuilt shows WhatsApp, never the wrong form',
          (tester) async {
        final errors = await pumpPromo(tester, serviceKey: unbuilt);
        expect(errors, isEmpty, reason: errors.join('\n---\n'));
        expect(find.byType(FlightInquirySection), findsNothing);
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
      //   all, so there is no second copy to disagree with;
      //   and a widget handed `_routing.serviceKey` is READING the
      //   authority, not minting a second copy of it — the form panel
      //   needs to know which service's questions to show.
      final byHand = [
        for (final m in RegExp('serviceKey: ').allMatches(src))
          src.substring(m.start, m.end + 24)
      ]
          .where((x) => !x.startsWith("serviceKey: 'flight'"))
          .where((x) => !x.startsWith('serviceKey: _routing.serviceKey'))
          .where((x) => !src.substring(0, src.indexOf(x))
              .endsWith('CampaignRouting('))
          .toList();
      expect(byHand, isEmpty, reason: byHand.join(' | '));
      // …and not through the map either. campaignDocuments is the one
      // place that MINTS this key onto a page document.
      //
      // One map write is allowed, and only this one: the routing-wipe
      // guard in the editor's Save (5 Dec 2026). When the routing stream
      // had not arrived as the editor opened and the panel was never
      // touched, `_routing` is the empty default, so the pair would
      // stamp the default's 'flight' onto a hotel campaign's page. The
      // guard writes no routing document in that case and puts the
      // page's OWN stored mirror back. That is not a second copy of the
      // decision: it is the first copy left alone, and it is what keeps
      // the page and the routing agreeing on a slow connection.
      final mentions = "['serviceKey']".allMatches(src).length;
      // None at all is the original shape of this promise and still
      // passes; one must be the guard's, checked line by line below.
      if (mentions == 0) return;
      final stamps = RegExp(r"(\w+)\['serviceKey'\]\s*=\s*([^;]+);")
          .allMatches(src)
          .toList();
      expect(mentions, 1,
          reason: 'the key is touched through a map in $mentions places; '
              'only the routing-wipe guard may');
      expect(stamps.length, 1,
          reason: 'the one map mention must be the guard\'s write');
      final stamp = stamps.single;
      expect(stamp.group(1), 'pageMap');
      expect(stamp.group(2)!.trim(), 'existingKey',
          reason: 'the guard may only put back what the page already '
              'held, never a key from anywhere else');
      // What it puts back is the stored page's mirror…
      expect(
          'final existingKey = widget.existing!.serviceKey.trim();'
              .allMatches(src)
              .length,
          1);
      expect(RegExp(r'\bexistingKey\s*=[^=]').allMatches(src).length, 1,
          reason: 'existingKey must have one source: the stored page');
      // …only inside the branch that skips the routing write…
      final guard = src.indexOf('if (skipRoutingWrite) {');
      final batch = src.indexOf('final batch = db.batch()', guard);
      expect(guard, greaterThan(-1), reason: 'the guard moved');
      expect(batch, greaterThan(guard));
      expect(stamp.start, inInclusiveRange(guard, batch),
          reason: 'the key is stamped outside the routing-wipe guard');
      // A place in the text is not yet the branch: an `else` of the
      // guard, or a second `if` after it, sits in the same stretch and
      // would stamp the old key on a Save that DOES write the routing,
      // which is the very disagreement this test exists to stop. So
      // the whole stretch, from the guard to the batch, must be the one
      // shape that was read and allowed, and nothing more. Anyone who
      // changes the guard has to come here and say why it is still safe.
      expect(
          src.substring(guard, batch).replaceAll(RegExp(r'\s+'), ' ').trim(),
          'if (skipRoutingWrite) { '
          'final existingKey = widget.existing!.serviceKey.trim(); '
          "if (existingKey.isEmpty) { pageMap.remove('serviceKey'); } "
          "else { pageMap['serviceKey'] = existingKey; } }",
          reason: 'the guard is no longer the one shape that was read '
              'and allowed');
      // …and that branch really does leave the routing document alone,
      // so the pair cannot be half-written with two different keys.
      final commit = src.indexOf('batch.commit()', batch);
      expect(commit, greaterThan(batch));
      expect(
          RegExp(r'if \(!skipRoutingWrite\) \{\s*batch\.set\('
                  r"db\.collection\('campaignRouting'\)")
              .hasMatch(src.substring(batch, commit)),
          isTrue,
          reason: 'the editor writes the routing document even when the '
              'guard says to skip it');
      expect(
          "collection('campaignRouting')"
              .allMatches(src.substring(batch, commit))
              .length,
          1,
          reason: 'a second routing write in the same Save would not be '
              'behind the guard');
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
  _leadRoutingTests();
}

// ── Who works the lead, as opposed to who quotes it ───────────────────
//
// Campaign routing has always decided which SUPPLIERS a promo goes to.
// It said nothing about our own side, so every campaign lead landed in
// whichever department the SERVICE implied, assigned to nobody. These
// three fields are the campaign's own answer; the fan-out applies them.
void _leadRoutingTests() {
  group('the campaign says who works its leads', () {
    test('the three fields survive a round trip', () {
      const r = CampaignRouting(
        serviceKey: 'flight',
        leadDept: 'umrah',
        assignTo: ['zeeshan@mavensfly.dev'],
        notifyOnLead: false,
      );
      final back = CampaignRouting.fromMap(r.toMap());
      expect(back.leadDept, 'umrah');
      expect(back.assignTo, ['zeeshan@mavensfly.dev']);
      expect(back.notifyOnLead, isFalse);
    });

    test('the default is: no override, notify the team', () {
      const r = CampaignRouting();
      expect(r.leadDept, isEmpty,
          reason: 'overriding the department is the exception, so the '
              'default must be to inherit it from the service');
      expect(r.assignTo, isEmpty);
      expect(r.notifyOnLead, isTrue,
          reason: 'a campaign nobody is watching is how a paid click '
              'goes unanswered until the next morning');
    });

    test('emails are lower-cased and blanks dropped on the way in', () {
      // The picker writes what the staff document holds, but a routing
      // document edited by hand, or written by an older client, must
      // not produce an assignee nobody matches.
      final r = CampaignRouting.fromMap({
        'assignTo': ['  Zeeshan@MavensFly.dev ', '', '  '],
      });
      expect(r.assignTo, ['zeeshan@mavensfly.dev']);
    });

    test('copyWith carries them, so the panel can edit one at a time',
        () {
      const r = CampaignRouting(leadDept: 'umrah');
      expect(r.copyWith(notifyOnLead: false).leadDept, 'umrah');
      expect(r.copyWith(leadDept: 'hotels').assignTo, isEmpty);
    });

    test('the mirror never carries a staff email', () {
      // `campaignDocuments` copies the SERVICE key onto the public page
      // document. A department is harmless; an email address on a page
      // an ad links to is not.
      final docs = campaignDocuments(
        page: const MarketingPage(slug: 's', internalName: 'n'),
        routing: const CampaignRouting(
            leadDept: 'umrah', assignTo: ['zeeshan@mavensfly.dev']),
      );
      final page = docs.page.toString();
      expect(page.contains('zeeshan'), isFalse);
      expect(page.contains('assignTo'), isFalse);
      expect(page.contains('leadDept'), isFalse);
    });
  });
}
