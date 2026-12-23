// Pictures of the Posting Center's lists and of the check before an
// import (design part E.1), on a laptop and on two phones, with the
// console's own letters and colours:
//   build/test-output/posting-lists/<name>-<width>.png
//
// Every guest, hotel and account is made up.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/core/utils/export/file_ready_sheet.dart';
import 'package:mavensfly/core/utils/export/xlsx.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/traveller_lists.dart'
    show travellerFilePickerProvider;

import 'support/fake_import_server.dart';
import 'support/test_output.dart';

const _sizes = [Size(1280, 800), Size(390, 844), Size(360, 780)];

/// An iPhone: a file is handed over from the "Your file is ready" sheet.
class _IPhone extends FileHandOver {
  @override
  bool get needsFreshTap => true;
  @override
  bool get isHomeScreenApp => false;
}

class _Shots {
  _Shots(this.t, this.size, this.server);
  final WidgetTester t;
  final Size size;
  final FakeImportServer server;
  bool get phone => size.width < 700;

  Finder key(String k) => find.byKey(ValueKey(k));

  Future<void> tap(String k) async {
    // On a phone it may stand behind "More", or in a folded notice.
    for (final door in ['posting-more', 'posting-sync-alert']) {
      if (key(k).evaluate().isEmpty && key(door).evaluate().isNotEmpty) {
        await t.ensureVisible(key(door).last);
        await t.pumpAndSettle();
        await t.tap(key(door).last);
        await t.pumpAndSettle();
      }
    }
    await t.ensureVisible(key(k).last);
    await t.pumpAndSettle();
    await t.tap(key(k).last);
    await t.pumpAndSettle();
  }

  /// Swipes the list on top sideways, from a cell that says [from].
  Future<void> swipe(double by, {String from = 'Traveller Two'}) async {
    await t.timedDrag(find.text(from).last, Offset(-by, 0),
        const Duration(milliseconds: 400));
    await t.pumpAndSettle();
  }

  /// Moves what [k] scrolls by [by].
  Future<void> scroll(String k, double by) async {
    await t.drag(key(k), Offset(0, -by));
    await t.pumpAndSettle();
  }

  Future<void> shot(String name) async {
    // The typing cursor would blink in and out of the picture.
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull, reason: '$name at ${size.width}');
    final boundary = t
        .renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      testOutputFile('posting-lists/$name-${size.width.toInt()}.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }
}

/// Draws the pictures of [draw] on the Hotel screen, at every width.
/// The check in which row 5 may be either of two that stand in row 8 of two
/// sheets of one name, and row 6 is on an invoice.
Json _sameNames() {
  final a = likeCheckAnswer(of: 9);
  final rows = (a['rows'] as List).cast<Json>();
  Json like(int line) =>
      rows.firstWhere((r) => r['line'] == line)['like'] as Json;
  const who = 'Traveller One, Sample Tower Makkah, 10 Jan 2027';
  like(5)
    ..['words'] = 'Looks like the booking of row 8 of stays-dec.xlsx ($who, '
        'confirmation A1) or row 8 of stays-dec.xlsx ($who, confirmation A2). '
        'Which one is it, or is it a new one?'
    ..['others'] = [
      {...(like(5)['others'] as List).single as Json, 'line': 8},
    ];
  like(6)
    ..['invoice'] = 'MF-INV-20261222-0007'
    ..['words'] = 'Looks like the booking of row 12 of stays-dec.xlsx ($who), '
        'posted on MF-INV-20261222-0007. The same one, or a new one?';
  return a;
}

void _each(String what, Future<void> Function(_Shots s) draw,
    {FakeImportServer Function()? server,
    List<Size> sizes = _sizes,
    bool dark = false}) {
  for (final size in sizes) {
    testWidgets('$what, ${size.width.toInt()} wide', (t) async {
      await t.runAsync(loadConsoleFonts);
      t.view.physicalSize = size * 2;
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      consoleBrightness.value = dark;
      addTearDown(() => consoleBrightness.value = false);
      // Real shadows, not the solid frames tests draw in their place.
      debugDisableShadows = false;
      final s = server?.call() ?? FakeImportServer();
      final Uint8List sheet = buildXlsx(const XlsxSheet(
          name: 'Hotel',
          headers: ['Guest name', 'Hotel', 'Check-in', 'Check-out', 'Agent'],
          rows: [
            ['Traveller One', 'Sample Tower Makkah', '10/01/2027',
              '14/01/2027', 'Sample Tours'],
          ]));
      await t.pumpWidget(ProviderScope(
        overrides: [
          servicePostingApiProvider.overrideWithValue(s),
          visaTravelApiProvider.overrideWithValue(s),
          fxCurrenciesProvider.overrideWith((_) async => const <FxCurrency>[]),
          travellerFilePickerProvider.overrideWithValue(
              () async => (name: 'hotel-group.xlsx', bytes: sheet)),
        ],
        child: RepaintBoundary(
          key: const ValueKey('shot'),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            navigatorKey: rootNavigatorKey,
            scaffoldMessengerKey: rootMessengerKey,
            theme: consoleTheme(cc, AppTheme.console),
            home: const Scaffold(
                body: SafeArea(child: ServicePostingScreen())),
          ),
        ),
      ));
      await t.pumpAndSettle();
      final shots = _Shots(t, size, s);
      await shots.tap('posting-service-hotel');
      try {
        await draw(shots);
      } finally {
        debugDisableShadows = true;
      }
    });
  }
}

void main() {
  _each('the hotel list', (s) async {
    if (s.phone) {
      // The head swiped away: the list has the page to itself.
      await s.t.dragFrom(s.size.center(Offset.zero), const Offset(0, -690));
      await s.t.pumpAndSettle();
    }
    await s.shot('01-hotel-list');
    // On a phone the other columns come with a swipe.
    if (!s.phone) return;
    await s.swipe(300);
    await s.shot('02-hotel-list-swiped');
    await s.swipe(320, from: 'HCN00003');
    await s.shot('02-hotel-list-reasons');
  });

  _each('the top of the hotel screen', (s) async {
    await s.shot('00-hotel-top');
    if (!s.phone) return;
    // The card with the buttons, which a phone reaches by scrolling.
    await s.t.dragFrom(s.size.center(Offset.zero), const Offset(0, -690));
    await s.t.pumpAndSettle();
    await s.shot('00-hotel-card');
  });

  _each('View More', (s) async {
    await s.tap('posting-view-more');
    await s.shot('03-view-more');
    await s.swipe(s.phone ? 300 : 900);
    await s.shot('03-view-more-swiped');
  });

  _each('the view of one entry', (s) async {
    await s.tap('posting-view-h5');
    await s.shot('04-view-entry');
    await s.t.tapAt(const Offset(2, 2));
    await s.t.pumpAndSettle();
  });

  _each('the view of an entry with a note', (s) async {
    await s.tap('posting-view-h4');
    await s.shot('05-view-note');
  });

  _each('the check of a sheet', (s) async {
    await s.tap('posting-import');
    await s.shot('06-check');
    await s.scroll('posting-check-list', s.phone ? 560 : 330);
    await s.shot('07-check-rows');
    await s.scroll('posting-check-list', -2000);
    await s.tap('posting-account-demo travels');
    await s.shot('08-check-picker');
    await s.t.tap(s.key('picker-option-AG8'));
    await s.t.pumpAndSettle();
    await s.scroll('posting-check-list', -2000);
    await s.shot('09-check-chosen');
    await s.tap('posting-account-change-demo travels');
    await s.t.tap(find.text('No account — allocate later').last);
    await s.t.pumpAndSettle();
    await s.scroll('posting-check-list', -2000);
    s.server.failImport = const PostingFailure(
        'Could not reach the server. Check your connection and try again.',
        unanswered: true);
    await s.t.tap(s.key('posting-preview-import'));
    await s.t.pumpAndSettle();
    await s.shot('10-check-later-failed');
    s.server.failImport = null;
    await s.t.tap(s.key('posting-preview-import'));
    await s.t.pump();
    await s.t.pump(const Duration(milliseconds: 700));
    await s.shot('11-after-import');
  });

  _each('a sheet that knows more of bookings which are there', (s) async {
    await s.tap('posting-import');
    await s.shot('14-check-asks');
    await s.tap('posting-like-there-4-3');
    await s.tap('posting-like-new-4');
    await s.scroll('posting-check-list', -2000);
    await s.shot('15-check-answered');
  }, server: () => FakeImportServer(answer: likeCheckAnswer(of: 9)));

  // The sheet of every day has one name and starts at row 2.
  for (final dark in const [false, true]) {
    final night = dark ? '-night' : '';
    _each('two bookings in one row of two sheets$night', (s) async {
      await s.tap('posting-import');
      await s.scroll('posting-check-list', 330);
      await s.shot('16-check-same-row$night');
      await s.tap('posting-like-there-9-5');
      await s.shot('17-check-that-one$night');
    }, server: () => FakeImportServer(answer: _sameNames()), dark: dark,
        sizes: const [Size(1366, 768), Size(390, 844)]);
  }

  _each('the CEO\'s sheet in the basic door', (s) async {
    await s.tap('posting-import');
    await s.shot('12-refused');
  },
      server: () => FakeImportServer()
        ..refuse = 'This looks like the CEO\'s Full detail sheet. The basic '
            'import reads only the rupee Sale amount. Import it from the '
            'CEO\'s door, or remove the money columns.');

  _each('the import history', (s) async {
    await s.tap('posting-history-open');
    await s.shot('13-history');
  },
      server: () => FakeImportServer()
        ..imports = [
          for (var i = 24; i > 0; i--)
            {'id': 'B202612${i < 10 ? '0' : ''}${i}070500ABCD',
              'service': 'hotel',
              'source': i % 5 == 0
                  ? 'sample-tours-january-group-madinah-and-makkah-final.xlsx'
                  : 'hotel-group-$i.xlsx',
              'by': 'hotel.desk@example.test', 'byName': 'Hotel Desk',
              'at': '2026-12-${i < 10 ? '0' : ''}${i}T07:05:00.000Z',
              'total': i + 3, 'valid': i, 'invalid': i % 3,
              'duplicates': 3 - i % 3},
        ]);

  _each('the download on an iPhone', (s) async {
    fileHandOver = _IPhone();
    try {
      await s.tap('posting-download');
      await s.shot('14-file-ready');
    } finally {
      fileHandOver = const FileHandOver();
    }
  }, sizes: const [Size(390, 844), Size(360, 780)]);
}
