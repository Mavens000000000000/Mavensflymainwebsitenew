/// Console redesign batch S2 — enquiry safety repairs (PLAN §6.2, the S2
/// rows; PLAN-batch-S2-final).
///
/// The lead panel runs against a fake `AdminRepo` handed in through
/// `adminRepoProvider`; the campaigns list against pages handed in
/// through `marketingPagesProvider`. Nothing here touches a database.
///
///   * T16-T20 G12-P2: department, assignee, payment and documents wait
///             for the database and say what happened; the panel stays
///             open, cannot be closed mid-write, and every write starts
///             from what this sitting has already saved.
///   * T21     G12-P20: the three inline fields say "Saved", or that the
///             change is not confirmed; DEAL VALUE names what was stored.
///   * T22-T23 G12-P1: a filter with no match is not "No campaigns yet";
///             the Saudi seed asks first and names what it resets.
library;

import 'dart:async';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/marketing_page.dart';
import 'package:mavensfly/features/admin/admin_leads.dart';
import 'package:mavensfly/features/admin/admin_marketing.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

const _permission =
    'Your account does not have permission for this action. Ask an admin '
    'to grant it under User Management.';
const _reopen = 'Close and reopen the lead to see what was saved.';

const _me = StaffMember(
  email: 'owner@mavensflytravel.com',
  name: 'Owner',
  department: Department.superAdmin,
);

const _staff = [
  StaffMember(
      email: 'ali@mavensflytravel.com',
      name: 'Ali',
      department: Department.sales),
  StaffMember(
      email: 'sana@mavensflytravel.com',
      name: 'Sana',
      department: Department.visas),
];

const _lead = Lead(
  id: 'L1',
  kind: LeadKind.inquiry,
  name: 'Hamza Khan',
  phone: '03001234567',
  summary: 'Umrah for four in March',
  dept: 'sales',
  status: LeadStatus.contacted,
  raw: {'assignedTo': 'ali@mavensflytravel.com'},
);

/// One recorded repository call: what it was and the lead it was given.
typedef _Call = (String what, Lead lead, Object? value);

class _FakeRepo implements AdminRepo {
  final calls = <_Call>[];
  Object? error;
  Completer<void>? hold;

  Future<void> _run(_Call c) async {
    calls.add(c);
    if (hold != null) await hold!.future;
    if (error != null) throw error!;
  }

  @override
  Future<void> setLeadDept(Lead lead, String dept) =>
      _run(('dept', lead, dept));

  @override
  Future<void> assignLead(Lead lead, String? staffEmail) =>
      _run(('assign', lead, staffEmail));

  @override
  Future<void> setLeadFields(Lead lead, Map<String, Object?> fields,
          {String? logAs, bool history = true}) =>
      _run(('fields', lead, fields));

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

Future<_FakeRepo> _openLead(WidgetTester t, {Lead lead = _lead}) async {
  final repo = _FakeRepo();
  t.view.physicalSize = const Size(1400, 2600);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      adminRepoProvider.overrideWithValue(repo),
      staffSelfProvider.overrideWith((ref) => Stream.value(_me)),
      staffListProvider.overrideWith((ref) => Stream.value(_staff)),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: Consumer(builder: (context, ref, _) {
          ref.watch(staffSelfProvider);
          ref.watch(staffListProvider);
          return TextButton(
            // Opened exactly as the leads list opens it (barrier
            // dismissible, the default).
            onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => LeadDetailDialog(lead: lead)),
            child: const Text('open'),
          );
        }),
      ),
    ),
  ));
  await t.pumpAndSettle();
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
  return repo;
}

Future<void> _choose(WidgetTester t, String from, String to) async {
  await t.tap(find.text(from));
  await t.pumpAndSettle();
  await t.tap(find.text(to).last);
  await t.pump();
}

FirebaseException _denied() => FirebaseException(
    plugin: 'cloud_firestore', code: 'permission-denied');

bool _panelOpen() => find.text('Hamza Khan').evaluate().isNotEmpty;

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('the lead panel (G12-S12)', () {
    testWidgets('T16 a department change waits, stays open and says so',
        (t) async {
      final repo = await _openLead(t);
      await _choose(t, 'Dept: Sales Department', 'Dept: Visa Department');
      await t.pumpAndSettle();
      expect(repo.calls.single.$1, 'dept');
      expect(repo.calls.single.$3, 'visas');
      expect(_panelOpen(), isTrue, reason: 'the panel stays open');
      expect(find.text('Department saved: Visa Department.'), findsOneWidget);
      expect(find.text('Dept: Visa Department'), findsOneWidget);
    });

    testWidgets('T17 a refusal is said, and nothing claims it saved',
        (t) async {
      final repo = await _openLead(t);
      repo.error = _denied();
      await _choose(t, 'Dept: Sales Department', 'Dept: Visa Department');
      await t.pumpAndSettle();
      expect(_panelOpen(), isTrue);
      expect(
          find.text('Department change not confirmed. $_permission $_reopen'),
          findsOneWidget);
      // The control keeps the value it had before the attempt.
      expect(find.text('Dept: Sales Department'), findsOneWidget);
      expect(find.textContaining('saved: Visa'), findsNothing);
    });

    testWidgets('T18 payment toggled twice follows what was saved',
        (t) async {
      final repo = await _openLead(t);
      await t.tap(find.text('Payment pending'));
      await t.pumpAndSettle();
      expect(find.text('Payment marked received.'), findsOneWidget);
      expect(find.text('Payment received'), findsOneWidget);
      await t.tap(find.text('Payment received'));
      await t.pumpAndSettle();
      expect(repo.calls.map((c) => c.$3).toList(), [
        {'paymentStatus': 'received'},
        {'paymentStatus': 'pending'},
      ]);
      expect(repo.calls.last.$2.paymentStatus, 'received',
          reason: 'the second write starts from the first one');
      expect(find.text('Payment marked pending.'), findsOneWidget);
    });

    testWidgets('T19 Dept then Assign: the assignment carries the new '
        'department, and assigning back still reaches the repository with '
        'the assignee of this sitting', (t) async {
      final repo = await _openLead(t);
      await _choose(t, 'Dept: Sales Department', 'Dept: Visa Department');
      await t.pumpAndSettle();
      await _choose(t, 'Assign: ali@mavensflytravel.com',
          'Assign: sana@mavensflytravel.com');
      await t.pumpAndSettle();
      expect(find.text('Assigned to sana@mavensflytravel.com.'),
          findsOneWidget);
      final assign = repo.calls[1];
      expect(assign.$1, 'assign');
      expect(assign.$2.dept, 'visas');
      await _choose(t, 'Assign: sana@mavensflytravel.com',
          'Assign: ali@mavensflytravel.com');
      await t.pumpAndSettle();
      final back = repo.calls[2];
      expect(back.$3, 'ali@mavensflytravel.com');
      expect(back.$2.raw['assignedTo'], 'sana@mavensflytravel.com',
          reason: 'so the repository notifies Ali again');
      await _choose(t, 'Assign: ali@mavensflytravel.com', 'Assign: nobody');
      await t.pumpAndSettle();
      expect(find.text('Assigned to nobody.'), findsOneWidget);
    });

    testWidgets('T20 the panel cannot be closed while a write runs',
        (t) async {
      final repo = await _openLead(t);
      repo.hold = Completer<void>();
      await t.tap(find.text('Docs pending'));
      await t.pump();
      expect(find.text('Saving documents…'), findsOneWidget);
      await t.tap(find.text('Close'), warnIfMissed: false);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pump();
      await t.tapAt(const Offset(4, 4));
      await t.pump();
      expect(_panelOpen(), isTrue);
      repo.hold!.complete();
      await t.pumpAndSettle();
      expect(find.text('Documents marked received.'), findsOneWidget);
      // …and once it has landed, Close works again.
      await t.tap(find.text('Close'));
      await t.pumpAndSettle();
      expect(_panelOpen(), isFalse);
    });

    testWidgets('T20b two taps before a redraw give one write', (t) async {
      final repo = await _openLead(t);
      repo.hold = Completer<void>();
      await t.tap(find.text('Payment pending'));
      await t.tap(find.text('Payment pending'), warnIfMissed: false);
      await t.pump();
      expect(repo.calls.length, 1);
      repo.hold!.complete();
      await t.pumpAndSettle();
    });
  });

  group('the inline fields (G12-S16)', () {
    Finder save(int i) => find.widgetWithText(OutlinedButton, 'Save').at(i);

    testWidgets('T21 "Saved." after a write lands; Save waits for the next '
        'edit', (t) async {
      final repo = await _openLead(t);
      await t.enterText(
          find.widgetWithText(TextField, 'What exactly does the customer need?'),
          'Four adults, Makkah first');
      await t.pump();
      await t.tap(save(0));
      await t.pumpAndSettle();
      expect(repo.calls.single.$3,
          {'requirements': 'Four adults, Makkah first'});
      expect(find.text('Saved.'), findsOneWidget);
      expect(t.widget<OutlinedButton>(save(0)).onPressed, isNull);
    });

    testWidgets('T21b a failure keeps the text and Save, and says the change '
        'is not confirmed', (t) async {
      final repo = await _openLead(t);
      repo.error = _denied();
      await t.enterText(
          find.widgetWithText(TextField, 'What exactly does the customer need?'),
          'Four adults');
      await t.pump();
      await t.tap(save(0));
      await t.pumpAndSettle();
      expect(find.text('Not confirmed. $_permission $_reopen'),
          findsOneWidget);
      expect(find.text('Four adults'), findsOneWidget);
      expect(t.widget<OutlinedButton>(save(0)).onPressed, isNotNull);
      expect(find.text('Saved.'), findsNothing);
    });

    testWidgets('T21c DEAL VALUE says the number it stored', (t) async {
      final repo = await _openLead(t);
      await t.enterText(
          find.widgetWithText(TextField,
              'What this is worth if it closes — an estimate is worth more '
              'than a blank'),
          '185000.50');
      await t.pump();
      await t.tap(save(1));
      await t.pumpAndSettle();
      // The parse is unchanged (D-5, batch 15); the words are honest.
      expect(repo.calls.single.$3, {'valuePkr': 18500050});
      expect(find.text('Saved as Rs 18,500,050.'), findsOneWidget);
    });
  });

  group('the campaigns list (G12-S20)', () {
    const pages = [
      MarketingPage(
          slug: 'saudi-promo-tickets',
          internalName: 'Saudi Promo Tickets',
          status: 'published'),
      MarketingPage(
          slug: 'umrah-march',
          internalName: 'Umrah March',
          status: 'draft'),
    ];

    Future<void> openList(WidgetTester t, List<MarketingPage> list) async {
      t.view.physicalSize = const Size(1400, 1000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [
          marketingPagesProvider.overrideWith((ref) => Stream.value(list)),
          campaignRoutingProvider
              .overrideWith((ref) => Stream.value(const {})),
          staffSelfProvider.overrideWith((ref) => Stream.value(_me)),
        ],
        child: const MaterialApp(
            home: Scaffold(body: AdminMarketingSection())),
      ));
      await t.pumpAndSettle();
    }

    testWidgets('T22 a filter with no match is not "No campaigns yet"',
        (t) async {
      await openList(t, pages);
      await t.tap(find.text('archived'));
      await t.pumpAndSettle();
      expect(find.text('No campaigns match this filter'), findsOneWidget);
      expect(find.text('No campaigns yet'), findsNothing);
      expect(find.text('Create Saudi Promo campaign'), findsNothing);
      await t.tap(find.text('Clear filter'));
      await t.pumpAndSettle();
      expect(find.text('Umrah March'), findsWidgets);
      expect(find.text('No campaigns match this filter'), findsNothing);
    });

    testWidgets('T23 with no campaign at all the seed is offered, asks '
        'first and names what it resets; Cancel writes nothing', (t) async {
      await openList(t, const []);
      expect(find.text('No campaigns yet'), findsOneWidget);
      await t.tap(find.text('Create Saudi Promo campaign'));
      await t.pumpAndSettle();
      expect(find.text('Create the Saudi Promo campaign?'), findsOneWidget);
      for (final words in [
        'start and end dates',
        'views, WhatsApp clicks and leads',
        'lead routing',
        'who created it',
        'supplier limit',
        'last sync',
        'lead alerts, WhatsApp and sheet switches turned back on',
        'hidden from search engines',
      ]) {
        expect(find.textContaining(words), findsOneWidget, reason: words);
      }
      // No Firebase app in this test: a write would throw here.
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('Create the Saudi Promo campaign?'), findsNothing);
      expect(find.text('No campaigns yet'), findsOneWidget);
    });
  });
}
