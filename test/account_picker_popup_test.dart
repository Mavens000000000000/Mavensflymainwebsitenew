// Owner, 22 Dec: wherever an account is chosen — customer, agent,
// vendor, anywhere — one big premium popup card with a search bar on
// top; code or name typed brings that account up, a click chooses
// it. No scrolling a dropdown menu.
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
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

Future<void> _fonts() async {
  Future<void> load(String family, String file) async {
    final l = FontLoader(family)
      ..addFont(File('assets/google_fonts/$file')
          .readAsBytes()
          .then((b) => ByteData.view(b.buffer)));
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
        .readAsBytes()
        .then((b) => ByteData.view(b.buffer)));
  await icons.load();
}

void main() {
  testWidgets('big popup: search by code, name and phone in 3000 accounts',
      (t) async {
    await t.runAsync(_fonts);
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var chosen = '';
    final options = [
      for (var i = 1; i <= 3000; i++)
        PickOption('AG$i', 'Travels Number $i',
            subtitle: 'AG-${i.toString().padLeft(4, '0')} · '
                '0321 ${1000000 + i}',
            tag: 'Travel agent'),
      const PickOption('AGX', 'Al Noor Travels',
          subtitle: 'AG-0001 · 0324 4619805', tag: 'Travel agent'),
    ];
    await t.pumpWidget(RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: consoleTheme(ConsolePalette.light, AppTheme.console),
      home: Scaffold(
        body: Padding(
            padding: const EdgeInsets.all(24),
            child: StatefulBuilder(
              builder: (context, set) => SearchPickerField(
                key: const ValueKey('agent-field'),
                label: 'Agent *',
                hint: 'Choose the agent',
                icon: Icons.business_outlined,
                value: chosen,
                options: options,
                onChanged: (v) => set(() => chosen = v),
              ),
            ),
        ),
      ),
    )));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('agent-field')));
    await t.pumpAndSettle();
    // The big card: search bar on top, clean rows under it.
    expect(find.byKey(const ValueKey('picker-search')), findsOneWidget);
    expect(find.text('3001 accounts · search by name, code or phone'),
        findsOneWidget);
    final boundary =
        t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      Directory('../../account-picker-2026-12-22/screenshots')
          .createSync(recursive: true);
      File('../../account-picker-2026-12-22/screenshots/'
              '01-account-popup-card.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
    // By code.
    await t.enterText(
        find.byKey(const ValueKey('picker-search')), 'AG-2999');
    await t.pumpAndSettle();
    expect(find.text('Travels Number 2999'), findsOneWidget);
    expect(find.text('1 found'), findsOneWidget);
    // By phone digits.
    await t.enterText(
        find.byKey(const ValueKey('picker-search')), '4619805');
    await t.pumpAndSettle();
    expect(find.text('Al Noor Travels'), findsOneWidget);
    // By name, then a click chooses it.
    await t.enterText(find.byKey(const ValueKey('picker-search')), 'noor');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('picker-option-AGX')));
    await t.pumpAndSettle();
    expect(chosen, 'AGX');
    expect(find.text('Al Noor Travels'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('posting dialog agent opens the same popup', (t) async {
    await t.runAsync(_fonts);
    t.view.physicalSize = const Size(1500, 1050);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final rows = [
      PostingRow(
        id: '1',
        line: 1,
        fields: const {
          'name': 'Ali Raza',
          'passportNumber': 'AB1234567',
          'visaType': 'Umrah',
          'gender': 'Male',
          'salePkr': 45000
        },
        errors: const [],
        state: 'imported',
        agentId: '',
        agentName: '',
        importedAt: '',
        source: 'visas.xlsx',
        postingRef: '',
        invoice: '',
        postedBy: '',
        postedAt: '',
        paidPkr: 0,
        importStatus: 'Imported',
        allocation: 'Unallocated',
        posting: 'Unposted',
        payment: '',
        block: '',
      ),
    ];
    final board = PostingBoard(
      service: 'visa',
      fields: const [
        PostingField('name', 'Passenger name', 'text', true),
        PostingField('passportNumber', 'Passport number', 'passport', true),
      ],
      template: const [
        ['Passenger name'],
        ['']
      ],
      rows: rows,
      agents: const [
        PostingAgent('AG1', 'Al Noor Travels', code: 'AG-0001'),
        PostingAgent('AG2', 'Gill Travel', code: 'AG-0002'),
      ],
      customers: const [],
      vendors: const [PostingAgent('VN1', 'kashif MTTL', code: 'VN-0007')],
      batches: const [],
      services: const ['visa'],
      canImport: true,
      canPost: true,
    );
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: consoleTheme(ConsolePalette.light, AppTheme.console),
      home: Scaffold(body: PostToAccountDialog(board: board, rows: rows)),
    )));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('post-agent-false')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('picker-search')), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('picker-search')), 'AG-0002');
    await t.pumpAndSettle();
    await t.tap(find.text('Gill Travel'));
    await t.pumpAndSettle();
    expect(find.text('Gill Travel'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
