/// The selling desks' statement with the answer the server gives for the
/// owner's example (tool/rules/paymentrows.fixtures.json: the server's rig
/// holds functions/agent-statement.js to the same answer).
///
///     await openDeskStatement(t, laptop, DeskServer());
///
/// Made-up names only.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/data/agent_statement.dart';
import 'package:mavensfly/features/admin/agent_statement.dart';

import '../console_windows.dart' show key, settle, windowSize;
import 'console_look.dart';

final _shared =
    (jsonDecode(File('tool/rules/paymentrows.fixtures.json').readAsStringSync())
            as Map<String, dynamic>)['statement']
        as Map<String, dynamic>;

/// The server, with the answers of the shared cases.
class DeskServer implements AgentStatementApi {
  DeskServer({this.answer});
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

/// The page as a selling desk has it, with [server] behind it.
Widget deskStatement(AgentStatementApi server) => ProviderScope(
  overrides: [agentStatementApiProvider.overrideWithValue(server)],
  child: MaterialApp(
    navigatorKey: rootNavigatorKey,
    scaffoldMessengerKey: rootMessengerKey,
    debugShowCheckedModeBanner: false,
    theme: AppTheme.console,
    builder: consoleLookBuilder,
    home: const Scaffold(
      body: Padding(padding: EdgeInsets.all(12), child: AgentStatementView()),
    ),
  ),
);

/// Chooses Al Noor Travels on it.
Future<void> chooseNoor(WidgetTester t) async {
  await settle(t);
  await t.tap(key('statement-account'));
  await settle(t);
  await t.tap(find.text('Al Noor Travels · Travel agent').last);
  await settle(t);
}

/// The page at [size] with Al Noor Travels chosen.
Future<void> openDeskStatement(
  WidgetTester t,
  Size size,
  AgentStatementApi server,
) async {
  windowSize(t, size);
  await t.pumpWidget(deskStatement(server));
  await chooseNoor(t);
}
