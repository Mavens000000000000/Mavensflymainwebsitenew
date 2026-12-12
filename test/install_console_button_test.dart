import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/portal/install_console_button.dart';

Widget _app(Widget w) =>
    MaterialApp(home: Scaffold(backgroundColor: Colors.black, body: w));

void main() {
  testWidgets('installs in one press when the browser offers it', (t) async {
    var asked = 0;
    await t.pumpWidget(_app(InstallConsoleButton(
      canInstall: () => true,
      install: () async {
        asked++;
        return 'accepted';
      },
      standalone: () => false,
    )));
    await t.tap(find.byKey(const ValueKey('install-console')));
    await t.pump();
    expect(asked, 1);
    expect(find.textContaining('Installed.'), findsOneWidget);
    expect(find.byKey(const ValueKey('install-console')), findsNothing);
  });

  testWidgets('says how when the browser has no install prompt', (t) async {
    await t.pumpWidget(_app(InstallConsoleButton(
      canInstall: () => false,
      install: () async => 'unavailable',
      standalone: () => false,
    )));
    await t.tap(find.byKey(const ValueKey('install-console')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('install-console-howto')), findsOneWidget);
  });

  testWidgets('absent inside the installed app', (t) async {
    await t.pumpWidget(_app(InstallConsoleButton(
      canInstall: () => false,
      install: () async => 'unavailable',
      standalone: () => true,
    )));
    expect(find.byKey(const ValueKey('install-console')), findsNothing);
  });
}
