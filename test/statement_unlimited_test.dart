// Owner, 20 Dec 05:20: agent statement kholne par console stack
// overflow. Wajah: DataTable saari detailed rows ek pass mein layout
// karta tha, All dates default tha, aur statement PDF MultiPage ke
// 20-page default cap par marr jata tha. Owner: har cheez unlimited.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/agent_statement.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/agent_statement.dart';

const _account = StatementAccount(
    id: 'party-gill',
    name: 'Gill Travel',
    type: 'agent',
    phone: '0300 1234567',
    subHead: 'Receivable - Travel Agents');

AgentStatement _big(int n) {
  var bal = 0;
  return AgentStatement(
    account: _account,
    opening: 0,
    invoiced: n * 37730,
    received: 0,
    balance: n * 37730,
    aging: const [0, 0, 0, 0],
    services: const ['visas'],
    lines: [
      for (var i = 0; i < n; i++)
        AgentStatementLine(
          date:
              '2026-${(i % 12 + 1).toString().padLeft(2, '0')}-${(i % 28 + 1).toString().padLeft(2, '0')}',
          type: 'Invoice',
          ref: 'MF-INV-2612${1000 + i}',
          service: 'visas',
          details: [
            'Visa - Umrah Visa · Saudia · 15 Days · Traveller ${i + 1} · '
                'Passport AB${100000 + i} · Gender Male · '
                'Calculation: PKR 37,730 per person × 1 person',
          ],
          debit: 37730,
          credit: 0,
          balance: bal += 37730,
        ),
    ],
  );
}

class _FakeApi implements AgentStatementApi {
  String? lastFrom;
  String? lastTo;
  @override
  Future<List<StatementAccount>> accounts() async => const [_account];
  @override
  Future<AgentStatement> statement(String partyId,
      {String from = '', String to = '', String service = ''}) async {
    lastFrom = from;
    lastTo = to;
    return _big(500);
  }
}

Future<void> _loadFonts() async {
  Future<void> load(String family, String file) async {
    final loader = FontLoader(family)
      ..addFont(File('assets/google_fonts/$file')
          .readAsBytes()
          .then((b) => ByteData.view(b.buffer)));
    await loader.load();
  }

  await load('Inter', 'Inter-Regular.ttf');
  await load('Roboto', 'Inter-Regular.ttf');
  await load('Inter_w400', 'Inter-Regular.ttf');
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
  final icons = FontLoader('MaterialIcons')
    ..addFont(File(
            '${Platform.environment['HOME']}/workspace/.flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
        .readAsBytes()
        .then((b) => ByteData.view(b.buffer)));
  await icons.load();
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

Future<void> _shot(WidgetTester t, String name) async {
  final boundary =
      t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('../costing-single-mechanism-2026-12-20/screenshots/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Widget _app(_FakeApi api) => ProviderScope(
      overrides: [agentStatementApiProvider.overrideWithValue(api)],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, ThemeData.light()),
          home: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16),
              child: AgentStatementView(),
            ),
          ),
        ),
      ),
    );

Future<void> _open(WidgetTester t) async {
  await t.tap(find.byKey(const ValueKey('statement-account')));
  await _settle(t);
  await t.tap(find.textContaining('Gill Travel').last);
  await _settle(t);
}

void main() {
  test('statement PDF: 500 detailed lines, no 20-page death', () async {
    final s = _big(500);
    final bytes = await buildPartyStatementPdfBytes(
      party: const Party(id: 'party-gill', name: 'Gill Travel', type: 'agent'),
      subHead: 'Receivable - Travel Agents',
      from: DateTime(2026, 1, 1),
      to: DateTime(2026, 12, 20),
      scopeLabel: 'All services',
      opening: 0,
      aging: const [0, 0, 0, 0],
      lines: [
        for (final l in s.lines)
          StatementLine(
              date: DateTime.parse(l.date),
              voucherLabel: l.type,
              ref: l.ref,
              details: l.details.join('\n'),
              debit: l.debit,
              credit: l.credit,
              balance: l.balance),
      ],
    );
    // Rendering at all is the proof: at the old 20-page cap this
    // threw PdfTooBigPageException. Keep the file as evidence.
    expect(bytes.length, greaterThan(50000));
    File('../costing-single-mechanism-2026-12-20/screenshots/'
            '13-agent-statement-500-lines.pdf')
        .writeAsBytesSync(bytes);
  });

  testWidgets('500-line statement renders paginated, default 3 months',
      (t) async {
    await t.runAsync(_loadFonts);
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = _FakeApi();
    await t.pumpWidget(_app(api));
    await _settle(t);
    await _open(t);
    // Default range is the last three months, not all history.
    expect(api.lastFrom, isNotEmpty);
    final from = DateTime.parse(api.lastFrom!);
    final now = DateTime.now();
    expect(now.difference(from).inDays, inInclusiveRange(85, 95));
    // Only one page of rows is laid out — no stack overflow.
    expect(find.textContaining('Showing 1–50 of 500 lines'), findsOneWidget);
    expect(find.text('Page 1 of 10'), findsOneWidget);
    await _shot(t, '11-agent-statement-500-lines-desktop.png');
    await t.tap(find.byKey(const ValueKey('statement-next-page')));
    await _settle(t);
    expect(find.text('Page 2 of 10'), findsOneWidget);
    expect(find.textContaining('Showing 51–100 of 500'), findsOneWidget);
  });

  testWidgets('500-line statement on mobile width', (t) async {
    await t.runAsync(_loadFonts);
    t.view.physicalSize = const Size(420, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = _FakeApi();
    await t.pumpWidget(_app(api));
    await _settle(t);
    await _open(t);
    expect(find.textContaining('of 500 lines'), findsOneWidget);
    await _shot(t, '12-agent-statement-500-lines-mobile.png');
  });
}
