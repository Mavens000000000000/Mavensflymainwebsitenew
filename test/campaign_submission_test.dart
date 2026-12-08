// Three gaps and one hazard, asserted.
//
// The gaps, all live today:
//
//   1. The public hotel and transport forms write NO CRM lead.
//      `submitProcurementRequest` takes an optional `deferred` callback
//      and only the flight form passes one, so a hotel enquiry from the
//      website is invisible in Leads & CRM.
//   2. A procurement request carries no `dept` / `source` / `campaign`,
//      so the Central Leads sheet's Assigned Department column is blank
//      for every public submission ever made.
//   3. Attribution is stamped only on the CRM half; the procurement
//      request gets none, though the Saudia spec §8 asks for it.
//
// The hazard: a Meta campaign id is a 15-digit number, and the
// Gateway's PII guard reads a long digit run as a phone number and
// REFUSES THE WHOLE ROW. A request accepted from the public page then
// reaches no vendor, silently.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/marketing/attribution.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/marketing/campaign_form_spec.dart';
import 'package:mavensfly/features/marketing/campaign_submission.dart';

const metaAttribution = Attribution(
  source: 'meta-ads',
  campaign: 'ramadan-umrah',
  utm: {
    'utm_source': 'facebook',
    'utm_medium': 'cpc',
    'utm_campaign': '120210987654321',
  },
  clickId: 'fbclid=IwAR9xyz',
  referrerHost: 'l.facebook.com',
  landingPath: '/promo/umrah-december',
);

final hotelAnswers = {
  'city': 'Makkah',
  'checkIn': '2026-09-20',
  'checkOut': '2026-09-27',
  'rooms': '2',
  'adults': '4',
  'children': '1',
  'stars': '5-star',
  'hotelName': 'Swissotel Al Maqam',
  'mealPlan': 'Breakfast',
  'name': 'Ayesha Khan',
  'phone': '03001234567',
  'email': 'ayesha@example.com',
};

/// The day the visitor picked, read back the way the desk and the
/// Central Leads register read it: the stored text parsed, then put on
/// this computer's clock. A picked day is stored as the instant of local
/// midnight in UTC text, so on a computer east of Greenwich the text
/// itself starts with the day before. These checks compared the text,
/// passed only on a computer set to UTC, and failed on every Lahore one.
Matcher isPickedDay(String ymd) => predicate<Object?>((v) {
      final text = '$v';
      final at = DateTime.tryParse(text)?.toLocal();
      if (at == null || !text.endsWith('Z')) return false;
      String two(int n) => n.toString().padLeft(2, '0');
      return '${at.year}-${two(at.month)}-${two(at.day)}' == ymd &&
          at.hour == 0 &&
          at.minute == 0;
    }, 'local midnight of $ymd, stored as UTC text');

void main() {
  group('the CRM half is not optional any more', () {
    test('a HOTEL submission produces CRM lead fields', () {
      final s = composeMarketingSubmission(
          spec: kHotelForm, answers: hotelAnswers);
      expect(s.leadService, 'Hotel Booking');
      // Name and phone are the caller's own controllers — the composer
      // no longer restates them into a map nobody read. What it owes
      // the CRM half is the routing and the answers.
      expect(s.formAnswers['Preferred hotel (optional)'],
          'Swissotel Al Maqam');
    });

    test('and it routes to the Hotels desk, not to triage', () {
      final s = composeMarketingSubmission(
          spec: kHotelForm, answers: hotelAnswers);
      expect(s.leadDept, Department.hotels.id);
      // Both halves, from one value — they used to be computed twice.
      expect(s.requestFields['dept'], Department.hotels.id);
    });

    test('the same is true for air tickets and Umrah', () {
      expect(
          composeMarketingSubmission(
              spec: kAirTicketForm,
              answers: {'name': 'A', 'phone': '1'}).leadDept,
          Department.ticketing.id);
      expect(
          composeMarketingSubmission(
              spec: kUmrahForm,
              answers: {'name': 'A', 'phone': '1'}).leadDept,
          Department.umrah.id);
    });
  });

  group('the procurement request finally carries its routing', () {
    final s = composeMarketingSubmission(
        spec: kHotelForm,
        answers: hotelAnswers,
        campaignSlug: 'makkah-deals',
        campaignName: 'Makkah Hotel Deals');

    test('dept — the field the Central Leads sheet reads and never got',
        () {
      expect(s.requestFields['dept'], Department.hotels.id);
    });

    test('source and campaign', () {
      // 'campaign', not 'website'. A visitor who lands on one of our own
      // /promo/ pages with no ad tags — a WhatsApp forward, which is most
      // of this market — is still a campaign lead. Filing them as
      // "website" made them indistinguishable from an organic
      // contact-form lead and understated every campaign's conversions.
      expect(s.requestFields['source'], 'campaign');
      expect(s.requestFields['campaign'], 'Makkah Hotel Deals');
    });

    test('campaignId — the key the backend forks vendor routing on', () {
      expect(s.requestFields['campaignId'], 'makkah-deals');
    });

    test('and no campaignId key at all when there is no campaign', () {
      final plain = composeMarketingSubmission(
          spec: kHotelForm, answers: hotelAnswers);
      expect(plain.requestFields.containsKey('campaignId'), isFalse,
          reason: 'an empty campaignId would route to zero vendors by '
              'design — better to omit it');
    });
  });

  group('attribution reaches BOTH halves', () {
    final s = composeMarketingSubmission(
        spec: kUmrahForm,
        answers: {'name': 'A', 'phone': '1', 'packageTier': 'Premium'},
        campaignSlug: 'umrah-december',
        campaignName: 'Umrah December',
        attribution: metaAttribution);

    test('the CRM lead carries the utm map', () {
      final attr = s.attributionMap;
      expect((attr['utm'] as Map)['utm_source'], 'facebook');
      expect(attr['clickId'], 'fbclid=IwAR9xyz');
      expect(attr['landingPath'], '/promo/umrah-december');
    });

    test('and so does the PROCUREMENT REQUEST — the half that never '
        'had it', () {
      final attr = s.requestFields['attribution'] as Map<String, dynamic>;
      expect((attr['utm'] as Map)['utm_campaign'], '120210987654321');
      expect(attr['referrerHost'], 'l.facebook.com');
    });

    test('source comes from the ad click, not a hardcoded literal', () {
      expect(s.requestFields['source'], 'meta-ads');
      expect(s.leadSource, 'meta-ads');
    });

    test('with no attribution, source falls back to website and the '
        'key is omitted', () {
      final plain = composeMarketingSubmission(
          spec: kUmrahForm, answers: {'name': 'A', 'phone': '1'});
      expect(plain.requestFields['source'], 'website');
      expect(plain.requestFields.containsKey('attribution'), isFalse);
      expect(plain.attributionMap, isEmpty);
    });
  });

  group('the answers are keyed for BOTH readers', () {
    // The defect: one map, keyed by the human label. `vendor-row.js`
    // builds a supplier's requirements by field KEY — pick(d, "roomType")
    // — so a map keyed "Room type" resolved to nothing and the vendor
    // got a row with half the question missing. And it reported SUCCESS,
    // because `emptyRequirementPayload` only sees an entirely empty
    // payload and adults/children/dates are top-level and populated.
    final s = composeMarketingSubmission(
        spec: kHotelForm,
        answers: hotelAnswers,
        campaignName: 'Makkah Hotel Deals');
    final details = s.requestFields['details'] as Map<String, String>;

    test('details is keyed by FIELD KEY, which is what the vendor row '
        'builders look up', () {
      expect(details['roomType'], isNull,
          reason: 'roomType is not in these answers');
      expect(details['stars'], '5-star');
      expect(details['mealPlan'], 'Breakfast');
      expect(details['hotelName'], 'Swissotel Al Maqam');
      // And NOT by label — the whole point.
      expect(details.containsKey('Hotel category'), isFalse);
      expect(details.containsKey('Preferred hotel (optional)'), isFalse);
    });

    test('every key in details is a real FormFieldSpec key', () {
      // Generic, so the next field added cannot be keyed by its label
      // and quietly hollow the row again.
      final keys = {for (final f in kHotelForm.fields) f.key};
      for (final k in details.keys) {
        expect(keys, contains(k), reason: '"$k" is not a field key');
      }
    });

    test('formAnswers is keyed by the QUESTION, which is what a person '
        'reads', () {
      expect(s.formAnswers['Hotel category'], '5-star');
      expect(s.formAnswers['Preferred hotel (optional)'],
          'Swissotel Al Maqam');
      expect(s.formAnswers['Meals'], 'Breakfast');
    });

    test('the campaign NAME rides on formAnswers, not on details', () {
      // central-leads.js flattens formAnswers into Requirements, so the
      // register reads exactly as it did when details carried the label.
      expect(s.formAnswers['Campaign'], 'Makkah Hotel Deals');
      expect(details.containsKey('Campaign'), isFalse);
    });

    test('both maps hold the same answers — one source, two keyings', () {
      expect(details.length, s.formAnswers.length - 1,
          reason: 'formAnswers additionally carries Campaign');
      expect(details.values.toSet(),
          s.formAnswers.values.toSet().difference({'Makkah Hotel Deals'}));
    });

    test('neither map carries a contact field', () {
      // `spec.fields` excludes them by construction; `allFields` would
      // not. Pinned so a future edit to either cannot leak one.
      for (final m in [details, s.formAnswers]) {
        final joined = '${m.keys.join(" ")} ${m.values.join(" ")}';
        expect(joined.contains('Ayesha'), isFalse);
        expect(joined.contains('03001234567'), isFalse);
        expect(joined.contains('@example.com'), isFalse);
      }
    });
  });

  group('a Meta id must never reach a vendor sheet', () {
    test('a 15-digit campaign id is recognised', () {
      expect(looksLikeAdPlatformId('120210987654321'), isTrue);
      expect(looksLikeAdPlatformId('23851234567890123'), isTrue);
    });

    test('a real answer is not', () {
      // False positives cost one cell of vendor context; false
      // negatives cost the whole request. But these must survive.
      expect(looksLikeAdPlatformId('Makkah'), isFalse);
      expect(looksLikeAdPlatformId('5-star'), isFalse);
      expect(looksLikeAdPlatformId('2026-09-20'), isFalse);
      expect(looksLikeAdPlatformId('Swissotel Al Maqam'), isFalse);
      expect(looksLikeAdPlatformId('2'), isFalse);
      expect(looksLikeAdPlatformId('30kg'), isFalse);
    });

    test('a date RANGE survives, though it has many digits', () {
      expect(looksLikeAdPlatformId('2026-09-01 to 2026-09-15'), isFalse);
    });

    test('vendorSafe strips the id and keeps everything else', () {
      final safe = vendorSafe({
        'Destination': 'Makkah',
        'Campaign': 'Makkah Hotel Deals',
        'Ad id': '120210987654321',
      });
      expect(safe.containsKey('Ad id'), isFalse);
      expect(safe['Destination'], 'Makkah');
      expect(safe['Campaign'], 'Makkah Hotel Deals');
    });

    test('the vendor-facing map carries the campaign NAME, never an '
        'id, and no attribution at all', () {
      final s = composeMarketingSubmission(
          spec: kHotelForm,
          answers: hotelAnswers,
          campaignSlug: 'makkah-deals',
          campaignName: 'Makkah Hotel Deals',
          attribution: metaAttribution);
      // The name reaches the sheet's Campaign column from the top-level
      // field — `vendor-row.js` reads `req.campaign || req.campaignId`,
      // so the slug is only ever the fallback.
      expect(s.requestFields['campaign'], 'Makkah Hotel Deals');
      final details = s.requestFields['details'] as Map<String, String>;
      final joined = details.values.join(' ');
      expect(joined.contains('120210987654321'), isFalse,
          reason: 'this single value would make the Gateway refuse the '
              'entire row and the request would reach nobody');
      expect(joined.contains('fbclid'), isFalse);
      expect(joined.contains('facebook'), isFalse);
      // The slug must not reach a vendor either — it is an address.
      expect(joined.contains('makkah-deals'), isFalse);
    });

    test('and no contact detail either', () {
      final s = composeMarketingSubmission(
          spec: kHotelForm, answers: hotelAnswers);
      final details = s.requestFields['details'] as Map<String, String>;
      final joined = details.values.join(' ');
      expect(joined.contains('Ayesha'), isFalse);
      expect(joined.contains('03001234567'), isFalse);
      expect(joined.contains('ayesha@example.com'), isFalse);
    });
  });

  group('typed fields, so the desk summary reads correctly', () {
    test('a hotel submission types its dates, rooms and pax', () {
      final s = composeMarketingSubmission(
          spec: kHotelForm, answers: hotelAnswers);
      expect(s.requestFields['checkIn'], isPickedDay('2026-09-20'));
      expect(s.requestFields['checkOut'], isPickedDay('2026-09-27'));
      expect(s.requestFields['rooms'], 2);
      expect(s.requestFields['adults'], 4);
    });

    test('a flight submission types its departure, and never rooms', () {
      final s = composeMarketingSubmission(spec: kAirTicketForm, answers: {
        'from': 'Lahore', 'to': 'Jeddah', 'departDate': '2026-09-15',
        'adults': '3', 'name': 'A', 'phone': '1',
      });
      expect(s.requestFields['checkIn'], isPickedDay('2026-09-15'));
      expect(s.requestFields.containsKey('rooms'), isFalse,
          reason: 'the bug on MF-REQ-20260817-9526 — a flight with '
              'rooms on it');
    });

    test('a blank field is ABSENT, never a default', () {
      // hasCheckIn / hasRooms / hasPax are derived from presence. A
      // default here is what printed "1 Jan" and "1 rooms" on requests
      // that had neither.
      final s = composeMarketingSubmission(spec: kAirTicketForm, answers: {
        'from': 'Lahore', 'to': 'Jeddah', 'name': 'A', 'phone': '1',
      });
      expect(s.requestFields.containsKey('checkIn'), isFalse);
      expect(s.requestFields.containsKey('checkOut'), isFalse);
      expect(s.requestFields.containsKey('adults'), isFalse);
    });

    test('an unparseable date is dropped rather than stored as text', () {
      final s = composeMarketingSubmission(spec: kHotelForm, answers: {
        ...hotelAnswers, 'checkIn': '20 Sept',
      });
      expect(s.requestFields.containsKey('checkIn'), isFalse);
    });
  });

  group('the summary speaks the service', () {
    test('hotel', () {
      expect(
          composeMarketingSubmission(
                  spec: kHotelForm, answers: hotelAnswers)
              .summary,
          'Makkah · Swissotel Al Maqam · 2 rooms · 5 pax');
    });

    test('flight — pax, never rooms', () {
      final s = composeMarketingSubmission(spec: kAirTicketForm, answers: {
        'from': 'Lahore', 'to': 'Jeddah', 'cabin': 'Economy',
        'adults': '3', 'name': 'A', 'phone': '1',
      });
      expect(s.summary, 'Lahore › Jeddah · Economy · 3 pax');
      expect(s.summary.contains('room'), isFalse);
    });

    test('umrah', () {
      final s = composeMarketingSubmission(spec: kUmrahForm, answers: {
        'packageTier': 'Premium', 'makkahNights': '7',
        'madinahNights': '5', 'adults': '2', 'name': 'A', 'phone': '1',
      });
      expect(s.summary, 'Premium · 7N Makkah · 5N Madinah · 2 pax');
    });

    test('an empty form still says something', () {
      expect(
          composeMarketingSubmission(spec: kHotelForm, answers: const {})
              .summary,
          'Hotel Booking');
    });
  });

  group('no service is left to the defaults', () {
    // HotelRequest defaults 2 adults, 1 room and 1 Jan 2000 for both
    // dates; the composer must write what the form asked for every
    // service, or the desk and the Central Leads register print those
    // defaults as facts.
    test('a visa lead carries its applicant count and travel date', () {
      final c = composeMarketingSubmission(
        spec: kVisaForm,
        answers: const {'name': 'A', 'phone': '03001234567',
          'country': 'UAE', 'pax': '6', 'travelDate': '2026-10-01'},
        campaignSlug: 'uae-visa', campaignName: 'UAE Visa',
        attribution: const Attribution(),
      );
      expect(c.requestFields['adults'], 6);
      expect(c.requestFields['checkIn'], isPickedDay('2026-10-01'));
      expect(c.requestFields.containsKey('checkOut'), isFalse);
      expect(c.requestFields.containsKey('rooms'), isFalse);
    });

    test('a group-ticket block carries its seats and both dates', () {
      final c = composeMarketingSubmission(
        spec: kGroupTicketForm,
        answers: const {'name': 'A', 'phone': '03001234567',
          'seatsNeeded': '40', 'travelDate': '2026-12-01',
          'returnDate': '2026-12-15'},
        campaignSlug: 'group', campaignName: 'Group',
        attribution: const Attribution(),
      );
      expect(c.requestFields['adults'], 40);
      expect(c.requestFields['checkOut'], isPickedDay('2026-12-15'));
    });
  });

  group('a tagless arrival on a campaign page is still a campaign lead', () {
    test('the slug names the source when attribution has nothing', () {
      final c = composeMarketingSubmission(
        spec: kVisaForm,
        answers: const {'name': 'A', 'phone': '03001234567'},
        campaignSlug: 'uae-visa', campaignName: 'UAE Visa',
        attribution: const Attribution(),
      );
      expect(c.leadSource, 'campaign');
      expect(c.requestFields['source'], 'campaign');
    });

    test('a real first touch still wins', () {
      final c = composeMarketingSubmission(
        spec: kVisaForm,
        answers: const {'name': 'A', 'phone': '03001234567'},
        campaignSlug: 'uae-visa', campaignName: 'UAE Visa',
        attribution: metaAttribution,
      );
      expect(c.leadSource, 'meta-ads');
    });

    test('no campaign and no tags is the plain website', () {
      final c = composeMarketingSubmission(
        spec: kVisaForm,
        answers: const {'name': 'A', 'phone': '03001234567'},
        campaignSlug: '', campaignName: '',
        attribution: const Attribution(),
      );
      expect(c.leadSource, 'website');
    });
  });
}
