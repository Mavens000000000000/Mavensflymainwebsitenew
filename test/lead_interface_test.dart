import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/lead_desk.dart';
import 'package:mavensfly/data/lead_desk_models.dart';
import 'package:mavensfly/data/lead_fields.dart';
import 'package:mavensfly/data/lead_rules.dart';
import 'package:mavensfly/data/lead_words.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/leads/away_sheet.dart';
import 'package:mavensfly/features/admin/leads/give_window.dart';
import 'package:mavensfly/features/admin/leads/lead_ask.dart';
import 'package:mavensfly/features/admin/leads/lead_rights.dart';
import 'package:mavensfly/features/admin/leads/open_lead.dart';
import 'package:mavensfly/features/admin/leads/team_page.dart';

const _ayesha = StaffMember(
  email: 'ayesha@example.test',
  name: 'Ayesha Khan',
  department: Department.sales,
);
const _nida = StaffMember(
  email: 'nida@example.test',
  name: 'Nida Akram',
  department: Department.hr,
);
const _boss = StaffMember(
  email: 'boss@example.test',
  name: 'Company Owner',
  department: Department.superAdmin,
);

Lead _lead(Map<String, dynamic> raw) => Lead(
  id: 'a',
  kind: LeadKind.inquiry,
  name: 'Bilal Aslam',
  phone: '0300 1112223',
  summary: '',
  dept: 'sales',
  status: LeadStatus.byId('new'),
  raw: raw,
);

class _Desk extends HttpLeadDeskApi {
  const _Desk();
  @override
  Future<LeadDesk> desk() async =>
      LeadDesk(const {'at': '2026-12-28T09:05:00Z'});
}

void main() {
  test('who may read and change a lead', () {
    final free = _lead({'handledBy': ''});
    final hers = _lead({'handledBy': 'ayesha@example.test'});
    final his = _lead({'handledBy': 'omar@example.test'});
    expect(mayWork(_ayesha, hers), isTrue);
    expect(
      mayRead(_ayesha, free),
      isFalse,
      reason: 'the number of a free lead',
    );
    expect(mayWork(_ayesha, his), isFalse);
    expect(mayWork(_nida, free), isFalse);
    expect(mayWork(_boss, his), isTrue);
    expect(mayRead(_boss, free), isTrue);
    expect(mayDelete(_ayesha), isFalse);
    expect(mayDelete(_boss), isTrue);
  });

  test('what stands on a lead', () {
    final l = _lead({
      'handledBy': 'ayesha@example.test',
      'category': 'hotels',
      'callBy': '2026-12-28T06:00:00.000Z',
      'passAt': '',
      'lastContact': {
        'kind': 'call',
        'text': '',
        'at': '2026-12-28T05:40:00.000Z',
        'by': 'ayesha@example.test',
      },
      'knownFrom': {
        'lead': 'inquiries/x',
        'who': 'hamza@example.test',
        'name': 'Hamza',
        'at': '2026-03-04T08:00:00.000Z',
      },
    });
    expect(serviceWord(l), 'Hotel');
    expect(l.callBy, isNotNull);
    expect(l.passAt, isNull);
    expect(l.lastContact!.text, isEmpty);
    expect(l.knownFrom!.name, 'Hamza');
    expect(l.convertedTo, isNull);
    expect(l.seen, (
      collection: 'inquiries',
      id: 'a',
      seen: 'ayesha@example.test',
    ));
  });

  test(
    'without a document everything is off, and the page can be asked',
    () async {
      final c = ProviderContainer(
        overrides: [leadDeskApiProvider.overrideWithValue(const _Desk())],
      );
      addTearDown(c.dispose);
      final sub = c.listen(leadRulesProvider, (_, _) {});
      final rules = await c.read(leadRulesProvider.future);
      expect(rules.on || rules.hasLimit || rules.goesOn, isFalse);
      sub.close();
      c.read(leadAskProvider.notifier).ask(const LeadAsk(team: TeamTab.rules));
      expect(c.read(leadAskProvider)!.team, TeamTab.rules);
      c.read(leadAskProvider.notifier).done();
      expect(c.read(leadAskProvider), isNull);
      expect((await c.read(leadDeskApiProvider).desk()).waiting, isEmpty);
      expect(const LeadRules().tellWho, isEmpty);
      // The doors the three builders give each other.
      expect([
        showGiveLeads,
        showAwaySheet,
        openLead,
        TeamPage.new,
        AwayLine.new,
      ], hasLength(5));
    },
  );
}
