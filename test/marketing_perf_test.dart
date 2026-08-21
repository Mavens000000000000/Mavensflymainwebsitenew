// "Forty leads came from that campaign" and "that campaign paid for
// itself" are different sentences, and only the second one is a
// decision.
//
// CRM Insights counted leads — total, today, new, working, won, lost,
// payment pending, payment received, conversion. Every column a COUNT,
// not one a rupee. Wave 6 made `source` and `campaign` true for the
// first time and added `valuePkr`; all three landed with nothing reading
// them for money.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/marketing_perf.dart';

final today0 = DateTime(2026, 8, 21);

Lead lead({
  String campaign = '',
  String source = 'website',
  LeadStatus status = LeadStatus.fresh,
  int value = 0,
  DateTime? createdAt,
  String dept = 'umrah',
  String assignedTo = '',
  String payment = 'pending',
}) =>
    Lead(
      id: 'l${value}_${campaign}_${status.name}',
      kind: LeadKind.inquiry,
      name: 'Ayesha',
      phone: '03001234567',
      summary: 'Umrah',
      dept: dept,
      status: status,
      createdAt: createdAt ?? DateTime(2026, 8, 1),
      raw: {
        'campaign': campaign,
        'source': source,
        'valuePkr': value,
        'assignedTo': assignedTo,
        'paymentStatus': payment,
      },
    );

void main() {
  group('a bucket carries money, not just a count', () {
    test('an open lead is pipeline; a won one is revenue', () {
      final p = LeadPerf()
        ..add(lead(status: LeadStatus.fresh, value: 100000), today0)
        ..add(lead(status: LeadStatus.quoted, value: 250000), today0)
        ..add(lead(status: LeadStatus.won, value: 300000), today0);
      expect(p.total, 3);
      expect(p.pipelinePkr, 350000,
          reason: 'fresh + quoted, the money that has not happened yet');
      expect(p.wonPkr, 300000, reason: 'the money that did');
    });

    test('a lost lead is neither — it gets its own line', () {
      final p = LeadPerf()
        ..add(lead(status: LeadStatus.lost, value: 2400000), today0);
      expect(p.lostPkr, 2400000);
      expect(p.pipelinePkr, 0,
          reason: 'a lost deal is not pipeline; it is gone');
      expect(p.wonPkr, 0);
    });

    test('the average won deal, and no NaN when nothing is won', () {
      final none = LeadPerf()
        ..add(lead(status: LeadStatus.fresh, value: 100000), today0);
      expect(none.avgWonPkr, 0,
          reason: 'a cell reading NaN is worse than one reading 0');
      final some = LeadPerf()
        ..add(lead(status: LeadStatus.won, value: 300000), today0)
        ..add(lead(status: LeadStatus.won, value: 100000), today0);
      expect(some.avgWonPkr, 200000);
    });

    test('a lead nobody has valued still counts', () {
      final p = LeadPerf()..add(lead(status: LeadStatus.won), today0);
      expect(p.won, 1);
      expect(p.wonPkr, 0);
      expect(p.conversion, 100);
    });

    test('the counts that were already there still work', () {
      final p = LeadPerf()
        ..add(lead(status: LeadStatus.fresh), today0)
        ..add(lead(status: LeadStatus.contacted), today0)
        ..add(lead(status: LeadStatus.quoted), today0)
        ..add(lead(status: LeadStatus.won), today0)
        ..add(lead(status: LeadStatus.lost), today0);
      expect(p.fresh, 1);
      expect(p.working, 2, reason: 'contacted and quoted');
      expect(p.pending, 3);
      expect(p.won, 1);
      expect(p.lost, 1);
      expect(p.conversion, 20);
    });

    test("today counts today's arrivals only", () {
      final p = LeadPerf()
        ..add(lead(createdAt: DateTime(2026, 8, 21, 9)), today0)
        ..add(lead(createdAt: DateTime(2026, 8, 20, 23, 59)), today0);
      expect(p.today, 1);
    });
  });

  group('campaign and source are two questions', () {
    final leads = [
      lead(source: 'facebook', campaign: 'ramadan-umrah',
          status: LeadStatus.won, value: 300000),
      lead(source: 'facebook', campaign: 'summer-visas',
          status: LeadStatus.fresh, value: 50000),
      lead(source: 'google', campaign: 'ramadan-umrah',
          status: LeadStatus.fresh, value: 90000),
      lead(source: 'walk-in'),
    ];

    test('grouping by campaign merges across sources', () {
      final g = groupLeads(leads, campaignOf, today0: today0);
      expect(g['ramadan-umrah']!.total, 2);
      expect(g['summer-visas']!.total, 1);
    });

    test('grouping by source merges across campaigns — the question '
        'the old single column could not answer at all', () {
      final g = groupLeads(leads, sourceOf, today0: today0);
      // Two campaigns, one source. Keyed on
      // `campaign.isEmpty ? source : campaign`, facebook had NO row:
      // it disappeared behind its own campaigns.
      expect(g['facebook']!.total, 2);
      expect(g['facebook']!.wonPkr, 300000);
      expect(g['facebook']!.pipelinePkr, 50000);
      expect(g['google']!.total, 1);
    });

    test('an untagged lead is filed under a label, not a blank', () {
      final g = groupLeads(leads, campaignOf, today0: today0);
      expect(g.containsKey(kNoCampaign), isTrue);
      expect(g.containsKey(''), isFalse,
          reason: 'a blank row reads as a rendering fault');
      expect(g[kNoCampaign]!.total, 1);
    });

    test('whitespace is not a campaign', () {
      final g = groupLeads([lead(campaign: '   ')], campaignOf,
          today0: today0);
      expect(g[kNoCampaign]!.total, 1);
    });

    test('a campaign is trimmed, so " x " and "x" are one row', () {
      final g = groupLeads(
          [lead(campaign: 'eid-offer'), lead(campaign: ' eid-offer ')],
          campaignOf,
          today0: today0);
      expect(g['eid-offer']!.total, 2);
    });
  });

  group('the ordering is the recommendation', () {
    test('money won ranks above volume', () {
      // Exactly the case sorting by `total` got backwards: a big bucket
      // of cheap leads on top, and the campaign that brought three
      // bookings worth two million buried underneath it.
      final leads = [
        for (var i = 0; i < 40; i++)
          lead(campaign: 'cheap-clicks', status: LeadStatus.fresh),
        for (var i = 0; i < 3; i++)
          lead(campaign: 'ramadan-umrah',
              status: LeadStatus.won, value: 700000),
      ];
      final ranked =
          rankedByValue(groupLeads(leads, campaignOf, today0: today0));
      expect(ranked.first.key, 'ramadan-umrah');
      expect(ranked.first.value.wonPkr, 2100000);
      expect(ranked.last.key, 'cheap-clicks');
      expect(ranked.last.value.total, 40);
    });

    test('with nothing won, the bigger pipeline leads', () {
      final leads = [
        lead(campaign: 'a', status: LeadStatus.quoted, value: 10000),
        lead(campaign: 'b', status: LeadStatus.quoted, value: 900000),
      ];
      final ranked =
          rankedByValue(groupLeads(leads, campaignOf, today0: today0));
      expect(ranked.first.key, 'b');
    });

    test('with no money at all, volume decides', () {
      final leads = [
        lead(campaign: 'a'),
        lead(campaign: 'b'),
        lead(campaign: 'b'),
      ];
      final ranked =
          rankedByValue(groupLeads(leads, campaignOf, today0: today0));
      expect(ranked.first.key, 'b');
    });

    test('and identical buckets keep a stable order, so the table does '
        'not look alive when nothing changed', () {
      final leads = [lead(campaign: 'zebra'), lead(campaign: 'alpha')];
      final once =
          rankedByValue(groupLeads(leads, campaignOf, today0: today0));
      final twice =
          rankedByValue(groupLeads(leads, campaignOf, today0: today0));
      expect(once.map((e) => e.key).toList(),
          twice.map((e) => e.key).toList());
      expect(once.first.key, 'alpha');
    });

    test('an empty set ranks to nothing rather than throwing', () {
      expect(rankedByValue(<String, LeadPerf>{}), isEmpty);
    });
  });
}
