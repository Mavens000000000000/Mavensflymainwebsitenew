import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/net/online_status.dart';
import 'package:mavensfly/core/widgets/offline_bar.dart';

Widget _app(Future<bool> Function() probe) => MaterialApp(
      builder: (context, child) =>
          OfflineBarHost(probe: probe, child: child!),
      home: const Scaffold(body: Text('page')),
    );

void main() {
  tearDown(() => onlineStatus.value = true);

  testWidgets('no bar while online', (t) async {
    await t.pumpWidget(_app(() async => true));
    expect(find.byKey(const ValueKey('offline-bar')), findsNothing);
    expect(find.text('page'), findsOneWidget);
  });

  testWidgets('bar appears when the connection drops and leaves when it '
      'returns', (t) async {
    await t.pumpWidget(_app(() async => true));
    onlineStatus.value = false;
    await t.pump();
    expect(find.textContaining('You are offline'), findsOneWidget);
    expect(find.text('page'), findsOneWidget);
    onlineStatus.value = true;
    await t.pump();
    expect(find.byKey(const ValueKey('offline-bar')), findsNothing);
  });

  testWidgets('Retry that still fails says so and stays', (t) async {
    final c = Completer<bool>();
    await t.pumpWidget(_app(() => c.future));
    onlineStatus.value = false;
    await t.pump();
    await t.tap(find.byKey(const ValueKey('offline-bar-retry')));
    await t.pump();
    expect(find.text('Checking…'), findsOneWidget);
    c.complete(false);
    await t.pump();
    expect(find.textContaining('Still offline'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('Retry that succeeds removes the bar', (t) async {
    await t.pumpWidget(_app(() async => true));
    onlineStatus.value = false;
    await t.pump();
    await t.tap(find.byKey(const ValueKey('offline-bar-retry')));
    await t.pump();
    expect(find.byKey(const ValueKey('offline-bar')), findsNothing);
  });
}
