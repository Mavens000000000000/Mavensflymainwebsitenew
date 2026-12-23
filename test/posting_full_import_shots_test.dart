// Pictures of the CEO's Full detail import, on a laptop and on two phones,
// with the console's own fonts and theme:
//   build/test-output/posting-full-import/<name>-<width>.png
// "full" in a name: the whole page, as long as it is.
//
// Every name, passport and account is made up (design E.3).
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/xlsx.dart';

import 'support/fake_full_import_server.dart';
import 'support/full_import_page.dart';
import 'support/test_output.dart';

class _Shots extends FullImportPage {
  _Shots(super.t, this.size);
  final Size size;

  Future<void> shot(String name, {bool still = true}) async {
    FocusManager.instance.primaryFocus?.unfocus();
    still ? await t.pumpAndSettle() : await pumps(2);
    final boundary =
        t.renderObject<RenderRepaintBoundary>(key('shot'));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      testOutputFile('posting-full-import/$name-${size.width.toInt()}.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  /// The whole page in one picture.
  Future<void> full(String name) async {
    final list = t.state<ScrollableState>(find.byType(Scrollable).first);
    // The length of rows not yet built is a guess: grow until it is all in.
    for (var i = 0; i < 6 && list.position.maxScrollExtent > 0; i++) {
      final h = t.view.physicalSize.height + list.position.maxScrollExtent;
      t.view.physicalSize = Size(size.width, math.min(h, 12000));
      await t.pumpAndSettle();
    }
    await shot('$name-full');
    t.view.physicalSize = size;
    await t.pumpAndSettle();
  }

  Future<void> top() async {
    t.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
    await t.pumpAndSettle();
  }
}

void _each(String what, Future<void> Function(_Shots s) draw,
    {bool dark = false, List<Size>? sizes}) {
  for (final size in sizes ??
      const [kFullLaptop, kFullPhone, kFullSmallPhone]) {
    testWidgets('$what, ${size.width.toInt()} wide', (t) async {
      await t.runAsync(loadConsoleFonts);
      // Real shadows, not the solid frames tests draw in their place.
      debugDisableShadows = false;
      final s = _Shots(t, size);
      try {
        await s.open(size: size, dark: dark);
        await draw(s);
      } finally {
        debugDisableShadows = true;
      }
    });
  }
}

void main() {
  final december =
      fullDetailWorkbook(hotels: designHotels(), visas: designVisas());

  for (final size in const [kFullLaptop, kFullPhone, kFullSmallPhone]) {
    testWidgets('the button in the list, ${size.width.toInt()} wide',
        (t) async {
      await t.runAsync(loadConsoleFonts);
      debugDisableShadows = false;
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final s = _Shots(t, size);
      try {
        await t.pumpWidget(
            fullImportCenter(FullImportCenter(ceo: true), file: december));
        await t.pumpAndSettle();
        await t.ensureVisible(s.key('posting-full-import'));
        await s.shot('00-the-button');
      } finally {
        debugDisableShadows = true;
      }
    });
  }

  _each('the start page and a CSV', (s) async {
    await s.shot('01-start');
    s.server.hold = Completer<void>();
    await s.choose(december, settle: false);
    await s.shot('02-checking', still: false);
    s.server.hold!.complete();
    s.server.hold = null;
    await s.t.pumpAndSettle();
    await s.t.tap(s.key('full-import-back'));
    await s.t.pumpAndSettle();
    await s.t.tap(s.key('open-the-import'));
    await s.t.pumpAndSettle();
    await s.choose(december.sublist(4), name: 'hotel-group.csv');
    await s.shot('03-csv-refused');
  });

  _each('the check screen', (s) async {
    await s.choose(december);
    await s.shot('10-check');
    await s.full('10-check');
    await s.tap('full-import-post');
    await s.shot('11-question');
    s.server.holdRun = Completer<void>();
    await s.tap('full-import-yes', settle: false);
    await s.shot('12-posting', still: false);
    s.server.holdRun!.complete();
    s.server.holdRun = null;
    await s.t.pumpAndSettle();
    await s.shot('13-result');
    await s.full('13-result');
  });

  _each('choosing an account, and the currency of a tab', (s) async {
    await s.choose(december);
    await s.t.tap(find.descendant(
        of: s.key('full-import-agent-demo travels'),
        matching: find.byType(InputDecorator)));
    await s.t.pumpAndSettle();
    await s.shot('14-choose-account');
    await s.t.tap(find.byTooltip('Close'));
    await s.t.pumpAndSettle();
    if (s.size.width < 700) await s.tap('full-import-tune-Hotel');
    await s.tap('full-import-currency-Hotel');
    await s.shot('15-choose-currency');
  });

  _each('a changed exchange rate, and one name without an account', (s) async {
    await s.choose(fullDetailWorkbook(hotels: [
      for (final (i, r) in designHotels().indexed)
        if (i < 4) hotelLine(i + 1, r.first, roe: '78') else if (i != 4) r,
    ]));
    await s.shot('20-why-this-rate');
    await s.full('20-why-this-rate');
    await s.reveal('full-import-reason-SAR|78');
    await s.t.enterText(
        s.key('full-import-reason-SAR|78'), 'Agreed with the agent');
    await s.t.pump(const Duration(seconds: 1));
    await s.t.pumpAndSettle();
    await s.shot('21-why-answered');
    await s.top();
    await s.tap('full-import-add-agent-demo travels');
    await s.shot('22-add-new-agent');
  });

  _each('forty agents on one sheet', (s) async {
    await s.choose(fullDetailWorkbook(hotels: [
      for (var i = 1; i <= 40; i++)
        hotelLine(i, 'Traveller $i',
            agent: 'Sample Travel and Tours of a Long Street $i'),
    ]));
    await s.full('25-many-names');
  });

  _each('how a tab is read, and its rows', (s) async {
    await s.choose(december);
    if (s.size.width < 700) {
      await s.tap('full-import-tune-Hotel');
      await s.shot('26-how-it-is-read');
    }
    await s.tap('full-import-more-Hotel');
    await s.reveal('full-import-row-Hotel-8');
    await s.shot('27-every-row');
  });

  _each('a tab without a currency', (s) async {
    await s.choose(fullDetailWorkbook(hotels: [
      for (var i = 1; i <= 5; i++)
        hotelLine(i, 'Traveller $i', currency: '', agent: ''),
    ]));
    await s.full('30-currency-blank');
    await s.shot('30-currency-blank');
    await s.tap('full-import-to-question');
    await s.shot('31-to-the-question');
  });

  _each('something changed since the check', (s) async {
    await s.choose(december);
    s.server.daily['SAR'] = 78;
    await s.tap('full-import-post');
    await s.tap('full-import-yes');
    await s.shot('40-changed');
  });

  _each('no answer came', (s) async {
    await s.choose(december);
    s.server.loseAnswer = true;
    await s.tap('full-import-post');
    await s.tap('full-import-yes');
    await s.shot('41-no-answer');
  });

  _each('one service did not post', (s) async {
    await s.choose(december);
    s.server.fails['visa'] = 'December 2026 is closed.';
    await s.tap('full-import-post');
    await s.tap('full-import-yes');
    await s.shot('42-one-failed');
  });

  _each('stored only', (s) async {
    await s.choose(december);
    await s.tap('full-import-only');
    await s.shot('43-stored-only');
  });

  _each('columns that were not read', (s) async {
    await s.choose(fullDetailWorkbook(hotels: [
      for (var i = 1; i <= 3; i++) hotelLine(i, 'Traveller $i'),
    ], more: const [
      XlsxSheet(name: 'Rough work', headers: ['Note'], rows: [['Call them']]),
      XlsxSheet(name: 'Visa', headers: ['Passenger name', 'Passport', 'Rate'],
          rows: [['Test Visitor 1', 'ZZ0000001', '45000']]),
    ]));
    await s.shot('44-not-read');
  });

  _each('leaving', (s) async {
    await s.choose(december);
    await s.pick('full-import-agent-demo travels', 'AG9');
    await s.full('45-two-agents');
    await s.tap('full-import-back');
    await s.shot('46-leaving');
  });

  // Rows that may be a booking of the team: asked about, and answered.
  for (final dark in const [false, true]) {
    final night = dark ? '-night' : '';
    _each('a booking that is there already$night', (s) async {
      FakeTwin twin(String id, int line, String guest,
              {String invoice = '',
              String confirmation = '',
              List<(String, String)> adds = const []}) =>
          (id: id, line: line, source: 'hotel-dec.xlsx', invoice: invoice,
              adds: adds, what: '$guest, Sample Tower Makkah, 10 Jan 2027'
                  '${confirmation.isEmpty ? '' : ', confirmation '
                      '$confirmation'}');
      const double = [('Room type', 'Double')];
      s.server.saysWhich = true;
      s.server.twins.addAll({
        'Traveller Two': [twin('st4', 4, 'Traveller Two', adds: double)],
        'Traveller Three': [
          twin('st7', 7, 'Traveller Three', adds: double),
          twin('st9', 9, 'Traveller Three', confirmation: 'A1'), //
        ],
        'Traveller Five': [
          twin('st5', 5, 'Traveller Five', invoice: 'MF-INV-20261222-0007'),
        ],
        'Traveller Eight': [twin('st8', 8, 'Traveller Eight', adds: double)],
      });
      await s.choose(fullDetailWorkbook(hotels: [
        for (final (i, r) in designHotels().take(10).indexed)
          if (i == 7) hotelLine(8, r.first, rate: '') else if (i == 4)
            hotelLine(5, r.first) else r,
      ]));
      await s.full('60-asked$night');
      await s.tap('full-import-same-Hotel-3');
      await s.tap('full-import-new-Hotel-4');
      await s.reveal('full-import-row-Hotel-3');
      await s.shot('61-answered-two$night');
      await s.tap('full-import-same-Hotel-6');
      await s.tap('full-import-same-Hotel-9');
      await s.full('62-answered$night');
      // One more came in since, from a sheet with the name of the others.
      s.server.twins['Traveller Three']!
          .add(twin('st9b', 9, 'Traveller Three', confirmation: 'A2'));
      await s.tap('full-import-post');
      await s.tap('full-import-yes');
      await s.shot('63-one-more$night');
      await s.reveal('full-import-row-Hotel-4');
      await s.shot('64-one-more-row$night');
      // One of the three; then back, to be posted without an answer: the row
      // waits, and the page says how to go on.
      await s.tap('full-import-same-Hotel-4-st9b');
      await s.shot('66-that-one$night');
      await s.tap('full-import-unsay-Hotel-4');
      await s.tap('full-import-post');
      await s.tap('full-import-yes');
      await s.full('65-result-waits$night');
    }, dark: dark, sizes: const [Size(1366, 768), kFullPhone]);
  }

  _each('at night', (s) async {
    await s.choose(december);
    await s.full('50-night');
  }, dark: true, sizes: const [kFullLaptop, kFullPhone]);
}
