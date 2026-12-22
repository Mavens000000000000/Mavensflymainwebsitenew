import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:mavensfly/core/constants/brand_images.dart';
import 'package:mavensfly/features/ramadan_offer/ramadan_enrol_form.dart';
import 'package:mavensfly/features/ramadan_offer/ramadan_enrol_service.dart';
import 'package:mavensfly/features/ramadan_offer/ramadan_image_compress.dart';
import 'package:mavensfly/features/ramadan_offer/ramadan_offer_models.dart';
import 'package:mavensfly/features/ramadan_offer/ramadan_offer_page.dart';

// Ramadan Umrah Installment Offer — math, validation, enrolment flow.
// Run with TZ=Asia/Karachi.

const _fakeFile = <int>[1, 2, 3];

Future<RamadanUploadFile?> fakePickFile(String label) async =>
    RamadanUploadFile(
      name: '$label.jpg',
      mime: 'image/jpeg',
      bytes: Uint8List.fromList(_fakeFile),
    );

RamadanEnrolService serviceReturning(Map<String, dynamic> body) =>
    RamadanEnrolService(
      endpoint: 'https://example.invalid/exec',
      client: MockClient((_) async => http.Response(jsonEncode(body), 200)),
    );

/// Taps a widget that may be below the fold — scrolls it into view
/// first (the page is a long scroll view; the dialog scrolls too).
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  group('installment math', () {
    test('test packages: 40% advance, 60% in 6 equal installments', () {
      for (final package in kRamadanOfferPackages) {
        expect(package.pricePkr, 550000);
        expect(package.advancePkr, 220000);
        expect(package.balancePkr, 330000);
        expect(package.monthlyPkr, 55000);
        expect(package.lastMonthlyPkr, 55000);
        expect(package.hasEvenMonthly, isTrue);
        expect(package.installments, <int>[
          55000,
          55000,
          55000,
          55000,
          55000,
          55000,
        ]);
        expect(
          package.installments.reduce((a, b) => a + b),
          package.balancePkr,
        );
        expect(package.advancePkr + package.balancePkr, package.pricePkr);
      }
    });

    test('uneven balance: final installment carries the remainder', () {
      const package = RamadanOfferPackage(
        id: 'test-uneven',
        tierName: 'Test',
        hotelLabel: 'Test hotels',
        pricePkr: 550001,
      );
      expect(package.advancePkr, 220000);
      expect(package.balancePkr, 330001);
      expect(package.monthlyPkr, 55000);
      expect(package.lastMonthlyPkr, 55001);
      expect(package.hasEvenMonthly, isFalse);
      expect(package.installments.reduce((a, b) => a + b), package.balancePkr);
    });

    test('three tiers, each PKR 550,000', () {
      expect(kRamadanOfferPackages.length, 3);
      expect(kRamadanOfferPackages.map((p) => p.tierName).toList(), <String>[
        '3-Star',
        '4-Star',
        '5-Star',
      ]);
    });
  });

  group('validation', () {
    test('Pakistani mobile: good numbers accepted', () {
      expect(validatePakistaniMobile('03211234567'), isNull);
      expect(validatePakistaniMobile('0321 1234567'), isNull);
      expect(validatePakistaniMobile('0321-1234567'), isNull);
      expect(validatePakistaniMobile('+92 321 1234567'), isNull);
      expect(validatePakistaniMobile('+923211234567'), isNull);
      expect(validatePakistaniMobile('923211234567'), isNull);
    });

    test('Pakistani mobile: bad numbers rejected with a helpful message', () {
      for (final bad in <String>[
        '',
        '123',
        '0321',
        '0321123456',
        '032112345678',
        '0321abc4567',
        '04211234567',
        '+1 321 1234567',
      ]) {
        final error = validatePakistaniMobile(bad);
        expect(error, isNotNull, reason: 'expected "$bad" to be rejected');
        expect(error, contains('Mobile number'));
      }
    });

    test('Pakistani mobile: normalises +92 to the 03 form', () {
      expect(normalizePakistaniMobile('+92 321 1234567'), '03211234567');
      expect(normalizePakistaniMobile('923211234567'), '03211234567');
      expect(normalizePakistaniMobile('0321 1234567'), '03211234567');
    });

    test('email: good accepted, bad rejected', () {
      expect(validateEmail('name@example.com'), isNull);
      expect(validateEmail('a.b+tag@sub.example.co.uk'), isNull);
      for (final bad in <String>['', 'a', 'a@b', 'a@b.', 'a b@c.com', 'a@']) {
        expect(validateEmail(bad), isNotNull, reason: '"$bad"');
      }
    });

    test('required: empty rejected, text accepted', () {
      expect(validateRequired('', 'Full name'), isNotNull);
      expect(validateRequired('   ', 'Full name'), isNotNull);
      expect(validateRequired('Muhammad Ahmed', 'Full name'), isNull);
    });
  });

  group('upload file', () {
    test('serialises to the endpoint shape (base64, mime, name)', () {
      final file = RamadanUploadFile(
        name: 'receipt.jpg',
        mime: 'image/jpeg',
        bytes: Uint8List.fromList(<int>[1, 2, 3]),
      );
      expect(file.toJson(), <String, dynamic>{
        'data': 'AQID',
        'mime': 'image/jpeg',
        'name': 'receipt.jpg',
      });
    });
  });

  group('enrolment service', () {
    final package = kRamadanOfferPackages[0];
    final receipt = RamadanUploadFile(
      name: 'receipt.jpg',
      mime: 'image/jpeg',
      bytes: Uint8List.fromList(_fakeFile),
    );
    final cnic = RamadanUploadFile(
      name: 'cnic.jpg',
      mime: 'image/jpeg',
      bytes: Uint8List.fromList(_fakeFile),
    );
    final passport = RamadanUploadFile(
      name: 'passport.jpg',
      mime: 'image/jpeg',
      bytes: Uint8List.fromList(_fakeFile),
    );

    Future<RamadanEnrolResult> submit(RamadanEnrolService service) =>
        service.submit(
          package: package,
          name: 'Muhammad Ahmed',
          mobile: '03211234567',
          whatsapp: '+92 321 1234567',
          email: 'name@example.com',
          receipt: receipt,
          cnic: cnic,
          passport: passport,
        );

    test(
      'success returns the endpoint reference, never an invented one',
      () async {
        final result = await submit(
          serviceReturning(<String, dynamic>{
            'ok': true,
            'ref': 'MF-RAM-260118-1234',
          }),
        );
        expect(result.ok, isTrue);
        expect(result.ref, 'MF-RAM-260118-1234');
      },
    );

    test('endpoint error is surfaced plainly', () async {
      final result = await submit(
        serviceReturning(<String, dynamic>{
          'ok': false,
          'error': 'Sheet is full',
        }),
      );
      expect(result.ok, isFalse);
      expect(result.error, 'Sheet is full');
    });

    test('placeholder endpoint short-circuits with a setup message', () async {
      // An endpoint that still carries the placeholder marker never
      // posts — the guard is what the pre-launch build relied on.
      final placeholder = RamadanEnrolService(
        endpoint: 'https://script.google.com/macros/s/REPLACE-WITH-DEPLOYED-WEB-APP-URL/exec',
      );
      final result = await submit(placeholder);
      expect(result.ok, isFalse);
      expect(result.error, contains('not set up yet'));
    });

    test('default endpoint is the live Apps Script URL', () async {
      late http.Request captured;
      final live = RamadanEnrolService(
        client: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode(<String, dynamic>{
              'ok': true,
              'ref': 'MF-RAM-261118-2522',
            }),
            200,
          );
        }),
      );
      final result = await submit(live);
      expect(result.ok, isTrue);
      expect(result.ref, 'MF-RAM-261118-2522');
      expect(captured.url.toString(), kRamadanEnrolEndpoint);
      expect(
        captured.url.toString(),
        startsWith('https://script.google.com/macros/s/AKfycb'),
      );
    });

    test('POST body carries the package, amounts and files', () async {
      late http.Request captured;
      final service = RamadanEnrolService(
        endpoint: 'https://example.invalid/exec',
        client: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode(<String, dynamic>{'ok': true, 'ref': 'MF-RAM-1'}),
            200,
          );
        }),
      );
      await submit(service);
      final body = jsonDecode(captured.body) as Map<String, dynamic>;
      expect(body['package'], 'ramadan-3-star');
      expect(body['name'], 'Muhammad Ahmed');
      expect(body['mobile'], '03211234567');
      expect(body['whatsapp'], '03211234567');
      expect(body['email'], 'name@example.com');
      expect(body['packagePrice'], 550000);
      expect(body['advance'], 220000);
      expect(body['monthly'], 55000);
      expect(body['receipt']['data'], 'AQID');
      expect(body['cnic']['name'], 'cnic.jpg');
      expect(body['passport']['mime'], 'image/jpeg');
    });
  });

  group('offer page', () {
    Future<void> pumpPage(
      WidgetTester tester, {
      Size size = const Size(1440, 900),
      double textScale = 1.0,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        MaterialApp(
          // The page is a child of AppShell (which provides the Scaffold)
          // in production; the test must supply one — ExpansionTile builds
          // a ListTile, which needs a Material ancestor.
          home: Scaffold(
            body: Builder(
              builder: (context) {
                final mq = MediaQuery.of(context);
                return MediaQuery(
                  data: mq.copyWith(textScaler: TextScaler.linear(textScale)),
                  child: const RamadanOfferPage(),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('renders hero, math, 3 packages, steps, FAQs, trust', (
      tester,
    ) async {
      await pumpPage(tester);
      expect(
        find.text('Ramadan Umrah on installments\nfrom Pakistan'),
        findsOneWidget,
      );
      expect(find.text('Total package price'), findsOneWidget);
      expect(find.text('PKR 220,000'), findsWidgets);
      expect(find.text('PKR 55,000 / month'), findsOneWidget);
      expect(find.text('3-Star Umrah'), findsOneWidget);
      expect(find.text('4-Star Umrah'), findsOneWidget);
      expect(find.text('5-Star Umrah'), findsOneWidget);
      expect(find.text('Share your details'), findsOneWidget);
      expect(find.text('Pay 40% — upload the receipt'), findsOneWidget);
      expect(find.text('CNIC & passport'), findsOneWidget);
      expect(
        find.textContaining('8 February to 9 March 2027'),
        findsOneWidget,
      );
      expect(find.text('Questions, answered'), findsOneWidget);
      expect(find.text('Ready for Ramadan?'), findsOneWidget);
      // Trust badges (verbatim, reused widget).
      // S6 (refined): 'IATA' now appears twice — once in the small
      // trust cards under the math card, once in the five-badge section
      // at the bottom. 'PIA PSA' stays bottom-only.
      expect(find.text('IATA'), findsWidgets);
      expect(find.text('PIA PSA'), findsOneWidget);
    });

    testWidgets('no overflow at 390px mobile width', (tester) async {
      await pumpPage(tester, size: const Size(390, 844));
      expect(
        find.text('Ramadan Umrah on installments\nfrom Pakistan'),
        findsOneWidget,
      );
      expect(find.text('Enroll — 3-Star'), findsOneWidget);
    });

    testWidgets('no overflow at 390px with 1.3x text scaling', (tester) async {
      await pumpPage(tester, size: const Size(390, 844), textScale: 1.3);
      expect(find.text('Enroll — 3-Star'), findsOneWidget);
    });

    testWidgets('Enroll pre-selects the package it came from', (tester) async {
      await pumpPage(tester);
      await tapVisible(tester, find.text('Enroll — 5-Star'));
      final subtitle = tester.widget<Text>(
        find.byKey(const ValueKey('ramadan-enrol-selected-package')),
      );
      expect(subtitle.data, contains('5-Star'));
      expect(subtitle.data, contains('PKR 550,000'));
    });

    testWidgets('package selector inside the form changes the selection', (
      tester,
    ) async {
      await pumpPage(tester);
      await tapVisible(tester, find.text('Enroll — 3-Star'));
      await tapVisible(
        tester,
        find.byKey(const ValueKey('ramadan-package-option-ramadan-4-star')),
      );
      final subtitle = tester.widget<Text>(
        find.byKey(const ValueKey('ramadan-enrol-selected-package')),
      );
      expect(subtitle.data, contains('4-Star'));
    });

    testWidgets('empty details are rejected with field errors', (tester) async {
      await pumpPage(tester);
      await tapVisible(tester, find.text('Enroll — 3-Star'));
      await tapVisible(tester, find.text('Continue'));
      expect(find.textContaining('is required'), findsWidgets);
      expect(find.text('Step 1 of 3 — Your details'), findsOneWidget);
    });

    testWidgets('bad phone and email are rejected, good data advances', (
      tester,
    ) async {
      await pumpPage(tester);
      await tapVisible(tester, find.text('Enroll — 3-Star'));
      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(4));
      await tester.enterText(fields.at(0), 'Muhammad Ahmed');
      await tester.enterText(fields.at(1), '123');
      await tester.enterText(fields.at(2), '03211234567');
      await tester.enterText(fields.at(3), 'not-an-email');
      await tapVisible(tester, find.text('Continue'));
      expect(
        find.textContaining('not a valid Pakistani number'),
        findsOneWidget,
      );
      expect(find.textContaining('does not look right'), findsOneWidget);
      await tester.enterText(fields.at(1), '03211234567');
      await tester.enterText(fields.at(3), 'name@example.com');
      await tapVisible(tester, find.text('Continue'));
      expect(find.text('Step 2 of 3 — Advance payment'), findsOneWidget);
      expect(find.text('PKR 220,000'), findsWidgets);
    });

    // ── Improvement round §11: shorter copy, real alt text, right
    // image sizes. Every tightened string is asserted word-for-word so
    // the page, the manifest body and the preview PDF cannot drift.
    // ── Round §12: the cut. Sections and strings removed here are
    // asserted ABSENT, so a regression that brings the content back
    // fails loudly instead of silently.

    test('hero uses the size the page actually needs', () {
      // Hero renders at most ~1440 CSS px: w=1920 (was w=2560, 2.99 MB).
      expect(BrandImages.ramadanHero, contains('w=1920'));
      expect(BrandImages.ramadanHero, isNot(contains('w=2560')));
      // §12: the band photo is gone — the date strip carries no image.
      // ramadanHaramWide was deleted from BrandImages; any surviving
      // reference would fail compilation (analyze), so there is nothing
      // left to assert here.
    });

    testWidgets('cut copy: one included line, 3-step strip, no band', (
      tester,
    ) async {
      await pumpPage(tester);
      expect(
        find.text(
          'Three hotel tiers. Same 21 days, same Pehla Ashra, same plan.',
        ),
        findsOneWidget,
      );
      // The six-card included section is one line under the math card.
      expect(
        find.text(
          'Visa, flights, hotels, transfers and Ziyarat — all included.',
        ),
        findsOneWidget,
      );
      expect(find.text('What your package includes'), findsNothing);
      expect(
        find.text('Everything below is included in your package price.'),
        findsNothing,
      );
      // The four step cards are a three-item strip; the band is a line.
      expect(find.text('How it works'), findsNothing);
      expect(
        find.text('Four steps from enrolment to your seat on the plane.'),
        findsNothing,
      );
      expect(find.text('When is Ramadan 2027?'), findsNothing);
      // Per-card breakdown rows repeated the math card on every card.
      expect(find.text('Balance (60%)'), findsNothing);
      expect(find.text('Monthly × 6'), findsNothing);
      // The CTA lost its sub-line (it repeated the math card).
      expect(
        find.text('Enrol today — pay 40% now and the rest over 6 months.'),
        findsNothing,
      );
    });

    testWidgets('Ramadan 2027 dates live in a slim strip, not a band', (
      tester,
    ) async {
      await pumpPage(tester);
      expect(
        find.text(
          'Ramadan 1448 AH runs about 8 February to 9 March 2027, '
          'subject to the sighting of the moon. The first 10 days — the '
          'Pehla Ashra — are included.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('4 FAQs are on the page, with shortened answers', (
      tester,
    ) async {
      await pumpPage(tester);
      const questions = [
        'How much do I pay first?',
        'What documents do I need?',
        'When will I know my travel dates?',
        'How do I pay?',
      ];
      for (final q in questions) {
        expect(find.text(q), findsOneWidget);
      }
      // Dropped in §12 — their answers live in the form, the footnote
      // or the WhatsApp action, not as standalone FAQs.
      for (final q in [
        'When do the monthly installments start?',
        'Can I change my package after enrolling?',
        'What if I cannot pay an installment on time?',
      ]) {
        expect(find.text(q), findsNothing);
      }
      // Answers live inside ExpansionTile children, which are built
      // only once the tile is opened — expand all 4 first.
      for (final q in questions) {
        await tapVisible(tester, find.text(q));
      }
      const answers = [
        '40% now — PKR 220,000. The other 60% in 6 monthly installments of PKR 55,000.',
        'Only your CNIC and passport for now. Your Umrah e-visa is arranged with the package.',
        'Our team confirms your exact dates after you enrol.',
        'By bank transfer to our official accounts, or cash at our office. No card payments online.',
      ];
      for (final a in answers) {
        expect(find.text(a), findsOneWidget);
      }
    });

    testWidgets('cut structure: 4 FAQ tiles, one featured accent bar', (
      tester,
    ) async {
      await pumpPage(tester);
      // Exactly four FAQ tiles — no more.
      expect(find.byType(ExpansionTile), findsNWidgets(4));
      // The featured (4-Star) card carries the one accent line: a
      // 32×3 gold500 bar under its tier name. Nothing else on the page
      // is that size.
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.constraints?.maxWidth == 32 &&
              w.constraints?.maxHeight == 3,
        ),
        findsOneWidget,
      );
    });

    // NOTE: asserted on the Image widget's semanticLabel property, NOT
    // on the semantics tree. In a widget test every network image fails
    // (the binding's HttpClient returns 400), and Image drops its
    // Semantics wrapper on the error path — so find.bySemanticsLabel
    // can never match here. What this test proves is the wiring: the
    // label IS on the Image, and on the web the framework turns it into
    // the img alt attribute whenever the photo loads (the normal case).
    // §12: the band is gone, so only the hero image is asserted.
    // S1: the 5-Star card reuses the same Tawaf photo, so the label now
    // appears twice — hero and 5-Star card. Same photo, same alt: that
    // is correct, not a duplicate.
    testWidgets('hero image carries real alt text', (tester) async {
      await pumpPage(tester);
      Finder labelled(String label) => find.byWidgetPredicate(
        (w) => w is Image && w.semanticLabel == label,
      );
      expect(
        labelled(
          'Pilgrims performing Tawaf around the Kaaba in Masjid al-Haram, Makkah',
        ),
        findsNWidgets(2),
      );
    });

    // S1: each card carries its own Makkah photo — the featured 4-Star
    // the golden-hour Haram, 3-Star and 5-Star different crops of the
    // Tawaf photo. Asserted on the Image widget's URL + label, the same
    // wiring proof as the hero test above (network images fail in tests).
    testWidgets('S1 package cards are image-led with distinct photos', (
      tester,
    ) async {
      await pumpPage(tester);
      // SmartImage passes cacheWidth, so Image.network wraps the
      // NetworkImage in a ResizeImage — unwrap one level to read the URL.
      String? networkUrl(Image w) {
        final image = w.image;
        if (image is NetworkImage) return image.url;
        if (image is ResizeImage &&
            image.imageProvider is NetworkImage) {
          return (image.imageProvider as NetworkImage).url;
        }
        return null;
      }

      Finder networked(String url) => find.byWidgetPredicate(
        (w) => w is Image && networkUrl(w) == url,
      );
      Finder labelled(String label) => find.byWidgetPredicate(
        (w) => w is Image && w.semanticLabel == label,
      );
      expect(networked(BrandImages.ramadanCardHaram), findsOneWidget);
      expect(networked(BrandImages.ramadanCardTawafKaaba), findsOneWidget);
      expect(networked(BrandImages.ramadanCardTawafCrowd), findsOneWidget);
      expect(
        labelled('Masjid al-Haram at golden hour, Makkah'),
        findsOneWidget,
      );
      expect(
        labelled('Pilgrims performing Tawaf in Masjid al-Haram, Makkah'),
        findsOneWidget,
      );
      // The three card photos are three different images, not one
      // photo reused three times.
      expect(
        <String>{
          BrandImages.ramadanCardHaram,
          BrandImages.ramadanCardTawafKaaba,
          BrandImages.ramadanCardTawafCrowd,
        }.length,
        3,
      );
    });

    // S1 (constants): the card crops are the verified ones — the
    // golden-hour Haram photo for the featured card, and two genuinely
    // different focalpoint crops of the Tawaf photo (fp-y 0.5 keeps the
    // Kaaba in frame, fp-y 0.8 is the crowd below it).
    test('S1 card photo URLs are the verified crops', () {
      expect(
        BrandImages.ramadanCardHaram,
        contains('photo-1592326871020-04f58c1a52f3'),
      );
      expect(
        BrandImages.ramadanCardTawafKaaba,
        contains('photo-1513072064285-240f87fa81e8'),
      );
      expect(
        BrandImages.ramadanCardTawafKaaba,
        contains('fp-y=0.5'),
      );
      expect(
        BrandImages.ramadanCardTawafCrowd,
        contains('photo-1513072064285-240f87fa81e8'),
      );
      expect(
        BrandImages.ramadanCardTawafCrowd,
        contains('fp-y=0.8'),
      );
    });

    // S3: the monthly price where the eye lands — hero chip and the
    // same figure again in the final CTA.
    testWidgets('S3 hero chip and final CTA carry the monthly price', (
      tester,
    ) async {
      await pumpPage(tester);
      expect(
        find.text('PKR 55,000 / month · after a PKR 220,000 advance'),
        findsOneWidget,
      );
      expect(
        find.text('PKR 55,000 a month after a PKR 220,000 advance.'),
        findsOneWidget,
      );
    });

    // S4: the tier leads — 12 stars across the three cards (3 + 4 + 5),
    // tier name at h2 (32px) with the price one step smaller (26px),
    // and the one approved line under the packages subtitle.
    testWidgets('S4 tier-first hierarchy: stars, big tier name, smaller price', (
      tester,
    ) async {
      await pumpPage(tester);
      expect(find.byIcon(Icons.star), findsNWidgets(12));
      expect(
        find.text(
          'Only the hotel class changes — the flights, visa, transfers, '
          'Ziyarat and installment plan are the same for all three.',
        ),
        findsOneWidget,
      );
      final tier = tester.widget<Text>(find.text('4-Star Umrah'));
      expect(tier.style?.fontSize, 32);
      for (final element in find.text('PKR 550,000').evaluate()) {
        expect((element.widget as Text).style?.fontSize, 26);
      }
    });

    // S6 (refined): three small logo cards under the math card — IATA,
    // SECP, DTS only. Each bundled logo appears twice on the page (the
    // card + the five-badge section at the bottom); the 'AUTHORIZED BY'
    // eyebrow above the cards appears once.
    testWidgets('S6 trust cards: three small logo cards under the math card', (
      tester,
    ) async {
      await pumpPage(tester);
      expect(find.text('AUTHORIZED BY'), findsOneWidget);
      for (final asset in <String>[
        'assets/images/trust/iata.png',
        'assets/images/trust/secp.png',
        'assets/images/trust/dts.png',
      ]) {
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is Image &&
                w.image is AssetImage &&
                (w.image as AssetImage).assetName == asset,
          ),
          findsNWidgets(2),
        );
      }
      // Serene Air PSA and PIA PSA stay bottom-only — no second copy.
      expect(find.text('Serene Air PSA'), findsOneWidget);
      expect(find.text('PIA PSA'), findsOneWidget);
    });

    testWidgets('form labels are shorter but mean the same', (tester) async {
      await pumpPage(tester);
      await tapVisible(tester, find.text('Enroll — 3-Star'));
      expect(find.text('Same as my mobile number'), findsOneWidget);
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Muhammad Ahmed');
      await tester.enterText(fields.at(1), '03211234567');
      await tester.enterText(fields.at(2), '03211234567');
      await tester.enterText(fields.at(3), 'name@example.com');
      await tapVisible(tester, find.text('Continue'));
      expect(find.text('Step 2 of 3 — Advance payment'), findsOneWidget);
      expect(
        find.text(
          'Pay the 40% advance to any account below. Then upload your receipt.',
        ),
        findsOneWidget,
      );
    });
  });

  // S2: the sticky Enrol bar lives in an overlay driven by the SHELL's
  // scroll position, so these tests pump the page inside a
  // SingleChildScrollView that plays the shell's part — the page's own
  // scroll view never scrolls in production.
  group('S2 sticky enrol bar', () {
    const barKey = ValueKey('ramadan-sticky-enrol-bar');

    Future<void> pumpPageInShellScroll(
      WidgetTester tester, {
      Size size = const Size(390, 844),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: RamadanOfferPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    // A drag would be swallowed by the page's own (non-scrolling) scroll
    // view, so move the shell's scroll position directly.
    Future<void> scrollShellTo(WidgetTester tester, double offset) async {
      final scrollable =
          tester.state<ScrollableState>(find.byType(Scrollable).first);
      scrollable.position.jumpTo(offset);
      await tester.pumpAndSettle();
    }

    testWidgets('hidden at the top, shown after scrolling past the hero', (
      tester,
    ) async {
      await pumpPageInShellScroll(tester);
      expect(find.byKey(barKey), findsNothing);
      await scrollShellTo(tester, 600);
      expect(find.byKey(barKey), findsOneWidget);
      expect(find.text('6 × PKR 55,000 / month'), findsOneWidget);
      // Back to the top and it goes away again.
      await scrollShellTo(tester, 0);
      expect(find.byKey(barKey), findsNothing);
    });

    testWidgets('never appears on desktop widths', (tester) async {
      await pumpPageInShellScroll(tester, size: const Size(1440, 900));
      await scrollShellTo(tester, 600);
      expect(find.byKey(barKey), findsNothing);
    });

    testWidgets('hides while the form is open, returns when it closes', (
      tester,
    ) async {
      await pumpPageInShellScroll(tester);
      await scrollShellTo(tester, 600);
      expect(find.byKey(barKey), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byKey(barKey),
          matching: find.text('Enrol now'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Step 1 of 3 — Your details'), findsOneWidget);
      expect(find.byKey(barKey), findsNothing);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byKey(barKey), findsOneWidget);
    });
  });

  // S5: on-device photo compression (ramadan_image_compress.dart).
  group('S5 image compression', () {
    // A JPEG of pure noise, generated in-test: real photos are large
    // the same way (high-frequency detail), and a solid colour would
    // compress to almost nothing and prove nothing.
    Uint8List makeNoiseJpeg({required int width, required int height}) {
      final image = img.Image(width: width, height: height);
      var seed = 987654321;
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          seed = (seed * 1103515245 + 12345) & 0x7fffffff;
          image.setPixelRgb(
            x,
            y,
            (seed >> 16) & 0xff,
            (seed >> 8) & 0xff,
            seed & 0xff,
          );
        }
      }
      return Uint8List.fromList(img.encodeJpg(image, quality: 100));
    }

    test('PDFs pass through untouched', () {
      final pdf = Uint8List.fromList(List<int>.generate(900000, (i) => i % 256));
      final out = compressForUpload(
        bytes: pdf,
        mime: 'application/pdf',
        name: 'receipt.pdf',
      );
      expect(out.bytes, pdf);
      expect(out.mime, 'application/pdf');
      expect(out.name, 'receipt.pdf');
    });

    test('small photos pass through untouched', () {
      final small = Uint8List.fromList(const <int>[1, 2, 3]);
      final out = compressForUpload(
        bytes: small,
        mime: 'image/jpeg',
        name: 'cnic.jpg',
      );
      expect(out.bytes, small);
      expect(out.mime, 'image/jpeg');
      expect(out.name, 'cnic.jpg');
    });

    test('undecodable bytes pass through untouched', () {
      final junk = Uint8List.fromList(
        List<int>.generate(900000, (i) => (i * 7) % 256),
      );
      final out = compressForUpload(
        bytes: junk,
        mime: 'image/jpeg',
        name: 'broken.jpg',
      );
      expect(out.bytes, junk);
      expect(out.name, 'broken.jpg');
    });

    test('a large photo shrinks and becomes a JPEG', () {
      final original = makeNoiseJpeg(width: 1200, height: 900);
      expect(original.lengthInBytes, greaterThan(800 * 1024));
      final out = compressForUpload(
        bytes: original,
        mime: 'image/png',
        name: 'passport.png',
      );
      expect(out.bytes.lengthInBytes, lessThan(original.lengthInBytes));
      expect(out.mime, 'image/jpeg');
      expect(out.name, 'passport.jpg');
    });

    test('a large photo is resized to a 1600px long edge', () {
      final original = makeNoiseJpeg(width: 2000, height: 1500);
      expect(original.lengthInBytes, greaterThan(800 * 1024));
      final out = compressForUpload(
        bytes: original,
        mime: 'image/jpeg',
        name: 'cnic.jpg',
      );
      expect(out.bytes.lengthInBytes, lessThan(original.lengthInBytes));
      final decoded = img.decodeJpg(out.bytes)!;
      expect(decoded.width, 1600);
      expect(decoded.height, 1200);
    });

    // Audit 29, BOOKINGS-E6: a passport photo from a phone was always
    // refused in the booking's Documents, whose files hold 700 KB.
    test('with a limit the photo is made to fit it', () {
      final original = makeNoiseJpeg(width: 1200, height: 900);
      CompressedUpload under(int limit) => compressForUpload(
          bytes: original,
          mime: 'image/jpeg',
          name: 'passport.jpg',
          limit: limit);
      // The quality goes down first, and the photo keeps its size.
      final softer = under(800 * 1024);
      expect(softer.bytes.lengthInBytes, lessThanOrEqualTo(800 * 1024));
      expect(img.decodeJpg(softer.bytes)!.width, 1200);
      // One full of fine detail gets smaller as well.
      final smaller = under(600 * 1024);
      expect(smaller.bytes.lengthInBytes, lessThanOrEqualTo(600 * 1024));
      expect(img.decodeJpg(smaller.bytes)!.width, 900);
      // The public form, which sets no limit, keeps its own quality.
      final free = compressForUpload(
          bytes: original, mime: 'image/jpeg', name: 'passport.jpg');
      expect(free.bytes.lengthInBytes,
          greaterThan(softer.bytes.lengthInBytes));
      // One that fits already is not touched.
      final kept = compressForUpload(
          bytes: smaller.bytes,
          mime: smaller.mime,
          name: smaller.name,
          limit: 600 * 1024);
      expect(kept.bytes, same(smaller.bytes));
    });

    test('formatUploadSize reads like a person would say it', () {
      expect(formatUploadSize(3), '3 B');
      expect(formatUploadSize(480 * 1024), '480 KB');
      expect(formatUploadSize(1258291), '1.2 MB');
    });
  });

  group('enrolment form flow', () {
    Future<BuildContext> pumpDialog(
      WidgetTester tester, {
      required RamadanEnrolService service,
      RamadanOfferPackage? package,
    }) async {
      final initialPackage = package ?? kRamadanOfferPackages[0];
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) {
                context = c;
                return const RamadanOfferPage();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Do NOT await the dialog future — it completes only when the
      // dialog closes, which happens inside the test.
      unawaited(
        showRamadanEnrolForm(
          context,
          initialPackage: initialPackage,
          service: service,
          pickFile: fakePickFile,
        ),
      );
      await tester.pumpAndSettle();
      return context;
    }

    Future<void> fillDetailsAndAdvance(WidgetTester tester) async {
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Muhammad Ahmed');
      await tester.enterText(fields.at(1), '03211234567');
      await tester.enterText(fields.at(2), '03211234567');
      await tester.enterText(fields.at(3), 'name@example.com');
      await tapVisible(tester, find.text('Continue'));
      expect(find.text('Step 2 of 3 — Advance payment'), findsOneWidget);
    }

    testWidgets('receipt upload field present; missing receipt blocks', (
      tester,
    ) async {
      await pumpDialog(
        tester,
        service: serviceReturning(<String, dynamic>{
          'ok': true,
          'ref': 'MF-RAM-260118-1234',
        }),
      );
      await fillDetailsAndAdvance(tester);
      expect(
        find.text(
          'Pay the 40% advance to any account below. Then upload your receipt.',
        ),
        findsOneWidget,
      );
      // Bank accounts (reused widget) + receipt upload field.
      expect(find.text('Payment receipt'), findsOneWidget);
      expect(find.text('Pay by bank transfer'), findsOneWidget);
      expect(find.text('Askari Bank Limited'), findsOneWidget);
      await tapVisible(tester, find.text('Continue'));
      expect(find.textContaining('Receipt required'), findsOneWidget);
    });

    testWidgets('document fields present; full flow ends in success', (
      tester,
    ) async {
      await pumpDialog(
        tester,
        service: serviceReturning(<String, dynamic>{
          'ok': true,
          'ref': 'MF-RAM-260118-1234',
        }),
      );
      await fillDetailsAndAdvance(tester);
      await tapVisible(tester, find.text('Upload'));
      expect(find.text('receipt.jpg'), findsOneWidget);
      await tapVisible(tester, find.text('Continue'));
      expect(find.text('Step 3 of 3 — Documents'), findsOneWidget);
      expect(
        find.text(
          'Only these two for now. We will ask for anything else after we contact you.',
        ),
        findsOneWidget,
      );
      expect(find.text('CNIC / ID card'), findsOneWidget);
      expect(find.text('Passport'), findsOneWidget);
      // Two upload buttons; re-find after each tap — the first tap turns
      // that button into 'Remove', so a stale finder would miss.
      expect(find.text('Upload'), findsNWidgets(2));
      await tapVisible(tester, find.text('Upload').first);
      await tapVisible(tester, find.text('Upload').first);
      expect(find.text('cnic.jpg'), findsOneWidget);
      expect(find.text('passport.jpg'), findsOneWidget);
      await tapVisible(tester, find.text('Submit enrolment'));
      expect(find.text('Enrolment received'), findsOneWidget);
      expect(find.textContaining('MF-RAM-260118-1234'), findsOneWidget);
    });

    testWidgets('endpoint failure shows a plain error and keeps the data', (
      tester,
    ) async {
      await pumpDialog(
        tester,
        service: serviceReturning(<String, dynamic>{
          'ok': false,
          'error': 'Sheet is full',
        }),
      );
      await fillDetailsAndAdvance(tester);
      await tapVisible(tester, find.text('Upload'));
      await tapVisible(tester, find.text('Continue'));
      await tapVisible(tester, find.text('Upload').first);
      await tapVisible(tester, find.text('Upload').first);
      await tapVisible(tester, find.text('Submit enrolment'));
      expect(find.text('Sheet is full'), findsOneWidget);
      expect(find.text('Step 3 of 3 — Documents'), findsOneWidget);
    });

    // S5: a picked file shows what it is — a thumbnail, its name AND
    // its size — plus Remove. The 3-byte fake pick reads as '3 B'.
    testWidgets('S5 picked file shows thumbnail, name, size and Remove', (
      tester,
    ) async {
      await pumpDialog(
        tester,
        service: serviceReturning(<String, dynamic>{
          'ok': true,
          'ref': 'MF-RAM-260118-1234',
        }),
      );
      await fillDetailsAndAdvance(tester);
      await tapVisible(tester, find.text('Upload'));
      expect(find.text('receipt.jpg'), findsOneWidget);
      expect(find.text('3 B'), findsOneWidget);
      expect(find.text('Remove'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is Image && w.image is MemoryImage,
        ),
        findsOneWidget,
      );
    });

    // S5: while the submit is in flight the form says what it is doing
    // (not a bare bar), and the success screen offers Copy reference.
    testWidgets('S5 submit shows staged status; success offers Copy reference', (
      tester,
    ) async {
      // Clipboard has no platform side in a widget test — swallow it.
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall call) async => null,
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });
      final slowService = RamadanEnrolService(
        endpoint: 'https://example.invalid/exec',
        client: MockClient((_) async {
          await Future.delayed(const Duration(milliseconds: 300));
          return http.Response(
            jsonEncode(<String, dynamic>{
              'ok': true,
              'ref': 'MF-RAM-260118-1234',
            }),
            200,
          );
        }),
      );
      await pumpDialog(tester, service: slowService);
      await fillDetailsAndAdvance(tester);
      await tapVisible(tester, find.text('Upload'));
      await tapVisible(tester, find.text('Continue'));
      await tapVisible(tester, find.text('Upload').first);
      await tapVisible(tester, find.text('Upload').first);
      await tester.ensureVisible(find.text('Submit enrolment'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit enrolment'));
      // One frame in: the three files are prepared, the POST is in
      // flight, and the staged label says so.
      await tester.pump();
      expect(find.text('Sending your enrolment…'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Enrolment received'), findsOneWidget);
      expect(find.text('Copy reference'), findsOneWidget);
      await tapVisible(tester, find.text('Copy reference'));
      expect(find.text('Copied'), findsOneWidget);
    });
  });
}
