// §4/§5 — the lead that was never written, the lead that lost its ad,
// and the lead that landed in someone else's queue.
//
// Three silent failures, none of which produced an error, a log line or
// a missing-data warning. Each simply meant a real enquiry from a real
// customer went somewhere nobody was looking.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/marketing/attribution.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/inquiry.dart';

Lead leadFrom(Map<String, dynamic> raw, {String dept = ''}) => Lead(
      id: 'x',
      kind: LeadKind.inquiry,
      name: '${raw['name'] ?? ''}',
      phone: '${raw['phone'] ?? ''}',
      summary: '',
      dept: dept.isEmpty
          ? (departmentForService(raw['service'] as String?) ??
                  kUnroutedDepartment)
              .id
          : dept,
      status: LeadStatus.byId('new'),
      raw: raw,
    );

void main() {
  group('a lead goes to the department that can actually serve it', () {
    test('the service decides, not the position of a string in an enum',
        () {
      expect(departmentForService('Turkey visa'), Department.visas);
      expect(departmentForService('Air Ticketing'), Department.ticketing);
      expect(departmentForService('Umrah 15-day'), Department.umrah);
      expect(departmentForService('Hotel in Makkah'), Department.hotels);
      expect(departmentForService('Airport transfer'), Department.transport);
      expect(departmentForService('Baku tour package'), Department.tours);
    });

    test('a longer key is not shadowed by a shorter one inside it', () {
      // "groupTicket" contains "ticket". Matching in map order would
      // have sent every group-fare enquiry to individual ticketing.
      expect(departmentForService('groupTicket'), Department.groupTickets);
      expect(departmentForService('Group ticket block'),
          Department.groupTickets);
      expect(departmentForService('flight ticket'), Department.ticketing);
    });

    test('Hajj is served by the Umrah team — one desk, two seasons', () {
      expect(departmentForService('Hajj 2027'), Department.umrah);
    });

    test('an unrecognisable service returns null rather than guessing', () {
      expect(departmentForService('something nobody has heard of'), isNull);
      expect(departmentForService(''), isNull);
      expect(departmentForService(null), isNull);
    });

    test('and an unrouted lead goes to the triage desk, NOT to a '
        'delivery team', () {
      // The read used to fall back to `'umrah'`, so every unlabelled
      // enquiry in the business joined one delivery team's queue because
      // that string happened to be the fallback somebody typed — and the
      // WhatsApp/phone-intent capture path never wrote a dept at all.
      expect(kUnroutedDepartment, Department.sales);
      expect(kUnroutedDepartment, isNot(Department.umrah));
    });

    test('the read reproduces the routing when the document has no dept',
        () {
      expect(leadFrom({'service': 'Turkey visa'}).dept, 'visas');
      expect(leadFrom({'service': 'Air Ticketing'}).dept, 'ticketing');
      // The case that was hurting: a phone-intent lead about a visa,
      // written with no dept, read as Umrah.
      expect(leadFrom({'service': 'visa'}).dept, isNot('umrah'));
      expect(leadFrom({}).dept, 'sales');
    });

    test('an explicit dept always wins — routing is a fallback, not an '
        'override', () {
      // A department head who reassigns a lead must not have it snap
      // back on the next read.
      expect(leadFrom({'service': 'Turkey visa'}, dept: 'umrah').dept,
          'umrah');
    });
  });

  group('the reference the customer quotes', () {
    test('is readable off the lead at last', () {
      // Written on every lead since references existed, and there was no
      // getter — so nothing rendered it, the search could not find it,
      // and both exports omitted it.
      expect(leadFrom({'requestRef': 'MF-REQ-20260821-0007'}).requestRef,
          'MF-REQ-20260821-0007');
    });

    test('and a booking\'s own key answers to the same name', () {
      expect(leadFrom({'number': 'MF-REQ-20260821-0008'}).requestRef,
          'MF-REQ-20260821-0008');
    });

    test('absent is empty, never a placeholder', () {
      expect(leadFrom({}).requestRef, '');
    });
  });

  group('what the lead is worth', () {
    test('the operator\'s estimate is the number', () {
      expect(leadFrom({'valuePkr': 450000}).valuePkr, 450000);
    });

    test('a booking\'s own total answers when nobody has typed one — '
        'that one IS known', () {
      expect(leadFrom({'totalPkr': 265000}).valuePkr, 265000);
      // …and a typed estimate still wins over it, because a person
      // looked at this deal and the total did not.
      expect(leadFrom({'totalPkr': 265000, 'valuePkr': 300000}).valuePkr,
          300000);
    });

    test('zero and nonsense both read as "nobody has said"', () {
      expect(leadFrom({}).valuePkr, 0);
      expect(leadFrom({'valuePkr': 0}).valuePkr, 0);
      expect(leadFrom({'valuePkr': -5}).valuePkr, 0);
      expect(leadFrom({'valuePkr': 'lots'}).valuePkr, 0);
    });

    test('a double is kept rather than throwing', () {
      expect(leadFrom({'valuePkr': 450000.4}).valuePkr, 450000.4);
    });
  });

  group('a campaign lead keeps its identity through the write', () {
    // The flight form passed requestRef/name/phone/email/city/service/
    // dept/message to the CRM and NEITHER campaign NOR source — so a
    // Saudi-Promo enquiry appeared in Leads & CRM as source "website"
    // with a blank campaign, and the campaign filter could never find
    // it. The fix is at the WRITE; a read-side guess is only ever a
    // guess.
    Inquiry promoLead() => Inquiry(
          name: 'Ayesha Ali',
          phone: '+92 300 1112222',
          message: 'Two seats, March',
          service: 'Air Ticketing',
          dept: 'ticketing',
          campaign: 'Saudi Promo 2026',
          source: 'campaign',
        );

    test('the campaign reaches the CRM document', () {
      expect(promoLead().toMap()['campaign'], 'Saudi Promo 2026');
      expect(promoLead().toMap()['source'], 'campaign');
    });

    test('and first-touch attribution does not overwrite what the form '
        'already knew', () {
      // Wave 6 stamps attribution onto leads that left source/campaign
      // at their defaults. A form that named its own campaign is not a
      // default.
      final fromAnAd = Attribution.read(
          Uri.parse('https://mavensflytravel.com/?gclid=abc'));
      final out = withAttribution(promoLead(), fromAnAd);
      expect(out.campaign, 'Saudi Promo 2026');
      expect(out.source, 'campaign');
    });

    test('while an ordinary form still receives it', () {
      final plain = Inquiry(
          name: 'A', phone: '+92 300 1112222', message: 'Umrah');
      final fromAnAd = Attribution.read(Uri.parse(
          'https://mavensflytravel.com/?utm_source=google&utm_medium=cpc'
          '&utm_campaign=umrah-mar'));
      final out = withAttribution(plain, fromAnAd);
      expect(out.source, 'google-ads');
      expect(out.campaign, 'umrah-mar');
    });
  });
}
