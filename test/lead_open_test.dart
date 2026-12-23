// A lead opens, whatever its record looks like (owner, 23 Dec 2026: "a lead
// has just landed, I clicked it, and the screen went completely blank").
//
// The website stores the moment of a visitor's first click as a number; the
// lead's window asked for text, threw while it was built, and a grey sheet
// covered the whole console. The records here are the ones the website's own
// forms write (MavensflyHTML, assets/js/mf-enquiry.js, mf-plan.js and
// mf-attribution.js), with made-up people.
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/marketing/attribution_labels.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/data/lead_ownership.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_leads.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

import 'support/console_look.dart';

/// 22 Dec 2026, 14:20:05 in Lahore, as `Date.now()` gives it.
const _firstClick = 1797931205000;

Map<String, dynamic> _website(
  String service,
  Map<String, dynamic> answers, {
  String page = '/hotels/',
  Map<String, dynamic> also = const {},
}) => {
  'requestRef': 'MF-REQ-20261223-0007',
  'source': 'google-ads',
  'campaign': 'Umrah December',
  'name': '03001112223',
  'phone': '03001112223',
  'email': null,
  'city': '',
  'service': service,
  'message': 'Hotel in Makkah, 4 star, 12 Jan 2027, 5 nights.',
  'formAnswers': answers,
  'packageId': null,
  'packageTitle': null,
  'handled': false,
  'dept': 'sales',
  'status': 'new',
  'paymentStatus': 'pending',
  'docsStatus': 'pending',
  'createdAt': '2026-12-23T22:55:10.412Z',
  'attribution': {
    'utm': {'utm_source': 'google', 'utm_campaign': 'Umrah December'},
    'clickId': 'Cj0KCQiA-made-up',
    'referrerHost': 'www.google.com',
    'landingPath': page,
    'at': _firstClick,
  },
  'campaignId': '',
  ...also,
};

final _forms = <String, Map<String, dynamic>>{
  'hotel form': _website('hotels', {
    'city': 'Makkah',
    'band': '4 star',
    'checkIn': '2027-01-12',
    'nights': '5',
  }),
  'flight form': _website('flights', {
    'from': 'Lahore',
    'to': 'Jeddah',
    'date': '2027-01-12',
    'pax': '2',
  }, page: '/flights/'),
  'group ticket form': _website('group-tickets', {
    'route': 'Lahore to Jeddah',
    'date': '2027-01-12',
    'pax': '30',
  }, page: '/group-tickets/'),
  'transport form': _website('transport', {
    'route': 'Jeddah to Makkah',
    'vehicle': 'Hiace',
    'date': '',
    'pax': '8',
  }, page: '/transport/'),
  'contact page': _website(
    'contact',
    {'name': 'Bilal Aslam', 'message': 'Please call me.'},
    page: '/contact/',
    also: {'name': 'Bilal Aslam', 'message': 'Please call me.'},
  ),
  'trip planner': _website(
    'trip-planner',
    {
      'type': 'Umrah',
      'month': 'January',
      'duration': '10 days',
      'adults': 2,
      'children': 1,
      'origin': 'Lahore',
      'budget': null,
      'notes': '',
    },
    page: '/plan/',
    also: {'source': 'trip-planner', 'name': 'Bilal Aslam'},
  ),
  'WhatsApp button': {
    'service': 'umrah',
    'source': 'google-ads',
    'message': 'I would like a quote for Umrah.',
    'channel': 'whatsapp',
    'intentOnly': true,
    'handled': false,
    'createdAt': '2026-12-23T22:55:10.412Z',
    'attribution': {
      'utm': <String, dynamic>{},
      'clickId': '',
      'referrerHost': '',
      'landingPath': '/umrah/',
      'at': _firstClick,
    },
  },
};

String _t(Object? v) => v is String ? v : '';

/// As the console's provider reads an enquiry from the database.
Lead _lead(Map<String, dynamic> m) => Lead(
  id: 'L1',
  kind: LeadKind.inquiry,
  name: _t(m['name']),
  phone: _t(m['phone']),
  summary: _t(m['message']),
  dept: m['dept'] is String ? m['dept'] as String : 'sales',
  status: LeadStatus.byId(_t(m['status']).isEmpty ? 'new' : _t(m['status'])),
  createdAt: DateTime.tryParse(_t(m['createdAt']))?.toLocal(),
  raw: m,
);

const _ceo = StaffMember(
  email: 'ceo@example.test',
  name: 'Company Owner',
  department: Department.superAdmin,
);

Future<void> _open(
  WidgetTester t,
  Widget home,
  List<Lead> leads, {
  Size size = const Size(1366, 900),
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
        staffListProvider.overrideWith((ref) => Stream.value(const [_ceo])),
        leadsProvider.overrideWith((ref) => AsyncValue.data(leads)),
        leadNotesProvider.overrideWith(
          (ref, key) => Stream.value(const <LeadNote>[]),
        ),
      ],
      child: MaterialApp(
        scaffoldMessengerKey: rootMessengerKey,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        builder: consoleLookBuilder,
        home: Scaffold(body: home),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// All the words of the lead's window.
String _words(WidgetTester t) => t
    .widgetList<Widget>(
      find.descendant(
        of: find.byType(LeadDetailDialog),
        matching: find.byWidgetPredicate(
          (w) => w is Text || w is SelectableText,
        ),
      ),
    )
    .map((w) => w is Text ? w.data ?? '' : (w as SelectableText).data ?? '')
    .join(' | ');

void main() {
  test('where a lead came from: the first click as the website stores it', () {
    final rows = {
      for (final r in attributionRows({
        ..._forms['hotel form']!['attribution'] as Map<String, dynamic>,
        'source': 'google-ads',
      }))
        r.label: r.value,
    };
    expect(rows['First click'], '22/12/2026');
    expect(rows['Landing page'], '/hotels/');
    expect(rows['Campaign'], 'Umrah December');
    expect(rows['Referring site'], 'www.google.com');
    // As the console's own forms and an import store it.
    for (final at in [
      '2026-12-22T09:20:05.000Z',
      Timestamp.fromMillisecondsSinceEpoch(_firstClick),
      DateTime.fromMillisecondsSinceEpoch(_firstClick),
    ]) {
      expect(attributionRows({'source': 'website', 'at': at}).last, (
        label: 'First click',
        value: '22/12/2026',
      ));
    }
  });

  for (final MapEntry(key: form, value: record) in _forms.entries) {
    testWidgets('a lead of the website\'s $form opens, with all it brought', (
      t,
    ) async {
      for (final size in const [Size(1366, 900), Size(390, 844)]) {
        await _open(
          t,
          LeadDetailDialog(lead: _lead(record)),
          const [],
          size: size,
        );
        expect(t.takeException(), isNull);
        final words = _words(t);
        expect(words, contains('First click | 22/12/2026'));
        expect(words, contains('Landing page | '));
        expect(words, contains(_t(record['message'])));
        expect(words, contains('PIPELINE ACTIONS'));
        for (final a in (record['formAnswers'] as Map? ?? const {}).entries) {
          if (a.value == null || '${a.value}'.isEmpty) continue;
          expect(words, contains('${a.key} | ${a.value}'));
        }
      }
    });
  }

  testWidgets('pressed in the list, its window opens over the list', (t) async {
    await _open(t, const AdminLeadsSection(), [_lead(_forms['hotel form']!)]);
    await t.tap(find.text('hotels').first);
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    // On a laptop a press shows the lead beside the list first.
    final open = find.widgetWithText(FilledButton, 'Open');
    if (open.evaluate().isNotEmpty) {
      await t.tap(open.last);
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }
    expect(t.takeException(), isNull);
    expect(find.byType(LeadDetailDialog), findsOneWidget);
    expect(_words(t), contains('First click | 22/12/2026'));
    await t.tap(find.text('Close').last);
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(LeadDetailDialog), findsNothing);
    expect(find.text('Website Leads'), findsOneWidget);
  });

  testWidgets('no field of a lead, in whatever shape it was stored, takes its '
      'window, its preview or its row down', (t) async {
    const fields = [
      'requestRef', 'number', 'source', 'campaign', 'campaignId', 'name',
      'phone', 'whatsapp', 'email', 'city', 'service', 'message',
      'formAnswers', 'packageTitle', 'dept', 'status', 'createdAt',
      'followUpAt', 'attribution', 'assignedTo', 'handledBy', 'handledByName',
      'handledAt', 'firstClaimedAt', 'releasedAt', 'firstContactAt',
      'lastActivityAt', 'followUpsDone', 'resubmitCount', 'duplicateOf',
      'closure', 'closeReason', 'paymentStatus', 'docsStatus', 'sheetSource',
      'requirements', 'finalResult', 'valuePkr', 'totalPkr', 'wonAt',
      'receiptUrl', //
    ];
    const inside = [
      'utm',
      'clickId',
      'referrerHost',
      'landingPath',
      'at',
      'source',
      'campaign',
    ]; //
    final odd = <Object?>[
      null, 7, 2.5, true, '', const ['a', 1], const {'a': 1},
      Timestamp.fromMillisecondsSinceEpoch(_firstClick), //
    ];
    final base = _forms['hotel form']!;
    final records = <String, Map<String, dynamic>>{
      for (final f in fields)
        for (final v in odd) '$f = $v': {...base, f: v},
      for (final f in inside)
        for (final v in odd)
          'attribution.$f = $v': {
            ...base,
            'attribution': {
              ...base['attribution'] as Map<String, dynamic>,
              f: v,
            },
          },
    };
    t.view.physicalSize = const Size(1366, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final MapEntry(key: what, value: record) in records.entries) {
      final lead = _lead(record);
      expect(
        () => [
          for (final c in leadColumns(DateTime(2026, 12, 24)))
            (c.text(lead), c.sortKey?.call(lead)),
          LeadCounts([lead], DateTime(2026, 12, 24)),
          leadPerformance([lead]),
        ],
        returnsNormally,
        reason: 'the row and the counters: $what',
      );
      await t.pumpWidget(
        ProviderScope(
          key: ValueKey(what),
          overrides: [
            staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
            staffListProvider.overrideWith((ref) => Stream.value(const [_ceo])),
            leadNotesProvider.overrideWith(
              (ref, key) => Stream.value([
                LeadNote.fromMap('n', {
                  'text': record['message'],
                  'byEmail': record['email'],
                  'at': (record['attribution'] is Map
                      ? (record['attribution'] as Map)['at']
                      : null),
                  'kind': record['status'],
                }),
              ]),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.console,
            home: Scaffold(body: LeadDetailDialog(lead: lead)),
          ),
        ),
      );
      await t.pump();
      await t.pump();
      expect(t.takeException(), isNull, reason: 'the window: $what');
      expect(find.byType(ErrorWidget), findsNothing, reason: what);
      expect(find.text('PIPELINE ACTIONS'), findsOneWidget, reason: what);
    }
  });
}
