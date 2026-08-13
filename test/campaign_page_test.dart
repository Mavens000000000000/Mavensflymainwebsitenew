import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/marketing_page.dart';
import 'package:mavensfly/features/marketing/campaign_screen.dart';

/// The Saudi Airlines Promo 2026 campaign page, offline-rendered
/// (Firebase is never initialized inside flutter_test, so
/// [CampaignPageView] is built directly — the same widget the live
/// route renders once the Firestore document resolves).
///
/// Same philosophy as home_smoke_test.dart: pump through build +
/// entrance frames at both phone and desktop sizes and fail on any
/// exception, because a release web build paints a crashed subtree as a
/// silent gray rectangle.
void main() {
  const fullCampaign = CampaignConfig(
    heroTitle: 'Saudi Airlines Promo 2026',
    heroSubtitle: 'Promotional fares for Umrah season, prepared before '
        'the booking window opens.',
    badgeLine: 'MavensFly Campaign · Saudi Airlines Promotional Fares',
    bookingWindowText: 'Booking opens 18th — after 12:00 PM',
    fareNote: 'Promotional fares from PKR 135,000–145,000*',
    fareDisclaimer: '*Indicative only — final fare confirmed in writing.',
    b2bTiers: [
      CampaignTier(tickets: 10, benefit: '1 Umrah visa free'),
      CampaignTier(tickets: 20, benefit: '1 infant ticket free'),
      CampaignTier(tickets: 30, benefit: 'Infant + child ticket free'),
    ],
    advancePaymentTerms: 'Advance payment terms as written by the '
        'admin.\nRendered verbatim, line by line.',
    passportNote: 'Send passport details in advance on WhatsApp.',
    faq: [
      CampaignFaqItem(q: 'Is the fare final?', a: 'Confirmed in writing.'),
      CampaignFaqItem(q: 'How do I pay?', a: 'Only after confirmation.'),
    ],
    ctaPrimary: 'Reserve My Seats',
    ctaSecondary: 'See Campaign Details',
    termsLines: ['Fares subject to availability.', 'No advance payment.'],
  );

  Future<List<String>> pumpCampaign(
    WidgetTester tester, {
    required Size size,
    CampaignConfig campaign = const CampaignConfig(),
    Map<String, dynamic>? content,
    bool live = true,
  }) async {
    content ??= saudiPromoSeed;
    // Surface AND logical window: setSurfaceSize alone leaves
    // MediaQuery at the 800x600 default, so `narrow` would be computed
    // against a width the layout never gets.
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: CampaignPageView(
          slug: 'saudi-promo-tickets',
          content: content,
          campaign: campaign,
          live: live,
        ),
      ),
    ));
    final errors = <String>[];
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      final e = tester.takeException();
      if (e != null) errors.add('frame $i: $e');
    }
    // Network fonts/images legitimately fail inside flutter_test —
    // anything else is a production bug.
    return errors
        .where((e) =>
            !e.contains('HTTP request failed') &&
            !e.contains('NetworkImage') &&
            !e.contains('SocketException') &&
            !e.contains('Failed host lookup') &&
            !e.contains('google_fonts'))
        .toList();
  }

  for (final (label, size) in [
    ('phone 390px', const Size(390, 844)),
    ('desktop 1280px', const Size(1280, 900)),
  ]) {
    testWidgets('full campaign config renders every section at $label',
        (tester) async {
      final errors =
          await pumpCampaign(tester, size: size, campaign: fullCampaign);
      expect(errors, isEmpty, reason: errors.join('\n---\n'));
      expect(find.text('Saudi Airlines Promo 2026'), findsOneWidget);
      expect(find.text('Booking opens 18th — after 12:00 PM'),
          findsWidgets);
      expect(find.text('Submit Your Passport in Advance'), findsOneWidget);
      expect(find.text('Group & B2B volume incentives'), findsOneWidget);
      expect(find.text('1 Umrah visa free'), findsOneWidget);
      expect(find.text('Advance payment policy'), findsOneWidget);
      expect(find.text('How it works'), findsOneWidget);
      expect(find.text('Is the fare final?'), findsOneWidget);
    });

    testWidgets('empty campaign config still builds cleanly at $label',
        (tester) async {
      final errors = await pumpCampaign(tester,
          size: size,
          campaign: const CampaignConfig(),
          content: const {});
      expect(errors, isEmpty, reason: errors.join('\n---\n'));
      // Sections with no admin content hide rather than render blanks.
      expect(find.text('Group & B2B volume incentives'), findsNothing);
      expect(find.text('Advance payment policy'), findsNothing);
      // The structural sections always stand.
      expect(find.text('Submit Your Passport in Advance'), findsOneWidget);
      expect(find.text('How it works'), findsOneWidget);
    });
  }

  testWidgets('paused campaign shows the friendly ended state',
      (tester) async {
    final errors = await pumpCampaign(tester,
        size: const Size(390, 844),
        campaign: fullCampaign,
        live: false);
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    expect(find.text('This promotion has ended.'), findsOneWidget);
    expect(find.text('Saudi Airlines Promo 2026'), findsNothing);
  });

  test('campaign block round-trips through toMap/fromMap', () {
    final page = MarketingPage(
        slug: 's',
        internalName: 'n',
        status: 'paused',
        campaign: fullCampaign);
    final back = MarketingPage.fromMap('s', page.toMap());
    expect(back.campaign, isNotNull);
    expect(back.campaign!.heroTitle, fullCampaign.heroTitle);
    expect(back.campaign!.bookingWindowText,
        fullCampaign.bookingWindowText);
    expect(back.campaign!.b2bTiers.length, 3);
    expect(back.campaign!.b2bTiers[1].tickets, 20);
    expect(back.campaign!.b2bTiers[1].benefit, '1 infant ticket free');
    expect(back.campaign!.faq.length, 2);
    expect(back.campaign!.termsLines, fullCampaign.termsLines);
    expect(back.liveNow, isFalse, reason: 'paused pages are never live');

    // A doc without a campaign block stays null so merge-writes from
    // older editors cannot blank it.
    final bare =
        MarketingPage.fromMap('s', const {'slug': 's', 'internalName': 'n'});
    expect(bare.campaign, isNull);
    expect(bare.toMap().containsKey('campaign'), isFalse);
  });
}
