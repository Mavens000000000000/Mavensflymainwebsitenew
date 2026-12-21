// Owner, 22 Dec 04:06 PKT: Journal Voucher amounts — foreign
// currency and the actual PKR both travel together. Type the PKR
// amount, choose the foreign currency (e.g. Riyal/SAR), write the
// rate of exchange (ROE): the Riyal amount shows by itself
// (PKR / ROE) and the actual PKR shows too. A statement in riyals
// comes out in riyals, in rupees in rupees — both right, currency,
// ROE and foreign amount saved with the entry.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_journal.dart';
import 'package:mavensfly/features/admin/admin_providers.dart'
    show AdminRepo, adminRepoProvider, finPermsProvider;

const _ubl = FinAccount(
    id: 'ubl_bank',
    name: 'UBL Bank',
    type: AccountType.asset,
    group: 'Cash & Bank',
    isCash: true,
    openingPkr: 200000,
    order: 3);
const _clearing = FinAccount(
    id: 'clearing',
    name: 'Journal Clearing',
    type: AccountType.equity,
    group: 'System');

FinAccount _a(String id) {
  final base = kDefaultAccounts[id]!;
  return FinAccount(
    id: id,
    name: base.name,
    type: base.type,
    group: base.group,
    parentId: base.parentId,
    isCash: base.isCash,
    order: base.order,
  );
}

final _accounts = <FinAccount>[
  _a(kCashId),
  _a(kBankId),
  _ubl,
  _a(kAccountsReceivableId),
  _a(kAgentsSubHeadId),
  _a(kCustomersSubHeadId),
  _a(kAccountsPayableId),
  _a(kVendorsSubHeadId),
  _a('sales_umrah'),
  _a('owner_capital'),
];

const _kashif = Party(
    id: 'party-kashif',
    name: 'kashif MTTL',
    type: 'vendor',
    code: 'VN-0003',
    openingPkr: 108570);
const _parties = [_kashif];

/// Dr kashif MTTL PKR 108,570 shown in SAR at ROE 77,
/// Cr UBL Bank PKR 108,570 rupees only.
List<FinTxn> _txns() => buildJournalTxns(
      lines: const [
        (
          accountId: kVendorsSubHeadId,
          partyId: 'party-kashif',
          debit: true,
          amount: 108570,
          showCurrency: 'SAR',
          showRate: 77,
        ),
        (
          accountId: 'ubl_bank',
          partyId: null,
          debit: false,
          amount: 108570,
          showCurrency: 'PKR',
          showRate: 1,
        ),
      ],
      clearingId: 'clearing',
      date: DateTime(2026, 12, 22),
      narration: 'Vendor payment — Umrah visas',
      refNo: 'JV-261222-001',
      approved: true,
      createdBy: 'owner@mavensflytravel.com',
      partyNames: const {'party-kashif': 'kashif MTTL'},
    );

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
  final icons = FontLoader('MaterialIcons')
    ..addFont(File(
            '${Platform.environment['HOME']}/workspace/.flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
        .readAsBytes()
        .then((b) => ByteData.view(b.buffer)));
  await icons.load();
  await load('Inter_w400', 'Inter-Regular.ttf');
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
  await load('Inter_w800', 'Inter-ExtraBold.ttf');
}

Future<void> _shot(WidgetTester t, String name) async {
  final boundary =
      t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory('../screenshots').createSync(recursive: true);
    File('../screenshots/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

class _FakeRepo extends AdminRepo {
  _FakeRepo() : super(null);
  @override
  Future<void> saveDoc(String collection, String? id,
      Map<String, dynamic> data,
      {String? logAs}) async {}
}

Widget _app(Widget child) => ProviderScope(
      overrides: [
        adminRepoProvider.overrideWithValue(_FakeRepo()),
        finPermsProvider.overrideWithValue(
            const FinanceUser(email: 'owner@mavensflytravel.com', admin: true)),
        finAccountsProvider.overrideWith((ref) => Stream.value(_accounts)),
        partiesProvider.overrideWith((ref) => Stream.value(_parties)),
        fxCurrenciesProvider.overrideWith((ref) async => const [
              FxCurrency('PKR', 'Pakistani Rupee', 'Rs', 0),
              FxCurrency('SAR', 'Saudi Riyal', 'SAR', 2),
              FxCurrency('USD', 'US Dollar', r'$', 2),
            ]),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, ThemeData.light()),
          home: Scaffold(body: child),
        ),
      ),
    );

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  group('PKR amount, foreign currency + ROE beside it', () {
    test('hand hisaab: PKR 108,570 / ROE 77 = SAR 1,410 exactly', () {
      // 77 x 1,410 = 108,570.
      expect(fxFromPkr(108570, 77), 1410);
      // PKR 250,000 at 77 = SAR 3,246.75 (receipt FX, same helper).
      expect(fxFromPkr(250000, 77), 3246.75);
      final txns = _txns();
      final vendor = txns.first;
      // Actual rupees untouched, entry balanced in PKR.
      expect(vendor.amountPkr, 108570);
      expect(txns.last.amountPkr, 108570);
      expect(accountLedgerBalance(_clearing, txns), 0);
      // Currency / ROE / foreign amount saved with the entry.
      expect(vendor.currency, 'SAR');
      expect(vendor.fxRate, 77);
      expect(vendor.amountFx, 1410);
      expect(vendor.description,
          contains('PKR 108,570 = SAR 1,410 at ROE 77.0'));
      // The bank line stayed rupees only.
      expect(txns.last.currency, 'PKR');
      expect(txns.last.amountFx, 0);
      // Vendor ledger settled in rupees.
      expect(partyBalance(_kashif, txns), 0);
    });

    test('statement reads in riyals and in rupees, both right', () {
      final vendor = _txns().first;
      // As finance_statement builds it: signed foreign amount on
      // the line, rupees on the same line.
      final line = StatementLine(
        date: vendor.date,
        voucherLabel: 'Journal Voucher',
        ref: vendor.refNo,
        details: vendor.description,
        debit: 0,
        credit: vendor.amountPkr,
        balance: 0,
        fx: -vendor.amountFx,
        fxBalance: 0,
        fxRate: vendor.fxRate,
      );
      final fx = FxStatement('SAR', 1410, [line]);
      // Opening SAR 1,410 billed, SAR 1,410 paid by this journal.
      expect(fx.paid, 1410);
      expect(fx.closing, 0);
      expect(fx.pkrOnly, 0);
      // Rupees side of the same line.
      expect(line.credit, 108570);
    });

    test('foreign shown without ROE does not balance/post', () {
      expect(
          journalBalanced(const [
            (
              accountId: kVendorsSubHeadId,
              partyId: 'party-kashif',
              debit: true,
              amount: 108570,
              showCurrency: 'SAR',
              showRate: 0,
            ),
            (
              accountId: 'ubl_bank',
              partyId: null,
              debit: false,
              amount: 108570,
              showCurrency: 'PKR',
              showRate: 1,
            ),
          ]),
          isFalse);
    });
  });

  testWidgets('screenshot: PKR line also shown in SAR at ROE 77',
      (t) async {
    await t.runAsync(_loadFonts);
    t.view.physicalSize = const Size(1400, 1150);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(const JournalEntryScreen()));
    await _settle(t);

    await t.enterText(
        find.widgetWithText(TextField, 'Narration / description *'),
        'Vendor payment — Umrah visas');
    Future<void> pick(int line, String name) async {
      await t.enterText(
          find.byKey(ValueKey('journal-account-field-$line')), name);
      await _settle(t);
      await t.tap(find.text(name).last);
      await _settle(t);
    }

    await pick(0, 'kashif MTTL');
    await pick(1, 'UBL Bank');
    for (final i in [0, 1]) {
      await t.enterText(
          find.descendant(
              of: find.byKey(ValueKey('journal-amount-$i')),
              matching: find.byType(TextField)),
          '108570');
    }
    await _settle(t);
    // Line 1: also show in SAR, ROE 77 typed by hand.
    await t.tap(find.byKey(const ValueKey('journal-show-cur-0')));
    await _settle(t);
    await t.tap(find.text('SAR').last);
    await _settle(t);
    await t.enterText(
        find.byKey(const ValueKey('journal-show-roe-0')), '77');
    await _settle(t);
    // PKR 108,570 / 77 = SAR 1,410, actual PKR beside it.
    expect(find.byKey(const ValueKey('journal-show-fx-0')), findsOneWidget);
    expect(find.textContaining('SAR 1,410'), findsWidgets);
    expect(find.textContaining('PKR 108,570 actual'), findsOneWidget);
    expect(find.text('BALANCED'), findsOneWidget);
    await _shot(t, '01-journal-pkr-sar-roe.png');
  });
}
