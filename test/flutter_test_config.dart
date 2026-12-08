// Test configuration for every file under test/.
//
// ── Why this file exists: the Group B teardown race ────────────────────
//
// Ten widget tests — one per file, each the first testWidgets in its
// file (console_states_test.dart: the second) — failed at teardown in
// workflow run #494 with no assertion failure:
//
//     An animation is still running even after the widget tree was
//     disposed. There was one transient callback left.
//     RelayoutWhenSystemFontsChangeMixin._scheduleSystemFontsUpdate
//     → _SystemFontsNotifier.notifyListeners
//     → PaintingBinding.handleSystemMessage
//
// The chain, verified against the Flutter 3.47 sources CI runs:
//
//   1. The first text a test file lays out is styled with GoogleFonts
//      (Montserrat / Nunito, via lib/core/design/typography.dart and
//      lib/features/admin/design/admin_tokens.dart). Creating such a
//      style starts an asynchronous load of that face from the bundled
//      assets (google_fonts 6.3.3: `loadFontIfNecessary`).
//   2. When the load lands, the engine sends a `fontsChange` message
//      on the `flutter/system` channel — every `FontLoader.load()` ends
//      in `_sendFontChangeMessage()` (engine lib/ui/text.dart). The
//      framework notifies every attached RenderParagraph, and each one
//      schedules a transient callback for the next frame.
//   3. That notification lands AFTER the test body's last pump —
//      eight of the ten failing tests already end with pumpAndSettle
//      (or twenty 50 ms pumps), which is why adding another pump at the
//      end of the test body cannot fix them. It lands mid-way through
//      the framework's own post-test pump, so the callback is deferred
//      to a next frame that never comes, and the invariant check that
//      runs immediately after that pump
//      (`debugAssertNoTransientCallbacks`, in `_runTestBody` on 3.47,
//      before any tearDown runs) fails the test.
//
// The fix is to make step 1 happen before any test mounts a widget,
// so the notification fires while nothing is listening: this file
// creates one GoogleFonts style per bundled face and awaits
// `GoogleFonts.pendingFonts()`. After that, google_fonts' own
// `_loadedFonts` cache marks every face loaded, so no test can trigger
// another load — and therefore no further `fontsChange` — mid-test.
// The app code is untouched: every AnimationController and Timer in
// the pumped widgets is disposed correctly (verified from source), so
// there is no app-side leak to fix.
//
// Maintenance rules:
//   * If a new weight is bundled under assets/google_fonts/, add its
//     line to `faces` below. If a test ever needs a weight with no
//     bundled file, bundle the TTF first — do not re-enable runtime
//     fetching to paper over it.
//   * `allowRuntimeFetching = false` is set here on purpose: a face
//     missing from the bundle must fail this setup loudly, not be
//     fetched from a CDN in the middle of a test. Two test files
//     already set it in their own setUpAll; this makes it suite-wide.
//   * This file does NOT register the faces for rendering (that is
//     test/golden_console_test.dart's and tool/shots/'s own setUpAll,
//     which stay as they are). It only primes google_fonts' cache so
//     the loads — and their notifications — happen here, once, before
//     any test runs.
//
// Full root-cause write-up, dead ends, and what the CI run still has
// to prove: RATIONALE.md next to this file.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// The test harness entry point.
///
/// When test/flutter_test_config.dart exists, `flutter test` runs its
/// `testExecutable` around each test file's `main()` (flutter_tools'
/// test bootstrap, `generateTestBootstrap`), once per test file, before
/// any test in that file mounts a widget — which is exactly the moment
/// the font loads must happen.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();

  // No network in a test run. A face missing from the bundle must fail
  // this setup loudly instead of being fetched from a CDN mid-test.
  GoogleFonts.config.allowRuntimeFetching = false;

  // Every face the repo bundles (assets/google_fonts/). Creating each
  // style starts that face's load inside google_fonts; the list is
  // handed to pendingFonts() so the await below covers exactly these
  // loads. After this returns, google_fonts considers every bundled
  // face loaded and will not load — or notify — again for the rest of
  // this test file's run.
  final faces = <TextStyle>[
    GoogleFonts.montserrat(fontWeight: FontWeight.w400),
    GoogleFonts.montserrat(fontWeight: FontWeight.w500),
    GoogleFonts.montserrat(fontWeight: FontWeight.w600),
    GoogleFonts.montserrat(fontWeight: FontWeight.w700),
    GoogleFonts.montserrat(fontWeight: FontWeight.w800),
    GoogleFonts.nunito(fontWeight: FontWeight.w400),
    GoogleFonts.nunito(fontWeight: FontWeight.w500),
    GoogleFonts.nunito(fontWeight: FontWeight.w600),
    GoogleFonts.nunito(fontWeight: FontWeight.w700),
    GoogleFonts.nunito(fontWeight: FontWeight.w800),
    // Inter: the face every AppType role is set in since 2026-12-08.
    GoogleFonts.inter(fontWeight: FontWeight.w400),
    GoogleFonts.inter(fontWeight: FontWeight.w500),
    GoogleFonts.inter(fontWeight: FontWeight.w600),
    GoogleFonts.inter(fontWeight: FontWeight.w700),
    GoogleFonts.inter(fontWeight: FontWeight.w800),
  ];
  await GoogleFonts.pendingFonts(faces);

  await testMain();
}
