/// The real statement screen on a small ledger, and the papers its own
/// buttons hand over, read back as words.
///
///     setUpAll(loadPaper);
///     setUp(standInForTheBrowser);
///     tearDown(giveTheBrowserBack);
///     ...
///     await pumpStatement(t, zzDesk, [bill, payment]);
///     footer(t, 'CLOSING')            // 'Rs 7,700'
///     final words = await paper(t);   // the words of "Download statement"
///     closingOf(words!)               // 'Rs 7,700'
///     await sheet(t)                  // the rows of "Excel"
///
/// Made-up names only.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/core/utils/export/file_ready_sheet.dart';
import 'package:mavensfly/core/utils/export/pdf_branding.dart';
import 'package:mavensfly/core/utils/export/xlsx_read.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';

const zzDesk = Party(
    id: 'v1',
    name: 'ZZ Test Desk',
    type: 'vendor',
    phone: '0300 0000001',
    email: 'desk@example.test');

/// The daily rate the server would answer: rupees for one riyal.
class BenchFx extends FxApi {
  const BenchFx({this.sar = '77'});
  final String sar;
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      currency == 'SAR' && sar.isNotEmpty
          ? FxStamp(currency: currency, rate: sar, source: 'daily')
          : FxStamp(currency: currency, missing: true);
}

class _Files extends FileHandOver {
  final got = <String, Uint8List>{};
  @override
  bool get needsFreshTap => false;
  @override
  bool get isHomeScreenApp => false;
  @override
  Future<void> download(Uint8List bytes, String name, String mime) async =>
      got[name] = bytes;
}

late _Files _files;

/// The fonts, the logo and the settings every document waits for, loaded
/// once in real time: what a widget test loads belongs to its own clock and
/// never answers the next test of the file.
Future<void> loadPaper() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await mfDocTheme();
  await mfLogoImage();
  await mfDocSettings();
}

/// A browser that keeps every downloaded file for the test.
void standInForTheBrowser() => fileHandOver = _files = _Files();
void giveTheBrowserBack() => fileHandOver = const FileHandOver();

/// A bill of the vendor: `pkr` rupees, and `sar` riyals when it was
/// recorded in them.
FinTxn zzBill(String ref, DateTime date, num pkr,
        {num sar = 0,
        double rate = 77,
        String dept = 'hotels',
        String description = '',
        bool voided = false}) =>
    FinTxn(
        id: 'id-$ref',
        voucher: VoucherType.bill,
        date: date,
        debitAccountId: cosAccountFor(dept),
        creditAccountId: kAccountsPayableId,
        amountPkr: pkr,
        partyId: zzDesk.id,
        dept: dept,
        refNo: ref,
        description: description.isEmpty ? 'Rooms $ref' : description,
        currency: sar > 0 ? 'SAR' : 'PKR',
        fxRate: sar > 0 ? rate : 1,
        amountFx: sar,
        voided: voided);

/// A payment to the vendor, in rupees or (with `sar`) in riyals.
FinTxn zzPay(String ref, DateTime date, num pkr,
        {num sar = 0,
        double rate = 77,
        String? dept,
        String description = ''}) =>
    FinTxn(
        id: 'id-$ref',
        voucher: VoucherType.payment,
        date: date,
        debitAccountId: kAccountsPayableId,
        creditAccountId: kBankId,
        amountPkr: pkr,
        partyId: zzDesk.id,
        dept: dept,
        refNo: ref,
        description: description.isEmpty ? 'Paid $ref' : description,
        currency: sar > 0 ? 'SAR' : 'PKR',
        fxRate: sar > 0 ? rate : 1,
        amountFx: sar);

Future<void> pumpStatement(
  WidgetTester t,
  Party party,
  List<FinTxn> txns, {
  List<InvoiceDoc> invoices = const [],
  FxApi fx = const BenchFx(),
  double width = 1500,
}) async {
  t.view.physicalSize = Size(width, 1100);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(const StaffMember(
          email: 'ceo@example.test',
          name: 'Sample CEO',
          department: Department.superAdmin))),
      finPermsProvider.overrideWithValue(
          const FinanceUser(email: 'ceo@example.test', admin: true)),
      finTxnsProvider.overrideWith((ref) => Stream.value(txns)),
      finAccountsProvider.overrideWith((ref) => Stream.value(const [])),
      partiesProvider.overrideWith((ref) => Stream.value([party])),
      invoicesProvider.overrideWith((ref) => Stream.value(invoices)),
      docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
      fxApiProvider.overrideWithValue(fx),
      fxCurrenciesProvider.overrideWith((ref) async => const [
            FxCurrency('PKR', 'Pakistani Rupee', 'Rs', 0),
            FxCurrency('SAR', 'Saudi Riyal', 'SAR', 2),
            FxCurrency('GBP', 'Pound Sterling', 'GBP', 2),
          ]),
    ],
    child: MaterialApp(
        navigatorKey: rootNavigatorKey,
        scaffoldMessengerKey: rootMessengerKey,
        home: Scaffold(body: StatementBody(fixedParty: party))),
  ));
  await t.pumpAndSettle();
}

/// One figure of the footer under the table: 'OPENING', 'CLOSING', …
String footer(WidgetTester t, String label) {
  final column = find
      .ancestor(of: find.text(label), matching: find.byType(Column))
      .first;
  return t
          .widgetList<Text>(
              find.descendant(of: column, matching: find.byType(Text)))
          .last
          .data ??
      '';
}

/// 'All time', 'This month', 'Previous month', …
Future<void> choosePeriod(WidgetTester t, String words) async {
  await t.tap(find.byWidgetPredicate((w) =>
      w is DropdownButtonFormField<String> &&
      '${w.key}'.contains('statement-preset')));
  await t.pumpAndSettle();
  await t.tap(find.text(words).last);
  await t.pumpAndSettle();
}

/// A period of its own, typed into the From and To boxes.
Future<void> chooseDates(WidgetTester t, DateTime from, DateTime to) async {
  for (final (box, day) in [('from', from), ('to', to)]) {
    await t.tap(find.byKey(ValueKey('statement-$box')));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.edit_outlined).last);
    await t.pumpAndSettle();
    await t.enterText(
        find.descendant(
            of: find.byType(Dialog), matching: find.byType(TextField)),
        '${day.month}/${day.day}/${day.year}');
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
  }
  await t.tap(find.byKey(const ValueKey('statement-apply')));
  await t.pumpAndSettle();
}

final _printIn = find.byKey(const ValueKey('statement-print-currency'));

/// What "Print in" offers, as it reads; empty when the choice is not
/// on the screen at all.
List<String> printChoices(WidgetTester t) => _printIn.evaluate().isEmpty
    ? const []
    : [
        for (final i in t
            .widget<DropdownButton<String>>(find.descendant(
                of: _printIn, matching: find.byType(DropdownButton<String>)))
            .items!)
          (i.child as Text).data ?? '',
      ];

/// What "Print in" stands on.
String printChoice(WidgetTester t) {
  final b = t.widget<DropdownButton<String>>(find.descendant(
      of: _printIn, matching: find.byType(DropdownButton<String>)));
  return (b.items!.firstWhere((i) => i.value == b.value).child as Text).data!;
}

Future<void> choosePrint(WidgetTester t, String words) async {
  await t.tap(_printIn);
  await t.pumpAndSettle();
  await t.tap(find.text(words).last);
  await t.pumpAndSettle();
}

Future<Uint8List> _press(WidgetTester t, String button) async {
  _files.got.clear();
  await t.tap(find.text(button));
  // Fonts and the logo are read from disk, outside the test's own clock.
  for (var i = 0; i < 400 && _files.got.isEmpty; i++) {
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)));
    await t.pump(const Duration(milliseconds: 20));
  }
  await t.pumpAndSettle();
  expect(_files.got, hasLength(1), reason: '$button hands over one file');
  return _files.got.values.single;
}

/// Presses [button] and answers the one file it hands over.
Future<Uint8List> handedOver(WidgetTester t, String button) =>
    _press(t, button);

/// The name of that file. What it says of the paper can be read everywhere;
/// its words ([pdfWords]) only where pdftotext is installed.
String get handedOverName => _files.got.keys.single;

/// The words of a PDF on one line, or null where pdftotext is not
/// installed: read across the page (the figures under their headings),
/// then as it was written (the sentences whole). The paper's own number is
/// drawn at random, so it is left out: a test that looks for a rate must
/// not find it there.
String? pdfWords(Uint8List bytes) {
  final f = File('${Directory.systemTemp.createTempSync('mf-stmt').path}/s.pdf')
    ..writeAsBytesSync(bytes);
  try {
    final read = [
      for (final how in ['-layout', '-raw'])
        Process.runSync('pdftotext', [how, f.path, '-']),
    ];
    return read.every((r) => r.exitCode == 0)
        ? read
            .map((r) => '${r.stdout}'
                .replaceAll(RegExp(r'MF-STM-[\d-]+'), 'MF-STM')
                .replaceAll(RegExp(r'\s+'), ' '))
            .join(' ¶ ')
        : null;
  } catch (_) {
    return null;
  } finally {
    f.parent.deleteSync(recursive: true);
  }
}

/// Presses "Download statement" and reads the paper.
Future<String?> paper(WidgetTester t) async =>
    pdfWords(await _press(t, 'Download statement'));

/// The words of the paper that [button] of a window hands over.
Future<String?> paperOf(WidgetTester t, String button) async =>
    pdfWords(await _press(t, button));

/// The strip of four figures on a paper: opening, billed, paid, closing.
List<String> figuresOf(String words) {
  final m = RegExp(r'OPENING (?:BILLED|INVOICED) (?:PAID|RECEIVED) CLOSING '
          r'(\S+ \S+) (\S+ \S+) (\S+ \S+) (\S+ \S+)')
      .firstMatch(words);
  return [for (var i = 1; i <= 4; i++) m?[i] ?? '?'];
}

/// The closing balance as the foot of a paper says it, which must be the
/// figure of the strip.
String closingOf(String words) {
  final foot = RegExp(r'Closing balance payable (?:to|by) .*?: (\S+ \S+)')
          .firstMatch(words)?[1] ??
      '?';
  expect(figuresOf(words).last, foot);
  return foot;
}

/// Presses "Excel" and reads the sheet, row by row.
Future<List<List<String>>> sheet(WidgetTester t) async =>
    readXlsxRows(await _press(t, 'Excel'));
