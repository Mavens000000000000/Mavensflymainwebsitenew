// An Unposted entry is invoiced at the rate just saved, as the server
// reads it ("PKR 52,000" is 52,000), and only what was changed in the
// window is sent. In a file of its own on purpose: on 22 December the
// repair was put back by accident, three minutes after it went live.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';

const _accounts = {'AG1': 'Test Tours One', 'AG2': 'Test Tours Two'};

/// The server as far as the window needs it: it keeps the fields and the
/// account it is sent, reads an amount the way functions/
/// service-posting.js does, and posts at the rate sent with the posting
/// or, when none is sent, at the rate it has stored.
class _Server implements ServicePostingApi {
  @override
  Future<({int done, int skipped, int posted})> delete(List<String> ids) async =>
      (done: ids.length, skipped: 0, posted: 0);

  final fields = <String, dynamic>{
    'name': 'Traveller 1',
    'passportNumber': 'ZZ0000001',
    'visaType': 'Umrah',
    'gender': 'Male',
    'travelDate': '',
    'returnDate': '',
    'salePkr': 45000,
  };
  String agentId = '';
  String failPost = '';
  Map<String, dynamic>? posting;
  final invoiced = <num>[];
  final sent = <String>[];

  /// "PKR 52,000", "Rs 52000" and "52 000" are 52000; nothing is 0.
  static num _money(String typed) =>
      num.tryParse(typed.replaceAll(
          RegExp(r'(rs\.?|pkr|,|\s)', caseSensitive: false), '')) ??
      0;

  PostingRow get _row => PostingRow.fromJson({
        'id': 'r1',
        'line': 1,
        'state': 'imported',
        'errors': <String>[],
        'fields': {...fields},
        'agentId': agentId,
        'agentName': _accounts[agentId] ?? '',
        'travel': <String, String>{},
        'posting': posting,
        'status': {
          'import': 'Imported',
          'allocation': agentId.isEmpty ? 'Not Allocated' : 'Allocated',
          'posting': posting == null
              ? 'Not Posted to Agent Account'
              : 'Posted to Agent Account',
          'payment': posting == null ? '' : 'Payment Pending',
        },
        'block': agentId.isEmpty ? 'Agent not selected' : '',
        'reversals': [
          {
            'invoice': 'MF-INV-20261220-0009',
            'by': 'Test Accounts',
            'at': '2026-12-21T10:00:00Z',
            'reason': 'Removed from invoice MF-INV-20261220-0009; back to '
                'Unposted, account cleared, selling amount retained.',
          },
        ],
      });

  @override
  Future<PostingBoard> board(String service) async => PostingBoard(
        service: service,
        fields: const [
          PostingField('name', 'Passenger name', 'text', true),
          PostingField('passportNumber', 'Passport number', 'passport', true),
          PostingField('visaType', 'Visa type', 'text', true),
          PostingField('gender', 'Gender', 'gender', false),
          PostingField('travelDate', 'Travel date', 'date', false),
          PostingField('returnDate', 'Return date', 'date', false),
          PostingField('agent', 'Agent', 'text', false),
          PostingField('salePkr', 'Sale amount (PKR)', 'money', false),
        ],
        template: const [
          ['Passenger name'],
          ['']
        ],
        rows: [_row],
        agents: [
          for (final a in _accounts.entries)
            PostingAgent(a.key, a.value, code: 'AG-000${a.key.substring(2)}'),
        ],
        customers: const [],
        vendors: const [],
        batches: const [],
        services: const ['visa'],
        canImport: true,
        canPost: true,
      );

  @override
  Future<PostingSummary> summary() async => PostingSummary(
      all: PostingCount(
          total: 1,
          unposted: posting == null ? 1 : 0,
          posted: posting == null ? 0 : 1),
      services: const {},
      labels: const {'visa': 'Visa'});

  @override
  Future<({List<StuckRow> stuck, List<StuckRow> manual})> stuckRows(
          String service) async =>
      (stuck: const <StuckRow>[], manual: const <StuckRow>[]);

  @override
  Future<List<String>> update(String id, Map<String, String> changed,
      {TravelSeen? travelSeen,
      ({PostingFx? fx})? pricedAt,
      String? description}) async {
    sent.addAll(changed.keys);
    for (final e in changed.entries) {
      fields[e.key] = e.key == 'salePkr' ? _money(e.value) : e.value;
    }
    return const [];
  }

  @override
  Future<({int done, int skipped})> allocate(List<String> ids, String agent,
      {bool reject = false}) async {
    agentId = agent;
    return (done: 1, skipped: 0);
  }

  @override
  Future<PostingOutcome> post(List<String> ids,
      {String agentId = '',
      Map<String, num> rates = const {},
      Map<String, ({String vendorId, num costPkr})> costs = const {},
      Map<String, PostingFx> rateFx = const {},
      Map<String, PostingFx> costFx = const {},
      String departure = '',
      String returnDate = '',
      List<String> datesOver = const [],
      String description = ''}) async {
    final amount = rates['r1'] ?? fields['salePkr'] as num;
    if (amount <= 0) {
      return const PostingOutcome(
          postings: [],
          already: 0,
          blocked: [(name: 'Traveller 1', reason: 'Rate required')]);
    }
    if (failPost.isNotEmpty) {
      return PostingOutcome(
          postings: const [], already: 0, failed: ['Posting failed: $failPost']);
    }
    invoiced.add(amount);
    if (agentId.isNotEmpty) this.agentId = agentId;
    posting = {
      'invoice': 'MF-INV-20261222-0101',
      'ref': 'MF-PST-20261222-0001',
      'by': 'Test Accounts',
      'at': '2026-12-22T09:00:00Z',
      'amountPkr': amount,
    };
    return PostingOutcome(postings: [
      PostingDone('MF-PST-20261222-0001', 'MF-INV-20261222-0101',
          _accounts[this.agentId] ?? '', 1, amount),
    ], already: 0);
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _Travel implements VisaTravelApi {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

/// The owner's own way: See Unposted, click the traveller, Edit.
Future<_Server> _openCard(WidgetTester t) async {
  t.view.physicalSize = const Size(1500, 1050);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final server = _Server();
  await t.pumpWidget(ProviderScope(
    overrides: [
      servicePostingApiProvider.overrideWithValue(server),
      visaTravelApiProvider.overrideWithValue(_Travel()),
    ],
    child: MaterialApp(
      theme: consoleTheme(ConsolePalette.light, AppTheme.console),
      home: const Scaffold(body: ServicePostingScreen()),
    ),
  ));
  await t.pumpAndSettle();
  await t.tap(find.text('See Unposted'));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('returned-row-r1')));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('posting-entry-edit')));
  await t.pumpAndSettle();
  return server;
}

Future<void> _account(WidgetTester t, String id) async {
  final box = find.byKey(const ValueKey('posting-entry-agent'));
  await t.ensureVisible(box);
  await t.pumpAndSettle();
  await t.tap(box);
  await t.pumpAndSettle();
  await t.tap(find.byKey(ValueKey('picker-option-$id')));
  await t.pumpAndSettle();
}

Future<void> _rate(WidgetTester t, String text) async {
  final box = find.byKey(const ValueKey('posting-entry-salePkr'));
  await t.ensureVisible(box);
  await t.enterText(box, text);
}

Future<void> _save(WidgetTester t) async {
  await t.tap(find.byKey(const ValueKey('posting-entry-save')));
  await t.pumpAndSettle();
}

void main() {
  for (final typed in ['PKR 52,000', 'Rs 52000', '52 000', '52000']) {
    testWidgets('a rate typed as "$typed" is invoiced at 52,000', (t) async {
      final server = await _openCard(t);
      await _account(t, 'AG1');
      await _rate(t, typed);
      await _save(t);
      expect(server.invoiced, [52000]);
      expect(server.agentId, 'AG1');
    });
  }

  testWidgets('an emptied rate invoices nothing and says why', (t) async {
    final server = await _openCard(t);
    await _account(t, 'AG1');
    await _rate(t, '');
    await _save(t);
    expect(server.invoiced, isEmpty);
    expect(server.agentId, 'AG1', reason: 'the account chosen is kept');
    // The window says it itself; the server is not asked for a posting.
    expect(find.textContaining('Saved, but not posted: add the selling rate '
        'first'), findsOneWidget);
  });

  testWidgets('a rate corrected elsewhere is not put back', (t) async {
    final server = await _openCard(t);
    // Somebody else corrects the rate while this window stands open.
    server.fields['salePkr'] = 50000;
    await _account(t, 'AG1');
    await _save(t);
    expect(server.sent, isNot(contains('salePkr')));
    expect(server.invoiced, [50000]);
  });

  testWidgets('the account stays on the entry when posting fails', (t) async {
    final server = await _openCard(t);
    server.failPost = 'the server is busy';
    await _account(t, 'AG2');
    await _save(t);
    expect(server.invoiced, isEmpty);
    expect(server.agentId, 'AG2');
  });
}
