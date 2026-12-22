// Owner, 22 Dec: View More full screen was stuck — scroll/swipe did
// not work, spaces everywhere, not the whole screen; and the import
// Excel templates reached the end of downloading and stuck there.
// The table now fits the screen it is on and a mouse drag swipes
// it; the spreadsheet download keeps its blob URL alive (the PDF
// path always did), which was the coding fault, not the internet.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/export/xlsx.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/widgets/profit_gate.dart';

PostingRow _row(int i) => PostingRow(
      id: '$i',
      missing: const [],
      line: i,
      fields: {
        'name': 'Traveller $i',
        'passportNumber': 'AB12345$i',
        'visaType': 'Umrah',
        'salePkr': 45000,
      },
      errors: const [],
      state: 'imported',
      agentId: i <= 10 ? 'AG2' : '',
      agentName: i <= 10 ? 'Gill Travel' : '',
      importedAt: '2026-12-12T08:00:00Z',
      source: 'group.xlsx',
      postingRef: '',
      invoice: '',
      postedBy: '',
      postedAt: '',
      paidPkr: 0,
      edits: const [],
      reversals: const [],
      invoiceTotalPkr: 0,
      importStatus: 'Imported',
      allocation: 'Not Allocated',
      posting: 'Not Posted to Agent Account',
      payment: '',
      block: 'No agent is allocated.',
    );

class _Api implements ServicePostingApi {
  @override
  Future<({int done, int skipped, int posted})> delete(List<String> ids) async =>
      (done: ids.length, skipped: 0, posted: 0);

  @override
  Future<PostingBoard> board(String service) async => PostingBoard(
        service: service,
        fields: const [
          PostingField('name', 'Traveller name', 'text', true),
          PostingField('passportNumber', 'Passport number', 'passport', true),
          PostingField('visaType', 'Visa type', 'text', true),
          PostingField('gender', 'Gender', 'text', true),
          PostingField('agent', 'Agent', 'text', false),
          PostingField('salePkr', 'Sale amount (PKR)', 'money', false),
        ],
        template: const [
          ['Traveller name', 'Passport number', 'Visa type', 'Gender'],
          ['EXAMPLE — delete this row', '', 'Umrah', '']
        ],
        rows: [for (var i = 1; i <= 60; i++) _row(i)],
        agents: const [PostingAgent('AG2', 'Gill Travel')],
        customers: const [],
        vendors: const [PostingAgent('VN1', 'kashif MTTL')],
        batches: const [],
        services: const ['visa', 'ticket', 'hotel', 'transport'],
        canImport: true,
        canPost: true,
      );
  @override
  Future<PostingSummary> summary() async => const PostingSummary(
        all: PostingCount(total: 60, unposted: 60, ready: 0, noAgent: 60),
        services: {'visa': PostingCount(unposted: 60)},
        labels: {'visa': 'Visa'},
      );
  @override
  Future<({List<StuckRow> stuck, List<StuckRow> manual})> stuckRows(
          String s) async =>
      (stuck: const <StuckRow>[], manual: const <StuckRow>[]);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> _fonts() async {
  Future<void> load(String f, String file) async {
    final l = FontLoader(f)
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
  for (final root in [
    '${Platform.environment['HOME']}/flutter-sdk/flutter',
    '${Platform.environment['HOME']}/workspace/.flutter-sdk/flutter',
  ]) {
    final f = File(
        '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (f.existsSync()) {
      final icons = FontLoader('MaterialIcons')
        ..addFont(f.readAsBytes().then((b) => ByteData.view(b.buffer)));
      await icons.load();
      break;
    }
  }
}

Future<void> _shot(WidgetTester t, String name) async {
  await t.pump();
  final boundary =
      t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory('../screenshots').createSync(recursive: true);
    File('../screenshots/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _open(WidgetTester t, Size size) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      servicePostingApiProvider.overrideWithValue(_Api()),
      profitVisibleProvider.overrideWithValue(true),
    ],
    child: RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: const Scaffold(body: ServicePostingScreen(embedded: true)),
      ),
    ),
  ));
  await t.pumpAndSettle();
  await t.ensureVisible(find.byKey(const ValueKey('posting-view-more')));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('posting-view-more')));
  await t.pumpAndSettle();
  expect(find.byKey(const ValueKey('posting-full-page')), findsOneWidget);
}

void main() {
  for (final size in [
    const Size(1366, 768),
    const Size(800, 600),
    const Size(390, 844),
  ]) {
    testWidgets('view more fits ${size.width}x${size.height}, buttons in '
        'view, drag scrolls', (t) async {
      await t.runAsync(_fonts);
      await _open(t, size);
      // Every adjust button stands inside the screen.
      for (final k in [
        'posting-full-search',
        'posting-full-picked',
        'posting-full-agent',
        'posting-full-allocate',
        'posting-full-post',
        'posting-full-costing',
        'posting-full-close',
      ]) {
        final f = find.byKey(ValueKey(k));
        expect(f, findsOneWidget, reason: k);
        final r = t.getRect(f);
        expect(r.left, greaterThanOrEqualTo(0), reason: '$k left');
        expect(r.right, lessThanOrEqualTo(size.width + 0.5),
            reason: '$k right ${r.right}');
        expect(r.top, greaterThanOrEqualTo(0), reason: '$k top');
        expect(r.bottom, lessThanOrEqualTo(size.height + 0.5),
            reason: '$k bottom');
      }
      if (size.width == 1366) {
        await _shot(t, '04-view-more-fits-laptop.png');
        // Row actions stand on the whole screen: view, edit, delete.
        expect(find.byKey(const ValueKey('posting-view-1')), findsWidgets);
        expect(find.byKey(const ValueKey('posting-edit-1')), findsWidgets);
        expect(find.byKey(const ValueKey('posting-delete-1')), findsWidgets);
        // Choosing the travel agent shows only that agent's data.
        await t.tap(find.byKey(const ValueKey('posting-full-agent')));
        await t.pumpAndSettle();
        await t.tap(find.text('Gill Travel').last);
        await t.pumpAndSettle();
        expect(find.textContaining('Travellers — Visa (10)'), findsOneWidget);
        expect(find.text('Traveller 11'), findsNothing);
        await _shot(t, '06-view-more-agent-filter.png');
        // All accounts brings everyone back.
        await t.tap(find.byKey(const ValueKey('posting-full-agent')));
        await t.pumpAndSettle();
        await t.tap(find.text('All accounts — show everyone').last);
        await t.pumpAndSettle();
        expect(find.textContaining('Travellers — Visa (60)'), findsOneWidget);
      }
      if (size.width == 390) {
        await _shot(t, '05-view-more-fits-mobile.png');
      }
      // A real drag on the travellers scrolls the list (swipe).
      expect(find.text('Traveller 60'), findsNothing);
      await t.drag(find.text('Traveller 5').last, const Offset(0, -600));
      await t.pumpAndSettle();
      await t.drag(find.byType(ListView).last, const Offset(0, -600));
      await t.pumpAndSettle();
      // Traveller 1 remains only in the table behind the page.
      expect(find.text('Traveller 1'), findsOneWidget,
          reason: 'list scrolled away from the top');
      expect(find.text(size.width == 390 ? 'Traveller 20' : 'Traveller 30'),
          findsOneWidget);
      // Sideways drag on a narrow screen moves the table too.
      if (size.width == 390) {
        final before = t.getTopLeft(find.text('Traveller name').last).dx;
        await t.drag(find.text('Traveller name').last, const Offset(-160, 0));
        await t.pumpAndSettle();
        final after = t.getTopLeft(find.text('Traveller name').last).dx;
        expect(after, lessThan(before), reason: 'sideways swipe works');
      }
    });
  }

  test('every service template builds a real workbook that opens', () {
    // The template columns of each service (functions/service-posting.js).
    const templates = <String, List<String>>{
      'visa': ['Traveller name', 'Passport number', 'Visa type', 'Gender',
        'Travel date', 'Return date'],
      'ticket': ['Traveller name', 'Passport number', 'PNR', 'Ticket number',
        'Sector'],
      'hotel': ['Traveller name', 'Hotel', 'Check-in', 'Check-out',
        'Confirmation number'],
      'transport': ['Traveller name', 'Pickup', 'Drop-off', 'Date'],
      'package': ['Traveller name', 'Passport number', 'Package'],
      'tour': ['Traveller name', 'Passport number', 'Destination'],
    };
    for (final e in templates.entries) {
      final bytes = buildXlsx(XlsxSheet(
        name: '${e.key} import template',
        title: '',
        headers: e.value,
        rows: [
          ['EXAMPLE — delete this row', ...List.filled(e.value.length - 1, '')]
        ],
        types: inferTypes(e.value, const []),
      ));
      expect(bytes.length, greaterThan(1000), reason: e.key);
      final archive = ZipDecoder().decodeBytes(bytes);
      final sheet = archive.files
          .firstWhere((f) => f.name == 'xl/worksheets/sheet1.xml');
      final xml = utf8.decode(sheet.content as List<int>);
      for (final h in e.value) {
        expect(xml, contains(h), reason: '${e.key}: $h');
      }
    }
    // The download hand-over keeps the blob URL alive and puts the
    // anchor in the document — revoking at once was the fragile part.
    // (A widget test cannot run the browser half.) Since 22 Dec the
    // spreadsheet helper hands over through fileHandOver, and the one
    // recipe for every file lives in pdf_open_web.dart: the address is
    // kept for kBlobKeepAlive (at least the 30 s this test first asked
    // for) and the link is in the document when it is clicked.
    final csv = File('lib/core/utils/export/csv_download_web.dart')
        .readAsStringSync();
    expect(csv, contains('fileHandOver.download('));
    expect(csv, isNot(contains('revokeObjectURL')));
    final web = File('lib/core/utils/export/pdf_open_web.dart')
        .readAsStringSync();
    expect(web, contains('document.body?.append(anchor)'));
    final keep = RegExp(r'kBlobKeepAlive\s*=\s*Duration\(minutes:\s*(\d+)\)')
        .firstMatch(web);
    expect(keep, isNotNull);
    expect(int.parse(keep!.group(1)!) * 60, greaterThanOrEqualTo(30));
    expect(web, isNot(contains('anchor.click();\n  web.URL.revoke')));
  });
}
