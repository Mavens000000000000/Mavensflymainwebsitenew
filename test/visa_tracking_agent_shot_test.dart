// Owner screenshot 24 Dec: tracking PDF rows 58-60 (Rameen Shahzad,
// Shahzad Ahmad, Adeeba Shahzad) showed a blank Agent although posted
// to Gill Travel — the account lived on the invoice, not the row, and
// the report never resolved it. The server now resolves the agent
// from the invoice (test/visa_travel_dates_test.js); this shot shows
// the same three travellers with Gill Travel in the Agent column.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/visa_travel_report.dart';

import 'support/test_output.dart';

Map<String, dynamic> _row(String id, String agent, String name, String pp,
        String dep, String ret, String status, String label,
        {int? remaining, String remainingText = '',
        String postedAt = '2026-12-19T05:00:00.000Z',
        String postedBy = 'mavensflytravelandtours@gmail.com'}) =>
    {
      'id': id, 'posted': true, 'ref': 'Posted via invoice',
      'invoice': 'MF-INV-20261219-0001', 'postedAt': postedAt,
      'postedBy': postedBy, 'agentId': '', 'agentName': agent,
      'name': name, 'passportNumber': pp, 'visaType': 'Umrah Visa',
      'departure': dep, 'return': ret, 'plannedDays': 16,
      'remainingDays': remaining, 'remaining': remainingText,
      'status': status, 'statusLabel': label, 'history': const [],
    };

class _FakeApi implements VisaTravelApi {
  @override
  Future<VisaTravelReport> report() async => VisaTravelReport(
        rows: [
          VisaTraveller.fromMap(_row('t1', 'Tripspot Travels',
              'Muhammad Usman', 'EQ2858982', '2027-01-14', '2027-01-28',
              'upcoming', 'Upcoming',
              remaining: 35, remainingText: '35 Days Remaining',
              postedAt: '2026-12-20T05:00:00.000Z', postedBy: 'Areeba')),
          VisaTraveller.fromMap(_row('g1', 'Gill Travel', 'Rameen Shahzad',
              'VJ5169181', '2026-12-06', '2026-12-22', 'overdue',
              'Return Overdue',
              remaining: -2, remainingText: '2 Days Overdue')),
          VisaTraveller.fromMap(_row('g2', 'Gill Travel', 'Shahzad Ahmad',
              'JW1185071', '2026-12-06', '2026-12-22', 'overdue',
              'Return Overdue',
              remaining: -2, remainingText: '2 Days Overdue')),
          VisaTraveller.fromMap(_row('g3', 'Gill Travel', 'Adeeba Shahzad',
              'SP5168311', '2026-12-06', '2026-12-22', 'overdue',
              'Return Overdue',
              remaining: -2, remainingText: '2 Days Overdue')),
        ],
        today: '2026-12-24',
        generatedAt: '2026-12-24T00:08:00.000Z',
        canEdit: true,
        canSeePosting: true,
      );

  @override
  Future<VisaTraveller> setDates(String id,
          {required String departure, required String returnDate}) async =>
      throw UnimplementedError();

  @override
  Future<VisaTraveller> confirmReturned(String id, String actual) async =>
      throw UnimplementedError();

  @override
  Future<VisaTraveller> undoReturned(String id, String reason) async =>
      throw UnimplementedError();
}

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
  await loadMaterialIconsFont();
}

void main() {
  testWidgets('invoice-linked visas show their agent, never blank', (t) async {
    await t.runAsync(_fonts);
    t.view.physicalSize = const Size(1700, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [visaTravelApiProvider.overrideWithValue(_FakeApi())],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: const Scaffold(body: VisaTravelReportScreen()),
        ),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('Rameen Shahzad'), findsOneWidget);
    expect(find.text('Shahzad Ahmad'), findsOneWidget);
    expect(find.text('Adeeba Shahzad'), findsOneWidget);
    // The Agent column carries Gill Travel for all three.
    expect(find.text('Gill Travel'), findsWidgets);
    final boundary = t.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('shot')));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      testOutputFile('visa-tracking-agent/01-tracking-agent-gill.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  });
}
