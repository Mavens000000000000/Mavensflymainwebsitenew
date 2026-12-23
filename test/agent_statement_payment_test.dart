// The selling desks' statement of the owner's example (23 December 2026): one
// payment of Rs 200,000 over three invoices is one line, on the screen, on the
// paper that goes to the agent and in Excel.
//
// What the server answers is not made up here: it is the answer the server's
// own rig holds functions/agent-statement.js to (tool/rules/
// paymentrows.fixtures.json, read by tool/rules/agentstatement.test.mjs).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/data/agent_statement.dart';
import 'package:mavensfly/features/admin/agent_statement.dart';
import 'package:mavensfly/features/admin/widgets/payment_tags.dart';

import 'console_windows.dart' show key, laptop, phone, settle, windowSize;
import 'support/console_look.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/statement_bench.dart'
    show
        figuresOf,
        giveTheBrowserBack,
        handedOver,
        loadPaper,
        pdfWords,
        sheet,
        standInForTheBrowser;

const _payment = 'MF-CRV-261223-201546';
const _three = [
  'MF-INV-261220-0001 · 15,250',
  'MF-INV-261220-0002 · 110,880',
  'MF-INV-261221-0001 · 73,870',
];

final _shared =
    (jsonDecode(File('tool/rules/paymentrows.fixtures.json').readAsStringSync())
            as Map<String, dynamic>)['statement']
        as Map<String, dynamic>;

/// The server, with the answers of the shared cases.
class _Server implements AgentStatementApi {
  _Server({this.answer});
  final Map<String, dynamic>? answer;

  @override
  Future<List<StatementAccount>> accounts() async => const [
    StatementAccount(id: 'AG1', name: 'Al Noor Travels', type: 'agent'),
  ];

  @override
  Future<AgentStatement> statement(
    String partyId, {
    String from = '',
    String to = '',
    String service = '',
  }) async => AgentStatement.fromMap({
    'account': {'id': 'AG1', 'name': 'Al Noor Travels', 'type': 'agent'},
    ...answer ??
        _shared[service.isEmpty ? 'answer' : 'answerForTicketing']
            as Map<String, dynamic>,
  });
}

Future<void> _open(WidgetTester t, Size size, AgentStatementApi server) async {
  windowSize(t, size);
  await t.pumpWidget(
    ProviderScope(
      overrides: [agentStatementApiProvider.overrideWithValue(server)],
      child: MaterialApp(
        navigatorKey: rootNavigatorKey,
        scaffoldMessengerKey: rootMessengerKey,
        theme: AppTheme.console,
        builder: consoleLookBuilder,
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(12),
            child: AgentStatementView(),
          ),
        ),
      ),
    ),
  );
  await settle(t);
  await t.tap(key('statement-account'));
  await settle(t);
  await t.tap(find.text('Al Noor Travels · Travel agent').last);
  await settle(t);
}

List<String> _tags(WidgetTester t) => [
  for (final e
      in find
          .descendant(of: find.byType(PaymentTags), matching: find.byType(Text))
          .evaluate())
    (e.widget as Text).data ?? '',
];

void main() {
  setUpAll(() async {
    await loadConsoleFonts();
    await loadPaper();
  });
  setUp(standInForTheBrowser);
  tearDown(giveTheBrowserBack);

  for (final (where, size) in [('laptop', laptop), ('phone', phone)]) {
    testWidgets('$where: four lines, the payment whole with its invoices', (
      t,
    ) async {
      await _open(t, size, _Server());
      final table = t.widget<DataTable>(find.byType(DataTable));
      expect(table.rows, hasLength(4));
      expect(find.text(_payment), findsOneWidget);
      expect(
        find.text('PKR 200,000'),
        findsNWidgets(2),
        reason: 'and Received',
      );
      expect(find.text('PKR 73,870'), findsNothing);
      expect(_tags(t), _three);
      // Said once: the words for an older console are not said beside them.
      expect(find.textContaining('Against invoice'), findsNothing);
      expect(find.text('Method: Bank Transfer'), findsOneWidget);
      expect(find.text('Owes us PKR 16,130'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('one service: its part, and the payment it is a part of', (
    t,
  ) async {
    await _open(t, laptop, _Server());
    await t.tap(key('statement-service'));
    await settle(t);
    await t.tap(find.text('Ticketing Department').last);
    await settle(t);
    expect(_tags(t), [_three.last]);
    expect(find.text('Part of a payment of PKR 200,000'), findsOneWidget);
    final words = pdfWords(await handedOver(t, 'PDF'));
    if (words == null) return markTestSkipped('pdftotext is not installed');
    expect(words, contains('Rs 73,870 was received by Bank Transfer.'));
    expect(words, contains('Part of a payment of Rs 200,000.'));
  });

  testWidgets('the paper and the sheet', (t) async {
    await _open(t, laptop, _Server());
    final rows = await sheet(t);
    final paid = rows.singleWhere((r) => r.contains(_payment));
    expect(
      paid,
      containsAll([
        '200000',
        'Against invoice MF-INV-261220-0001: Rs 15,250 | Against invoice '
            'MF-INV-261220-0002: Rs 110,880 | Against invoice '
            'MF-INV-261221-0001: Rs 73,870 | Method: Bank Transfer',
      ]),
    );
    expect(num.parse(paid.last), 16130);
    final words = pdfWords(await handedOver(t, 'PDF'));
    if (words == null) return markTestSkipped('pdftotext is not installed');
    expect(figuresOf(words), ['Rs 0', 'Rs 216,130', 'Rs 200,000', 'Rs 16,130']);
    expect(
      words,
      contains('Payment received Rs 200,000 was received by Bank Transfer.'),
    );
    for (final tag in _three) {
      expect(words, contains(tag));
    }
    expect(words, isNot(contains('Against invoice')));
  });

  testWidgets('a server from before that: its three lines are shown as they '
      'come', (t) async {
    await _open(
      t,
      laptop,
      _Server(
        answer: {
          'opening': 0,
          'invoiced': 126130,
          'received': 126130,
          'balance': 0,
          'lines': [
            for (final (ref, invoice, amount, balance) in [
              ('MF-RCP-1', 'MF-INV-261220-0001', 15250, -15250),
              ('MF-RCP-2', 'MF-INV-261220-0002', 110880, -126130),
            ])
              {
                'date': '2026-12-23',
                'type': 'Receipt',
                'ref': ref,
                'service': 'umrah',
                'details': ['Against invoice $invoice', 'Method: Cash'],
                'debit': 0,
                'credit': amount,
                'balance': balance,
              },
          ],
          'aging': [0, 0, 0, 0],
        },
      ),
    );
    expect(find.byType(PaymentTags), findsNothing);
    expect(
      find.text('Against invoice MF-INV-261220-0001\nMethod: Cash'),
      findsOneWidget,
    );
    expect(find.text('PKR 110,880'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
