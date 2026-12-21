// The owner, 19 Dec: "On my iPhone I was trying to download the
// statement and send it to a travel agent, but the screen was stuck at
// the download button." These tests stand in for the browser and check
// the "Your file is ready" sheet and the job guard.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/core/utils/export/file_ready_sheet.dart';
import 'package:mavensfly/core/utils/export/pdf_deliver.dart';
import 'package:mavensfly/core/utils/export/share_outcome.dart';

class _FakeHandOver extends FileHandOver {
  _FakeHandOver({this.phone = true, this.homeScreen = false});

  final bool phone;
  final bool homeScreen;
  ShareOutcome shareAnswer = ShareOutcome.shared;
  bool openAnswer = true;
  final shares = <String>[];
  final opens = <String>[];
  final saves = <String>[];

  @override
  bool get needsFreshTap => phone;
  @override
  bool get isHomeScreenApp => homeScreen;
  @override
  Future<ShareOutcome> share(
      Uint8List bytes, String name, String mime, String? text) async {
    shares.add('$name|$mime|${text ?? ''}');
    return shareAnswer;
  }

  @override
  Future<bool> open(Uint8List bytes, String name, String mime) async {
    opens.add(name);
    return openAnswer;
  }

  @override
  void save(Uint8List bytes, String name, String mime) => saves.add(name);
}

/// A share whose answer comes later, as a phone's share screen does.
class _LateShare extends _FakeHandOver {
  _LateShare(this.answer);
  final Completer<ShareOutcome> answer;
  @override
  Future<ShareOutcome> share(
          Uint8List bytes, String name, String mime, String? text) =>
      answer.future;
}

final _pdfBytes = Uint8List.fromList(List.filled(2048, 7));

Widget _app() => MaterialApp(
      navigatorKey: rootNavigatorKey,
      scaffoldMessengerKey: rootMessengerKey,
      home: const Scaffold(body: Text('screen')),
    );

void main() {
  late _FakeHandOver fake;

  setUp(() {
    fake = _FakeHandOver();
    fileHandOver = fake;
    pdfJobLimit = const Duration(minutes: 2);
  });
  tearDown(() {
    fileHandOver = const FileHandOver();
    fileReadyTheme = null;
  });

  testWidgets('iPhone: download builds the file, then the ready sheet hands '
      'it over from a fresh tap (no false "Saved" message)', (t) async {
    await t.pumpWidget(_app());
    final ok = await runPdfGuarded(
        () => deliverPdf(_pdfBytes, 'Statement — Gill Travel'),
        label: 'statement PDF');
    await t.pumpAndSettle();
    expect(ok, isTrue);
    expect(find.byKey(const ValueKey('file-ready-sheet')), findsOneWidget);
    expect(find.text('Statement-Gill-Travel.pdf'), findsOneWidget);
    expect(find.textContaining('Saved'), findsNothing);
    await t.tap(find.byKey(const ValueKey('file-ready-share')));
    await t.pumpAndSettle();
    expect(fake.shares, ['Statement-Gill-Travel.pdf|application/pdf|']);
    expect(find.byKey(const ValueKey('file-ready-sheet')), findsNothing);
  });

  testWidgets('a share the phone refuses asks for one more tap', (t) async {
    fake.shareAnswer = ShareOutcome.needsTap;
    await t.pumpWidget(_app());
    unawaited(runPdfGuarded(() => deliverPdf(_pdfBytes, 'Statement')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('file-ready-share')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('file-ready-note')), findsOneWidget);
    expect(find.textContaining('Tap Share again'), findsOneWidget);
    expect(find.byKey(const ValueKey('file-ready-sheet')), findsOneWidget);
  });

  testWidgets('Open and Save each act on their own tap', (t) async {
    await t.pumpWidget(_app());
    unawaited(runPdfGuarded(() => deliverPdf(_pdfBytes, 'Invoice 7')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('file-ready-open')));
    await t.pumpAndSettle();
    expect(fake.opens, ['Invoice-7.pdf']);
    unawaited(runPdfGuarded(() => deliverPdf(_pdfBytes, 'Invoice 7')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('file-ready-save')));
    await t.pumpAndSettle();
    expect(fake.saves, ['Invoice-7.pdf']);
  });

  testWidgets('a refused new page says so and keeps the sheet', (t) async {
    fake.openAnswer = false;
    await t.pumpWidget(_app());
    unawaited(runPdfGuarded(() => previewPdf(_pdfBytes, 'Voucher')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('file-ready-open')));
    await t.pumpAndSettle();
    expect(find.textContaining('did not open a new page'), findsOneWidget);
    expect(find.byKey(const ValueKey('file-ready-sheet')), findsOneWidget);
  });

  testWidgets('Home Screen icon: no Save (it cannot work there)', (t) async {
    fake = _FakeHandOver(homeScreen: true);
    fileHandOver = fake;
    await t.pumpWidget(_app());
    unawaited(runPdfGuarded(() => deliverPdf(_pdfBytes, 'Statement')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('file-ready-save')), findsNothing);
    expect(find.byKey(const ValueKey('file-ready-share')), findsOneWidget);
    expect(find.byKey(const ValueKey('file-ready-open')), findsOneWidget);
  });

  testWidgets('sending the statement: a refused share opens the sheet and '
      'tells the caller not to fall back to a download', (t) async {
    fake.shareAnswer = ShareOutcome.needsTap;
    await t.pumpWidget(_app());
    late PdfShareResult result;
    await runPdfGuarded(() async {
      result = await sharePdf(_pdfBytes, 'statement-Gill Travel',
          text: 'Your statement');
    });
    await t.pumpAndSettle();
    expect(result, PdfShareResult.shared);
    expect(find.byKey(const ValueKey('file-ready-sheet')), findsOneWidget);
    fake.shareAnswer = ShareOutcome.shared;
    await t.tap(find.byKey(const ValueKey('file-ready-share')));
    await t.pumpAndSettle();
    expect(fake.shares.last,
        'statement-Gill-Travel.pdf|application/pdf|Your statement');
    expect(find.byKey(const ValueKey('file-ready-sheet')), findsNothing);
  });

  testWidgets('print on an iPhone uses the sheet (its share screen has '
      'Print)', (t) async {
    await t.pumpWidget(_app());
    unawaited(runPdfGuarded(() => printPdf(_pdfBytes, 'Ticket')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('file-ready-sheet')), findsOneWidget);
  });

  testWidgets('an Excel file gets Share and Save, not Open', (t) async {
    await t.pumpWidget(_app());
    unawaited(showFileReady(
        bytes: _pdfBytes,
        name: 'ledger.xlsx',
        mime: 'application/vnd.openxmlformats-officedocument.'
            'spreadsheetml.sheet'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('file-ready-open')), findsNothing);
    expect(find.byKey(const ValueKey('file-ready-save')), findsOneWidget);
    expect(find.text('2 KB'), findsOneWidget);
  });

  testWidgets('computer: one click, no sheet', (t) async {
    fake = _FakeHandOver(phone: false);
    fileHandOver = fake;
    await t.pumpWidget(_app());
    // Outside a browser the stub download hands the file to the
    // platform sheet, which never answers in a test: the job limit
    // gives the button back, and no ready sheet ever appears.
    pdfJobLimit = const Duration(seconds: 1);
    final job = runPdfGuarded(() => deliverPdf(_pdfBytes, 'Statement'));
    await t.pump(const Duration(seconds: 2));
    await job;
    await t.pump();
    expect(find.byKey(const ValueKey('file-ready-sheet')), findsNothing);
  });

  testWidgets('a job that never finishes gives the button back', (t) async {
    pdfJobLimit = const Duration(seconds: 1);
    await t.pumpWidget(_app());
    final never = Completer<void>();
    final first = runPdfGuarded(() => never.future, label: 'statement PDF');
    await t.pump(const Duration(seconds: 2));
    expect(await first, isFalse);
    await t.pump();
    // The plain PDF failure sentence (plan step 4, 21 Dec).
    expect(
        find.text('Could not build the PDF. It took too long: press the '
            'button again.'),
        findsOneWidget);
    // The next press is not told "already being prepared".
    var ran = false;
    final second = await runPdfGuarded(() async => ran = true);
    expect(second, isTrue);
    expect(ran, isTrue);
  });

  testWidgets('a late answer closes its own sheet, never the one on top',
      (t) async {
    final first = Completer<ShareOutcome>();
    final phone = _LateShare(first);
    fileHandOver = phone;
    await t.pumpWidget(_app());
    unawaited(showFileReady(
        bytes: _pdfBytes, name: 'first.pdf', mime: 'application/pdf'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('file-ready-share')));
    await t.pump();
    // A second file arrives while the phone's share screen is open.
    unawaited(showFileReady(
        bytes: _pdfBytes, name: 'second.pdf', mime: 'application/pdf'));
    await t.pumpAndSettle();
    first.complete(ShareOutcome.shared);
    await t.pumpAndSettle();
    expect(find.text('first.pdf'), findsNothing);
    expect(find.text('second.pdf'), findsOneWidget);
  });

  testWidgets('a browser that cannot share points to Save', (t) async {
    fake.shareAnswer = ShareOutcome.unsupported;
    await t.pumpWidget(_app());
    unawaited(showFileReady(
        bytes: _pdfBytes, name: 'ledger.csv', mime: 'text/csv'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('file-ready-share')));
    await t.pumpAndSettle();
    expect(find.textContaining('Tap Save instead'), findsOneWidget);
  });

  testWidgets('inside the console the sheet takes the console look',
      (t) async {
    fileReadyTheme = ThemeData(primaryColor: const Color(0xFF123456));
    await t.pumpWidget(_app());
    unawaited(showFileReady(
        bytes: _pdfBytes, name: 'x.pdf', mime: 'application/pdf'));
    await t.pumpAndSettle();
    final inSheet = t.element(find.text('Your file is ready'));
    expect(Theme.of(inSheet).primaryColor, const Color(0xFF123456));
  });

  test('on a phone a caller must not say the file was saved', () {
    fileHandOver = _FakeHandOver();
    expect(savesThroughSheet, isTrue);
    fileHandOver = _FakeHandOver(phone: false);
    expect(savesThroughSheet, isFalse);
  });
}
