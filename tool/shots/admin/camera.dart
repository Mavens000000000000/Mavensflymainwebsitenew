// The offline camera's moving parts: viewport, brightness, reduced
// motion, navigation, the fixed pump schedule, the error collector, the
// capture, the SAMPLE band, sha256 and the manifest.
//
// Every choice here is from offline-camera.md (section numbers below)
// and plan section 5 step S2:
//   * viewport through `tester.view`, never `setSurfaceSize` alone (3.3);
//   * dark by tapping the top bar's own "Switch to dark" AFTER mounting,
//     because the console resets its brightness when it mounts (3.4);
//   * reduced motion through FakeAccessibilityFeatures (3.5);
//   * navigation by the rail, scoped to `AdminSidebar`; on the phone,
//     the menu button and the drawer (3.6);
//   * a fixed pump schedule, never `pumpAndSettle`: the skeleton pulses
//     forever, and a fixed total lands the pulse on the same frame in
//     the before and after sets (3.6);
//   * `captureImage` of the MaterialApp, i.e. the whole view at physical
//     resolution including dialogs and drawers, encoded inside
//     `runAsync` (3.7); never `matchesGoldenFile`;
//   * overflow errors recorded, every other error fails the shot (3.9).
//
// Nothing here talks to a network or to Firebase: there is no Firebase
// app in `flutter test`, and flutter_test replaces every dart:io
// HttpClient with a mock that answers 400 (offline-camera.md 8).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show FlutterExceptionHandler;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderEditable, RenderParagraph;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/core/design/console_palette.dart'
    show consoleBrightness;
import 'package:mavensfly/features/admin/quotation/admin_quotation_bookings.dart'
    show AdminBooking;
import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart'
    show QuotationRow;
import 'package:mavensfly/features/admin/widgets/admin_nav_config.dart'
    show AdminNavItem;
import 'package:mavensfly/features/admin/widgets/admin_sidebar.dart'
    show AdminSidebar;
import 'package:mavensfly/features/admin/widgets/admin_topbar.dart'
    show AdminTopBar;

import 'demo_staff.dart';
import 'frame.dart';
import 'sections.dart';
import 'shot_quotation_adapter.dart';

// ── Widths ────────────────────────────────────────────────────────────

/// The two viewports (plan section 2.4). 1440x900 at 1x gives a
/// 1440x900 px picture; 390x844 at 2x gives 780x1688 px.
enum ShotWidth {
  desktop(1440, 900, 1.0),
  phone(390, 844, 2.0);

  const ShotWidth(this.width, this.height, this.dpr);
  final int width;
  final int height;
  final double dpr;

  /// `1440x900`: the logical viewport, as in folder names.
  String get viewport => '${width}x$height';

  /// The inline rail shows at 980 and wider (admin_dashboard.dart).
  bool get wide => width >= 980;

  static ShotWidth? byWidth(int w) {
    for (final v in values) {
      if (v.width == w) return v;
    }
    return null;
  }
}

/// Shell surfaces beyond the 37 sections (plan section 6.1).
abstract final class ShellSurface {
  static const drawer = 'drawer';
  static const railCollapsed = 'rail-collapsed';
  static const notifications = 'notifications';
}

// ── One picture ───────────────────────────────────────────────────────

/// Everything that decides one picture.
class ShotPlan {
  const ShotPlan({
    required this.section,
    required this.state,
    required this.width,
    required this.dark,
    this.surface,
    this.reducedMotion = false,
    this.composedCheck = false,
  });

  /// Null for a shell surface (`00-shell`).
  final ShotSection? section;
  final ShotState state;
  final ShotWidth width;
  final bool dark;

  /// One of [ShellSurface]; null for a section's first screen.
  final String? surface;
  final bool reducedMotion;

  /// The composed Quotations frame in its error state, written to
  /// build/ only, so its chrome can be compared with the in-shell error
  /// picture (plan section 10.1, "the composed frame drifts").
  final bool composedCheck;

  String get theme => dark ? 'dark' : 'light';

  /// `390x844-light-reduced-motion`.
  String get folder =>
      '${width.viewport}-$theme${reducedMotion ? '-reduced-motion' : ''}';

  /// `03-leads-and-crm--loading`, `00-shell.drawer--empty`.
  String get name {
    final base = section?.id ?? '00-shell';
    final dot = surface == null ? '' : '.$surface';
    return '$base$dot--${state.slug}';
  }

  /// Relative to the set's folder.
  String get file => '$folder/$name.png';

  /// Quotations outside its error-connection state is drawn in the
  /// composed frame (and so is the composed check).
  bool get composed =>
      composedCheck ||
      (section?.route == ShotRoute.aComposed &&
          state != ShotState.errorConnection);

  /// As written in the manifest: A or A-composed.
  String get routeLabel =>
      composed ? ShotRoute.aComposed.label : ShotRoute.a.label;

  /// Counts towards the 222 rule: a section's first screen, light, not
  /// the reduced-motion copy, in one of the three counted states.
  bool get countsFor222 =>
      section != null &&
      surface == null &&
      !dark &&
      !reducedMotion &&
      !composedCheck &&
      state.counted;

  /// The test's name; `--plain-name 03-leads-and-crm` selects a section.
  String testName(String set) =>
      '${composedCheck ? 'composed-check' : set} $file';
}

// ── The run ───────────────────────────────────────────────────────────

/// SAMPLE data handed in by the entry point (fixtures.dart), so this
/// file does not depend on the fixtures.
class SampleWorld {
  const SampleWorld({
    required this.overrides,
    required this.overrideNames,
    required this.quotationRows,
    required this.quotationBookings,
  });

  final List<Override> Function() overrides;
  final List<String> overrideNames;
  final List<QuotationRow> Function() quotationRows;
  final List<AdminBooking> Function() quotationBookings;
}

/// One invocation of the camera: where pictures go, and the manifest.
class ShotRun {
  ShotRun({
    required this.set,
    required this.commit,
    required this.outDir,
    required this.settings,
    this.sample,
  });

  /// `scratch`, `before`, `after-0.1`, …
  final String set;

  /// Short sha of the commit the pictures are taken on.
  final String commit;

  /// `build/shots/admin` for scratch, else
  /// `docs/admin-redesign/screenshots/<set>`.
  final String outDir;

  /// The switches this run was started with, for the manifest.
  final Map<String, String> settings;

  /// Null unless SHOT_FIXTURES=on.
  final SampleWorld? sample;

  final String startedAt = DateTime.now().toUtc().toIso8601String();
  String materialIcons = '';

  final List<Map<String, Object?>> rows = [];
  final List<Map<String, Object?>> failures = [];
  final List<Map<String, Object?>> checks = [];

  /// Pictures this run could not draw offline (an [OfflineGap] that
  /// reproduced): no PNG, one entry each under `not_drawn_offline`.
  final List<Map<String, Object?>> notDrawn = [];

  /// The composed error check always goes to the git-ignored build/, in
  /// a sibling of the scratch set's folder (build/shots/admin), so the
  /// index of the scratch set never finds these unlisted files.
  static const composedCheckDir = 'build/shots/admin-composed-check';

  String get manifestPath => '$outDir/manifest-route-a.json';

  /// Writes (merges into) `manifest-route-a.json`.
  ///
  /// Rows are keyed by `file`: a later run of the same set (for example
  /// the populated run of step S5) replaces its own rows and keeps the
  /// others. `identical_to` is recomputed over the merged rows, which is
  /// what exposes the states that flatten to empty.
  void flush() {
    final file = File(manifestPath);
    final byFile = <String, Map<String, Object?>>{};
    final runs = <Object?>[];
    var oldFailures = <Object?>[];
    var oldChecks = <Object?>[];
    var oldNotDrawn = <Object?>[];
    if (file.existsSync()) {
      try {
        final old = jsonDecode(file.readAsStringSync());
        if (old is Map<String, dynamic>) {
          for (final r in (old['pictures'] as List? ?? const [])) {
            if (r is Map<String, dynamic>) {
              byFile['${r['file']}'] = Map<String, Object?>.from(r);
            }
          }
          runs.addAll(old['runs'] as List? ?? const []);
          oldFailures = List<Object?>.from(
            old['failures'] as List? ?? const [],
          );
          oldChecks = List<Object?>.from(
            old['composed_checks'] as List? ?? const [],
          );
          oldNotDrawn = List<Object?>.from(
            old['not_drawn_offline'] as List? ?? const [],
          );
        }
      } catch (e) {
        stdout.writeln(
          'camera: could not read the old manifest ($e); '
          'starting a new one.',
        );
      }
    }
    final mine = {for (final r in rows) '${r['file']}'};
    // Every file this run attempted, whether it succeeded or failed: old
    // failure entries for these are replaced by this run's outcome.
    final failedNow = {for (final f in failures) '${f['file']}'};
    final notDrawnNow = {for (final n in notDrawn) '${n['file']}'};
    final attempted = {...mine, ...failedNow, ...notDrawnNow};
    // A picture that cannot be drawn offline has no row (an older row,
    // for example a blank picture from before the gap was declared, is
    // dropped with its file; takeShot deletes the file).
    for (final f in notDrawnNow) {
      byFile.remove(f);
    }
    for (final r in rows) {
      byFile['${r['file']}'] = r;
    }
    // A row kept from an earlier run whose file this run tried and failed
    // to take again says so, instead of reading as current.
    for (final f in failedNow) {
      final kept = byFile[f];
      if (kept != null && !mine.contains(f)) {
        kept['last_attempt_failed'] = startedAt;
      }
    }
    final pictures = byFile.values.toList()
      ..sort((a, b) => '${a['file']}'.compareTo('${b['file']}'));
    final bySha = <String, List<String>>{};
    for (final p in pictures) {
      bySha.putIfAbsent('${p['sha256']}', () => []).add('${p['file']}');
    }
    for (final p in pictures) {
      p['identical_to'] = [
        for (final f in bySha['${p['sha256']}'] ?? const <String>[])
          if (f != p['file']) f,
      ];
    }
    // The run time and commit of the counted (non-SAMPLE) pictures, not of
    // whichever run wrote last: the S5 populated run must not replace the
    // S4 time that the before/after comparison and the index read.
    final counted = [
      for (final p in pictures)
        if (p['data'] != 'SAMPLE') p,
    ];
    final takenTimes = [
      for (final p in counted)
        if (p['taken'] is String) p['taken'] as String,
    ]..sort();
    final countedCommits = <String>{
      for (final p in counted)
        if (p['commit'] is String) p['commit'] as String,
    };
    final countedRun = takenTimes.isEmpty ? startedAt : takenTimes.first;
    final countedCommit = countedCommits.isEmpty
        ? commit
        : (countedCommits.toList()..sort()).join(',');
    // A picture whose shot collected an error other than an overflow is
    // written with threw: true and then fails its test; count those too,
    // so the summary never says "0 failure(s)" over a run that threw.
    final threwNow = rows.where((r) => r['threw'] == true).length;
    runs.add({
      'started': startedAt,
      'finished': DateTime.now().toUtc().toIso8601String(),
      'commit': commit,
      'settings': settings,
      'pictures': rows.length,
      'threw': threwNow,
      'failures': failures.length,
      'not_drawn_offline': notDrawn.length,
    });
    final out = <String, Object?>{
      'set': set,
      'route': 'A',
      'commit': countedCommit,
      'flutter': _flutterVersion(),
      'dart': Platform.version.split(' ').first,
      'route_a_run': countedRun,
      'last_run': startedAt,
      'last_commit': commit,
      'material_icons': materialIcons,
      'pictures': pictures,
      'failures': [
        for (final f in oldFailures)
          if (f is Map && !attempted.contains('${f['file']}')) f,
        ...failures,
      ],
      'not_drawn_offline': [
        for (final n in oldNotDrawn)
          if (n is Map && !attempted.contains('${n['file']}')) n,
        ...notDrawn,
      ],
      'composed_checks': [
        for (final c in oldChecks)
          if (c is Map && !checks.any((n) => '${n['file']}' == '${c['file']}'))
            c,
        ...checks,
      ],
      'runs': runs,
    };
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(out)}\n',
    );
    stdout.writeln(
      'camera: ${rows.length} picture(s), $threwNow threw, '
      '${failures.length} failure(s), ${notDrawn.length} not drawable '
      'offline -> $manifestPath',
    );
  }
}

String _flutterVersion() {
  final env = Platform.environment;
  // The same SDK roots prepareTypeAndIcons tries.
  final roots = [
    env['FLUTTER_ROOT'] ?? '',
    '${env['HOME'] ?? ''}/flutter-sdk',
    '${env['HOME'] ?? ''}/flutter-sdk/flutter',
  ];
  for (final root in roots) {
    final f = File('$root/bin/cache/flutter.version.json');
    try {
      if (!f.existsSync()) continue;
      final j = jsonDecode(f.readAsStringSync());
      if (j is Map && j['frameworkVersion'] is String) {
        return j['frameworkVersion'] as String;
      }
    } catch (_) {
      // Try the next root; the version is metadata, not a gate.
    }
  }
  return 'unknown';
}

// ── Type and icons (offline-camera.md 3.2) ────────────────────────────

const _faces = {
  'Regular': 400,
  'Medium': 500,
  'SemiBold': 600,
  'Bold': 700,
  'ExtraBold': 800,
};

/// Registers the bundled faces and MaterialIcons, and primes
/// google_fonts. Returns the MaterialIcons file used.
///
/// The camera lives under tool/, so test/flutter_test_config.dart does
/// NOT apply to it: it does all of this itself.
///   1. No runtime font fetching (no network in a test).
///   2. Each bundled TTF under `<Family>_<weight>` (the name google_fonts
///      asks for) and the bare family.
///   3. Roboto = Nunito-Regular, as production declares in pubspec.yaml:
///      the dark console theme is built from ThemeData.dark(), whose
///      text theme asks for Roboto; without this every Material label in
///      a dark picture paints as boxes. Text whose style names no family
///      at all cannot be reached this way; takeShot redraws it in Roboto
///      before the capture (_applyDefaultFamily).
///   4. MaterialIcons from the SDK cache, and a THROW if it is missing:
///      a picture without icons is a picture of a different screen.
///   5. google_fonts primed once (the same list as
///      test/flutter_test_config.dart), so no face loads mid-test.
Future<String> prepareTypeAndIcons() async {
  GoogleFonts.config.allowRuntimeFetching = false;

  for (final family in ['Montserrat', 'Nunito']) {
    for (final e in _faces.entries) {
      final file = File('assets/google_fonts/$family-${e.key}.ttf');
      if (!file.existsSync()) {
        throw StateError(
          'Missing bundled face ${file.path}: run from the '
          'repository root.',
        );
      }
      final bytes = file.readAsBytesSync();
      for (final name in ['${family}_${e.value}', family]) {
        final loader = FontLoader(name)
          ..addFont(Future.value(ByteData.sublistView(bytes)));
        await loader.load();
      }
    }
  }
  final fallback = File('assets/google_fonts/Nunito-Regular.ttf');
  final roboto = FontLoader('Roboto')
    ..addFont(Future.value(ByteData.sublistView(fallback.readAsBytesSync())));
  await roboto.load();

  final env = Platform.environment;
  final candidates = [
    '${env['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts',
    '${env['HOME'] ?? ''}/flutter-sdk/bin/cache/artifacts/material_fonts',
    '${env['HOME'] ?? ''}/flutter-sdk/flutter/bin/cache/artifacts/material_fonts',
  ];
  String? icons;
  for (final dir in candidates) {
    final f = File('$dir/MaterialIcons-Regular.otf');
    if (!f.existsSync()) continue;
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    await loader.load();
    icons = f.path;
    break;
  }
  if (icons == null) {
    throw StateError(
      'MaterialIcons-Regular.otf not found in any of:\n'
      '  ${candidates.join('\n  ')}\n'
      'Every icon would paint as an empty box. Set FLUTTER_ROOT.',
    );
  }

  final faces = <TextStyle>[
    for (final w in const [
      FontWeight.w400,
      FontWeight.w500,
      FontWeight.w600,
      FontWeight.w700,
      FontWeight.w800,
    ]) ...[
      GoogleFonts.montserrat(fontWeight: w),
      GoogleFonts.nunito(fontWeight: w),
    ],
  ];
  await GoogleFonts.pendingFonts(faces);
  return icons;
}

// ── Viewport, motion ──────────────────────────────────────────────────

/// Sets the logical viewport through `tester.view` (so MediaQuery
/// follows) and resets it when the test ends.
void setViewport(WidgetTester tester, ShotWidth width) {
  tester.view.devicePixelRatio = width.dpr;
  tester.view.physicalSize = Size(
    width.width * width.dpr,
    width.height * width.dpr,
  );
  addTearDown(tester.view.reset);
}

/// Emulates "reduce motion" for this test only. Today only the console
/// skeleton reacts to it (admin_ui.dart), which is why the reduced-motion
/// picture is the loading state.
void emulateReducedMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(
        disableAnimations: true,
        reduceMotion: true,
      );
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

/// The fixed schedule: one frame, then 1,100 ms in 50 ms steps.
///
/// Never `pumpAndSettle`: the console skeleton repeats forever and
/// WhatsApp Templates shows a spinner. 1,100 ms is one full skeleton
/// pulse and clears the quotation table's 200 ms skeleton delay.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 22; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The brand logo is an asset decoded for real; under the fake clock it
/// never arrives unless it is decoded in `runAsync`. flutter_test keeps
/// the image cache between tests, so after the first test this is
/// immediate.
Future<void> precacheLogo(WidgetTester tester) async {
  final scaffolds = find.byType(Scaffold);
  final at = scaffolds.evaluate().isEmpty
      ? find.byType(MaterialApp).first
      : scaffolds.first;
  final context = tester.element(at);
  await tester.runAsync(
    () => precacheImage(const AssetImage('assets/images/logo.png'), context),
  );
}

// ── Errors (offline-camera.md 3.9) ────────────────────────────────────

/// Collects FlutterErrors during a shot.
///
/// Overflows ("A RenderFlex overflowed by …") are recorded and do not
/// fail the shot: the yellow-and-black stripes are a debug-only marker
/// that staff never see, and phone layouts overflow today. Any other
/// error is collected and fails the shot after its row is written,
/// except the debug-only advisories in [advisoryTexts], which are
/// recorded like overflows (they change no pixel).
/// The original handler is restored in `uninstall`, which the camera
/// calls in a `finally` (flutter_test checks it was restored).
class ShotErrors {
  final List<Map<String, String>> overflows = [];
  final List<Map<String, String>> advisories = [];
  final List<String> others = [];

  /// Debug-only reports that are advice about the app, not a failure to
  /// draw it: recorded in the row's `advisories`, never failing the shot.
  ///
  /// "ListTile background color or ink splashes may be invisible." is
  /// ListTile's debug check (list_tile.dart `_debugCheckBackgroundIsHidden`,
  /// inside an assert) that a coloured widget sits between the tile and
  /// its Material, so the tile's tap ripple is hidden. It is reported
  /// with FlutterError.reportError, not thrown, and paints nothing; the
  /// populated Packages & Services, Group Tickets and User Management
  /// tiles (inside AdminPanel) trigger it. It is evidence for the
  /// redesign (no tap feedback on those rows), not a camera fault.
  static const advisoryTexts = [
    'ListTile background color or ink splashes may be invisible.',
  ];

  /// Which part of the shot is running: overflows before the target
  /// screen is shown (the Dashboard behind a navigation, the drawer) are
  /// kept but not counted against the section.
  String phase = 'before-navigation';

  FlutterExceptionHandler? _original;
  bool _installed = false;

  static final _overflow = RegExp(r'overflowed by [\d.]+ pixels');

  void install() {
    _original = FlutterError.onError;
    _installed = true;
    FlutterError.onError = (details) {
      final text = details.exceptionAsString();
      final first = text.split('\n').first.trim();
      if (_overflow.hasMatch(text)) {
        overflows.add({'phase': phase, 'message': first});
      } else if (advisoryTexts.contains(first)) {
        advisories.add({'phase': phase, 'message': first});
      } else {
        others.add('[$phase] ${details.library ?? ''}: $first');
      }
    };
  }

  void uninstall() {
    if (!_installed) return;
    FlutterError.onError = _original;
    _installed = false;
  }

  int get targetOverflows =>
      overflows.where((o) => o['phase'] == 'target').length;
}

// ── Reading and driving the shell ─────────────────────────────────────

/// The live rail: `AdminSidebar.items` of the rail on screen (inline at
/// 1440, in the open drawer at 390).
List<AdminNavItem> readRail(WidgetTester tester) {
  final rail = find.byType(AdminSidebar);
  if (rail.evaluate().isEmpty) {
    throw StateError('No AdminSidebar on screen: the rail cannot be read.');
  }
  return tester.widget<AdminSidebar>(rail.first).items;
}

/// Fails the test when the live rail and sections.dart disagree.
void expectRailMatchesTable(List<AdminNavItem> live) {
  final problem = checkAgainstLiveRail(live);
  if (problem != null) fail(problem);
}

String _topBarTitle(WidgetTester tester) {
  final bar = find.byType(AdminTopBar);
  if (bar.evaluate().isEmpty) return '';
  return tester.widget<AdminTopBar>(bar.first).title;
}

/// How long the camera lets the light-to-dark change run in ONE frame.
///
/// Material's own `AnimatedDefaultTextStyle` (and the other implicit
/// theme transitions) run for kThemeChangeDuration, 200 ms. The console's
/// light text style inherits and Material's dark Typography does not, so
/// every in-between frame of that transition trips TextStyle.lerp's
/// debug-only assertion "Failed to interpolate TextStyles with different
/// inherit values" (in a release build the style simply jumps). One
/// frame longer than the transition lands every tween on its end value
/// (Tween.transform(1.0) returns `end` without lerping), so nothing
/// in-between is drawn and nothing in the console is changed. The
/// pictures show the settled dark console, as staff see it after the
/// toggle.
const kDarkTransitionFrame = Duration(milliseconds: 400);

/// Marks every element dirty, as a hot reload does, so the next frame
/// rebuilds the whole tree.
///
/// Why the camera needs it: the console's `ValueListenableBuilder`
/// rebuilds its subtree when the brightness changes, but Flutter does not
/// rebuild a `const` widget whose configuration is unchanged, and many
/// console widgets are `const` and read the global palette `cc` in their
/// own build (for example `const DashboardSectionHeader`,
/// admin_dashboard_home.dart:309). Right after the toggle those keep
/// their light colours until something else rebuilds them (in production
/// too: a navigation, or the next load, which mounts the console dark
/// from the saved preference). The camera photographs the dark console
/// as it is drawn when it is BUILT dark, which is what staff with the
/// preference saved see on every load; it cannot load the preference
/// itself, because `readLocal` is the non-web stub on the test VM.
void _rebuildEverything(WidgetTester tester) {
  void mark(Element e) {
    e.markNeedsBuild();
    e.visitChildren(mark);
  }

  tester.binding.rootElement?.visitChildren(mark);
}

/// Taps the top bar's own "Switch to dark" (both widths). Falls back to
/// the button's own `onPressed` if the tap does not land, and fails if
/// the console is still light. Then rebuilds the whole tree (see
/// [_rebuildEverything]) and lets the theme transition finish in one
/// frame ([kDarkTransitionFrame]). Returns how it was done.
Future<String> switchToDark(WidgetTester tester) async {
  final toggle = find.byTooltip('Switch to dark');
  if (toggle.evaluate().isEmpty) {
    throw StateError('No "Switch to dark" control in the top bar.');
  }
  await tester.tap(toggle.first, warnIfMissed: false);
  await tester.pump();
  var how = 'tap';
  if (!consoleBrightness.value) {
    how = 'onPressed';
    final button = find.ancestor(
      of: toggle.first,
      matching: find.byType(IconButton),
    );
    final onPressed = button.evaluate().isEmpty
        ? null
        : tester.widget<IconButton>(button.first).onPressed;
    onPressed?.call();
    await tester.pump();
  }
  if (!consoleBrightness.value) {
    throw StateError('The console did not switch to dark.');
  }
  _rebuildEverything(tester);
  await tester.pump();
  await tester.pump(kDarkTransitionFrame);
  return '$how, whole tree rebuilt, transition in one '
      '${kDarkTransitionFrame.inMilliseconds} ms frame';
}

/// Opens the phone drawer with the top bar's menu button.
Future<String> openDrawer(WidgetTester tester) async {
  var how = 'tap';
  final menu = find.byTooltip('Open navigation');
  if (menu.evaluate().isNotEmpty) {
    await tester.tap(menu.first, warnIfMissed: false);
  }
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  if (find.byType(Drawer).evaluate().isEmpty) {
    how = 'openDrawer()';
    tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
  if (find.byType(Drawer).evaluate().isEmpty) {
    throw StateError('The navigation drawer did not open.');
  }
  return how;
}

/// Whether [target] is built, lies wholly inside [scrollable]'s box and
/// would receive a tap at its centre (the rail's bottom user card sits
/// over the last rows: an item under it is not tappable). The same test
/// flutter_test's own "tap missed" warning uses.
bool _tappable(WidgetTester tester, Finder target, Finder scrollable) {
  if (target.evaluate().isEmpty || scrollable.evaluate().isEmpty) {
    return false;
  }
  final item = tester.getRect(target.first);
  final view = tester.getRect(scrollable);
  if (item.top < view.top || item.bottom > view.bottom) return false;
  final box = tester.renderObject(target.first);
  final result = tester.hitTestOnBinding(item.center);
  return result.path.any((entry) => entry.target == box);
}

/// Opens [label] from the rail on screen (inline or in the drawer):
/// scroll the rail until the label is built, tap it, and check the top
/// bar's title. Falls back to the rail's public `onSelect`, which runs
/// the dashboard's own navigation. On the phone the drawer closes as in
/// production (`onSelect` pops it). Returns how it was done.
Future<String> goTo(WidgetTester tester, String label) async {
  final rail = find.byType(AdminSidebar).first;
  final items = tester.widget<AdminSidebar>(rail).items;
  final index = items.indexWhere((i) => i.label == label);
  if (index < 0) throw StateError('"$label" is not on the live rail.');
  final target = find.descendant(of: rail, matching: find.text(label));
  final scrollable = find
      .descendant(of: rail, matching: find.byType(Scrollable))
      .first;
  var how = 'tap';
  try {
    // A person taps an item that is already on screen without scrolling
    // the rail. scrollUntilVisible always ends in ensureVisible, which
    // would move even a visible item to the top of the rail, so it is
    // used only for an item outside the rail's visible part.
    if (!_tappable(tester, target, scrollable)) {
      await tester.scrollUntilVisible(
        target,
        120,
        scrollable: scrollable,
        maxScrolls: 60,
      );
      await tester.pump();
      how = 'scroll, tap';
      if (!_tappable(tester, target, scrollable)) {
        how = 'scroll, tap (not tappable after the scroll)';
      }
    }
    await tester.tap(target.first, warnIfMissed: false);
  } catch (e) {
    how = 'onSelect (scroll or tap failed: ${e.runtimeType})';
  }
  await tester.pump();
  if (_topBarTitle(tester) != label) {
    if (!how.startsWith('onSelect')) how = '$how missed; onSelect';
    final rails = find.byType(AdminSidebar);
    if (rails.evaluate().isEmpty) {
      throw StateError('The rail vanished before "$label" was opened.');
    }
    tester.widget<AdminSidebar>(rails.first).onSelect(index);
    await tester.pump();
  }
  if (_topBarTitle(tester) != label) {
    throw StateError(
      'Could not open "$label" (top bar shows '
      '"${_topBarTitle(tester)}").',
    );
  }
  // The drawer closes on selection; wait for it, and close it if a
  // missed tap left it open.
  await tester.pump(const Duration(milliseconds: 400));
  if (find.byType(Drawer).evaluate().isNotEmpty) {
    tester.state<ScaffoldState>(find.byType(Scaffold).first).closeDrawer();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    how = '$how, drawer closed by closeDrawer()';
  }
  return how;
}

/// Collapses the 1440 rail with its own toggle.
Future<String> collapseRail(WidgetTester tester) async {
  final rail = find.byType(AdminSidebar).first;
  final chevron = find.descendant(
    of: rail,
    matching: find.byIcon(Icons.chevron_left),
  );
  var how = 'tap';
  if (chevron.evaluate().isNotEmpty) {
    await tester.tap(chevron.first, warnIfMissed: false);
  }
  await tester.pump();
  if (!tester.widget<AdminSidebar>(find.byType(AdminSidebar).first).collapsed) {
    how = 'onToggleCollapse';
    tester
        .widget<AdminSidebar>(find.byType(AdminSidebar).first)
        .onToggleCollapse();
    await tester.pump();
  }
  if (!tester.widget<AdminSidebar>(find.byType(AdminSidebar).first).collapsed) {
    throw StateError('The rail did not collapse.');
  }
  return how;
}

/// Opens the notification centre with the top bar's bell.
Future<String> openNotifications(WidgetTester tester) async {
  final bell = find.byTooltip('Notifications');
  if (bell.evaluate().isEmpty) {
    throw StateError('No "Notifications" bell in the top bar.');
  }
  var how = 'tap';
  await tester.tap(bell.first, warnIfMissed: false);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  if (find.byType(AlertDialog).evaluate().isEmpty) {
    how = 'onPressed';
    final button = find.ancestor(
      of: bell.first,
      matching: find.byType(IconButton),
    );
    tester.widget<IconButton>(button.first).onPressed?.call();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }
  if (find.byType(AlertDialog).evaluate().isEmpty) {
    throw StateError('The notification centre did not open.');
  }
  return how;
}

// ── The two flows ─────────────────────────────────────────────────────

/// Mounts the real console, checks the rail, switches theme, opens the
/// drawer on the phone, and goes to the plan's section or surface.
Future<void> _shellFlow(
  WidgetTester tester,
  ShotPlan plan,
  ShotRun run,
  List<Override> overrides,
  List<String> notes,
  ShotErrors errors,
) async {
  final label = plan.section?.label ?? kShotSections.first.label;
  final targetIsHome = label == kShotSections.first.label;
  errors.phase = targetIsHome ? 'target' : 'before-navigation';

  await tester.pumpWidget(
    productionRoot(key: ValueKey('${plan.file}#shell'), overrides: overrides),
  );
  await tester.pump();
  await precacheLogo(tester);
  await tester.pump(const Duration(milliseconds: 100));

  if (plan.width.wide) expectRailMatchesTable(readRail(tester));
  if (plan.dark) notes.add('dark: ${await switchToDark(tester)}');

  if (!plan.width.wide) {
    notes.add('drawer: ${await openDrawer(tester)}');
    expectRailMatchesTable(readRail(tester));
    if (plan.surface == ShellSurface.drawer) {
      errors.phase = 'target';
      return;
    }
  }

  if (!plan.width.wide || !targetIsHome) {
    errors.phase = 'target';
    notes.add('nav: ${await goTo(tester, label)}');
  }

  switch (plan.surface) {
    case ShellSurface.railCollapsed:
      notes.add('rail: ${await collapseRail(tester)}');
    case ShellSurface.notifications:
      notes.add('bell: ${await openNotifications(tester)}');
    default:
      break;
  }
}

/// Reads the live rail from the real console, then mounts the composed
/// Quotations frame with the camera's adapter.
Future<void> _composedFlow(
  WidgetTester tester,
  ShotPlan plan,
  ShotRun run,
  List<Override> overrides,
  List<String> notes,
  ShotErrors errors,
) async {
  await tester.pumpWidget(productionRoot(key: ValueKey('${plan.file}#rail')));
  await tester.pump();
  await precacheLogo(tester);
  await tester.pump(const Duration(milliseconds: 100));
  if (!plan.width.wide) await openDrawer(tester);
  final items = readRail(tester);
  expectRailMatchesTable(items);

  final sample = run.sample;
  final adapter = switch (plan.state) {
    ShotState.empty => ShotQuotationAdapter(mode: ShotQuotationMode.empty),
    ShotState.loading => ShotQuotationAdapter(mode: ShotQuotationMode.loading),
    ShotState.errorConnection => ShotQuotationAdapter(
      mode: ShotQuotationMode.error,
      error: connectionLost(),
    ),
    ShotState.errorNoAccess => ShotQuotationAdapter(
      mode: ShotQuotationMode.error,
      error: accessDenied(),
    ),
    ShotState.populated => ShotQuotationAdapter(
      mode: ShotQuotationMode.populated,
      rows: sample?.quotationRows() ?? const [],
      bookings: sample?.quotationBookings() ?? const [],
    ),
  };
  notes.add('adapter: ShotQuotationAdapter(${adapter.mode.name})');

  errors.phase = 'target';
  await tester.pumpWidget(
    productionRoot(
      key: ValueKey('${plan.file}#composed'),
      overrides: overrides,
      console: ComposedQuotationsFrame(
        items: items,
        me: kDemoStaff,
        adapter: adapter,
      ),
    ),
  );
  await tester.pump();
  await precacheLogo(tester);
  if (plan.dark) notes.add('dark: ${await switchToDark(tester)}');
}

// ── Capture ───────────────────────────────────────────────────────────

/// Logical height of the SAMPLE band under populated pictures
/// (plan section 2.4): a 1440x900 picture becomes 1440x928.
const kSampleBandHeight = 28;
const kSampleBandText = 'SAMPLE DATA · test harness';

class _Png {
  const _Png(this.bytes, this.width, this.height);
  final Uint8List bytes;
  final int width;
  final int height;
}

/// The band is drawn in a new image BELOW the captured frame, so the
/// app's viewport and layout are untouched.
Future<ui.Image> _withSampleBand(ui.Image shot, double dpr) async {
  final band = (kSampleBandHeight * dpr).round();
  final w = shot.width;
  final h = shot.height;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawImage(shot, ui.Offset.zero, ui.Paint());
  canvas.drawRect(
    ui.Rect.fromLTWH(0, h.toDouble(), w.toDouble(), band.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF7A1F1F),
  );
  final builder =
      ui.ParagraphBuilder(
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
        ..addText(kSampleBandText);
  final paragraph = builder.build()
    ..layout(ui.ParagraphConstraints(width: w - 24 * dpr));
  canvas.drawParagraph(
    paragraph,
    ui.Offset(12 * dpr, h + (band - paragraph.height) / 2),
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(w, h + band);
  } finally {
    picture.dispose();
  }
}

/// `captureImage` of the MaterialApp: it climbs to the RenderView, so
/// the whole view is captured at physical resolution, dialogs and
/// drawers included. Encoded inside `runAsync`, as flutter_test's own
/// golden matcher does.
Future<_Png> _capture(
  WidgetTester tester, {
  required bool band,
  required double dpr,
}) async {
  final element = find.byType(MaterialApp).evaluate().first;
  _Png? out;
  await tester.runAsync(() async {
    final shot = await captureImage(element);
    ui.Image? banded;
    try {
      if (band) banded = await _withSampleBand(shot, dpr);
      final image = banded ?? shot;
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('PNG encoding returned nothing.');
      out = _Png(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        image.width,
        image.height,
      );
    } finally {
      banded?.dispose();
      shot.dispose();
    }
  });
  final result = out;
  if (result == null) throw StateError('The capture failed.');
  return result;
}

// ── One shot, end to end ──────────────────────────────────────────────

/// Takes [plan]'s picture, writes it and its manifest row.
Future<void> takeShot(WidgetTester tester, ShotPlan plan, ShotRun run) async {
  setViewport(tester, plan.width);
  if (plan.reducedMotion) emulateReducedMotion(tester);
  addTearDown(() => consoleBrightness.value = false);

  final section = plan.section;
  final populated = plan.state == ShotState.populated;
  final sample = run.sample;
  if (populated && sample == null) {
    throw StateError('populated pictures need SHOT_FIXTURES=on.');
  }
  final overrides = section == null
      ? (populated ? sample!.overrides() : const <Override>[])
      : stateOverrides(
          section,
          plan.state,
          populated: populated ? sample!.overrides() : const [],
        );
  final overrideNames = [
    'staffSelfProvider=data(demo)',
    ...(section == null
        ? (populated ? sample!.overrideNames : const <String>[])
        : stateOverrideNames(
            section,
            plan.state,
            populated: populated ? sample!.overrideNames : const [],
          )),
  ];
  final notes = <String>[
    for (final tag in section?.noteTags ?? const <String>[])
      if (tag != 'composed' || plan.composed) tag,
    if (section?.route == ShotRoute.aComposed && !plan.composed)
      'in shell (live adapter, offline)',
    if (plan.composedCheck) 'composed check (build/ only)',
  ];

  final gap = (section == null || plan.composed || plan.composedCheck)
      ? null
      : section.offlineGapFor(plan.width.width, plan.state);
  bool gapHit(ShotErrors errors) =>
      gap != null && errors.others.any((e) => e.contains(gap.signature));
  // An OfflineGap that reproduced: no PNG (it would be blank), an entry
  // under not_drawn_offline, and the test passes; the gap is the record.
  void recordGap(ShotErrors errors, Object? thrown) {
    final stale = File('${run.outDir}/${plan.file}');
    if (stale.existsSync()) stale.deleteSync();
    run.notDrawn.add({
      'file': plan.file,
      'section': section!.nn,
      'label': section.label,
      'width': plan.width.width,
      'theme': plan.theme,
      'state': plan.state.slug,
      'data': populated ? 'SAMPLE' : 'none',
      'reason': gap!.reason,
      'signature': gap.signature,
      if (thrown != null) 'thrown': '$thrown',
      'errors': errors.others.take(3).toList(),
      'errors_total': errors.others.length,
      'commit': run.commit,
      'taken': DateTime.now().toUtc().toIso8601String(),
    });
    stdout.writeln(
      'camera: ${plan.file} NOT DRAWN offline (${gap.signature}; '
      '${errors.others.length} error(s) collected)',
    );
  }

  final errors = ShotErrors()..install();
  try {
    if (plan.composed) {
      await _composedFlow(tester, plan, run, overrides, notes, errors);
    } else {
      await _shellFlow(tester, plan, run, overrides, notes, errors);
    }
    await settle(tester);
  } catch (e) {
    errors.uninstall();
    if (gapHit(errors)) {
      recordGap(errors, e);
      return;
    }
    run.failures.add({
      'file': plan.file,
      'error': '$e',
      'errors': errors.others,
    });
    rethrow;
  } finally {
    errors.uninstall();
  }
  if (gapHit(errors)) {
    recordGap(errors, null);
    return;
  }
  if (gap != null) {
    notes.add('offline gap declared in sections.dart no longer reproduces');
  }

  final defaultFamily = await _applyDefaultFamily(tester);
  final png = await _capture(tester, band: populated, dpr: plan.width.dpr);
  final sha = sha256Hex(png.bytes);
  final dir = plan.composedCheck ? ShotRun.composedCheckDir : run.outDir;
  final path = '$dir/${plan.file}';
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(png.bytes);

  // Text still in the test font after the step above paints as boxes:
  // the shot fails rather than show a label the app never draws.
  final unpatched = [
    for (final t in defaultFamily.remaining)
      'text with no font family is still in the test font (boxes): "$t"',
  ];
  final problems = [...errors.others, ...unpatched];
  final threw = problems.isNotEmpty;
  final row = <String, Object?>{
    'file': plan.file,
    'route': plan.routeLabel,
    'section': section?.nn ?? 0,
    'label': section?.label ?? 'Shell',
    'slug': section?.slug ?? 'shell',
    'surface': plan.surface,
    'width': plan.width.width,
    'viewport': plan.width.viewport,
    'pixels': '${png.width}x${png.height}',
    'dpr': plan.width.dpr,
    'theme': plan.theme,
    'reducedMotion': plan.reducedMotion,
    'state': plan.state.slug,
    'counts_for_222': plan.countsFor222,
    'data': populated ? 'SAMPLE' : 'none',
    'overrides': overrideNames,
    'identical_to': <String>[],
    'overflows': errors.targetOverflows,
    // Flutter reports each overflowing RenderFlex once, so an overflow of
    // the 390 top bar shows up while the Dashboard is still mounted:
    // overflows_total counts every phase (the index sums this one).
    'overflows_total': errors.overflows.length,
    'overflow_messages': errors.overflows,
    // Debug-only advice from the app (ShotErrors.advisoryTexts): recorded,
    // never a failure.
    'advisories_total': errors.advisories.length,
    'advisories': _countMessages(errors.advisories),
    'threw': threw,
    'errors': problems,
    'notes': notes,
    // Text the app styles with no font family, drawn in the production
    // default face (see _applyDefaultFamily).
    if (defaultFamily.patched.isNotEmpty) ...{
      'default_family_text': (defaultFamily.patched.toSet().toList()..sort()),
      'default_family_total': defaultFamily.patched.length,
    },
    'bytes': png.bytes.length,
    'sha256': sha,
    'commit': run.commit,
    'taken': DateTime.now().toUtc().toIso8601String(),
  };
  if (plan.composedCheck) {
    run.checks.add(row..['file'] = '${ShotRun.composedCheckDir}/${plan.file}');
  } else {
    run.rows.add(row);
  }
  stdout.writeln(
    'camera: ${plan.file} ${png.width}x${png.height} '
    '${png.bytes.length} B, overflows ${errors.targetOverflows}'
    '${errors.advisories.isEmpty ? '' : ', advisories ${errors.advisories.length}'}'
    '${threw ? ', THREW' : ''}',
  );
  if (threw) {
    fail(
      '${plan.file}: ${problems.length} error(s) other than '
      'overflow:\n  ${problems.join('\n  ')}',
    );
  }
}

// ── Text with no font family ──────────────────────────────────────────

/// What [_applyDefaultFamily] did: the texts it redrew in the default
/// face, and any still in the test font afterwards.
class _DefaultFamily {
  const _DefaultFamily(this.patched, this.remaining);
  final List<String> patched;
  final List<String> remaining;
}

/// The family production draws text in when the app names none.
///
/// A few app styles name no font family (for example the Quotations row
/// buttons' `TextStyle(fontSize: 12.5)`, which replaces the theme's label
/// style). In the release web build such text falls back to the engine's
/// default face, the bundled family literally called Roboto, which
/// pubspec.yaml maps to Nunito (see the comment there). Under
/// `flutter test` it falls back to the test font instead and paints as
/// boxes, and no FontLoader can change that: the engine resolves an
/// unnamed family to the test font before any loaded font (shown by a
/// probe: loading Nunito as Roboto, Ubuntu, Arial, sans-serif,
/// FlutterTest, Ahem or the empty name leaves unnamed text in the test
/// font). prepareTypeAndIcons registers Roboto = Nunito-Regular.
const _kDefaultFamily = 'Roboto';

String _clip(String s) => s.length <= 60 ? s : '${s.substring(0, 57)}...';

bool _unnamed(InlineSpan span) => span.style?.fontFamily == null;

InlineSpan _named(InlineSpan span) {
  final style = (span.style ?? const TextStyle()).copyWith(
    fontFamily: _kDefaultFamily,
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

/// Finds every paragraph and text field whose text names no font family
/// and gives its root span the production default family, then lays the
/// frame out again without moving the clock (a zero-length pump: the
/// pictures without such text stay byte-identical, because nothing is
/// pumped for them). Children inherit the family from the root span
/// unless they name their own. A rebuild during that pump can put the
/// unnamed style back; whatever is still unnamed afterwards is returned
/// in `remaining` and fails the shot.
Future<_DefaultFamily> _applyDefaultFamily(WidgetTester tester) async {
  List<RenderObject> unnamed() => [
    for (final o in tester.allRenderObjects)
      if ((o is RenderParagraph && o.text is TextSpan && _unnamed(o.text)) ||
          (o is RenderEditable &&
              o.text is TextSpan &&
              _unnamed(o.text!) &&
              (o.text!.toPlainText().isNotEmpty)))
        o,
  ];
  String textOf(RenderObject o) => _clip(
    (o is RenderParagraph ? o.text : (o as RenderEditable).text!)
        .toPlainText()
        .trim(),
  );
  final found = unnamed().where((o) => textOf(o).isNotEmpty).toList();
  if (found.isEmpty) return const _DefaultFamily([], []);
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
  final remaining = [
    for (final o in unnamed())
      if (textOf(o).isNotEmpty) textOf(o),
  ];
  return _DefaultFamily(patched, remaining);
}

/// `[{message, phase, count}]`, one entry per distinct message and phase.
List<Map<String, Object>> _countMessages(List<Map<String, String>> list) {
  final counts = <String, Map<String, Object>>{};
  for (final m in list) {
    final key = '${m['phase']}\u0000${m['message']}';
    final entry = counts.putIfAbsent(
      key,
      () => {
        'message': m['message'] ?? '',
        'phase': m['phase'] ?? '',
        'count': 0,
      },
    );
    entry['count'] = (entry['count'] as int) + 1;
  }
  return counts.values.toList();
}

// ── sha256 (no package: crypto is not a direct dependency) ────────────

const _k = <int>[
  0x428a2f98,
  0x71374491,
  0xb5c0fbcf,
  0xe9b5dba5,
  0x3956c25b,
  0x59f111f1,
  0x923f82a4,
  0xab1c5ed5,
  0xd807aa98,
  0x12835b01,
  0x243185be,
  0x550c7dc3,
  0x72be5d74,
  0x80deb1fe,
  0x9bdc06a7,
  0xc19bf174,
  0xe49b69c1,
  0xefbe4786,
  0x0fc19dc6,
  0x240ca1cc,
  0x2de92c6f,
  0x4a7484aa,
  0x5cb0a9dc,
  0x76f988da,
  0x983e5152,
  0xa831c66d,
  0xb00327c8,
  0xbf597fc7,
  0xc6e00bf3,
  0xd5a79147,
  0x06ca6351,
  0x14292967,
  0x27b70a85,
  0x2e1b2138,
  0x4d2c6dfc,
  0x53380d13,
  0x650a7354,
  0x766a0abb,
  0x81c2c92e,
  0x92722c85,
  0xa2bfe8a1,
  0xa81a664b,
  0xc24b8b70,
  0xc76c51a3,
  0xd192e819,
  0xd6990624,
  0xf40e3585,
  0x106aa070,
  0x19a4c116,
  0x1e376c08,
  0x2748774c,
  0x34b0bcb5,
  0x391c0cb3,
  0x4ed8aa4a,
  0x5b9cca4f,
  0x682e6ff3,
  0x748f82ee,
  0x78a5636f,
  0x84c87814,
  0x8cc70208,
  0x90befffa,
  0xa4506ceb,
  0xbef9a3f7,
  0xc67178f2,
];

const _mask = 0xffffffff;

int _rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & _mask;

/// SHA-256 of [data] as 64 lowercase hex digits (FIPS 180-4).
String sha256Hex(List<int> data) {
  final len = data.length;
  final padded = ((len + 9 + 63) ~/ 64) * 64;
  final m = Uint8List(padded)..setRange(0, len, data);
  m[len] = 0x80;
  final bits = len * 8;
  for (var i = 0; i < 8; i++) {
    m[padded - 1 - i] = (bits >> (8 * i)) & 0xff;
  }
  final h = <int>[
    0x6a09e667,
    0xbb67ae85,
    0x3c6ef372,
    0xa54ff53a,
    0x510e527f,
    0x9b05688c,
    0x1f83d9ab,
    0x5be0cd19,
  ];
  final w = List<int>.filled(64, 0);
  for (var o = 0; o < padded; o += 64) {
    for (var t = 0; t < 16; t++) {
      final i = o + t * 4;
      w[t] = (m[i] << 24) | (m[i + 1] << 16) | (m[i + 2] << 8) | m[i + 3];
    }
    for (var t = 16; t < 64; t++) {
      final s0 = _rotr(w[t - 15], 7) ^ _rotr(w[t - 15], 18) ^ (w[t - 15] >> 3);
      final s1 = _rotr(w[t - 2], 17) ^ _rotr(w[t - 2], 19) ^ (w[t - 2] >> 10);
      w[t] = (w[t - 16] + s0 + w[t - 7] + s1) & _mask;
    }
    var a = h[0], b = h[1], c = h[2], d = h[3];
    var e = h[4], f = h[5], g = h[6], hh = h[7];
    for (var t = 0; t < 64; t++) {
      final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
      final ch = (e & f) ^ ((e ^ _mask) & g);
      final t1 = (hh + s1 + ch + _k[t] + w[t]) & _mask;
      final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final t2 = (s0 + maj) & _mask;
      hh = g;
      g = f;
      f = e;
      e = (d + t1) & _mask;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & _mask;
    }
    h[0] = (h[0] + a) & _mask;
    h[1] = (h[1] + b) & _mask;
    h[2] = (h[2] + c) & _mask;
    h[3] = (h[3] + d) & _mask;
    h[4] = (h[4] + e) & _mask;
    h[5] = (h[5] + f) & _mask;
    h[6] = (h[6] + g) & _mask;
    h[7] = (h[7] + hh) & _mask;
  }
  return h.map((x) => x.toRadixString(16).padLeft(8, '0')).join();
}
