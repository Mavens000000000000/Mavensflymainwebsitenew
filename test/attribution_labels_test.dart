// Which ad produced this lead, in words the owner can act on.
//
// The whole picture has been stored on every paid-click lead since
// attribution shipped — source, medium, campaign, campaign id, ad set,
// ad, click id, referring host, landing page — and the CRM showed one
// line of it: `Source: meta-ads`. The rest was in the document and on
// no screen.
//
// Showing it raw would not have been the fix. The point of these
// assertions is that the SAME KEY means different things on different
// platforms, and stating one of them wrongly sends someone hunting for
// an ad set that does not exist.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/marketing/attribution.dart';
import 'package:mavensfly/core/marketing/attribution_labels.dart';
import 'package:mavensfly/data/models/cms_models.dart';

Map<String, String> rowsOf(Map<String, dynamic> m) => {
      for (final r in attributionRows(m)) r.label: r.value,
    };

const metaLead = {
  'source': 'meta-ads',
  'campaign': 'Ramadan Umrah 2027',
  'utm': {
    'utm_source': 'instagram',
    'utm_medium': 'paid_social',
    'utm_campaign': 'Ramadan Umrah 2027',
    'utm_id': '120210987654321',
    'utm_term': '30-45 Lahore lookalike',
    'utm_content': 'Carousel B — Kaaba night',
  },
  'clickId': 'fbclid=IwAR9xyz',
  'referrerHost': 'l.facebook.com',
  'landingPath': '/promo/umrah-december',
  'at': '2026-08-14T09:30:00Z',
};

void main() {
  group('the same key, named the way the platform names it', () {
    test('on META, utm_term is the AD SET and utm_content is the AD',
        () {
      final r = rowsOf(metaLead);
      expect(r['Ad set'], '30-45 Lahore lookalike');
      expect(r['Ad'], 'Carousel B — Kaaba night');
      expect(r.containsKey('Keyword'), isFalse);
    });

    test('on GOOGLE, the same field is the KEYWORD', () {
      // Not cosmetic: labelling a Google keyword "Ad set" tells someone
      // to look for an ad set that does not exist.
      final r = rowsOf({
        'source': 'google-ads',
        'utm': {'utm_term': 'umrah package lahore', 'utm_content': 'v2'},
      });
      expect(r['Keyword'], 'umrah package lahore');
      expect(r['Ad variant'], 'v2');
      expect(r.containsKey('Ad set'), isFalse);
    });

    test('an unknown platform gets neutral wording, never a guess', () {
      final r = rowsOf({
        'source': 'pinterest-ads',
        'utm': {'utm_term': 'something'},
      });
      expect(r['Term'], 'something');
      expect(r.containsKey('Ad set'), isFalse);
      expect(r.containsKey('Keyword'), isFalse);
    });
  });

  group('a slug is never put in front of a person', () {
    test('every source in the vocabulary has a human name', () {
      for (final s in kLeadSources) {
        final label = sourceLabel(s);
        expect(label, isNotEmpty, reason: s);
        // "Walk-in" keeps its hyphen because English does; what must
        // never survive is the raw slug itself.
        expect(label, isNot(s), reason: '$s was rendered unchanged');
        expect(label[0], label[0].toUpperCase(), reason: s);
      }
    });

    test('and one this file has not met is title-cased, not dropped',
        () {
      expect(sourceLabel('snapchat-ads'), 'Snapchat Ads');
    });

    test('the medium reads as English', () {
      expect(mediumLabel('cpc'), 'Paid click');
      expect(mediumLabel('paid_social'), 'Paid social');
      expect(mediumLabel('influencer_x'), 'Influencer x');
      expect(mediumLabel(''), '');
    });
  });

  group('a campaign ID is called an ID', () {
    test('a numeric campaign is labelled Campaign ID', () {
      // Meta ads are routinely built with {{campaign.id}} in
      // utm_campaign. Calling that "Campaign" invites someone to
      // search Ads Manager for a name that is a number.
      final r = rowsOf({
        'source': 'meta-ads',
        'utm': {'utm_campaign': '120210987654321'},
      });
      expect(r['Campaign ID'], '120210987654321');
      expect(r.containsKey('Campaign'), isFalse);
    });

    test('a named campaign keeps its own row AND its id', () {
      final r = rowsOf(metaLead);
      expect(r['Campaign'], 'Ramadan Umrah 2027');
      expect(r['Campaign ID'], '120210987654321');
    });

    test('a year in the campaign name is not mistaken for an id', () {
      final r = rowsOf({
        'source': 'meta-ads',
        'utm': {'utm_campaign': '2027'},
      });
      expect(r['Campaign'], '2027');
      expect(r.containsKey('Campaign ID'), isFalse);
    });

    test('utm_id repeating the campaign is not shown twice', () {
      final r = attributionRows({
        'source': 'meta-ads',
        'campaign': '120210987654321',
        'utm': {'utm_id': '120210987654321'},
      });
      expect(r.where((x) => x.label == 'Campaign ID').length, 1);
    });
  });

  group('the placement, only when it says something new', () {
    test('instagram on a meta-ads lead IS worth seeing', () {
      expect(rowsOf(metaLead)['Placement'], 'Instagram');
    });

    test('a utm_source that just repeats the source is not repeated',
        () {
      final r = rowsOf({
        'source': 'meta-ads',
        'utm': {'utm_source': 'meta-ads'},
      });
      expect(r.containsKey('Placement'), isFalse);
    });
  });

  group('the rest of the picture', () {
    test('landing page, referrer, click id and first-click date', () {
      final r = rowsOf(metaLead);
      expect(r['Landing page'], '/promo/umrah-december');
      expect(r['Referring site'], 'l.facebook.com');
      expect(r['Click ID'], 'fbclid=IwAR9xyz');
      expect(r['First click'], isNotNull);
    });

    test('a very long click id is truncated, not allowed to wreck the '
        'layout', () {
      final r = rowsOf({
        'source': 'google-ads',
        'clickId': 'gclid=${'x' * 200}',
      });
      expect(r['Click ID']!.length, lessThanOrEqualTo(45));
      expect(r['Click ID']!.endsWith('…'), isTrue);
    });

    test('an organic lead produces NO panel rather than a panel of '
        'dashes', () {
      expect(attributionRows(const {}), isEmpty);
    });

    test('a half-empty map only shows what it actually knows', () {
      final rows = attributionRows({'source': 'whatsapp'});
      expect(rows.length, 1);
      expect(rows.single.label, 'Came from');
      expect(rows.single.value, 'WhatsApp');
    });
  });

  group('the CRM can finally read it', () {
    test('Lead.attribution reaches the stored map', () {
      // Written on every lead since attribution shipped, with no
      // getter — so nothing in the console could render it.
      final lead = Lead(
        id: 'l1',
        kind: LeadKind.inquiry,
        name: 'A',
        phone: '1',
        summary: '',
        dept: 'ticketing',
        status: LeadStatus.fresh,
        raw: const {'attribution': metaLead},
      );
      expect(lead.attribution['source'], 'meta-ads');
      expect(attributionRows(lead.attribution), isNotEmpty);
    });

    test('a lead with no attribution reads as an empty map, not null',
        () {
      const lead = Lead(
        id: 'l1',
        kind: LeadKind.inquiry,
        name: 'A',
        phone: '1',
        summary: '',
        dept: 'ticketing',
        status: LeadStatus.fresh,
      );
      expect(lead.attribution, isEmpty);
    });

    test('the lead dialog renders the rows, not the raw keys', () {
      final src =
          File('lib/features/admin/admin_leads.dart').readAsStringSync();
      expect(src.contains('attributionRows(lead.attribution)'), isTrue);
      expect(src.contains("DetailRow('Source', sourceLabel(lead.source))"),
          isTrue,
          reason: 'the one attribution line that was already on screen '
              'was showing a slug');
      expect(src.contains("utm_term"), isFalse,
          reason: 'a raw utm key in the CRM means someone is printing '
              'the database instead of the answer');
    });
  });

  group('the summary line', () {
    test('is the two facts a list row has space for', () {
      expect(attributionSummary(metaLead),
          'Meta Ads · Ramadan Umrah 2027 · 120210987654321');
    });

    test('and is empty for an organic lead', () {
      expect(attributionSummary(const {}), '');
    });
  });
}
