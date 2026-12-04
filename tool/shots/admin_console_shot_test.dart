// The offline camera (Route A): photographs every console section the
// app can draw without a backend, at 1440x900 and 390x844, light and
// dark, in the states empty, loading and error-connection, plus one
// reduced-motion picture per section and the shell extras. With
// SHOT_FIXTURES=on it takes the populated (SAMPLE) pictures instead.
//
// It lives OUTSIDE test/, so the default `flutter test` never runs it
// and test/flutter_test_config.dart does not wrap it (it sets up its own
// fonts; see admin/camera.dart). It asserts nothing about the app: it
// writes PNGs and a manifest for people to look at and for
// tool/shots/build_index.mjs to index.
//
// Run from the repository root (flutter is not on PATH here):
//
//   FL=/root/flutter-sdk/flutter/bin/flutter
//   $FL test tool/shots/admin_console_shot_test.dart --no-pub -r expanded \
//     --dart-define=SHOT_SET=scratch \
//     --dart-define=SHOT_COMMIT=$(git rev-parse --short HEAD)
//
// Switches (--dart-define=NAME=value; an environment variable of the
// same name is used when no define is given):
//   SHOT_SET       scratch (default; git-ignored build/shots/admin/),
//                  before or after-<batch> (into
//                  docs/admin-redesign/screenshots/<set>/); nothing else
//   SHOT_COMMIT    short sha recorded in the manifest (default: git)
//   SHOT_ONLY      section numbers, e.g. 01,02,14,35; 00 = shell extras
//   SHOT_STATES    empty,loading,error-connection (default);
//                  also error-no-access, populated
//   SHOT_FIXTURES  on | off (default off); populated needs on
//   SHOT_THEMES    light,dark (default)
//   SHOT_WIDTHS    1440,390 (default)
//   SHOT_REDUCED_MOTION  on (default) | off: one 390 light loading
//                  picture per section, in <W>x<H>-light-reduced-motion/
//   SHOT_EXTRAS    on (default) | off: drawer, collapsed rail and
//                  notification centre (00-shell), with the empty state
//   SHOT_COMPOSED_CHECK  on (default) | off: the composed Quotations
//                  frame in its error state, into build/ only
//
// Safety (plan section 3):
//   * it pumps AdminDashboard, NEVER AdminScreen (whose connecting step
//     would initialise Firebase with the live project), and asserts that
//     Firebase is not initialised before the first and after the last
//     picture;
//   * flutter_test answers every dart:io HTTP request with a local 400,
//     so the Email & AI screen's health check never leaves the machine;
//   * SAMPLE data and every helper live in tool/shots/ only;
//   * it never uses matchesGoldenFile and never writes test/goldens/.
//
// Picture names (plan section 6.1):
//   <set>/<W>x<H>-<theme>[-reduced-motion]/<nn>-<slug>[.<surface>]--<state>.png
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/firebase/firebase_bootstrap.dart';

import 'admin/camera.dart';
import 'admin/fixtures.dart' as fixtures;
import 'admin/frame.dart';
import 'admin/sections.dart';

/// `--dart-define` values. `String.fromEnvironment` needs a literal key,
/// hence one line per switch.
const _defines = <String, String>{
  'SHOT_SET': String.fromEnvironment('SHOT_SET'),
  'SHOT_COMMIT': String.fromEnvironment('SHOT_COMMIT'),
  'SHOT_ONLY': String.fromEnvironment('SHOT_ONLY'),
  'SHOT_STATES': String.fromEnvironment('SHOT_STATES'),
  'SHOT_FIXTURES': String.fromEnvironment('SHOT_FIXTURES'),
  'SHOT_THEMES': String.fromEnvironment('SHOT_THEMES'),
  'SHOT_WIDTHS': String.fromEnvironment('SHOT_WIDTHS'),
  'SHOT_REDUCED_MOTION': String.fromEnvironment('SHOT_REDUCED_MOTION'),
  'SHOT_EXTRAS': String.fromEnvironment('SHOT_EXTRAS'),
  'SHOT_COMPOSED_CHECK': String.fromEnvironment('SHOT_COMPOSED_CHECK'),
};

String _opt(String key, String fallback) {
  final define = (_defines[key] ?? '').trim();
  if (define.isNotEmpty) return define;
  final env = (Platform.environment[key] ?? '').trim();
  if (env.isNotEmpty) return env;
  return fallback;
}

List<String> _list(String key, String fallback) => [
  for (final part in _opt(key, fallback).split(','))
    if (part.trim().isNotEmpty) part.trim(),
];

bool _on(String key, String fallback) {
  final v = _opt(key, fallback).toLowerCase();
  if (v == 'on' || v == 'true' || v == '1' || v == 'yes') return true;
  if (v == 'off' || v == 'false' || v == '0' || v == 'no') return false;
  throw ArgumentError('$key must be on or off, not "$v".');
}

String _gitShortSha() {
  try {
    final r = Process.runSync('git', ['rev-parse', '--short', 'HEAD']);
    if (r.exitCode == 0) return '${r.stdout}'.trim();
  } catch (_) {
    // No git on PATH: the manifest says unknown, and SHOT_COMMIT fixes it.
  }
  return 'unknown';
}

/// The run's switches, checked before any test is declared.
class _Config {
  _Config() {
    // The same set names tool/shots/build_index.mjs and the browser
    // driver accept, so a mistyped set never leaves pictures in docs/
    // that the index cannot read.
    if (!RegExp(r'^(before|scratch|after-[A-Za-z0-9._-]+)$').hasMatch(set)) {
      throw ArgumentError(
        'SHOT_SET "$set": use before, scratch or after-<batch> '
        '(for example after-0.1).',
      );
    }
    for (final s in stateSlugs) {
      if (ShotState.bySlug(s) == null) {
        throw ArgumentError(
          'SHOT_STATES: unknown state "$s" (known: '
          '${ShotState.values.map((v) => v.slug).join(', ')}).',
        );
      }
    }
    if (states.contains(ShotState.populated) && !fixturesOn) {
      throw ArgumentError('SHOT_STATES=populated needs SHOT_FIXTURES=on.');
    }
    for (final t in themes) {
      if (t != 'light' && t != 'dark') {
        throw ArgumentError('SHOT_THEMES: "$t" is not light or dark.');
      }
    }
    for (final w in widthValues) {
      if (ShotWidth.byWidth(int.tryParse(w) ?? -1) == null) {
        throw ArgumentError('SHOT_WIDTHS: "$w" is not 1440 or 390.');
      }
    }
    for (final n in only) {
      if (n != 0 && !kShotSections.any((s) => s.nn == n)) {
        throw ArgumentError('SHOT_ONLY: there is no section $n.');
      }
    }
  }

  final String set = _opt('SHOT_SET', 'scratch');
  final String commit = _opt('SHOT_COMMIT', '');
  final List<int> only = [
    for (final s in _list('SHOT_ONLY', ''))
      int.tryParse(s) ??
          (throw ArgumentError('SHOT_ONLY: "$s" is not a number.')),
  ];
  final List<String> stateSlugs = _list(
    'SHOT_STATES',
    'empty,loading,error-connection',
  );
  final bool fixturesOn = _on('SHOT_FIXTURES', 'off');
  final List<String> themes = _list('SHOT_THEMES', 'light,dark');
  final List<String> widthValues = _list('SHOT_WIDTHS', '1440,390');
  final bool reducedMotion = _on('SHOT_REDUCED_MOTION', 'on');
  final bool extras = _on('SHOT_EXTRAS', 'on');
  final bool composedCheck = _on('SHOT_COMPOSED_CHECK', 'on');

  List<ShotState> get states => [
    for (final s in stateSlugs) ShotState.bySlug(s)!,
  ];
  List<ShotWidth> get widths => [
    for (final w in widthValues) ShotWidth.byWidth(int.parse(w))!,
  ];
  List<bool> get darks => [for (final t in themes) t == 'dark'];

  String get outDir => set == 'scratch'
      ? 'build/shots/admin'
      : 'docs/admin-redesign/screenshots/$set';

  bool wants(int nn) => only.isEmpty || only.contains(nn);

  Map<String, String> get settings => {
    'SHOT_SET': set,
    'SHOT_ONLY': only.join(','),
    'SHOT_STATES': stateSlugs.join(','),
    'SHOT_FIXTURES': fixturesOn ? 'on' : 'off',
    'SHOT_THEMES': themes.join(','),
    'SHOT_WIDTHS': widthValues.join(','),
    'SHOT_REDUCED_MOTION': reducedMotion ? 'on' : 'off',
    'SHOT_EXTRAS': extras ? 'on' : 'off',
    'SHOT_COMPOSED_CHECK': composedCheck ? 'on' : 'off',
  };
}

/// The SAMPLE world (batch 0.1b): fixtures.dart, handed to the camera.
SampleWorld _sampleWorld() => const SampleWorld(
  overrides: fixtures.samplePopulatedOverrides,
  overrideNames: fixtures.kSamplePopulatedOverrideNames,
  quotationRows: fixtures.sampleQuotationRows,
  quotationBookings: fixtures.sampleQuotationBookings,
);

/// Every picture this run takes, in order: section, state, width, theme.
List<ShotPlan> _plan(_Config c) {
  final plans = <ShotPlan>[];
  final sections = [
    for (final s in kShotSections)
      if (s.route != ShotRoute.c && c.wants(s.nn)) s,
  ];
  for (final s in sections) {
    for (final state in c.states) {
      for (final w in c.widths) {
        for (final dark in c.darks) {
          plans.add(ShotPlan(section: s, state: state, width: w, dark: dark));
        }
      }
      // The composed frame in the error state, beside the in-shell
      // error picture, so their chrome can be compared (build/ only).
      if (s.route == ShotRoute.aComposed &&
          state == ShotState.errorConnection &&
          c.composedCheck) {
        for (final w in c.widths) {
          for (final dark in c.darks) {
            plans.add(
              ShotPlan(
                section: s,
                state: state,
                width: w,
                dark: dark,
                composedCheck: true,
              ),
            );
          }
        }
      }
    }
  }
  // One reduced-motion picture per section: 390, light, loading (the
  // skeleton is the console's only reduced-motion branch today).
  if (c.reducedMotion &&
      c.states.contains(ShotState.loading) &&
      c.widths.contains(ShotWidth.phone) &&
      c.darks.contains(false)) {
    for (final s in sections) {
      plans.add(
        ShotPlan(
          section: s,
          state: ShotState.loading,
          width: ShotWidth.phone,
          dark: false,
          reducedMotion: true,
        ),
      );
    }
  }
  // Shell extras (00-shell), empty state only.
  if (c.extras && c.states.contains(ShotState.empty) && c.wants(0)) {
    for (final dark in c.darks) {
      if (c.widths.contains(ShotWidth.phone)) {
        plans.add(
          ShotPlan(
            section: null,
            surface: ShellSurface.drawer,
            state: ShotState.empty,
            width: ShotWidth.phone,
            dark: dark,
          ),
        );
      }
      if (c.widths.contains(ShotWidth.desktop)) {
        plans.add(
          ShotPlan(
            section: null,
            surface: ShellSurface.railCollapsed,
            state: ShotState.empty,
            width: ShotWidth.desktop,
            dark: dark,
          ),
        );
      }
      for (final w in c.widths) {
        plans.add(
          ShotPlan(
            section: null,
            surface: ShellSurface.notifications,
            state: ShotState.empty,
            width: w,
            dark: dark,
          ),
        );
      }
    }
  }
  return plans;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final pubspec = File('pubspec.yaml');
  if (!pubspec.existsSync() ||
      !pubspec.readAsStringSync().contains('name: mavensfly')) {
    throw StateError('Run the camera from the repository root.');
  }

  final config = _Config();
  final run = ShotRun(
    set: config.set,
    commit: config.commit.isNotEmpty ? config.commit : _gitShortSha(),
    outDir: config.outDir,
    settings: config.settings,
    sample: config.fixturesOn ? _sampleWorld() : null,
  );
  final plans = _plan(config);

  setUpAll(() async {
    expect(
      FirebaseBootstrap.initialized,
      isFalse,
      reason:
          'The offline camera must never run with Firebase '
          'initialised.',
    );
    // Nothing may leave the machine: flutter_test's binding installs a
    // mock HttpClient (every request answers 400, no socket is opened).
    // Email & AI (35) sends its health GET to the live API base, so prove
    // the mock is in place before any picture. Without the mock this
    // probe goes to the local discard port and fails, which stops the run.
    expect(
      HttpOverrides.current,
      isNotNull,
      reason:
          "flutter_test's HttpClient mock must be installed; nothing may "
          'leave the machine.',
    );
    final probe = await HttpClient()
        .getUrl(Uri.parse('http://127.0.0.1:9/'))
        .then((request) => request.close())
        .timeout(const Duration(seconds: 5));
    expect(
      probe.statusCode,
      400,
      reason: "the HTTP probe was not answered by flutter_test's mock",
    );
    run.materialIcons = await prepareTypeAndIcons();
    final settingsNote = config.wants(37)
        ? '; 37-settings is Route C (tool/shots/admin_console_browser.mjs)'
        : '';
    stdout.writeln(
      'camera: set ${run.set} at ${run.commit}, '
      '${plans.length} picture(s) -> ${run.outDir}$settingsNote',
    );
  });

  tearDownAll(() {
    run.flush();
    expect(
      FirebaseBootstrap.initialized,
      isFalse,
      reason: 'Something initialised Firebase during the camera run.',
    );
  });

  // The table in admin/sections.dart against the live rail, once, before
  // any picture: a mismatch stops here with the differences listed.
  testWidgets('rail: the live rail matches tool/shots/admin/sections.dart', (
    tester,
  ) async {
    setViewport(tester, ShotWidth.desktop);
    await tester.pumpWidget(productionRoot(key: const ValueKey('rail')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expectRailMatchesTable(readRail(tester));
  });

  for (final plan in plans) {
    testWidgets(
      plan.testName(run.set),
      (tester) => takeShot(tester, plan, run),
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }
}
