import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/widgets/offline_bar.dart';
import 'package:mavensfly/data/server_status.dart';

void main() {
  setUp(resetServerStatus);
  tearDown(resetServerStatus);

  Widget host() => const MaterialApp(
      home: OfflineBarHost(child: Scaffold(body: Text('console'))));

  testWidgets('a server that still answers raises no notice', (t) async {
    await t.pumpWidget(host());
    await noteServerUnreachable(probe: () async => true);
    await t.pump();
    expect(serverState.value, ServerState.ok);
    expect(find.byKey(const ValueKey('server-updating-bar')), findsNothing);
  });

  testWidgets('a restarting server shows the notice, then clears itself',
      (t) async {
    var up = false;
    await t.pumpWidget(host());
    await noteServerUnreachable(
        probe: () async => up,
        every: const Duration(seconds: 1),
        backFor: const Duration(seconds: 2));
    await t.pump();
    expect(find.byKey(const ValueKey('server-updating-bar')), findsOneWidget);
    expect(find.textContaining('updating'), findsOneWidget);
    // Still down a second later: the notice stays, and a second report
    // does not start a second watcher.
    await noteServerUnreachable(probe: () async => up);
    await t.pump(const Duration(seconds: 1));
    expect(serverState.value, ServerState.updating);
    up = true;
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(find.byKey(const ValueKey('server-back-bar')), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    expect(serverState.value, ServerState.ok);
    expect(find.text('console'), findsOneWidget);
  });

  testWidgets('an outage longer than any deploy stops calling it an update',
      (t) async {
    await t.pumpWidget(host());
    await noteServerUnreachable(
        probe: () async => false,
        every: const Duration(seconds: 1),
        giveUpAfter: Duration.zero);
    await t.pump();
    expect(serverState.value, ServerState.updating);
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(serverState.value, ServerState.ok);
  });
}
