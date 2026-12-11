import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/speed_log.dart';
import 'package:mavensfly/features/admin/speed_report.dart';

void main() {
  setUp(clearSpeedEntries);

  test('an action is timed, kept newest first, and its error passes through',
      () async {
    expect(await timed('Save invoice', () async => 7), 7);
    await expectLater(
        timed<int>('Invoice PDF', () async => throw StateError('x')),
        throwsStateError);
    final e = speedEntries();
    expect([for (final x in e) '${x.what} ${x.ok}'],
        ['Invoice PDF false', 'Save invoice true']);
  });

  test('only a slow action is reported to the company log', () {
    final told = <String>[];
    onSlowAction = (e) => told.add(e.what);
    addTearDown(() => onSlowAction = null);
    recordSpeed(SpeedEntry('Save invoice', 900, DateTime(2026, 12, 11)));
    recordSpeed(SpeedEntry('Save quotation', 6200, DateTime(2026, 12, 11)));
    expect(told, ['Save quotation']);
    final s = speedSummary([
      ...speedEntries(),
      SpeedEntry('Save invoice', 1100, DateTime(2026, 12, 11)),
    ]);
    expect([for (final r in s) '${r.what} ${r.count} ${r.avgMs} ${r.maxMs} ${r.slow}'],
        ['Save quotation 1 6200 6200 1', 'Save invoice 2 1000 1100 0']);
    expect(speedLabel(900), '900 ms');
    expect(speedLabel(6200), '6.2 s');
  });

  testWidgets('the report lists each action and the slow ones', (t) async {
    recordSpeed(SpeedEntry('Save invoice', 900, DateTime(2026, 12, 11)));
    recordSpeed(SpeedEntry('Quotation PDF', 6200, DateTime(2026, 12, 11)));
    await t.pumpWidget(MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(
          body: SpeedReportDialog(slowAcrossStaff: Future.value(const []))),
    ));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.byKey(const ValueKey('speed-row-Save invoice')), findsOneWidget);
    expect(find.textContaining('average 6.2 s'), findsOneWidget);
    expect(find.byKey(const ValueKey('speed-no-slow')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('speed-clear')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('speed-empty')), findsOneWidget);
  });
}
