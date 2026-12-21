// Owner, 21 Dec: travelling dates option gayab — posting dialog mein
// hamesha nazar aaye, screenshot approval ke liye.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/posting_dialog.dart';

PostingRow _row(String id, String name, String pp,
        {String travel = '', String ret = ''}) =>
    PostingRow(
      id: id, line: int.parse(id),
      fields: {'name': name, 'passportNumber': pp, 'visaType': 'Umrah',
        'gender': 'Male', 'travelDate': travel, 'returnDate': ret,
        'salePkr': 45000},
      errors: const [], state: 'imported', agentId: 'AG1',
      agentName: 'Al Noor Travels', importedAt: '', source: 'visas.xlsx',
      postingRef: '', invoice: '', postedBy: '', postedAt: '', paidPkr: 0,
      importStatus: 'Imported', allocation: 'Allocated',
      posting: 'Unposted', payment: '', block: '',
    );

PostingBoard _board(List<PostingRow> rows) => PostingBoard(
      service: 'visa',
      fields: const [
        PostingField('name', 'Passenger name', 'text', true),
        PostingField('passportNumber', 'Passport number', 'passport', true),
        PostingField('visaType', 'Visa type', 'text', true),
        PostingField('travelDate', 'Travel date', 'date', false),
        PostingField('returnDate', 'Return date', 'date', false),
      ],
      template: const [['Passenger name'], ['']],
      rows: rows,
      agents: const [PostingAgent('AG1', 'Al Noor Travels', code: 'AG-0001')],
      customers: const [],
      vendors: const [PostingAgent('VN1', 'kashif MTTL', code: 'VN-0007')],
      batches: const [], services: const ['visa'],
      canImport: true, canPost: true,
    );

Future<void> _fonts() async {
  Future<void> load(String family, String file) async {
    final l = FontLoader(family)
      ..addFont(File('assets/google_fonts/$file')
          .readAsBytes().then((b) => ByteData.view(b.buffer)));
    await l.load();
  }
  await load('Inter', 'Inter-Regular.ttf');
  await load('Roboto', 'Inter-Regular.ttf');
  await load('Inter_w400', 'Inter-Regular.ttf');
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
  final icons = FontLoader('MaterialIcons')
    ..addFont(File('${Platform.environment['HOME']}/flutter-sdk/flutter/'
            'bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
        .readAsBytes().then((b) => ByteData.view(b.buffer)));
  await icons.load();
}

void main() {
  testWidgets('travelling dates always visible in posting dialog', (t) async {
    await t.runAsync(_fonts);
    t.view.physicalSize = const Size(1500, 1050);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final rows = [
      _row('1', 'Ali Raza', 'AB1234567'),
      _row('2', 'Sara Raza', 'CD7654321'),
      _row('3', 'Bilal Khan', 'EF9876543'),
    ];
    await t.pumpWidget(ProviderScope(child: RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(
            body: PostToAccountDialog(board: _board(rows), rows: rows)),
      ),
    )));
    await t.pumpAndSettle();
    // No hidden button to find: the dates are on the dialog at once,
    // with the missing-dates warning in plain words.
    expect(find.byKey(const ValueKey('post-travel-dates')), findsOneWidget);
    expect(find.text('TRAVELLING DATES'), findsOneWidget);
    expect(find.textContaining('Missing Travel Dates'), findsOneWidget);
    // Big red alert sign on the missing dates (owner, 21 Dec).
    expect(find.byKey(const ValueKey('post-no-dates-alert')),
        findsOneWidget);
    expect(find.text('NO TRAVEL DATES'), findsOneWidget);
    // Description: one long row, the whole width of the popup.
    final desc = find.byKey(const ValueKey('post-description'));
    expect(desc, findsOneWidget);
    await t.enterText(
        desc, 'Group of 3 — hotel near Haram, transport included');
    await t.pumpAndSettle();
    expect(t.getSize(desc).width, greaterThan(900));
    final boundary = t.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('shot')));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      Directory('../../visa-travel-dates-2026-12-21/screenshots')
          .createSync(recursive: true);
      File('../../visa-travel-dates-2026-12-21/screenshots/'
              '01-posting-travelling-dates.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  });

  testWidgets('shared sheet dates prefill the dialog', (t) async {
    await t.runAsync(_fonts);
    t.view.physicalSize = const Size(1500, 1050);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final rows = [
      _row('1', 'Ali Raza', 'AB1234567',
          travel: '2026-12-24', ret: '2027-01-08'),
      _row('2', 'Sara Raza', 'CD7654321',
          travel: '2026-12-24', ret: '2027-01-08'),
    ];
    await t.pumpWidget(ProviderScope(child: MaterialApp(
      theme: consoleTheme(ConsolePalette.light, AppTheme.console),
      home: Scaffold(
          body: PostToAccountDialog(board: _board(rows), rows: rows)),
    )));
    await t.pumpAndSettle();
    expect(find.textContaining('24 Dec 2026'), findsWidgets);
    expect(find.textContaining('Missing Travel Dates'), findsNothing);
    expect(find.byKey(const ValueKey('post-no-dates-alert')),
        findsNothing);
  });
}
