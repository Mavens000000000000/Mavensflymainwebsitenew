// A part of the console that cannot be built says so, and the rest stands
// (owner, 23 Dec 2026: a lead was opened and the screen went blank).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

/// A fault that says of itself what the published page would say.
class _Says implements Exception {
  const _Says(this.text);
  final String text;
  @override
  String toString() => text;
}

class _Throws extends StatelessWidget {
  const _Throws(this.fault);
  final Object fault;
  @override
  Widget build(BuildContext context) => throw fault;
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
    // The window is a healthy one: a Close here would throw away what is
    // typed in it.
    expect(find.byKey(const ValueKey('broken-window-close')), findsNothing);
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

  for (final (name, size, window) in [
    // As the card after a posting stands: its frame is outside what fails.
    (
      'phone',
      const Size(390, 844),
      const Dialog(
        insetPadding: EdgeInsets.all(10),
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: Padding(padding: EdgeInsets.zero, child: _Broken()),
      ),
    ),
    (
      'laptop',
      const Size(1366, 860),
      const Dialog(child: SizedBox(width: 900, height: 600, child: _Broken())),
    ),
    (
      'phone, a window as large as the screen',
      const Size(390, 844),
      const Dialog.fullscreen(child: _Broken()),
    ),
    (
      'phone lying down',
      const Size(740, 360),
      const Dialog(child: SizedBox(width: 300, height: 120, child: _Broken())),
    ),
  ]) {
    testWidgets('a window of which only the frame could be drawn says so and '
        'closes ($name)', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        _console(
          (_) => _screen(
            onOpen: (context) => showDialog<void>(
              context: context,
              // A press beside it does nothing.
              barrierDismissible: false,
              builder: (_) => window,
            ),
          ),
        ),
      );
      await t.enterText(find.byKey(const ValueKey('typed')), 'Bilal, 4 rooms');
      await t.tap(find.text('Open the lead'));
      await _wait(t);
      await _expectFault(t, 'is not a subtype of type');
      final close = find.byKey(const ValueKey('broken-window-close'));
      expect(close, findsOneWidget);
      expect(find.text('This window cannot be shown'), findsOneWidget);
      await t.ensureVisible(close);
      await t.tap(close);
      await _wait(t);
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Bilal, 4 rooms'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('one broken row of a list in a window gets no Close', (t) async {
    await t.pumpWidget(
      _console(
        (_) => _screen(
          onOpen: (context) => showDialog<void>(
            context: context,
            builder: (_) => Dialog(
              child: ListView(
                children: const [Text('Row 1'), _Broken(), Text('Row 3')],
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open the lead'));
    await _wait(t);
    await _expectFault(t, 'is not a subtype of type');
    expect(find.text('Row 3'), findsOneWidget);
    expect(
      find.textContaining('This part could not be shown.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('broken-window-close')), findsNothing);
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

  test(
    'the technical line names the kinds and never a value of the record',
    () {
      // Left: the first line of the fault as the published page writes it (a
      // program compiled as the page is, 24 Dec 2026), with made-up values.
      const said = {
        'TypeError: "ZZ0000001": type \'String\' is not a subtype of type '
                '\'int\'':
            "type 'String' is not a subtype of type 'int'",
        'TypeError: "Paid 180,500\nto Bilal": type \'String\' is not a '
                'subtype of type \'List<dynamic>\'':
            "type 'String' is not a subtype of type 'List<dynamic>'",
        "type 'int' is not a subtype of type 'String' in type cast":
            "type 'int' is not a subtype of type 'String'",
        'FormatException: 0300 0000000': 'FormatException',
        'FormatException: SyntaxError: Unexpected token \'P\', "Paid 180,5"... '
                'is not valid JSON':
            'FormatException',
        'Invalid argument (name): No enum value with that name: "Bilal"':
            'Invalid argument',
        'Bad state: MF-INV-20261224-0001 of Bilal Aslam': 'Bad state',
        'Bad state: No element': 'Bad state: No element',
        'Null check operator used on a null value':
            'Null check operator used on a null value',
        'RangeError (end): Invalid value: Not in inclusive range 0..9: 40':
            'RangeError',
        'Exception: No booking of Bilal Aslam': 'Exception',
        'Bilal Aslam: no passport': 'Unknown fault',
        'Refused: ZZ0000001 is not known': 'Unknown fault',
      };
      expect({
        for (final text in said.keys) text: BrokenPart.kindOf(_Says(text)),
      }, said);
    },
  );

  test('the places in the code, without the text a browser puts before them', () {
    String places(String stack) =>
        BrokenPart.placesOf(StackTrace.fromString(stack));
    expect(
      places(
        'TypeError: "Paid 180,500\nat the desk by Bilal": type \'String\' is not '
        'a subtype of type \'int\'\n'
        '    at Object.b (https://example.test/main.dart.js:1:2345)\n'
        '    at aQ.gA (https://example.test/main.dart.js:2:16)',
      ),
      '    at Object.b (https://example.test/main.dart.js:1:2345)\n'
      '    at aQ.gA (https://example.test/main.dart.js:2:16)',
    );
    // Safari and Firefox give the places alone.
    const safari =
        'b@https://example.test/main.dart.js:1:2345\n'
        '@https://example.test/main.dart.js:2:16';
    expect(places(safari), safari);
    expect(
      places('#0      Row.build (package:x/x.dart:7:9)'),
      startsWith('#0'),
    );
    expect(places('Bilal Aslam, ZZ0000001'), '');
    expect(BrokenPart.placesOf(null), '');
  });

  testWidgets('neither the window, the page behind nor "Copy details" shows a '
      'value of the record', (t) async {
    const fault = _Says(
      'TypeError: "ZZ0000001": type \'String\' is not a subtype of type '
      '\'int\'',
    );
    var copied = '';
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await t.pumpWidget(
      _console(
        (_) => _screen(
          part: const _Throws(fault),
          onOpen: (context) => showDialog<void>(
            context: context,
            builder: (_) => const _Throws(fault),
          ),
        ),
      ),
    );
    await _wait(t);
    await _expectFault(t, 'ZZ0000001');
    await t.tap(find.text('Open the lead'));
    await _wait(t);
    await _expectFault(t, 'ZZ0000001');
    expect(find.textContaining('ZZ0000001'), findsNothing);
    expect(find.textContaining('is not a subtype of type'), findsNWidgets(2));
    await t.tap(find.text('Copy details'));
    await _wait(t);
    expect(copied, contains("type 'String' is not a subtype of type 'int'"));
    expect(copied, contains('_Throws.build'));
    expect(copied, isNot(contains('ZZ0000001')));
    // The button itself says so; a message at the foot of the page stood
    // dimmed behind the window.
    expect(find.text('Copied'), findsOneWidget);
    expect(find.text('Details copied.'), findsNothing);
  });

  testWidgets('nor does the error page', (t) async {
    await t.pumpWidget(
      _console(
        (_) => const _Throws(
          _Says('Exception: no passport of Bilal Aslam, ZZ0000001'),
        ),
      ),
    );
    await _wait(t);
    await _expectFault(t, 'ZZ0000001');
    expect(find.text('The console failed to render'), findsOneWidget);
    expect(find.text('Exception'), findsOneWidget);
    expect(find.textContaining('ZZ0000001'), findsNothing);
  });

  for (final (name, size) in [
    ('laptop', const Size(1366, 860)),
    ('phone', const Size(390, 844)),
    ('phone lying down', const Size(740, 360)),
  ]) {
    testWidgets('a whole section that fails says what to do and can be tried '
        'again; the menu beside it stands ($name)', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      var broken = true;
      await t.pumpWidget(
        _console(
          (_) => Scaffold(
            body: Column(
              children: [
                const TextField(key: ValueKey('typed')),
                Expanded(
                  child: Builder(
                    builder: (_) =>
                        broken ? const _Broken() : const Text('The leads'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await _wait(t);
      await _expectFault(t, 'is not a subtype of type');
      await t.enterText(find.byKey(const ValueKey('typed')), 'Bilal');
      expect(find.text('This part could not be shown.'), findsOneWidget);
      expect(
        find.textContaining('look in the list whether it went through'),
        findsOneWidget,
      );
      expect(find.text('Copy details'), findsOneWidget);
      // Nobody can close a section.
      expect(find.byKey(const ValueKey('broken-window-close')), findsNothing);
      final again = find.text('Try again');
      await t.ensureVisible(again);
      await t.tap(again);
      await _wait(t);
      await _expectFault(t, 'is not a subtype of type');
      expect(again, findsOneWidget);
      broken = false;
      await t.ensureVisible(again);
      await t.tap(again);
      await _wait(t);
      expect(t.takeException(), isNull);
      expect(find.text('The leads'), findsOneWidget);
      expect(find.text('This part could not be shown.'), findsNothing);
      expect(find.text('Bilal'), findsOneWidget);
    });
  }
}
