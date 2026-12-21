// Owner, 22 Dec 03:06 PKT, apni screen par: Vouchers > New Voucher >
// Journal (general entry) mein phir wahi sub-heads show ho rahe thay,
// Gill Travel search mein nahi aa raha tha JV lagane ke liye. Wajah:
// Journal Entry screen ka open search alag tha, New Voucher wala
// journal purana chart-only dialog kholta tha. Ab dono ek hi open
// journal system kholte hain.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show showVoucherDialog;
import 'package:mavensfly/features/admin/admin_journal.dart';
import 'package:mavensfly/features/admin/admin_providers.dart'
    show finPermsProvider;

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
  const FinAccount(
      id: 'ubl_bank',
      name: 'UBL Bank',
      type: AccountType.asset,
      group: 'Cash & Bank',
      isCash: true,
      order: 3),
  _a(kAccountsReceivableId),
  _a(kAgentsSubHeadId),
  _a(kCustomersSubHeadId),
  _a(kAccountsPayableId),
  _a(kVendorsSubHeadId),
  _a('rent'),
  const FinAccount(
      id: 'loss_adjustment',
      name: 'Loss on Adjustment',
      type: AccountType.expense,
      group: 'Operating Expenses',
      order: 15),
];

const _parties = [
  Party(
      id: 'party-gill',
      name: 'Gill Travel',
      type: 'agent',
      code: 'AG-0007',
      phone: '0300 1234567'),
  Party(id: 'party-kashif', name: 'kashif MTTL', type: 'vendor'),
  Party(id: 'party-customer', name: 'Adeeba Shahzad', type: 'customer'),
];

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
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  testWidgets(
      'New Voucher > Journal opens the open general entry: '
      'Gill Travel search se milta hai', (t) async {
    await t.runAsync(_loadFonts);
    t.view.physicalSize = const Size(1440, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [
        finPermsProvider.overrideWithValue(const FinanceUser(
            email: 'owner@mavensflytravel.com', admin: true)),
        finAccountsProvider.overrideWith((ref) => Stream.value(_accounts)),
        partiesProvider.overrideWith((ref) => Stream.value(_parties)),
        fxCurrenciesProvider
            .overrideWith((ref) async => const <FxCurrency>[]),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, ThemeData.light()),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  key: const ValueKey('open-journal'),
                  onPressed: () =>
                      showVoucherDialog(context, VoucherType.journal),
                  child: const Text('New Voucher > Journal'),
                ),
              ),
            ),
          ),
        ),
      ),
    ));
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('open-journal')));
    await _settle(t);

    // Wahi open journal system, purana sub-head dialog nahi.
    expect(find.byType(JournalEntryScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-debit-account')), findsNothing);

    // Owner flow: Gill Travel search karke select.
    await t.enterText(
        find.byKey(const ValueKey('journal-account-field-0')), 'Gill');
    await _settle(t);
    expect(find.text('Gill Travel'), findsWidgets);
    await t.tap(find.text('Gill Travel').last);
    await _settle(t);
    final field = t.widget<TextField>(
        find.byKey(const ValueKey('journal-account-field-0')));
    expect(field.controller!.text, 'Gill Travel');

    // Browse popup card mein bhi saare accounts: vendor + bank.
    await t.tap(find.byKey(const ValueKey('journal-browse-1')));
    await _settle(t);
    await t.enterText(find.byKey(const ValueKey('picker-search')), 'kashif');
    await _settle(t);
    expect(find.text('kashif MTTL'), findsWidgets);
    await t.tap(find.text('kashif MTTL').last);
    await _settle(t);

    final boundary = t.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('shot')));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = Directory('../screenshots')..createSync(recursive: true);
      File('${dir.path}/01-general-entry-gill-travel.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }, timeout: const Timeout(Duration(minutes: 3)));
}
