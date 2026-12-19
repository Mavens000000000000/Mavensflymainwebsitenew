import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/widgets/profit_gate.dart';

/// Pictures of the ledger calculation fixes for the owner (made-up
/// agents and amounts). Run:
///   `OUT=dir flutter test --no-pub tool/shots/calc_ledger_shot_test.dart`
final _out = Platform.environment['OUT'] ?? 'build/shots';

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

const _ceo = StaffMember(
  email: 'ceo.desk@example.test',
  name: 'Made-up CEO',
  department: Department.superAdmin,
  enabled: true,
);

final _chart = [
  for (final e in kDefaultAccounts.entries)
    FinAccount.fromMap(e.key, e.value.toMap()),
];

FinTxn _t(String id, VoucherType v, String dr, String cr, num pkr,
        DateTime at, {String? party, String ref = ''}) =>
    FinTxn(
        id: id,
        voucher: v,
        date: at,
        debitAccountId: dr,
        creditAccountId: cr,
        amountPkr: pkr,
        partyId: party,
        refNo: ref.isEmpty ? id : ref);

/// This month's made-up books: foreign sales with paisa (SAR x ROE), a
/// receipt, a hotel cost, a vendor payment, salaries and an exchange
/// gain on a vendor paid at a better rate.
List<FinTxn> _books() {
  final now = DateTime.now();
  DateTime d(int hour) => DateTime(now.year, now.month, now.day, hour);
  return [
    _t('1', VoucherType.sale, 'ar_agents', 'sales_umrah', 24958.35, d(9),
        party: 'AG1', ref: 'MF-INV-20261218-0101'),
    _t('2', VoucherType.sale, 'ar_agents', 'sales_tours', 96140.8, d(10),
        party: 'AG1', ref: 'MF-INV-20261218-0102'),
    _t('3', VoucherType.sale, 'ar_customers', 'sales_visas', 5763.45, d(11),
        party: 'CU1', ref: 'MF-INV-20261218-0103'),
    _t('4', VoucherType.receipt, 'bank', 'ar_agents', 60000, d(12),
        party: 'AG1', ref: 'MF-RCP-20261218-0101'),
    _t('5', VoucherType.bill, 'cos_umrah', 'ap_vendors', 74850.25, d(13),
        party: 'V1', ref: 'MF-INV-20261218-0102-COST-1'),
    _t('6', VoucherType.payment, 'ap_vendors', 'bank', 40000, d(14),
        party: 'V1', ref: 'MF-VPV-20261218-0001'),
    _t('7', VoucherType.journal, 'ap_vendors', kFxGainId, 1440.6, d(14),
        party: 'V1', ref: 'FXD-MF-VPV-20261218-0001-1'),
    _t('8', VoucherType.expense, 'salaries', 'bank', 18500, d(15),
        ref: 'MF-VCH-20261218-0001'),
  ];
}

final _frame = GlobalKey();

Future<void> _open(WidgetTester t) async {
  const size = Size(1280, 1100);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      finPermsProvider.overrideWithValue(
          const FinanceUser(email: 'ceo.desk@example.test', admin: true)),
      finAccountsProvider.overrideWith((ref) => Stream.value(_chart)),
      finTxnsProvider.overrideWith((ref) => Stream.value(_books())),
      partiesProvider.overrideWith((ref) => Stream.value(const [
            Party(id: 'AG1', name: 'Zamzam Travels', type: 'agent'),
            Party(id: 'CU1', name: 'Bilal Hussain', type: 'customer'),
            Party(id: 'V1', name: 'Hijaz Hotels', type: 'vendor'),
          ])),
      profitReportsVisibleProvider.overrideWithValue(true),
      profitVisibleProvider.overrideWithValue(false),
    ],
    child: RepaintBoundary(
      key: _frame,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(cc, AppTheme.console),
        home: const Scaffold(body: FinanceReportsScreen()),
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
    final image = await b.toImage(pixelRatio: 1.5);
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

  testWidgets('1 a balanced trial balance with paisa amounts', (t) async {
    await _open(t);
    await t.tap(find.text('Trial Balance'));
    await t.pumpAndSettle();
    expect(find.textContaining('IN BALANCE'), findsOneWidget);
    expect(find.textContaining('OUT OF BALANCE'), findsNothing);
    await _shoot(t, 'calc-led-1-trial-balance');
  });

  testWidgets('2 the P&L with Gross Profit above Other Income', (t) async {
    await _open(t);
    await t.tap(find.text('Profit & Loss'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('Gross Profit')).dy,
        lessThan(t.getTopLeft(find.text('OTHER INCOME')).dy));
    // The sales-only line says so; "income" alone means all income.
    expect(find.text('Total sales income'), findsOneWidget);
    expect(find.text('Total Income'), findsNothing);
    await _shoot(t, 'calc-led-2-pnl');
  });
}
