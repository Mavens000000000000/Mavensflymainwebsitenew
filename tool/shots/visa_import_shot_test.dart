import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/export/xlsx.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/traveller_lists.dart'
    show travellerFilePickerProvider;

/// Pictures of the visa sheet import for the owner. The data is what the
/// REAL server code sends after importing a made-up sheet (see
/// make-data.mjs); this file only draws it. Run explicitly:
///   `DATA=dir OUT=dir flutter test --no-pub tool/shots/visa_import_shot_test.dart`
final _data = Platform.environment['DATA'] ?? 'build/shots/data';
final _out = Platform.environment['OUT'] ?? 'build/shots';

Map<String, dynamic> _json(String name) =>
    json.decode(File('$_data/$name').readAsStringSync()) as Map<String, dynamic>;
int _i(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

Future<void> _fonts() async {
  const weights = {
    'Regular': 400,
    'Medium': 500,
    'SemiBold': 600,
    'Bold': 700,
    'ExtraBold': 800,
  };
  for (final e in weights.entries) {
    final file = File('assets/google_fonts/Inter-${e.key}.ttf');
    final bytes = file.readAsBytesSync();
    for (final name in ['Inter_${e.value}', 'Inter', if (e.value == 400) 'Roboto']) {
      final l = FontLoader(name)..addFont(Future.value(ByteData.view(bytes.buffer)));
      await l.load();
    }
  }
  final icons = File(
      '/root/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  final l = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.view(icons.readAsBytesSync().buffer)));
  await l.load();
}

class _RealDataApi implements ServicePostingApi {
  @override
  Future<PostingBoard> board(String service) async {
    final m = _json('board.json');
    return PostingBoard(
      service: service,
      fields: [
        for (final f in m['fields'] as List)
          PostingField('${f['key']}', '${f['label']}', '${f['type']}',
              f['required'] == true,
              need: f['need'] == true),
      ],
      template: [
        for (final r in m['template'] as List) [for (final c in r as List) '$c'],
      ],
      rows: [
        for (final r in m['rows'] as List)
          PostingRow.fromJson(Map<String, dynamic>.from(r as Map)),
      ],
      agents: [
        for (final a in m['agents'] as List)
          PostingAgent('${a['id']}', '${a['name']}', code: '${a['code'] ?? ''}'),
      ],
      batches: [
        for (final b in m['batches'] as List)
          PostingBatch('${b['source'] ?? ''}', '${b['byName'] ?? b['by'] ?? ''}',
              '${b['at'] ?? ''}', _i(b['total']), _i(b['valid']),
              _i(b['invalid']), _i(b['duplicates'])),
      ],
      services: [for (final s in m['services'] as List) '$s'],
      canImport: m['canImport'] == true,
      canPost: m['canPost'] == true,
    );
  }

  @override
  Future<PostingSummary> summary() async {
    final m = _json('summary.json');
    final labels = Map<String, dynamic>.from(m['labels'] as Map? ?? const {});
    final services = Map<String, dynamic>.from(m['services'] as Map? ?? const {});
    return PostingSummary(
      all: PostingCount.fromJson(m['all']),
      services: {for (final k in labels.keys) k: PostingCount.fromJson(services[k])},
      labels: {for (final e in labels.entries) e.key: '${e.value}'},
    );
  }

  @override
  Future<ImportResult> import(String service, String source,
      List<List<String>> table,
      {required bool dryRun, Map<String, String> accounts = const {}}) async {
    final m = _json('dry.json');
    final c = Map<String, dynamic>.from(m['count'] as Map);
    return ImportResult(
        _i(c['total']), _i(c['valid']), _i(c['invalid']), _i(c['duplicates']), [
      for (final r in m['rows'] as List)
        PreviewRow(
            _i(r['line']),
            Map<String, dynamic>.from(r['fields'] as Map),
            [for (final e in (r['errors'] as List? ?? const [])) '$e'],
            '${r['already'] ?? ''}',
            '${r['agentName'] ?? ''}'),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

final _frame = GlobalKey();

Future<void> _pump(WidgetTester t, Size size) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(ProviderScope(
    overrides: [
      servicePostingApiProvider.overrideWithValue(_RealDataApi()),
      travellerFilePickerProvider.overrideWithValue(() async => (
            name: 'visas-december.xlsx',
            bytes: Uint8List.fromList(
                File('$_data/sheet.csv').readAsBytesSync()),
          )),
    ],
    child: RepaintBoundary(
      key: _frame,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.console,
        home: const Scaffold(body: ServicePostingScreen()),
      ),
    ),
  ));
  await GoogleFonts.pendingFonts();
  await t.pumpAndSettle();
}

Future<void> _shoot(WidgetTester t, String name) async {
  await t.pumpAndSettle();
  final b = _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await b.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory(_out).createSync(recursive: true);
    File('$_out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await _fonts();
  });

  test('template file, built exactly as the Template button builds it', () {
    final t = (json.decode(File('$_data/template.json').readAsStringSync())
        as Map<String, dynamic>)['visa'] as List;
    final headers = [for (final c in t[0] as List) '$c'];
    final rows = [
      [for (final c in t[1] as List) '$c']
    ];
    final bytes = buildXlsx(XlsxSheet(
      name: safeSheetName('visa-import-template'),
      headers: headers,
      rows: rows,
      types: inferTypes(headers, rows),
    ));
    Directory(_out).createSync(recursive: true);
    File('$_out/visa-import-template.xlsx').writeAsBytesSync(bytes);
  });

  testWidgets('visa table', (t) async {
    await _pump(t, const Size(1440, 900));
    await _shoot(t, '2-visa-table');
  });

  testWidgets('import check', (t) async {
    await _pump(t, const Size(1440, 900));
    await t.tap(find.text('Import Excel or CSV'));
    await _shoot(t, '3-import-check');
  });

  testWidgets('edit gender', (t) async {
    await _pump(t, const Size(1440, 900));
    final m = _json('board.json');
    final row = (m['rows'] as List)
        .firstWhere((r) => (r as Map)['fields']['name'] == 'Kamran Yousaf') as Map;
    await t.ensureVisible(find.byKey(ValueKey('posting-edit-${row['id']}')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(ValueKey('posting-edit-${row['id']}')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('posting-edit-gender')));
    await t.tap(find.byKey(const ValueKey('posting-edit-gender')));
    await _shoot(t, '4-edit-gender');
  });
}
