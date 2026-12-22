// The owner's picture of 22 December: SAR is chosen at the top of the
// posting window, and every row still asks for rupees; the dates are
// there, and nobody counts the nights. Five hotel stays, as on it.
//
// Every guest, hotel and account is made up.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';

import 'support/fake_posting_server.dart';
import 'support/test_output.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester t, String k) async {
  await t.ensureVisible(_key(k).last);
  await t.pumpAndSettle();
  await t.tap(_key(k).last);
  await t.pumpAndSettle();
}

/// Chooses [value] in the drop-down box labelled [label].
Future<void> _choose(WidgetTester t, String label, String value) async {
  final box = find.ancestor(
      of: find.text(label), matching: find.byType(InputDecorator));
  await t.ensureVisible(box.first);
  await t.pumpAndSettle();
  await t.tap(box.first);
  await t.pumpAndSettle();
  await t.tap(find.text(value).last);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('SAR chosen at the top: every row is typed in SAR, and the '
      'nights of each stay are counted', (t) async {
    await t.runAsync(loadConsoleFonts);
    t.view.physicalSize = const Size(1280, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final server = FakePostingServer({
      for (final (i, name) in [
        'Traveller One', 'Traveller Two', 'Traveller Three',
        'Traveller Four', 'Traveller Five', //
      ].indexed)
        '${i + 1}': hotelRow('${i + 1}', name, agent: 'AG1'),
    });
    await t.pumpWidget(ProviderScope(
      overrides: [
        servicePostingApiProvider.overrideWithValue(server),
        visaTravelApiProvider.overrideWithValue(server),
        fxApiProvider.overrideWithValue(FakeFxApi()),
        fxCurrenciesProvider.overrideWith((_) async => const <FxCurrency>[]),
      ],
      child: MaterialApp(
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: const Scaffold(body: ServicePostingScreen())),
    ));
    await t.pumpAndSettle();
    await _tap(t, 'posting-service-hotel');
    await _tap(t, 'posting-tick-all');
    await _tap(t, 'posting-post');

    await _choose(t, 'Rate currency', 'SAR');
    await _choose(t, 'Cost currency', 'SAR');
    Finder boxes(String label) => find.descendant(
        of: find.byWidgetPredicate((w) =>
            w is TextField &&
            w.key is ValueKey<String> &&
            RegExp(r'^post-(rate|cost)-\d$')
                .hasMatch((w.key! as ValueKey<String>).value)),
        matching: find.text(label));
    expect(boxes('Rate (PKR)'), findsNothing,
        reason: 'SAR is chosen, so no row may ask for rupees');
    expect(boxes('Cost (PKR)'), findsNothing);
    expect(boxes('Rate (SAR)'), findsNWidgets(5));
    expect(boxes('Cost (SAR)'), findsNWidgets(5));
    // 10 Jan 2027 to 14 Jan 2027, said in the window itself.
    expect(
        find.descendant(
            of: find.byType(Dialog), matching: find.textContaining('4 nights')),
        findsNWidgets(5));
  });
}
