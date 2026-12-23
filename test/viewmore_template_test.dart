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
import 'package:mavensfly/core/utils/export/file_ready_sheet.dart';
import 'package:mavensfly/core/utils/export/xlsx.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/traveller_lists.dart' show travellerFileTable;
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/widgets/profit_gate.dart';

import 'support/test_output.dart';

PostingRow _row(int i) => PostingRow(
      id: '$i',
      missing: const [],
      line: i,
      fields: {
        'name': 'Traveller $i',
        'passportNumber': 'ZZ00000$i',
        'visaType': 'Umrah',
        'salePkr': 45000,
      },
      errors: const [],
      state: 'imported',
      agentId: i <= 10 ? 'AG2' : '',
      agentName: i <= 10 ? 'Test Agent Two' : '',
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
        agents: const [PostingAgent('AG2', 'Test Agent Two')],
        customers: const [],
        vendors: const [PostingAgent('VN1', 'Test Vendor One')],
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

/// The six templates, from the file the server is held to
/// (tool/rules/postingtemplates.test.mjs): service › headings, example row.
final _templates = {
  for (final e in ((jsonDecode(
              File('tool/rules/fixtures/posting-templates.json')
                  .readAsStringSync()) as Map)['templates'] as Map)
      .entries)
    '${e.key}': (
      headings: List<String>.from((e.value as Map)['headings'] as List),
      example: List<String>.from((e.value as Map)['example'] as List),
    ),
};

/// Every service, with the template the server sends for it and no rows.
class _Sheets extends _Api {
  @override
  Future<PostingBoard> board(String service) async =>
      HttpServicePostingApi.boardOf(service, {
        'template': [
          _templates[service]!.headings,
          _templates[service]!.example,
        ],
        'services': _templates.keys.toList(),
        'canImport': true,
      });
}

/// Keeps what the browser would have been given.
class _Browser extends FileHandOver {
  final files = <String, Uint8List>{};
  @override
  bool get needsFreshTap => false;
  @override
  Future<void> download(Uint8List bytes, String name, String mime) async =>
      files[name] = bytes;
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
  await loadMaterialIconsFont();
}

Future<void> _shot(WidgetTester t, String name) async {
  await t.pump();
  final boundary =
      t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    testOutputFile('viewmore-template/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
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
  if (size.width < 700) {
    await t.tap(find.byKey(const ValueKey('posting-more')));
    await t.pumpAndSettle();
  }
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
        await t.tap(find.text('Test Agent Two').last);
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

  testWidgets('the Template button gives the sheet the server names, and the '
      'console reads it back as it was sent', (t) async {
    final browser = _Browser();
    fileHandOver = browser;
    addTearDown(() => fileHandOver = const FileHandOver());
    t.view.physicalSize = const Size(1366, 768);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [servicePostingApiProvider.overrideWithValue(_Sheets())],
      child: const MaterialApp(
          home: Scaffold(body: ServicePostingScreen(embedded: true))),
    ));
    await t.pumpAndSettle();
    for (final MapEntry(key: service, value: sheet) in _templates.entries) {
      await t.tap(find.byKey(ValueKey('posting-service-$service')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('posting-template')));
      await t.pumpAndSettle();
      final name = '$service-import-template.xlsx';
      final table = travellerFileTable(name, browser.files[name]!);
      expect(table, hasLength(2));
      expect(table[0], sheet.headings, reason: service);
      expect(table[0].last, 'Agent', reason: service);
      // A date comes back as Excel's number of the day, a count as a
      // number: the same values.
      for (final (i, was) in sheet.example.indexed) {
        final day = excelSerialDate(was);
        final (is_, want) = (num.tryParse(table[1][i]), day ?? num.tryParse(was));
        expect(want == null ? table[1][i] : is_, want ?? was,
            reason: '$service: ${sheet.headings[i]}');
      }
    }
  });

  test('every service template builds a real workbook that opens', () {
    expect(_templates, hasLength(6));
    for (final e in _templates.entries) {
      final (:headings, :example) = e.value;
      final bytes = buildXlsx(XlsxSheet(
        name: '${e.key} import template',
        title: '',
        headers: headings,
        rows: [example],
        types: inferTypes(headings, [example]),
      ));
      expect(bytes.length, greaterThan(1000), reason: e.key);
      final archive = ZipDecoder().decodeBytes(bytes);
      final sheet = archive.files
          .firstWhere((f) => f.name == 'xl/worksheets/sheet1.xml');
      final xml = utf8.decode(sheet.content as List<int>);
      for (final h in headings) {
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
