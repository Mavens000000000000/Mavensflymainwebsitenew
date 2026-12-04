// Batch S2 picture harness, the shared part: the batch 0.1 offline
// camera's own parts (fonts, viewport, "Switch to dark", reduced motion,
// error collector, SAMPLE band, sha256) around the real booking and
// enquiry screens, inside the shell's chrome (rail and top bar, as the S1
// harness draws them).
//
// Two frame files use it (see their headers for why there are two):
//   s2_booking_frames_test.dart    F1-F8  (G08-S17, G08-S18, G08-S20,
//                                          G09-S5, G09-S11)
//   s2_enquiry_frames_test.dart    F9-F13 (G12-S12, G12-S16, G12-S20)
//
// This file uses only APIs present at 5b02e42, so it compiles against
// both the base and the batch head. It lives OUTSIDE test/ (the default
// `flutter test` never runs it), it asserts nothing about the app, and it
// never uses matchesGoldenFile. Nothing leaves the machine: no Firebase
// app exists (asserted before the first and after the last frame),
// flutter_test answers every dart:io HTTP request with a local 400, and
// every repository the frames use is an offline fake.
//
// One run = one variant, in its own process:
//
//   $FL test tool/shots/s2/<file> --no-pub -r expanded \
//     --dart-define=S2_OUT=<folder> --dart-define=S2_VARIANT=390-light \
//     --dart-define=S2_COMMIT=<short sha> --dart-define=S2_SET=after
//
// S2_VARIANT: 1440-light, 1440-dark, 390-light, 390-dark or
// 390-light-reduced-motion. S2_SET (before or after) changes one thing
// only: F13 does not press the Saudi seed in the before set (at the base
// it writes at once). Pictures: <S2_OUT>/<variant>/<frame>.png, one
// manifest row per picture in <S2_OUT>/<variant>/manifest-<file>.json.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderEditable, RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart'
    show cc, consoleBrightness, consoleTheme, loadConsoleBrightness,
        setConsoleBrightness;
import 'package:mavensfly/data/firebase/firebase_bootstrap.dart';
import 'package:mavensfly/features/admin/firestore_health.dart'
    show FirestoreHealthBanner;
import 'package:mavensfly/features/admin/widgets/admin_nav_config.dart'
    show AdminNavItem;
import 'package:mavensfly/features/admin/widgets/admin_sidebar.dart'
    show AdminSidebar;
import 'package:mavensfly/features/admin/widgets/admin_topbar.dart'
    show AdminTopBar;

import '../admin/camera.dart';
import '../admin/demo_staff.dart';
import '../admin/frame.dart' show productionRoot;

const s2Out = String.fromEnvironment('S2_OUT', defaultValue: 'build/shots/s2');
const s2Variant = String.fromEnvironment(
  'S2_VARIANT',
  defaultValue: '390-light',
);
const s2Commit = String.fromEnvironment('S2_COMMIT', defaultValue: 'unknown');
const s2Set = String.fromEnvironment('S2_SET', defaultValue: 'after');
const _only = String.fromEnvironment('S2_ONLY');

/// The refusal the rules give a member of staff without the permission.
FirebaseException deniedForShots() => FirebaseException(
  plugin: 'cloud_firestore',
  code: 'permission-denied',
  message: 'Missing or insufficient permissions.',
);

/// What one frame's flow can reach while it runs.
class S2Run {
  /// Inside the console body: dialogs opened from here take the console's
  /// theme, as they do when staff open them.
  final hostKey = GlobalKey(debugLabel: 's2-host');

  /// Set by a body that needs a WidgetRef (Add booking).
  WidgetRef? ref;

  /// Errors no code on the screen caught (they would reach the browser's
  /// console in production, and nothing on the screen would say so).
  final uncaught = <String>[];

  /// What the fake repositories received.
  final writes = <String>[];

  BuildContext get host => hostKey.currentContext!;

  /// Runs [body] so that an error nothing on the screen catches is
  /// recorded here instead of ending the test.
  R? guarded<R>(R Function() body) => runZonedGuarded(body, (e, _) {
    uncaught.add(e.toString().split('\n').first);
  });
}

class S2Frame {
  const S2Frame(
    this.id,
    this.screen,
    this.what, {
    required this.section,
    required this.overrides,
    required this.body,
    required this.flow,
  });

  final String id;
  final String screen;
  final String what;

  /// The rail section the frame stands in (the top bar's title).
  final String section;
  final List<Override> Function(S2Run run) overrides;
  final Widget Function(S2Run run) body;
  final Future<List<String>> Function(WidgetTester t, S2Run run) flow;
}

// ── The chrome ────────────────────────────────────────────────────────

/// The shell's chrome around one section, as the S1 harness's frame (and
/// the camera's composed Quotations frame) draws it.
class _S2Chrome extends StatefulWidget {
  const _S2Chrome({
    required this.items,
    required this.section,
    required this.child,
  });

  final List<AdminNavItem> items;
  final String section;
  final Widget child;

  @override
  State<_S2Chrome> createState() => _S2ChromeState();
}

class _S2ChromeState extends State<_S2Chrome> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    loadConsoleBrightness();
  }

  @override
  void dispose() {
    consoleBrightness.value = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: consoleBrightness,
    builder: (context, _, _) => Theme(
      data: consoleTheme(cc, Theme.of(context)),
      child: _console(context),
    ),
  );

  Widget _console(BuildContext context) {
    final items = widget.items;
    final index = items.indexWhere((i) => i.label == widget.section);
    final selected = index < 0 ? 0 : index;
    final wide = MediaQuery.sizeOf(context).width >= 980;
    AdminSidebar sideNav({required bool drawer}) => AdminSidebar(
      items: items,
      selected: selected,
      onSelect: (_) {
        if (drawer) Navigator.of(context).maybePop();
      },
      collapsed: false,
      onToggleCollapse: () {},
      isDrawer: drawer,
      me: kDemoStaff,
    );
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: cc.paper,
      drawer: wide ? null : Drawer(width: 264, child: sideNav(drawer: true)),
      body: Row(
        children: [
          if (wide) sideNav(drawer: false),
          Expanded(
            child: Column(
              children: [
                const FirestoreHealthBanner(),
                AdminTopBar(
                  title: widget.section,
                  group: index < 0 ? '' : items[index].group,
                  me: kDemoStaff,
                  showMenuButton: !wide,
                  onMenuPressed: () => _scaffoldKey.currentState?.openDrawer(),
                  onBack: () {},
                  onForward: null,
                  onGroup: () {},
                  dueCount: 0,
                  onOpenNotifications: () {},
                  isDark: cc.dark,
                  onToggleBrightness: () => setConsoleBrightness(!cc.dark),
                  onViewWebsite: () {},
                  onSignOut: () {},
                ),
                const Divider(height: 1),
                Expanded(child: widget.child),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Driving ───────────────────────────────────────────────────────────

/// The camera's fixed schedule after every action: never pumpAndSettle.
Future<void> steps(WidgetTester t) => settle(t);

/// Taps [f] where it stands (scrolled into view first), inside
/// [S2Run.guarded] so an error nothing catches is recorded.
Future<void> tapIn(WidgetTester t, S2Run run, Finder f) async {
  if (f.evaluate().isEmpty) throw StateError('Nothing to tap: $f');
  await t.ensureVisible(f.first);
  await t.pump();
  await run.guarded(() => t.tap(f.first, warnIfMissed: false));
  await steps(t);
}

/// Types [text] into the text field labelled [label].
Future<void> typeIn(WidgetTester t, String label, String text) async {
  final f = find.widgetWithText(TextField, label);
  if (f.evaluate().isEmpty) throw StateError('No text field "$label"');
  await t.ensureVisible(f.first);
  await t.pump();
  await t.enterText(f.first, text);
  await steps(t);
  // The touch cursor's handle (the drop under the caret) would cover the
  // line under the box in the picture: hidden, the text and focus kept.
  final editable =
      find.descendant(of: f.first, matching: find.byType(EditableText));
  if (editable.evaluate().isNotEmpty) {
    t.state<EditableTextState>(editable.first).hideToolbar();
    await steps(t);
  }
}

/// Checks that [shows] is on screen; returns a note when it is not.
List<String> reached(Finder shows, String what, List<String> unreached) {
  if (shows.evaluate().isNotEmpty) return <String>[];
  unreached.add(what);
  return ['NOT REACHED: $what'];
}

// ── Capture (as the S1 harness: camera.dart's private parts) ──────────

Future<Uint8List> _capturePng(WidgetTester tester, double dpr) async {
  final element = find.byType(MaterialApp).evaluate().first;
  Uint8List? out;
  await tester.runAsync(() async {
    final shot = await captureImage(element);
    final band = (kSampleBandHeight * dpr).round();
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawImage(shot, ui.Offset.zero, ui.Paint());
    canvas.drawRect(
      ui.Rect.fromLTWH(
        0,
        shot.height.toDouble(),
        shot.width.toDouble(),
        band.toDouble(),
      ),
      ui.Paint()..color = const ui.Color(0xFF7A1F1F),
    );
    final paragraph =
        (ui.ParagraphBuilder(
                ui.ParagraphStyle(
                  fontFamily: 'Nunito_700',
                  fontSize: 13 * dpr,
                  maxLines: 1,
                ),
              )
              ..pushStyle(
                ui.TextStyle(
                  color: const ui.Color(0xFFFFFFFF),
                  letterSpacing: 0.6 * dpr,
                ),
              )
              ..addText(kSampleBandText))
            .build()
          ..layout(ui.ParagraphConstraints(width: shot.width - 24 * dpr));
    canvas.drawParagraph(
      paragraph,
      ui.Offset(12 * dpr, shot.height + (band - paragraph.height) / 2),
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(shot.width, shot.height + band);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    out = data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    image.dispose();
    picture.dispose();
    shot.dispose();
  });
  return out!;
}

bool _unnamed(InlineSpan span) => span.style?.fontFamily == null;

InlineSpan _named(InlineSpan span) {
  final style = (span.style ?? const TextStyle()).copyWith(
    fontFamily: 'Roboto',
  );
  if (span is TextSpan) {
    return TextSpan(
      text: span.text,
      children: span.children,
      style: style,
      recognizer: span.recognizer,
      mouseCursor: span.mouseCursor,
      onEnter: span.onEnter,
      onExit: span.onExit,
      semanticsLabel: span.semanticsLabel,
      locale: span.locale,
      spellOut: span.spellOut,
    );
  }
  return span;
}

/// Text with no font family, redrawn in the production default face
/// (B01-16). Returns [patched, remaining].
Future<List<List<String>>> _defaultFamily(WidgetTester tester) async {
  List<RenderObject> unnamed() => [
    for (final o in tester.allRenderObjects)
      if ((o is RenderParagraph && o.text is TextSpan && _unnamed(o.text)) ||
          (o is RenderEditable &&
              o.text is TextSpan &&
              _unnamed(o.text!) &&
              o.text!.toPlainText().isNotEmpty))
        o,
  ];
  String textOf(RenderObject o) =>
      (o is RenderParagraph ? o.text : (o as RenderEditable).text!)
          .toPlainText()
          .trim();
  final found = unnamed().where((o) => textOf(o).isNotEmpty).toList();
  if (found.isEmpty) return [[], []];
  final patched = <String>[];
  for (final o in found) {
    patched.add(textOf(o));
    if (o is RenderParagraph) {
      o.text = _named(o.text);
    } else if (o is RenderEditable) {
      o.text = _named(o.text!);
    }
  }
  await tester.pump();
  return [
    patched,
    [
      for (final o in unnamed())
        if (textOf(o).isNotEmpty) textOf(o),
    ],
  ];
}

// ── The run ───────────────────────────────────────────────────────────

/// Draws every frame of [frames] for the variant [s2Variant] and writes
/// `manifest-<file>.json` next to the pictures.
void runS2Frames(String file, List<S2Frame> frames) {
  TestWidgetsFlutterBinding.ensureInitialized();
  final parts = s2Variant.split('-');
  final width = ShotWidth.byWidth(int.parse(parts[0]))!;
  final dark = parts[1] == 'dark';
  final reduced = s2Variant.endsWith('reduced-motion');
  final dir = '$s2Out/$s2Variant';
  final rows = <Map<String, Object?>>[];
  final only = [
    for (final s in _only.split(','))
      if (s.trim().isNotEmpty) s.trim(),
  ];

  setUpAll(() async {
    expect(FirebaseBootstrap.initialized, isFalse);
    expect(HttpOverrides.current, isNotNull);
    await prepareTypeAndIcons();
    Directory(dir).createSync(recursive: true);
  });

  tearDownAll(() {
    File('$dir/manifest-$file.json').writeAsStringSync(
      const JsonEncoder.withIndent(' ').convert({
        'variant': s2Variant,
        'set': s2Set,
        'commit': s2Commit,
        'rows': rows,
      }),
    );
    expect(FirebaseBootstrap.initialized, isFalse);
  });

  for (final frame in frames) {
    if (only.isNotEmpty && !only.any(frame.id.startsWith)) continue;
    testWidgets('${frame.id} @ $s2Variant', (tester) async {
      setViewport(tester, width);
      if (reduced) emulateReducedMotion(tester);
      addTearDown(() => consoleBrightness.value = false);
      final run = S2Run();
      final errors = ShotErrors()..install();
      final sources = <String>[];
      final collect = FlutterError.onError;
      FlutterError.onError = (details) {
        final text = details.toString();
        if (RegExp(r'overflowed by [\d.]+ pixels').hasMatch(text)) {
          final at = RegExp(r'(\w+)\s+\S*?file://\S*?/(lib/\S+?\.dart:\d+)')
              .firstMatch(text);
          sources.add(
            '${details.exceptionAsString().split('\n').first.trim()} <- '
            '${at == null ? 'source not given' : '${at[1]} ${at[2]}'}',
          );
        }
        collect?.call(details);
      };
      final unreached = <String>[];
      final notes = <String>[];
      try {
        // The live rail, read from the real dashboard (as S1 does).
        await tester.pumpWidget(productionRoot(key: ValueKey('${frame.id}#r')));
        await tester.pump();
        await precacheLogo(tester);
        await tester.pump(const Duration(milliseconds: 100));
        if (!width.wide) await openDrawer(tester);
        final items = readRail(tester);

        errors.phase = 'target';
        await tester.pumpWidget(
          productionRoot(
            key: ValueKey('${frame.id}#s2'),
            overrides: frame.overrides(run),
            console: _S2Chrome(
              items: items,
              section: frame.section,
              child: KeyedSubtree(key: run.hostKey, child: frame.body(run)),
            ),
          ),
        );
        await tester.pump();
        await precacheLogo(tester);
        if (dark) notes.add('dark: ${await switchToDark(tester)}');
        await steps(tester);
        final flowNotes = await frame.flow(tester, run);
        for (final n in flowNotes) {
          if (n.startsWith('NOT REACHED: ')) {
            unreached.add(n.substring('NOT REACHED: '.length));
          }
        }
        notes.addAll(flowNotes);
        await steps(tester);
      } finally {
        FlutterError.onError = collect;
        errors.uninstall();
      }
      final fam = await _defaultFamily(tester);
      // Add booking's confirmation line prints the wall clock
      // ("<number> saved 10:52"); recorded so two runs can be told apart.
      // A dialog whose layout failed cannot be walked "on stage"; the
      // whole tree is walked instead.
      final clock = [
        for (final e in find
            .textContaining(RegExp(r' saved \d\d:\d\d'), skipOffstage: false)
            .evaluate())
          if (e.widget is Text) (e.widget as Text).data ?? '',
      ];
      final png = await _capturePng(tester, width.dpr);
      File('$dir/${frame.id}.png').writeAsBytesSync(png);
      final sha = sha256Hex(png);
      final problems = [
        ...errors.others,
        for (final t in fam[1]) 'unnamed text still in the test font: "$t"',
      ];
      rows.add({
        'file': '$s2Variant/${frame.id}.png',
        'frame': frame.id,
        'screen': frame.screen,
        'section': frame.section,
        'what': frame.what,
        'variant': s2Variant,
        'set': s2Set,
        'viewport': width.viewport,
        'dpr': width.dpr,
        'theme': dark ? 'dark' : 'light',
        'reducedMotion': reduced,
        'data': 'SAMPLE',
        'overflows': errors.targetOverflows,
        'overflow_messages': errors.overflows,
        'overflow_sources': sources,
        'unreached': unreached,
        'writes': run.writes,
        'uncaught': run.uncaught,
        if (clock.isNotEmpty) 'clock_text': clock,
        'notes': notes,
        if (fam[0].isNotEmpty) 'default_family_total': fam[0].length,
        'errors': problems,
        'bytes': png.length,
        'sha256': sha,
        'commit': s2Commit,
      });
      stdout.writeln(
        's2: ${frame.id} @ $s2Variant ${png.length} B '
        'overflows ${errors.targetOverflows} writes ${run.writes} '
        'uncaught ${run.uncaught} ${notes.join('; ')}',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 25));
      if (problems.isNotEmpty) fail(problems.join('\n'));
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
}
