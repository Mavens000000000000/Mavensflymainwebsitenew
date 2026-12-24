// A part of the console that cannot be built says so, and the rest stands
// (owner, 23 Dec 2026: a lead was opened and the screen went blank).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/routing/app_router.dart';
import 'package:mavensfly/core/routing/broken_part.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';

import 'support/console_look.dart';

/// Asks for text and gets a number, as the lead's window did.
class _Broken extends StatelessWidget {
  const _Broken();
  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic> record = {'at': 1797931205000};
    return Text(record['at'] as String);
  }
}

/// Built well, but asks for "all the height" of a list that has no end.
class _BreaksInLayout extends StatelessWidget {
  const _BreaksInLayout();
  @override
  Widget build(BuildContext context) =>
      const Column(children: [Expanded(child: Text('Never seen'))]);
}

/// A drawing the console can build and lay out, and cannot paint.
class _BadPaint extends CustomPainter {
  const _BadPaint();
  @override
  void paint(Canvas canvas, Size size) => throw StateError('No such colour');
  @override
  bool shouldRepaint(_BadPaint old) => false;
}

Widget _console(Widget Function(BuildContext) screen, {bool dark = false}) =>
    MaterialApp(
      scaffoldMessengerKey: rootMessengerKey,
      theme: consoleTheme(
        dark ? ConsolePalette.night : ConsolePalette.light,
        AppTheme.console,
      ),
      builder: consoleLookBuilder,
      home: AdminErrorBoundary(child: Builder(builder: screen)),
    );

Widget _screen({Widget? part, void Function(BuildContext)? onOpen}) => Scaffold(
  body: Builder(
    builder: (context) => ListView(
      children: [
        const Text('Website Leads'),
        const TextField(key: ValueKey('typed')),
        TextButton(
          onPressed: () => onOpen?.call(context),
          child: const Text('Open the lead'),
        ),
        ?part,
        const Text('The last line of the list'),
      ],
    ),
  ),
);

/// The faults a test means to cause are taken off its report; any other
/// fails it.
Future<void> _expectFault(WidgetTester t, String words) async {
  final e = t.takeException();
  expect('$e', contains(words));
}

Future<void> _wait(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  for (final (name, size) in [
    ('laptop', const Size(1366, 860)),
    ('phone', const Size(390, 844)),
  ]) {
    testWidgets('a window that cannot be built says so and closes; the console '
        'behind it stands ($name)', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        _console(
          (_) => _screen(
            onOpen: (context) => showDialog<void>(
              context: context,
              builder: (_) => const _Broken(),
            ),
          ),
        ),
      );
      await t.tap(find.text('Open the lead'));
      await _wait(t);
      await _expectFault(t, 'is not a subtype of type');
      expect(find.text('This window cannot be shown'), findsOneWidget);
      expect(find.textContaining('is not a subtype of type'), findsOneWidget);
      expect(find.text('The console failed to render'), findsNothing);
      expect(find.text('The last line of the list'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('broken-window-close')));
      await _wait(t);
      expect(find.text('This window cannot be shown'), findsNothing);
      expect(find.text('Website Leads'), findsOneWidget);
      // And the console works on.
      await t.tap(find.text('Open the lead'));
      await _wait(t);
      await _expectFault(t, 'is not a subtype of type');
      expect(find.text('This window cannot be shown'), findsOneWidget);
    });
  }

  testWidgets('a part of a window says it inside the window', (t) async {
    await t.pumpWidget(
      _console(
        (_) => _screen(
          onOpen: (context) => showDialog<void>(
            context: context,
            builder: (_) => const AlertDialog(
              title: Text('Bilal Aslam'),
              content: SizedBox(
                width: 300,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [_Broken(), Text('0300 1112223')],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open the lead'));
    await _wait(t);
    await _expectFault(t, 'is not a subtype of type');
    expect(find.text('Bilal Aslam'), findsOneWidget);
    expect(find.text('0300 1112223'), findsOneWidget);
    expect(
      find.textContaining('This part could not be shown.'),
      findsOneWidget,
    );
    expect(find.text('This window cannot be shown'), findsNothing);
  });

  testWidgets('a part of the screen says it in its place', (t) async {
    await t.pumpWidget(_console((_) => _screen(part: const _Broken())));
    await _wait(t);
    await _expectFault(t, 'is not a subtype of type');
    expect(
      find.textContaining('This part could not be shown.'),
      findsOneWidget,
    );
    expect(find.text('Website Leads'), findsOneWidget);
    expect(find.text('The last line of the list'), findsOneWidget);
    expect(find.text('The console failed to render'), findsNothing);
  });

  testWidgets('a part in a cell too small for words stays in its cell', (
    t,
  ) async {
    await t.pumpWidget(
      _console(
        (_) => _screen(
          part: const Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(width: 60, height: 20, child: _Broken()),
          ),
        ),
      ),
    );
    await _wait(t);
    await _expectFault(t, 'is not a subtype of type');
    expect(t.getSize(find.byType(BrokenPart)), const Size(60, 20));
    expect(find.text('The last line of the list'), findsOneWidget);
  });

  testWidgets('a page over the console says so and goes back', (t) async {
    await t.pumpWidget(
      _console(
        (_) => _screen(
          onOpen: (context) => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const _Broken())),
        ),
      ),
    );
    await t.tap(find.text('Open the lead'));
    await _wait(t);
    await _expectFault(t, 'is not a subtype of type');
    expect(find.text('This page cannot be shown'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('broken-page-back')));
    await _wait(t);
    expect(find.text('Website Leads'), findsOneWidget);
    expect(find.text('The console failed to render'), findsNothing);
  });

  testWidgets('the whole screen: the error page with Try again, as before', (
    t,
  ) async {
    var broken = true;
    await t.pumpWidget(
      _console(
        (_) =>
            broken ? const _Broken() : const Scaffold(body: Text('Dashboard')),
      ),
    );
    await _wait(t);
    await _expectFault(t, 'is not a subtype of type');
    expect(find.text('The console failed to render'), findsOneWidget);
    broken = false;
    await t.tap(find.text('Try again'));
    await _wait(t);
    expect(find.text('Dashboard'), findsOneWidget);
  });

  testWidgets('a fault of layout still brings the error page', (t) async {
    final report = FlutterError.onError;
    final faults = <Object>[];
    FlutterError.onError = (d) => faults.add(d.exception);
    var page = 0;
    try {
      await t.pumpWidget(
        _console((_) => _screen(part: const _BreaksInLayout())),
      );
      await _wait(t);
      page = find.text('The console failed to render').evaluate().length;
      // The console gives back what it found when it leaves the screen.
      await t.pumpWidget(const SizedBox());
    } finally {
      FlutterError.onError = report;
    }
    expect(faults, isNotEmpty);
    expect(page, 1);
  });

  testWidgets('what the console set, it gives back', (t) async {
    final before = ErrorWidget.builder;
    await t.pumpWidget(_console((_) => _screen()));
    expect(ErrorWidget.builder, isNot(before));
    await t.pumpWidget(const SizedBox());
    expect(ErrorWidget.builder, before);
  });

  testWidgets('a window that fails after its own press does not say that '
      'nothing happened', (t) async {
    // The last answer took a second, the money is posted, and the window
    // cannot draw what came back. "Nothing was changed" made the accountant
    // post it again.
    var posted = 0;
    await t.pumpWidget(
      _console(
        (_) => _screen(
          onOpen: (context) => showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (_) => StatefulBuilder(
              builder: (context, setState) => posted > 0
                  ? const _Broken()
                  : AlertDialog(
                      title: const Text('Receive payment'),
                      actions: [
                        FilledButton(
                          onPressed: () => setState(() => posted++),
                          child: const Text('Post PKR 180,500'),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open the lead'));
    await _wait(t);
    await t.tap(find.text('Post PKR 180,500'));
    await _wait(t);
    await _expectFault(t, 'is not a subtype of type');
    expect(posted, 1);
    expect(find.textContaining('Nothing was changed'), findsNothing);
    expect(find.text('This window cannot be shown'), findsOneWidget);
    expect(
      find.textContaining('look in the list whether it went through'),
      findsOneWidget,
    );
  });

  for (final (name, size) in [
    ('laptop', const Size(1366, 860)),
    ('phone', const Size(390, 844)),
  ]) {
    testWidgets('a drawing that cannot be painted in a window leaves the '
        'console, and what is typed on it, alone ($name)', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final report = FlutterError.onError;
      final log = <String>[];
      FlutterError.onError = (d) => log.add('${d.exception}');
      late final int page, typedBehind, typedAfter;
      try {
        await t.pumpWidget(
          _console(
            (_) => _screen(
              onOpen: (context) => showDialog<void>(
                context: context,
                builder: (_) => const AlertDialog(
                  title: Text('Costing'),
                  content: CustomPaint(
                    painter: _BadPaint(),
                    size: Size(200, 80),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.enterText(
          find.byKey(const ValueKey('typed')),
          'Bilal, 4 rooms',
        );
        await t.tap(find.text('Open the lead'));
        await _wait(t);
        page = find.text('The console failed to render').evaluate().length;
        typedBehind = find.text('Bilal, 4 rooms').evaluate().length;
        // A press beside the window closes it.
        await t.tapAt(const Offset(5, 5));
        await _wait(t);
        typedAfter = find.text('Bilal, 4 rooms').evaluate().length;
        await t.pumpWidget(const SizedBox());
      } finally {
        FlutterError.onError = report;
      }
      expect(log, contains('Bad state: No such colour'));
      expect((page, typedBehind, typedAfter), (0, 1, 1));
    });
  }

  testWidgets('a drawing of the console\'s own screen that cannot be painted '
      'brings the error page, also while a window lies over it', (t) async {
    final report = FlutterError.onError;
    FlutterError.onError = (_) {};
    late StateSetter redraw;
    var bad = false;
    late final int before, after;
    try {
      await t.pumpWidget(
        _console(
          (_) => _screen(
            part: StatefulBuilder(
              builder: (context, setState) {
                redraw = setState;
                return bad
                    ? const CustomPaint(
                        painter: _BadPaint(),
                        size: Size(200, 80),
                      )
                    : const Text('A chart');
              },
            ),
            onOpen: (context) => showDialog<void>(
              context: context,
              builder: (_) => const AlertDialog(title: Text('Costing')),
            ),
          ),
        ),
      );
      await t.tap(find.text('Open the lead'));
      await _wait(t);
      before = find.text('The console failed to render').evaluate().length;
      redraw(() => bad = true);
      await _wait(t);
      after = find.text('The console failed to render').evaluate().length;
      await t.pumpWidget(const SizedBox());
    } finally {
      FlutterError.onError = report;
    }
    expect((before, after), (0, 1));
  });
}
