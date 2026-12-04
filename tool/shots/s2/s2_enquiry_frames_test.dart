// Batch S2 pictures, enquiries: F9-F13 (G12-S12 the lead panel, G12-S16
// its inline fields, G12-S20 the campaigns list). The shared part is
// s2_common.dart.
//
// The lead panel and the campaigns list read their data and their writes
// through providers (`adminRepoProvider`, `marketingPagesProvider`), so
// this file needs no test entry point and compiles against 5b02e42 and the
// batch head alike: its before set is the base itself.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/marketing_page.dart';
import 'package:mavensfly/features/admin/admin_leads.dart';
import 'package:mavensfly/features/admin/admin_marketing.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

import '../admin/fixtures.dart' as fixtures;
import 's2_common.dart';

// ── SAMPLE data ───────────────────────────────────────────────────────

final _lead = Lead(
  id: 'sample-lead-s2',
  kind: LeadKind.inquiry,
  name: 'SAMPLE Customer 07',
  phone: fixtures.kSamplePhone,
  summary: 'SAMPLE enquiry: Umrah for four in March',
  dept: 'sales',
  status: LeadStatus.contacted,
  createdAt: fixtures.kSampleAnchor,
  raw: <String, dynamic>{
    'email': fixtures.sampleCustomerEmail(7),
    'assignedTo': fixtures.sampleStaffEmail(1),
    'source': 'website',
  },
);

/// The lead repository: records what it was given, and refuses when told.
class _LeadRepo implements AdminRepo {
  _LeadRepo(this.run, {this.refuse = false});
  final S2Run run;
  final bool refuse;

  Future<void> _write(String what) async {
    run.writes.add('$what${refuse ? ' -> refused' : ''}');
    if (refuse) throw deniedForShots();
  }

  @override
  Future<void> setLeadDept(Lead lead, String dept) =>
      _write('setLeadDept($dept)');

  @override
  Future<void> assignLead(Lead lead, String? staffEmail) =>
      _write('assignLead($staffEmail)');

  @override
  Future<void> setLeadFields(Lead lead, Map<String, Object?> fields,
          {String? logAs, bool history = true}) =>
      _write('setLeadFields($fields)');

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

List<Override> Function(S2Run) _leadWorld({bool refuse = false}) =>
    (run) => [
      ...fixtures.samplePopulatedOverrides(),
      adminRepoProvider.overrideWithValue(_LeadRepo(run, refuse: refuse)),
    ];

Widget _leads(S2Run run) => const AdminLeadsSection();

/// Opens the lead panel as the leads list does (showDialog, barrier
/// dismissible).
Future<List<String>> _openLead(WidgetTester t, S2Run run) async {
  run.guarded(() => showDialog<void>(
      context: run.host, builder: (_) => LeadDetailDialog(lead: _lead)));
  await steps(t);
  return reached(find.text('SAMPLE Customer 07'), 'the lead panel',
      <String>[]);
}

List<String> _panel() => [
  find.text('SAMPLE enquiry: Umrah for four in March').evaluate().isEmpty
      ? 'the lead panel is closed'
      : 'the lead panel is open',
];

Future<void> _chooseDept(WidgetTester t, S2Run run) async {
  await tapIn(t, run, find.text('Dept: Sales Department'));
  await tapIn(t, run, find.text('Dept: Visa Department').last);
}

List<Override> Function(S2Run) _campaignWorld(List<MarketingPage> pages) =>
    (run) => [
      marketingPagesProvider.overrideWith((ref) => Stream.value(pages)),
      campaignRoutingProvider.overrideWith((ref) => Stream.value(const {})),
    ];

Widget _campaigns(S2Run run) => const AdminMarketingSection();

/// Five SAMPLE campaigns, none archived.
final _fivePages = [
  for (final p in fixtures.sampleMarketingPages())
    if (p.status != 'archived') p,
];

// ── Frames ────────────────────────────────────────────────────────────

final _frames = <S2Frame>[
  S2Frame(
    'F9-lead-panel--dept-saved',
    'G12-S12',
    'The lead panel of SAMPLE Customer 07; Dept changed from Sales to Visa '
        'Department; the database accepts',
    section: 'Leads & CRM',
    overrides: _leadWorld(),
    body: _leads,
    flow: (t, run) async {
      final notes = await _openLead(t, run);
      if (notes.isNotEmpty) return notes;
      await _chooseDept(t, run);
      return [...notes, ..._panel()];
    },
  ),
  S2Frame(
    'F10-lead-panel--dept-refused',
    'G12-S12',
    'The same change; the database refuses (permission-denied)',
    section: 'Leads & CRM',
    overrides: _leadWorld(refuse: true),
    body: _leads,
    flow: (t, run) async {
      final notes = await _openLead(t, run);
      if (notes.isNotEmpty) return notes;
      await _chooseDept(t, run);
      return [...notes, ..._panel()];
    },
  ),
  S2Frame(
    'F11-lead-panel--deal-value-refused',
    'G12-S16',
    'The lead panel; DEAL VALUE (PKR) typed 185000 and its Save pressed; '
        'the database refuses (permission-denied)',
    section: 'Leads & CRM',
    overrides: _leadWorld(refuse: true),
    body: _leads,
    flow: (t, run) async {
      final notes = await _openLead(t, run);
      if (notes.isNotEmpty) return notes;
      await typeIn(t,
          'What this is worth if it closes — an estimate is worth more '
              'than a blank',
          '185000');
      await tapIn(t, run, find.widgetWithText(OutlinedButton, 'Save').at(1));
      return [...notes, ..._panel()];
    },
  ),
  S2Frame(
    'F11b-lead-panel--deal-value-saved',
    'G12-S16',
    'The lead panel; DEAL VALUE (PKR) typed 185000 and its Save pressed; '
        'the database accepts',
    section: 'Leads & CRM',
    overrides: _leadWorld(),
    body: _leads,
    flow: (t, run) async {
      final notes = await _openLead(t, run);
      if (notes.isNotEmpty) return notes;
      await typeIn(t,
          'What this is worth if it closes — an estimate is worth more '
              'than a blank',
          '185000');
      await tapIn(t, run, find.widgetWithText(OutlinedButton, 'Save').at(1));
      return [...notes, ..._panel()];
    },
  ),
  S2Frame(
    'F12-campaigns--filter-no-match',
    'G12-S20',
    'Marketing Pages with five SAMPLE campaigns (none archived); the '
        '"archived" filter chip pressed',
    section: 'Marketing Pages',
    overrides: _campaignWorld(_fivePages),
    body: _campaigns,
    flow: (t, run) async {
      final chip = find.widgetWithText(ChoiceChip, 'archived');
      final notes = reached(chip, 'the "archived" chip', <String>[]);
      if (notes.isNotEmpty) return notes;
      await tapIn(t, run, chip);
      return notes;
    },
  ),
  S2Frame(
    'F13-campaigns--empty-seed',
    'G12-S20',
    'Marketing Pages with no campaign at all; after set: "Create Saudi '
        'Promo campaign" pressed; before set: not pressed (at the base it '
        'writes at once)',
    section: 'Marketing Pages',
    overrides: _campaignWorld(const []),
    body: _campaigns,
    flow: (t, run) async {
      final seed = find.text('Create Saudi Promo campaign');
      final notes = reached(seed, 'the seed button', <String>[]);
      if (notes.isNotEmpty) return notes;
      if (s2Set == 'before') return ['seed not pressed (before set)'];
      await tapIn(t, run, seed);
      return [
        find.text('Create the Saudi Promo campaign?').evaluate().isEmpty
            ? 'no confirmation shown'
            : 'confirmation shown; not answered',
      ];
    },
  ),
];

void main() => runS2Frames('enquiry', _frames);
