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
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

/// Pictures of the Vouchers screen for the owner: the register on a desk
/// and on a phone, the Voucher window, the More menu, and Edit of a
/// pending and of a posted voucher. Made-up agents, vendors, staff and
/// amounts. Run:
///   `OUT=dir flutter test --no-pub tool/shots/vouchers_shot_test.dart`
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

const _staff = StaffMember(
  email: 'accounts.desk@example.test',
  name: 'Nida Akram',
  department: Department.accounts,
);

final _accounts = [
  for (final e in kDefaultAccounts.entries)
    FinAccount.fromMap(e.key, e.value.toMap()),
];

const _parties = [
  Party(
      id: 'ag1',
      name: 'Crescent Test Travels',
      type: 'agent',
      code: 'AG-0012',
      phone: '0300 0000012'),
  Party(
      id: 'cu1',
      name: 'Bilal Ahmed',
      code: 'CU-0044',
      accountId: 'ar_customers'),
  Party(id: 've1', name: 'Test Hotel Makkah', type: 'vendor', code: 'VN-0003'),
  Party(id: 've2', name: 'Skyline Test Airways', type: 'vendor', code: 'VN-0007'),
];

FinTxn _t(String id, VoucherType v, String dr, String cr, num pkr,
        {required String ref,
        required DateTime at,
        String? party,
        String description = '',
        String? dept,
        bool approved = true,
        bool voided = false,
        String currency = 'PKR',
        double fxRate = 1,
        num amountFx = 0,
        String attachment = '',
        String? invoiceId}) =>
    FinTxn(
      id: id,
      voucher: v,
      date: at,
      debitAccountId: dr,
      creditAccountId: cr,
      amountPkr: pkr,
      partyId: party,
      dept: dept,
      description: description,
      refNo: ref,
      approved: approved,
      voided: voided,
      currency: currency,
      fxRate: fxRate,
      amountFx: amountFx,
      attachmentName: attachment,
      invoiceId: invoiceId,
      createdBy: _staff.email,
      createdAt: at.add(const Duration(minutes: 20)),
    );

final _pending = _t('p1', VoucherType.payment, 'ap_vendors', 'bank', 250000,
    ref: 'MF-VCH-261219-41520',
    at: DateTime(2026, 12, 19, 11),
    party: 've1',
    dept: 'hotels',
    description: 'Deposit for 12 rooms, 2 to 9 Feb · via Bank Transfer · '
        'Ref: IBFT-77812',
    approved: false);

final _receipt = _t('r1', VoucherType.receipt, 'bank', 'ar_agents', 505000,
    ref: 'MF-VCH-261218-36011',
    at: DateTime(2026, 12, 18, 15),
    party: 'ag1',
    description: 'Balance for the January Umrah group · via Bank Transfer · '
        'Ref: MZN-55120',
    attachment: 'bank-slip-18-dec.jpg');

final _bill = _t('b1', VoucherType.bill, 'cos_hotels', 'ap_vendors', 372500,
    ref: 'MF-VCH-261217-29940',
    at: DateTime(2026, 12, 17, 10),
    party: 've1',
    dept: 'hotels',
    description: '5 nights, 10 rooms · Ref: HB-2231',
    currency: 'SAR',
    fxRate: 74.5,
    amountFx: 5000);

final _txns = [
  _pending,
  _receipt,
  _bill,
  _t('e1', VoucherType.expense, 'rent', 'cash', 85000,
      ref: 'MF-VCH-261216-12002',
      at: DateTime(2026, 12, 16, 9),
      description: 'Office rent for December · via Cash'),
  _t('s1', VoucherType.sale, 'ar_agents', 'sales_umrah', 480000,
      ref: 'MF-INV-261215-0031',
      at: DateTime(2026, 12, 15, 12),
      party: 'ag1',
      dept: 'umrah',
      invoiceId: 'inv31',
      description: 'AUTO · Umrah group, 12 travellers'),
  _t('t1', VoucherType.transfer, 'bank', 'cash', 150000,
      ref: 'MF-VCH-261214-50310',
      at: DateTime(2026, 12, 14, 17),
      description: 'Cash deposited at the bank'),
  _t('x1', VoucherType.payment, 'ap_vendors', 'cash', 64000,
      ref: 'MF-VCH-261213-44871',
      at: DateTime(2026, 12, 13, 13),
      party: 've2',
      dept: 'ticketing',
      description: 'Posted twice by mistake · via Cash',
      voided: true),
  _t('j1', VoucherType.journal, 'ar_agents', 'cash', 25000,
      ref: 'MF-VCH-261212-08155',
      at: DateTime(2026, 12, 12, 16),
      party: 'ag1',
      description: 'Overpayment returned to the agent'),
];

final _frame = GlobalKey();

Future<void> _size(WidgetTester t, Size size) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
}

Future<void> _register(WidgetTester t, Size size) async {
  await _size(t, size);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_staff)),
      staffListProvider.overrideWith((ref) => Stream.value(const [_staff])),
      finPermsProvider.overrideWithValue(
          const FinanceUser(email: 'accounts.desk@example.test', admin: true)),
      finAccountsProvider.overrideWith((ref) => Stream.value(_accounts)),
      finTxnsProvider.overrideWith((ref) => Stream.value(_txns)),
      partiesProvider.overrideWith((ref) => Stream.value(_parties)),
      invoicesProvider.overrideWith((ref) => Stream.value(const [
            InvoiceDoc(
                id: 'inv31',
                number: 'MF-INV-261215-0031',
                customerName: 'Crescent Test Travels',
                phone: '0300 0000012',
                dept: 'umrah',
                items: []),
          ])),
      fxCurrenciesProvider.overrideWith((ref) async => const <FxCurrency>[]),
    ],
    child: RepaintBoundary(
      key: _frame,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(cc, AppTheme.console),
        home: const Scaffold(body: VouchersScreen()),
      ),
    ),
  ));
  await GoogleFonts.pendingFonts();
  await t.pumpAndSettle();
}

Future<void> _shoot(WidgetTester t, String name) async {
  await t.pumpAndSettle();
  final b =
      _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await b.toImage(pixelRatio: 1.5);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory(_out).createSync(recursive: true);
    File('$_out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

const _desk = Size(1440, 900);
const _phone = Size(390, 844);

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await _fonts();
  });

  testWidgets('1 the register on a desk: View and More on every row',
      (t) async {
    await _register(t, _desk);
    expect(find.byKey(const ValueKey('voucher-view-p1')), findsOneWidget);
    await _shoot(t, 'vouchers-1-register-desktop');
  });

  testWidgets('2 the register on a phone: View, Share and More', (t) async {
    await _register(t, _phone);
    expect(find.byKey(const ValueKey('voucher-share-p1')), findsOneWidget);
    await _shoot(t, 'vouchers-2-register-phone');
  });

  testWidgets('3 the Voucher window on a phone', (t) async {
    await _register(t, _phone);
    await t.tap(find.byKey(const ValueKey('voucher-view-r1')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('voucher-window')), findsOneWidget);
    await _shoot(t, 'vouchers-3-window-phone');
  });

  testWidgets('4 the More menu', (t) async {
    await _register(t, _phone);
    await t.tap(find.byKey(const ValueKey('voucher-more-p1')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('voucher-menu-approve')), findsOneWidget);
    await _shoot(t, 'vouchers-4-more-menu');
  });

  testWidgets('5 Edit of a pending voucher: the same form, filled in',
      (t) async {
    await _register(t, _phone);
    await t.tap(find.byKey(const ValueKey('voucher-view-p1')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('voucher-window-edit')));
    await t.pumpAndSettle();
    expect(find.text('Edit Vendor Payment'), findsOneWidget);
    await _shoot(t, 'vouchers-5-edit-pending');
  });

  testWidgets('6 Edit of a posted voucher: narration in place, money by '
      'a corrected copy', (t) async {
    await _register(t, _phone);
    await t.tap(find.byKey(const ValueKey('voucher-view-r1')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('voucher-window-edit')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('voucher-edit-correct')), findsOneWidget);
    await _shoot(t, 'vouchers-6-edit-posted');
  });
}
