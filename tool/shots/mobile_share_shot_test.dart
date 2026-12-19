import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/core/utils/export/file_ready_sheet.dart';
import 'package:mavensfly/core/utils/export/share_outcome.dart';
import 'package:mavensfly/data/agent_statement.dart';
import 'package:mavensfly/features/admin/agent_statement.dart';

/// Pictures of the iPhone statement hand-over for the owner (made-up
/// data only). Run:
///   `OUT=dir flutter test --no-pub tool/shots/mobile_share_shot_test.dart`
final _out = Platform.environment['OUT'] ?? 'build/shots';

Future<void> _fonts() async {
  const weights = {'Regular': 400, 'Medium': 500, 'SemiBold': 600, 'Bold': 700};
  for (final e in weights.entries) {
    final bytes = File('assets/google_fonts/Inter-${e.key}.ttf').readAsBytesSync();
    for (final name in [
      'Inter_${e.value}',
      'Inter',
      if (e.value == 400) 'Roboto'
    ]) {
      final l = FontLoader(name)
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await l.load();
    }
  }
  final icons = File('/root/flutter-sdk/flutter/bin/cache/artifacts/'
      'material_fonts/MaterialIcons-Regular.otf');
  final l = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.view(icons.readAsBytesSync().buffer)));
  await l.load();
}

/// An iPhone as the console sees it: every hand-over needs a fresh tap.
class _Iphone extends FileHandOver {
  ShareOutcome answer = ShareOutcome.needsTap;
  @override
  bool get needsFreshTap => true;
  @override
  bool get isHomeScreenApp => false;
  @override
  Future<ShareOutcome> share(
          Uint8List bytes, String name, String mime, String? text) async =>
      answer;
  @override
  Future<bool> open(Uint8List bytes, String name, String mime) async => true;
  @override
  void save(Uint8List bytes, String name, String mime) {}
}

class _Statements implements AgentStatementApi {
  static const _gill = StatementAccount(
      id: 'AG7',
      name: 'Gill Travel & Tours',
      type: 'agent',
      phone: '+92 300 0000000');
  @override
  Future<List<StatementAccount>> accounts() async => const [_gill];

  @override
  Future<AgentStatement> statement(String partyId,
          {String from = '', String to = '', String service = ''}) async =>
      const AgentStatement(
          account: _gill,
          opening: 0,
          invoiced: 656040,
          received: 750000,
          balance: -93960,
          lines: [
            AgentStatementLine(
                date: '2026-12-02',
                type: 'Receipt',
                ref: 'CR-0412',
                debit: 0,
                credit: 450000,
                balance: -450000),
            AgentStatementLine(
                date: '2026-12-09',
                type: 'Receipt',
                ref: 'CR-0431',
                debit: 0,
                credit: 50000,
                balance: -500000),
            AgentStatementLine(
                date: '2026-12-16',
                type: 'Receipt',
                ref: 'CR-0447',
                debit: 0,
                credit: 250000,
                balance: -750000),
            AgentStatementLine(
                date: '2026-12-19',
                type: 'Invoice',
                ref: 'MF-INV-261219-112439',
                service: 'umrah',
                debit: 656040,
                credit: 0,
                balance: -93960),
          ],
          aging: [0, 0, 0, 0],
          services: ['umrah']);
}

final _frame = GlobalKey();

Future<void> _shoot(WidgetTester t, String name) async {
  await t.pump(const Duration(milliseconds: 400));
  final b =
      _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await b.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory(_out).createSync(recursive: true);
    File('$_out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  setUpAll(_fonts);

  testWidgets('iPhone: statement › WhatsApp › Your file is ready', (t) async {
    const size = Size(390, 844);
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final phone = _Iphone();
    fileHandOver = phone;
    addTearDown(() => fileHandOver = const FileHandOver());

    await t.pumpWidget(ProviderScope(
      overrides: [agentStatementApiProvider.overrideWithValue(_Statements())],
      child: RepaintBoundary(
        key: _frame,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorKey: rootNavigatorKey,
          scaffoldMessengerKey: rootMessengerKey,
          theme: consoleTheme(cc, AppTheme.console),
          home: Scaffold(
            backgroundColor: cc.paper,
            appBar: AppBar(title: const Text('Agent statement')),
            body: const Padding(
                padding: EdgeInsets.all(12), child: AgentStatementView()),
          ),
        ),
      ),
    ));
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('statement-account')));
    await _settle(t);
    await t.tap(find.text('Gill Travel & Tours · Travel agent').last);
    await _settle(t);
    await _shoot(t, 'phone-1-statement');

    // WhatsApp: the PDF is built, the phone refuses the share because
    // the tap was used up, and the ready sheet comes up instead.
    await t.ensureVisible(find.byKey(const ValueKey('statement-whatsapp')));
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('statement-whatsapp')));
    for (var i = 0; i < 40; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 250)));
      await t.pump(const Duration(milliseconds: 100));
      if (find.byKey(const ValueKey('file-ready-sheet')).evaluate().isNotEmpty) {
        break;
      }
    }
    await _settle(t);
    expect(find.byKey(const ValueKey('file-ready-sheet')), findsOneWidget);
    await _shoot(t, 'phone-2-ready-sheet');

    // If the phone still says no, the sheet says what to do.
    await t.tap(find.byKey(const ValueKey('file-ready-share')));
    await _settle(t);
    expect(find.byKey(const ValueKey('file-ready-note')), findsOneWidget);
    await _shoot(t, 'phone-3-tap-again');
  });
}
