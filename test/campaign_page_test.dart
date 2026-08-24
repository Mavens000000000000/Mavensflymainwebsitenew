import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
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
    String pageOpensAtIso = '',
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
          pageOpensAtIso: pageOpensAtIso,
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
      // Hero + final-CTA band both carry the campaign title now.
      expect(find.text('Saudi Airlines Promo 2026'), findsWidgets);
      expect(find.text('Booking opens 18th — after 12:00 PM'),
          findsWidgets);
      expect(find.text('Submit Your Passport in Advance'), findsOneWidget);
      expect(find.text('Group Booking Rewards'), findsOneWidget);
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
      expect(find.text('Group Booking Rewards'), findsNothing);
      expect(find.text('Advance payment policy'), findsNothing);
      // The structural sections always stand.
      expect(find.text('Submit Your Passport in Advance'), findsOneWidget);
      expect(find.text('How it works'), findsOneWidget);
    });
  }

  testWidgets('countdown renders live tiles before the target and the '
      'OPEN chip after it', (tester) async {
    final future = DateTime.now().add(const Duration(days: 3));
    final withCountdown = CampaignConfig(
        heroTitle: 'Saudi Airlines Promo 2026',
        countdownAtIso: future.toIso8601String());
    var errors = await pumpCampaign(tester,
        size: const Size(1280, 900), campaign: withCountdown);
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    // Hero teaser + dedicated countdown section both tick.
    expect(find.text('BOOKING OPENS IN'), findsWidgets);
    expect(find.text('DAYS'), findsWidgets);

    final past = DateTime.now().subtract(const Duration(minutes: 5));
    errors = await pumpCampaign(tester,
        size: const Size(1280, 900),
        campaign: CampaignConfig(
            heroTitle: 'Saudi Airlines Promo 2026',
            countdownAtIso: past.toIso8601String()));
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    expect(find.text('BOOKING IS OPEN'), findsWidgets);
    expect(find.text('BOOKING OPENS IN'), findsNothing);

    // Garbage in the field renders nothing, never a broken clock.
    errors = await pumpCampaign(tester,
        size: const Size(1280, 900),
        campaign: const CampaignConfig(
            heroTitle: 'X', countdownAtIso: 'not-a-date'));
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    expect(find.text('BOOKING OPENS IN'), findsNothing);
    expect(find.text('BOOKING IS OPEN'), findsNothing);
  });

  testWidgets('admin section toggles hide the form, passport section '
      'and sticky WhatsApp bar', (tester) async {
    const toggledOff = CampaignConfig(
      heroTitle: 'Saudi Airlines Promo 2026',
      showTicketForm: false,
      showPassport: false,
      showWhatsApp: false,
    );
    final errors = await pumpCampaign(tester,
        size: const Size(390, 844), campaign: toggledOff);
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    expect(find.text('Submit Your Passport in Advance'), findsNothing);
    expect(find.text('Request your promotional fare'), findsNothing);
    expect(find.text('WhatsApp'), findsNothing);
    expect(find.text('Send query'), findsNothing);
  });

  // The thumb bar is where paid mobile traffic converts, and it wants
  // two different things: fill the form, or talk to a human first. One
  // button forced everyone down one road — and its label was long
  // enough to truncate on a real phone, so the call to action read
  // "Get This Week's Fare on What".
  testWidgets('the mobile bar offers BOTH actions, and neither label '
      'truncates', (tester) async {
    final errors = await pumpCampaign(tester,
        size: const Size(390, 844), campaign: fullCampaign);
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    expect(find.text('Send query'), findsOneWidget);
    expect(find.text('WhatsApp'), findsOneWidget);

    // Equal halves: neither action is a second-class choice, and equal
    // widths are what stops the bar looking lopsided.
    final a = tester.getSize(find.ancestor(
        of: find.text('Send query'), matching: find.byType(SizedBox)).first);
    final b = tester.getSize(find.ancestor(
        of: find.text('WhatsApp'), matching: find.byType(SizedBox)).first);
    expect(a.width, b.width);
    expect(a.height, 50);

    // The labels must FIT. A RenderParagraph that had to ellipsize is
    // exactly the failure being fixed here.
    for (final label in ['Send query', 'WhatsApp']) {
      final p = tester.renderObject<RenderParagraph>(find.text(label));
      expect(p.didExceedMaxLines, isFalse,
          reason: '"$label" truncates at 390px — shorten it');
    }
  });

  // A Wrap sizes each button to its own label, so on a phone the two
  // hero CTAs stacked at DIFFERENT widths — a gold bar ending at 65%
  // above an outlined one ending at 60%, both hugging the left. That
  // ragged edge is what made the hero look unfinished on a real phone.
  // A price with two homes eventually disagrees with itself. The live
  // page advertised "from PKR 135,000–145,000" out of the free-text
  // note while the campaign's own structured numbers said something
  // else — to real customers, on a promotional page.
  testWidgets('the structured fare WINS over a stale free-text note',
      (tester) async {
    final errors = await pumpCampaign(tester,
        size: const Size(1280, 900),
        campaign: const CampaignConfig(
          heroTitle: 'SAUDIA 2026 PROMO',
          fareFrom: '115,000',
          fareTo: '140,000',
          fareCurrency: 'PKR',
          // Left over from an earlier price. It must not reach anybody.
          fareNote: 'Promotional fares from PKR 135,000–145,000*',
        ));
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    expect(find.textContaining('135,000', findRichText: true), findsNothing,
        reason: 'a stale note must never outrank the real numbers');
    expect(find.textContaining('145,000', findRichText: true), findsNothing);
    expect(
        find.textContaining('115,000–140,000', findRichText: true),
        findsWidgets);
  });

  testWidgets('a campaign with only a note still shows it', (tester) async {
    final errors = await pumpCampaign(tester,
        size: const Size(1280, 900),
        campaign: const CampaignConfig(
            heroTitle: 'X',
            fareNote: 'Fares on request this season'));
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    expect(find.textContaining('Fares on request this season',
        findRichText: true), findsWidgets);
  });

  testWidgets('the hero CTAs are equal full-width bars on a phone',
      (tester) async {
    final errors = await pumpCampaign(tester,
        size: const Size(390, 844), campaign: fullCampaign);
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    final primary = tester.getSize(find.ancestor(
        of: find.text('Reserve My Seats'),
        matching: find.byType(SizedBox)).first);
    final secondary = tester.getSize(find.ancestor(
        of: find.text('See Campaign Details'),
        matching: find.byType(SizedBox)).first);
    expect(primary.width, secondary.width);
    expect(primary.height, secondary.height);
    // Full width inside the hero's own padding, not an intrinsic width
    // that happens to look wide with this particular label.
    expect(primary.width, greaterThan(300));
  });

  testWidgets('on desktop they are equal bars in the offer card, not a '
      'ragged pair', (tester) async {
    // ── THIS ASSERTION CHANGED, AND ON PURPOSE ────────────────────────
    //
    // It used to require the two CTAs on ONE LINE at their own widths,
    // which was right while the hero was a single 980-wide column. The
    // hero is now two columns — narrative left, the offer as a card on
    // the right — and inside a ~380px card a side-by-side pair wraps to
    // two rows at their INTRINSIC widths: a gold bar ending at 65%
    // above an outlined one ending at 60%.
    //
    // That ragged edge is the exact defect the phone layout was written
    // to remove, and the property worth pinning was never "one line" —
    // it was "these two agree". So the rule is the same rule at both
    // sizes now: equal width, flush edges, stacked.
    final errors = await pumpCampaign(tester,
        size: const Size(1280, 900), campaign: fullCampaign);
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    // .first: the hero pair. The closing band repeats the primary CTA.
    final primary = tester.getSize(find.ancestor(
        of: find.text('Reserve My Seats').first,
        matching: find.byType(SizedBox)).first);
    final secondary = tester.getSize(find.ancestor(
        of: find.text('See Campaign Details').first,
        matching: find.byType(SizedBox)).first);
    expect(primary.width, secondary.width,
        reason: 'two CTAs at different widths is the ragged edge');
    expect(primary.height, secondary.height);
    // The BARS, not the labels. The primary carries an icon and the
    // secondary does not, so their centred text sits 30px apart inside
    // buttons whose edges line up exactly — comparing the words would
    // fail on a layout that is correct.
    final aBox = tester.getRect(find.ancestor(
        of: find.text('Reserve My Seats').first,
        matching: find.byType(SizedBox)).first);
    final bBox = tester.getRect(find.ancestor(
        of: find.text('See Campaign Details').first,
        matching: find.byType(SizedBox)).first);
    expect(aBox.left, closeTo(bBox.left, 1),
        reason: 'stacked bars share a left edge');
    expect(aBox.right, closeTo(bBox.right, 1),
        reason: 'and a right edge');
    expect(bBox.top, greaterThan(aBox.top),
        reason: 'primary first, secondary under it');
  });

  testWidgets('with the form off, WhatsApp takes the whole bar rather '
      'than leaving a dead half', (tester) async {
    final errors = await pumpCampaign(tester,
        size: const Size(390, 844),
        campaign: const CampaignConfig(
            heroTitle: 'Saudi Airlines Promo 2026', showTicketForm: false));
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    expect(find.text('Send query'), findsNothing);
    final w = tester.getSize(find.ancestor(
        of: find.text('WhatsApp'), matching: find.byType(SizedBox)).first);
    expect(w.width, 390 - 24, reason: 'full width minus the 12px padding');
  });

  test('campaign phase machine walks pre -> live -> endingSoon -> closed',
      () {
    final now = DateTime(2026, 8, 15, 12);
    String iso(DateTime d) => d.toIso8601String();
    final start = DateTime(2026, 8, 18, 12);
    final end = DateTime(2026, 8, 31, 23, 59);
    expect(campaignPhase(iso(start), iso(end), now).$1,
        CampaignPhase.pre);
    expect(
        campaignPhase(iso(start), iso(end), DateTime(2026, 8, 20)).$1,
        CampaignPhase.live);
    expect(
        campaignPhase(iso(start), iso(end), DateTime(2026, 8, 31, 12))
            .$1,
        CampaignPhase.endingSoon);
    expect(
        campaignPhase(iso(start), iso(end), DateTime(2026, 9, 1)).$1,
        CampaignPhase.closed);
    // Start only: opens and never auto-closes.
    expect(campaignPhase(iso(start), '', DateTime(2026, 9, 20)).$1,
        CampaignPhase.live);
    // Nothing configured: no clock at all.
    expect(campaignPhase('', '', now).$1, CampaignPhase.none);
  });

  testWidgets('fare showcase renders the structured range and the '
      'ending-soon state emphasises the close', (tester) async {
    final end =
        DateTime.now().add(const Duration(hours: 3)).toIso8601String();
    final start = DateTime.now()
        .subtract(const Duration(days: 2))
        .toIso8601String();
    final campaign = CampaignConfig(
      heroTitle: 'SAUDIA 2026 PROMO',
      fareFrom: '115,000',
      fareTo: '140,000',
      fareCurrency: 'PKR',
      countdownAtIso: start,
      bookingEndsAtIso: end,
    );
    final errors = await pumpCampaign(tester,
        size: const Size(1280, 900), campaign: campaign);
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    expect(find.text('PROMOTIONAL FARES'), findsOneWidget);
    // The showcase AND the summary card, both from the same numbers.
    expect(find.textContaining('115,000', findRichText: true),
        findsWidgets);
    expect(find.textContaining('140,000', findRichText: true),
        findsWidgets);
    expect(find.text('FROM'), findsWidgets);
    // Inside the last 24h: the clock counts down to CLOSE.
    expect(find.text('CAMPAIGN ENDING SOON'), findsWidgets);

    // After the close: CLOSED, automatically.
    final closed = CampaignConfig(
        heroTitle: 'X',
        countdownAtIso: start,
        bookingEndsAtIso: DateTime.now()
            .subtract(const Duration(hours: 1))
            .toIso8601String());
    final errs2 = await pumpCampaign(tester,
        size: const Size(1280, 900), campaign: closed);
    expect(errs2, isEmpty, reason: errs2.join('\n---\n'));
    expect(find.text('CAMPAIGN CLOSED'), findsWidgets);
    expect(find.text('BOOKING IS OPEN'), findsNothing);
  });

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

  testWidgets('published-but-not-started page renders the opens-soon '
      'page, NEVER the ended screen', (tester) async {
    // Live trap (14 Aug 2026): the admin set the page start to the
    // booking-open date and every pre-launch ad click read "This
    // promotion has ended." — for a not-yet-open page the full page
    // must render, with the countdown aimed at the opening moment.
    final opensAt =
        DateTime.now().add(const Duration(days: 3)).toIso8601String();
    final errors = await pumpCampaign(tester,
        size: const Size(1280, 900),
        campaign: const CampaignConfig(),
        live: false,
        pageOpensAtIso: opensAt);
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    expect(find.text('This promotion has ended.'), findsNothing);
    // The full page renders, with the hero's own clock aimed at the
    // page-open moment. (The separate "The Countdown Is On" band was
    // deleted — it was a second live clock counting to the same
    // instant as the hero's, about 230px below it.)
    expect(find.textContaining('BOOKING OPENS IN'), findsOneWidget);
    expect(find.text('DAYS'), findsOneWidget);
  });

  testWidgets('a future BOOKING date also prevents the ended screen',
      (tester) async {
    // The protection above depends on "Page visible from", which is
    // OPTIONAL and is blank on the live Saudi campaign — so an unpublish
    // before 18 August would have shown "This promotion has ended" on a
    // page advertising a window that had not opened. The booking-opens
    // date is independent evidence of the same fact, and now counts.
    final opens = DateTime.now().add(const Duration(days: 3)).toUtc();
    final errors = await pumpCampaign(tester,
        size: const Size(1280, 900),
        campaign: CampaignConfig(
            heroTitle: 'Saudi Airlines Promo 2026',
            countdownAtIso: opens.toIso8601String()),
        live: false);
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    expect(find.text('This promotion has ended.'), findsNothing);
    expect(find.text('Saudi Airlines Promo 2026'), findsWidgets);
  });

  testWidgets('a campaign whose booking window has PASSED still ends',
      (tester) async {
    // The other direction, so the guard above cannot become "never show
    // the ended screen": a booking date in the past is not evidence of
    // anything, and a paused page must still say it is over.
    final opened = DateTime.now().subtract(const Duration(days: 3)).toUtc();
    final errors = await pumpCampaign(tester,
        size: const Size(390, 844),
        campaign: CampaignConfig(countdownAtIso: opened.toIso8601String()),
        live: false);
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    expect(find.text('This promotion has ended.'), findsOneWidget);
  });

  testWidgets('the BOOKING WINDOW card never says "to be announced" '
      'when the campaign holds dates', (tester) async {
    // The live defect, at the widget level: this exact card rendered
    // "To be announced — submit your request early" on a paid-ads
    // landing page while the campaign's own ISO fields held 18 and
    // 31 August, and the hero one screen above rendered them correctly.
    final errors = await pumpCampaign(tester,
        size: const Size(1280, 900),
        campaign: const CampaignConfig(
          heroTitle: 'Saudi Airlines Promo 2026',
          countdownAtIso: '2036-08-18T12:00:00+05:00',
          bookingEndsAtIso: '2036-08-31T23:59:00+05:00',
          fareFrom: '115,000',
          fareTo: '140,000',
          fareCurrency: 'PKR',
        ));
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    expect(find.textContaining('To be announced'), findsNothing);
    expect(find.text('Booking opens 18 Aug 2036, 12:00 PM PKT'),
        findsOneWidget);
    // And the fare card is composed from the structured pair.
    expect(find.text('Promotional fares from PKR 115,000–140,000*'),
        findsWidgets);
  });

  testWidgets('the masthead carries the real logo and a way home',
      (tester) async {
    // Regression: an earlier build typed "MavensFly" as text instead of
    // showing the mark, and the owner rightly called it out. The
    // masthead must carry the asset, and the campaign page (which lives
    // OUTSIDE the app shell and therefore has no nav) must offer at
    // least one route back to the site.
    final errors = await pumpCampaign(tester,
        size: const Size(1280, 900), campaign: fullCampaign);
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    // Unwrap ResizeImage: the masthead decodes the mark near its display
    // size (cacheHeight) so a 1200px asset does not arrive as a blurry
    // 12x downscale, and that wraps the AssetImage in a ResizeImage.
    final logos = tester
        .widgetList<Image>(find.byType(Image))
        .map((i) => i.image)
        .map((p) => p is ResizeImage ? p.imageProvider : p)
        .whereType<AssetImage>()
        .map((a) => a.assetName)
        .toList();
    expect(logos.any((n) => n.contains('logo')), isTrue,
        reason: 'the brand mark must be an asset, never typed text');
    expect(find.text('WhatsApp us'), findsOneWidget);
  });

  testWidgets('admin copy overrides replace every built-in line',
      (tester) async {
    const custom = CampaignConfig(
      heroTitle: 'SAUDIA 2026 PROMO',
      passportTitle: 'Passport First, Fly First',
      passportCta: 'Send My Passport Now',
      b2bTiers: [CampaignTier(tickets: 10, benefit: '1 visa free')],
      b2bTitle: 'Family Group Rewards',
      b2bIntro: 'Bring the whole family.',
      b2bFootnote: 'Confirmed on your quotation.',
      howTitle: 'Your journey in 2 steps',
      howSteps: [
        'Send request || We receive it instantly',
        'Get fare || Written confirmation follows',
      ],
      faqTitle: 'Common questions',
      footerContactLine: 'MavensFly - Lahore - 0325 7359610',
      faq: [CampaignFaqItem(q: 'Q1?', a: 'A1.')],
    );
    final errors = await pumpCampaign(tester,
        size: const Size(1280, 900), campaign: custom);
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    expect(find.text('Passport First, Fly First'), findsOneWidget);
    expect(find.text('Send My Passport Now'), findsOneWidget);
    expect(find.text('Family Group Rewards'), findsOneWidget);
    expect(find.text('Bring the whole family.'), findsOneWidget);
    expect(find.text('Your journey in 2 steps'), findsOneWidget);
    expect(find.text('We receive it instantly'), findsOneWidget);
    expect(find.text('Common questions'), findsOneWidget);
    // The footer contact line is split on ' - ' and rendered one part
    // per centred line: as one 60-character string it wrapped through
    // the middle of the phone number on a phone, which is the one
    // string here a reader might actually need to copy.
    expect(find.text('MavensFly'), findsOneWidget);
    expect(find.text('Lahore'), findsOneWidget);
    expect(find.text('0325 7359610'), findsOneWidget);
    // Defaults are fully replaced, not duplicated.
    expect(find.text('Group Booking Rewards'), findsNothing);
    expect(find.text('How it works'), findsNothing);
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
    // New fields survive the round-trip with safe defaults.
    expect(back.campaign!.showTicketForm, isTrue);
    expect(back.campaign!.showPassport, isTrue);
    expect(back.campaign!.showWhatsApp, isTrue);
    expect(back.campaign!.countdownAtIso, '');
    expect(back.campaign!.howSteps, isEmpty);
    expect(back.campaign!.passportBullets, isEmpty);

    // Copy overrides round-trip verbatim.
    const copied = CampaignConfig(
        b2bTitle: 'Family Group Rewards',
        howSteps: ['Send request || We prepare it'],
        passportBullets: ['Private on WhatsApp'],
        countdownLabel: 'SEATS OPEN IN',
        footerContactLine: 'MavensFly - Lahore');
    final copyBack = MarketingPage.fromMap(
        's',
        MarketingPage(slug: 's', internalName: 'n', campaign: copied)
            .toMap());
    expect(copyBack.campaign!.b2bTitle, 'Family Group Rewards');
    expect(copyBack.campaign!.howSteps, ['Send request || We prepare it']);
    expect(copyBack.campaign!.passportBullets, ['Private on WhatsApp']);
    expect(copyBack.campaign!.countdownLabel, 'SEATS OPEN IN');
    expect(copyBack.campaign!.footerContactLine, 'MavensFly - Lahore');
    expect(back.liveNow, isFalse, reason: 'paused pages are never live');

    // A doc without a campaign block stays null so merge-writes from
    // older editors cannot blank it.
    final bare =
        MarketingPage.fromMap('s', const {'slug': 's', 'internalName': 'n'});
    expect(bare.campaign, isNull);
    expect(bare.toMap().containsKey('campaign'), isFalse);
  });

  _derivedCopyTests();
}

// ── Derived campaign copy ─────────────────────────────────────────────
//
// The three fixes verified on production on 15 Aug 2026 share one root
// cause: a fact stored twice, in a structured field and again as free
// text, with the free text winning or a hardcoded placeholder standing
// in for it. Every test below pins the rule that replaced it — explicit
// text is an OVERRIDE, the structured data is the source, and a section
// with neither hides rather than inventing copy.
void _derivedCopyTests() {
  // The real campaign, as saved in production.
  const live = CampaignConfig(
    countdownAtIso: '2026-08-18T12:00:00+05:00',
    bookingEndsAtIso: '2026-08-31T23:59:00+05:00',
    fareFrom: '115,000',
    fareTo: '140,000',
    fareCurrency: 'PKR',
  );
  DateTime pkt(String iso) => DateTime.parse(iso);

  group('booking window', () {
    test('never says "to be announced" while a date is on file', () {
      // The defect, exactly: bookingWindowText empty, both ISO fields
      // set, and the card rendered a hardcoded placeholder to every
      // visitor of a paid-ads landing page.
      final line = live.bookingWindowLine(now: pkt('2026-08-15T06:00:00Z'));
      expect(line, isNot(contains('To be announced')));
      expect(line, 'Booking opens 18 Aug 2026, 12:00 PM PKT');
    });

    test('walks opens → open → closing soon → closed on the clock alone',
        () {
      expect(live.bookingWindowLine(now: pkt('2026-08-17T00:00:00Z')),
          'Booking opens 18 Aug 2026, 12:00 PM PKT');
      // 18 Aug 12:00 PKT is 07:00 UTC; one minute later it is open.
      expect(live.bookingWindowLine(now: pkt('2026-08-18T07:01:00Z')),
          'Booking open until 31 Aug 2026, 11:59 PM PKT');
      // Closes 31 Aug 23:59 PKT = 18:59 UTC. 48h before is 29 Aug 18:59.
      expect(live.bookingWindowLine(now: pkt('2026-08-30T12:00:00Z')),
          'Closing soon — until 31 Aug 2026, 11:59 PM PKT');
      expect(live.bookingWindowLine(now: pkt('2026-09-01T00:00:00Z')),
          'Booking closed');
    });

    test('renders in PKT, not UTC — the customer reads their own clock',
        () {
      // 12:00+05:00 is 07:00Z. A UTC render would say 7:00 AM and every
      // caller would arrive five hours early.
      expect(live.bookingWindowLine(now: pkt('2026-08-01T00:00:00Z')),
          contains('12:00 PM PKT'));
    });

    test('explicit text overrides the dates', () {
      const withText = CampaignConfig(
        bookingWindowText: 'Booking opens 18 August — after 12:00 PM',
        countdownAtIso: '2026-08-18T12:00:00+05:00',
      );
      expect(withText.bookingWindowLine(now: pkt('2026-08-01T00:00:00Z')),
          'Booking opens 18 August — after 12:00 PM');
    });

    test('with neither text nor dates it says nothing at all', () {
      // Empty means the card hides. A placeholder is a claim, and
      // "to be announced" is false whenever a date exists — so the
      // safe default is silence, not a guess.
      expect(const CampaignConfig().bookingWindowLine(), '');
    });

    test('an opens date with no close reads as open, never as closed', () {
      const opensOnly =
          CampaignConfig(countdownAtIso: '2026-08-18T12:00:00+05:00');
      expect(opensOnly.bookingWindowLine(now: pkt('2026-08-20T00:00:00Z')),
          'Booking open now');
    });

    test('an unparseable date is ignored, not rendered', () {
      const junk = CampaignConfig(countdownAtIso: 'soon-ish');
      expect(junk.bookingWindowLine(), '');
    });
  });

  group('indicative fare', () {
    test('derives from the structured pair when the note is empty', () {
      expect(live.indicativeFareLine(),
          'Promotional fares from PKR 115,000–140,000*');
    });

    test('currency defaults to PKR rather than rendering a bare number',
        () {
      const noCur = CampaignConfig(fareFrom: '115,000', fareTo: '140,000');
      expect(noCur.fareRangeText, 'PKR 115,000–140,000');
    });

    test('a note that CONTRADICTS the pair is not rendered', () {
      // The live data: note said 135,000–145,000 while the pair said
      // 115,000–140,000. Treating the note as a plain override would
      // have put a bottom-of-range fare PKR 20,000 too high in front of
      // every visitor — fixing the architecture by shipping the bug.
      const stale = CampaignConfig(
        fareFrom: '115,000',
        fareTo: '140,000',
        fareCurrency: 'PKR',
        fareNote: 'Promotional fares from PKR 135,000–145,000*',
      );
      expect(stale.indicativeFareLine(), contains('115,000–140,000'));
      expect(stale.indicativeFareLine(), isNot(contains('135,000')));
      expect(stale.textContradictsFare(stale.fareNote), isTrue);
    });

    test('a note that agrees, or carries no figures, is honoured verbatim',
        () {
      const agrees = CampaignConfig(
        fareFrom: '115,000',
        fareTo: '140,000',
        fareNote: 'From PKR 115,000 to 140,000 — ask us for your date',
      );
      expect(agrees.indicativeFareLine(), agrees.fareNote);
      const prose = CampaignConfig(
        fareFrom: '115,000',
        fareTo: '140,000',
        fareNote: 'Ask our team for the fare on your travel date',
      );
      expect(prose.indicativeFareLine(), prose.fareNote);
      expect(prose.textContradictsFare(prose.fareNote), isFalse);
    });

    test('with no pair and no note it says nothing', () {
      expect(const CampaignConfig().indicativeFareLine(), '');
    });

    test('the mismatch check ignores small numbers like years', () {
      // "2026" is not a fare. Flagging it would train the admin to
      // ignore the warning, which is how a real mismatch gets through.
      const c = CampaignConfig(fareFrom: '115,000', fareTo: '140,000');
      expect(c.textContradictsFare('Saudi Promo 2026 fares'), isFalse);
    });
  });
}
