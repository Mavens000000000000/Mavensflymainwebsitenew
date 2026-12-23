// Lead ownership in the console: stage, counters, performance, and the
// claim dialog over a fake server.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/lead_ownership.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_leads.dart';
import 'package:mavensfly/features/admin/lead_ownership_widgets.dart';

final _now = DateTime(2026, 12, 14, 10);

Lead _lead(
  String id, {
  LeadStatus status = LeadStatus.fresh,
  String owner = '',
  DateTime? followUp,
  Map<String, dynamic> raw = const {},
}) => Lead(
  id: id,
  kind: LeadKind.inquiry,
  name: 'Customer $id',
  phone: '0300000000$id',
  summary: 'Umrah for 4',
  dept: 'umrah',
  status: status,
  followUpAt: followUp,
  createdAt: _now.subtract(const Duration(hours: 5)),
  raw: {'handledBy': owner, 'handledByName': owner, ...raw},
);

class _FakeApi implements LeadOwnershipApi {
  final calls = <String>[];
  String? refuse;
  @override
  Future<void> claim(Lead lead) async {
    if (refuse != null) throw LeadOwnershipFailure(refuse!);
    calls.add('claim ${lead.id}');
  }

  @override
  Future<void> release(Lead lead, {String reason = ''}) async =>
      calls.add('release ${lead.id} $reason');
  @override
  Future<void> reassign(
    Lead lead, {
    required String to,
    required String reason,
  }) async => calls.add('reassign ${lead.id} $to $reason');
}

void main() {
  test('a lead\'s stage follows its owner, status and follow-up', () {
    expect(_lead('1').stage, LeadStage.available);
    expect(
      _lead('1', raw: {'releasedAt': '2026-12-13T05:00:00Z'}).stage,
      LeadStage.released,
    );
    expect(_lead('1', owner: 'a@x').stage, LeadStage.claimed);
    expect(
      _lead('1', owner: 'a@x', status: LeadStatus.contacted).stage,
      LeadStage.inProgress,
    );
    expect(_lead('1', owner: 'a@x', followUp: _now).stage, LeadStage.followUp);
    expect(
      _lead('1', owner: 'a@x', status: LeadStatus.won).stage,
      LeadStage.converted,
    );
    expect(_lead('1', status: LeadStatus.lost).stage, LeadStage.lost);
    expect(
      _lead('1', status: LeadStatus.lost, raw: {'closure': 'closed'}).stage,
      LeadStage.closed,
    );
    // A lead assigned before ownership existed is that person's.
    expect(
      Lead(
        id: 'x',
        kind: LeadKind.inquiry,
        name: '',
        phone: '',
        summary: '',
        dept: 'sales',
        status: LeadStatus.fresh,
        raw: const {'assignedTo': 'Old@X.com'},
      ).owner,
      'old@x.com',
    );
  });

  test('the dashboard counters and the performance report', () {
    final leads = [
      _lead('1'),
      _lead(
        '2',
        owner: 'a@x',
        status: LeadStatus.contacted,
        raw: {
          'firstContactAt': _now
              .subtract(const Duration(hours: 3))
              .toIso8601String(),
          'followUpsDone': 2,
        },
      ),
      _lead('3', owner: 'a@x', status: LeadStatus.won),
      _lead(
        '4',
        owner: 'b@x',
        followUp: _now.subtract(const Duration(days: 1)),
      ),
      _lead('5', owner: 'b@x', status: LeadStatus.lost),
      _lead('6', status: LeadStatus.lost, raw: {'closure': 'closed'}),
    ];
    final c = LeadCounts(leads, _now);
    expect(
      [c.total, c.available, c.fresh, c.assigned, c.handling],
      [6, 1, 1, 2, 1],
    );
    expect([c.overdue, c.converted, c.lost, c.closed], [1, 1, 1, 1]);
    final p = leadPerformance(leads);
    expect(p.first.email, 'a@x');
    expect([p.first.received, p.first.contacted, p.first.converted], [2, 2, 1]);
    expect(p.first.conversionPct, 50);
    expect(p.first.followUpsDone, 2);
    expect(durationLabel(p.first.averageResponse), '2h 00m');
    expect(p.last.lost, 1);
  });

  test('an available lead\'s phone is not shown to a non-manager', () {
    final cols = leadColumns(_now, manager: false);
    final phone = cols.firstWhere((c) => c.id == 'phone');
    expect(phone.text(_lead('1')), '');
    expect(phone.text(_lead('1', owner: 'me@x')), '03000000001');
    expect(
      leadColumns(_now).firstWhere((c) => c.id == 'phone').text(_lead('1')),
      '03000000001',
    );
  });

  testWidgets('claiming: the dialog hides the contact, and says when a '
      'colleague got there first', (t) async {
    final api = _FakeApi();
    bool? result;
    await t.pumpWidget(
      ProviderScope(
        overrides: [leadOwnershipApiProvider.overrideWithValue(api)],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () async => result = await showLeadClaimDialog(
                  context,
                  ref,
                  _lead('7'),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.textContaining('03000000007'), findsNothing);
    expect(find.text('Customer 7'), findsNothing);
    api.refuse = 'This lead has just been claimed by a colleague.';
    await t.tap(find.byKey(const ValueKey('lead-claim')));
    await t.pumpAndSettle();
    // The refusal comes in its own box on top of the dialog, and the
    // claim button waits, disabled, until it has been read.
    final refusal = find.byKey(const ValueKey('refusal'));
    expect(refusal, findsOneWidget);
    expect(find.textContaining('claimed by a colleague'), findsOneWidget);
    expect(api.calls, isEmpty);
    final claim = find.byKey(const ValueKey('lead-claim'));
    expect(t.widget<FilledButton>(claim).enabled, isFalse);
    await t.tap(find.descendant(of: refusal, matching: find.text('OK')));
    await t.pumpAndSettle();
    expect(refusal, findsNothing);
    expect(t.widget<FilledButton>(claim).enabled, isTrue);
    api.refuse = null;
    await t.tap(find.byKey(const ValueKey('lead-claim')));
    await t.pumpAndSettle();
    expect(api.calls, ['claim 7']);
    expect(result, isTrue);
  });
}
