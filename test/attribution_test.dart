// §17 — "which ad produced this booking?"
//
// `Inquiry.source` and `Inquiry.campaign` have existed since the CRM
// shipped, and already flow to the desk, the leads grid and the Google
// Sheet. What they have never been is true: every form hard-codes
// `source: 'website'`, and the only code that ever read a UTM parameter
// concatenated it into a WhatsApp message string and threw it away.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/marketing/attribution.dart';
import 'package:mavensfly/data/models/inquiry.dart';

Attribution from(String url, {String referrer = ''}) =>
    Attribution.read(Uri.parse(url), referrer: referrer);

void main() {
  const site = 'https://mavensflytravel.com';

  group('the source vocabulary', () {
    test('a paid click id beats everything — the ad platform issued it', () {
      expect(from('$site/?gclid=abc123').source, 'google-ads');
      expect(from('$site/?fbclid=abc123').source, 'meta-ads');
      expect(from('$site/?ttclid=abc123').source, 'tiktok-ads');
      expect(from('$site/?msclkid=abc123').source, 'microsoft-ads');
      // Google's consent-mode replacements for gclid.
      expect(from('$site/?gbraid=abc').source, 'google-ads');
      expect(from('$site/?wbraid=abc').source, 'google-ads');
    });

    test('…even when whoever built the ad forgot the UTM tags, which is '
        'most of the time', () {
      final a = from('$site/umrah?fbclid=IwAR9');
      expect(a.source, 'meta-ads');
      expect(a.campaign, 'meta-ads');
      expect(a.clickId, 'fbclid=IwAR9');
    });

    test('a paid medium beats the platform\'s organic name', () {
      // utm_source=facebook&utm_medium=cpc is an ad, not a page post.
      expect(from('$site/?utm_source=facebook&utm_medium=cpc').source,
          'meta-ads');
      expect(from('$site/?utm_source=google&utm_medium=cpc').source,
          'google-ads');
      expect(from('$site/?utm_source=facebook').source, 'social-organic');
      expect(from('$site/?utm_source=google').source, 'google-organic');
    });

    test('an unknown utm_source is a referral, not a new vocabulary entry',
        () {
      // "fb", "FB Ads", "facebook" and "Meta" being four sources is how a
      // report stops being a report.
      expect(from('$site/?utm_source=some-blog').source, 'referral');
      expect(kLeadSources.contains(from('$site/?utm_source=x').source), isTrue);
    });

    test('the referrer is the weakest signal, and only its host is kept',
        () {
      final search = from('$site/tours',
          referrer: 'https://www.google.com/search?q=umrah+package+lahore');
      expect(search.source, 'google-organic');
      // A referrer PATH can carry the search terms somebody typed.
      expect(search.referrerHost, 'www.google.com');
      expect(search.toMap().toString(), isNot(contains('umrah+package')));

      expect(from('$site/', referrer: 'https://blog.example.com/post').source,
          'referral');
    });

    test('our own pages are not a referral', () {
      expect(from('$site/tours', referrer: '$site/').referrerHost, '');
      expect(from('$site/tours', referrer: '$site/').source, 'website');
    });

    test('an untagged arrival is honestly empty', () {
      final a = from('$site/umrah');
      expect(a.source, 'website');
      expect(a.isEmpty, isTrue);
    });

    test('landing on our own campaign page still says something', () {
      // Whoever shared the link shared THAT page.
      final a = from('$site/promo/saudi-promo-tickets');
      expect(a.source, 'campaign');
      expect(a.campaign, 'saudi-promo-tickets');
      expect(a.isEmpty, isTrue,
          reason: 'no tags means nothing to overwrite a real click with');
    });

    test('every utm parameter is kept for the report, not just campaign',
        () {
      final a = from('$site/?utm_source=google&utm_medium=cpc'
          '&utm_campaign=umrah-mar&utm_content=carousel-2&utm_term=umrah');
      expect(a.campaign, 'umrah-mar');
      expect(a.utm['utm_content'], 'carousel-2');
      expect(a.utm['utm_term'], 'umrah');
      expect(a.landingPath, '/');
    });

    test('a blank parameter is not a value', () {
      expect(from('$site/?utm_source=&utm_campaign=').utm, isEmpty);
      expect(from('$site/?gclid=').clickId, '');
    });

    test('survives a round trip through Firestore', () {
      final a = from('$site/x?utm_source=google&utm_medium=cpc'
          '&utm_campaign=c', referrer: 'https://t.co/abc');
      final b = Attribution.fromMap(a.toMap());
      expect(b.source, a.source);
      expect(b.campaign, a.campaign);
      expect(b.utm, a.utm);
      expect(b.referrerHost, a.referrerHost);
      expect(b.landingPath, a.landingPath);
    });
  });

  group('stamping a lead', () {
    Inquiry lead({String source = 'website', String campaign = ''}) => Inquiry(
          name: 'Ayesha Ali',
          phone: '+92 300 1112222',
          message: 'Umrah for four in March',
          source: source,
          campaign: campaign,
        );

    test('an untouched form gets the attribution it never set', () {
      final a = from('$site/?utm_source=google&utm_medium=cpc'
          '&utm_campaign=umrah-mar');
      final out = withAttribution(lead(), a);
      expect(out.source, 'google-ads');
      expect(out.campaign, 'umrah-mar');
      expect(out.attribution['utm'], containsPair('utm_medium', 'cpc'));
      expect(out.toMap()['source'], 'google-ads');
    });

    test('a caller that already knows wins', () {
      final a = from('$site/?gclid=abc');
      // A staff member typing a walk-in must not be relabelled
      // "google-ads" because that browser once clicked an ad.
      expect(withAttribution(lead(source: 'walk-in'), a).source, 'walk-in');
      // The campaign landing page names its own campaign.
      expect(withAttribution(lead(campaign: 'saudi-promo'), a).campaign,
          'saudi-promo');
    });

    test('an organic visit changes nothing', () {
      final out = withAttribution(lead(), from('$site/umrah'));
      expect(out.source, 'website');
      expect(out.campaign, '');
      expect(out.attribution, isEmpty);
      expect(out.toMap().containsKey('attribution'), isFalse,
          reason: 'an empty map is not worth a field on every lead');
    });

    test('but the EVIDENCE is attached anyway — this is the one that '
        'lost every paid lead', () {
      // The guard above used to return the lead whole, attribution and
      // all. Every campaign submission sets BOTH a campaign and a
      // non-website source, so both clauses fired together and the raw
      // arrival was discarded for precisely the leads that cost money.
      // `Lead.attribution` and the panel built to render it were empty
      // on the only leads that had any.
      final a = from('$site/?utm_source=facebook&utm_medium=cpc'
          '&utm_campaign=120210987654321&fbclid=IwAR9xyz');
      final out = withAttribution(
          lead(source: 'campaign', campaign: 'Saudia Promo 2026'), a);
      // Labels: still the caller's.
      expect(out.source, 'campaign');
      expect(out.campaign, 'Saudia Promo 2026');
      // Evidence: now present.
      expect(out.attribution['utm'], containsPair('utm_source', 'facebook'));
      expect(out.attribution['clickId'], contains('IwAR9xyz'));
      expect(out.toMap()['attribution'], isNotNull);
    });

    test('an attribution the caller supplied itself is never overwritten',
        () {
      final mine = <String, dynamic>{'utm': {'utm_source': 'mine'}};
      final out = withAttribution(
          Inquiry(
            name: 'A', phone: '1', message: 'm',
            source: 'campaign', campaign: 'c', attribution: mine,
          ),
          from('$site/?utm_source=facebook'));
      expect((out.attribution['utm'] as Map)['utm_source'], 'mine');
    });

    test('the routing key and the answers survive the stamp', () {
      // Both were added for campaign leads; dropping either here would
      // put the lead back in the wrong queue with a blank detail view.
      final out = withAttribution(
          Inquiry(
            name: 'A', phone: '1', message: 'm',
            campaignId: 'saudi-promo-tickets',
            formAnswers: const {'Cabin': 'Economy'},
          ),
          from('$site/?gclid=abc'));
      expect(out.campaignId, 'saudi-promo-tickets');
      expect(out.formAnswers['Cabin'], 'Economy');
      expect(out.toMap()['campaignId'], 'saudi-promo-tickets');
      expect(out.toMap()['formAnswers'], containsPair('Cabin', 'Economy'));
    });

    test('and neither key exists on an organic lead', () {
      final m = Inquiry(name: 'A', phone: '1', message: 'm').toMap();
      expect(m.containsKey('campaignId'), isFalse);
      expect(m.containsKey('formAnswers'), isFalse);
    });

    test('the reference the customer was shown is preserved, not '
        're-minted', () {
      final original = lead();
      final out = withAttribution(original, from('$site/?gclid=abc'));
      expect(out.requestRef, original.requestRef);
      expect(out.requestRef, isNotEmpty);
    });

    test('nothing else about the lead moves', () {
      final original = Inquiry(
        name: 'Ayesha Ali', phone: '+92 300 1112222', message: 'Umrah',
        email: 'a@example.com', city: 'Lahore', service: 'Umrah 15-day',
        packageId: 'pkg-1', packageTitle: 'Umrah Executive', dept: 'umrah',
      );
      final out = withAttribution(original, from('$site/?gclid=abc'));
      expect(out.name, original.name);
      expect(out.phone, original.phone);
      expect(out.email, original.email);
      expect(out.city, original.city);
      expect(out.service, original.service);
      expect(out.packageId, original.packageId);
      expect(out.packageTitle, original.packageTitle);
      expect(out.dept, original.dept);
    });
  });

  group('first touch, not last', () {
    setUp(resetAttributionCacheForTest);

    test('a Meta ad click keeps the credit when the customer comes back '
        'through a brand search two days later', () {
      final first = captureAttribution(Uri.parse('$site/?fbclid=abc'));
      expect(first.source, 'meta-ads');
      final second = captureAttribution(Uri.parse('$site/'),
          referrer: 'https://www.google.com/search?q=mavensfly');
      // Last touch would credit Google for a lead the ad bought.
      expect(second.source, 'meta-ads');
      expect(currentAttribution().source, 'meta-ads');
    });

    test('an organic arrival never overwrites a real one', () {
      captureAttribution(Uri.parse('$site/?utm_source=google&utm_medium=cpc'
          '&utm_campaign=umrah-mar'));
      captureAttribution(Uri.parse('$site/tours'));
      expect(currentAttribution().campaign, 'umrah-mar');
    });

    test('an unattributed session reads as the plain default every form '
        'already claimed', () {
      expect(currentAttribution().source, 'website');
      expect(currentAttribution().isEmpty, isTrue);
    });
  });
}
