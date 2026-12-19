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
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/voucher_party.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';

/// Pictures of the Journal voucher naming the travel agent, for the
/// owner (made-up agents, customers and amounts). Run:
///   `OUT=dir flutter test --no-pub tool/shots/voucher_party_shot_test.dart`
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

const _staff = StaffMember(
  email: 'accounts.desk@example.test',
  name: 'Nida Akram',
  department: Department.superAdmin,
  enabled: true,
);

final _accounts = [
  for (final e in kDefaultAccounts.entries)
    FinAccount.fromMap(e.key, e.value.toMap()),
];

const _agent = Party(
    id: 'ag1',
    name: 'Crescent Test Travels',
    type: 'agent',
    code: 'AG-0012',
    phone: '0300 0000012');
const _parties = [
  _agent,
  Party(
      id: 'ag2',
      name: 'Blue Lagoon Test Tours',
      type: 'agent',
      code: 'AG-0015',
      phone: '0321 0000015'),
  Party(
      id: 'ag3',
      name: 'Minar Test Holidays',
      type: 'agent',
      code: 'AG-0021',
      phone: '0333 0000021'),
  Party(
      id: 'cu1',
      name: 'Bilal Ahmed',
      code: 'CU-0044',
      accountId: 'ar_customers'),
  Party(id: 've1', name: 'Test Hotel Makkah', type: 'vendor', code: 'VN-0003'),
];

final _frame = GlobalKey();

Widget _app(Widget home) => RepaintBoundary(
      key: _frame,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(cc, AppTheme.console),
        home: home,
      ),
    );

Future<void> _size(WidgetTester t, Size size) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
}

Future<void> _openJournal(WidgetTester t) async {
  await _size(t, const Size(1100, 1250));
  await t.pumpWidget(ProviderScope(
    overrides: [
      finAccountsProvider.overrideWith((ref) => Stream.value(_accounts)),
      partiesProvider.overrideWith((ref) => Stream.value(_parties)),
    ],
    child: _app(Scaffold(
      // The launcher is invisible so the picture shows only the dialog.
      body: Builder(
        builder: (context) => Opacity(
          opacity: 0,
          child: TextButton(
            onPressed: () => showVoucherDialog(context, VoucherType.journal),
            child: const Text('open'),
          ),
        ),
      ),
    )),
  ));
  await GoogleFonts.pendingFonts();
  await t.pump();
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

Future<void> _pick(WidgetTester t, String field, String id) async {
  await t.tap(find.byKey(ValueKey(field)));
  await t.pumpAndSettle();
  await t.enterText(find.byType(TextField).last, id);
  await t.pumpAndSettle();
  await t.tap(find.byKey(ValueKey('account-option-$id')));
  await t.pumpAndSettle();
}

Future<void> _form(WidgetTester t) async {
  await _pick(t, 'voucher-debit-account', 'ar_agents');
  await _pick(t, 'voucher-credit-account', 'cash');
  await t.enterText(
      find.widgetWithText(TextField, 'Amount (PKR) *'), '25000');
  await t.enterText(
      find.widgetWithText(TextField, 'Description / narration'),
      'Overpayment returned to the agent');
  await t.pumpAndSettle();
}

Finder get _party => find.descendant(
    of: find.byKey(const ValueKey('voucher-journal-party')),
    matching: find.byType(TextField));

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

  testWidgets('1 the journal asks which travel agent', (t) async {
    await _openJournal(t);
    await _form(t);
    await t.tap(_party);
    await t.pumpAndSettle();
    await t.enterText(_party, 'cres');
    await t.pumpAndSettle();
    await t.tap(find.text('AG-0012 · Crescent Test Travels').last);
    await t.pumpAndSettle();
    expect(
        find.text('Will be posted to the account of Crescent Test Travels, under '
            'Receivable - Travel Agents.'),
        findsOneWidget);
    await _shoot(t, 'voucher-1-journal-agent-picker');
  });

  testWidgets('2 no agent chosen: refused', (t) async {
    await _openJournal(t);
    await _form(t);
    await t.tap(find.byKey(const ValueKey('voucher-save')));
    await t.pumpAndSettle();
    expect(
        find.text('Choose the travel agent or customer this entry is for.'),
        findsOneWidget);
    await _shoot(t, 'voucher-2-journal-refused');
  });

  testWidgets('3 the agent statement shows the journal', (t) async {
    // The sale, the receipt and the journal as they are posted: the
    // journal exactly as the voucher's plan posts it.
    final plan = planJournalVoucher(
        debitId: 'ar_agents',
        creditId: 'cash',
        partyId: _agent.id,
        parties: _parties,
        accounts: _accounts);
    final txns = [
      FinTxn(
          id: 's1',
          voucher: VoucherType.sale,
          date: DateTime(2026, 12, 2),
          debitAccountId: 'ar_agents',
          creditAccountId: 'sales_umrah',
          amountPkr: 480000,
          partyId: _agent.id,
          refNo: 'MF-INV-261202-0031',
          description: 'Umrah group, 12 travellers'),
      FinTxn(
          id: 'r1',
          voucher: VoucherType.receipt,
          date: DateTime(2026, 12, 9),
          debitAccountId: 'bank',
          creditAccountId: 'ar_agents',
          amountPkr: 505000,
          partyId: _agent.id,
          refNo: 'MF-RCP-261209-0007',
          description: 'via Bank Transfer'),
      FinTxn(
          id: 'j1',
          voucher: VoucherType.journal,
          date: DateTime(2026, 12, 18),
          debitAccountId: plan.debit,
          creditAccountId: plan.credit,
          amountPkr: 25000,
          partyId: plan.partyId,
          refNo: 'MF-VCH-261218-0003',
          description: 'Overpayment returned to the agent'),
    ];
    await _size(t, const Size(1440, 1100));
    await t.pumpWidget(ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(_staff)),
        finTxnsProvider.overrideWith((ref) => Stream.value(txns)),
        partiesProvider.overrideWith((ref) => Stream.value(_parties)),
        invoicesProvider
            .overrideWith((ref) => Stream.value(const <InvoiceDoc>[])),
        docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
      ],
      child: _app(const Scaffold(body: PartyStatementsScreen(type: 'agent'))),
    ));
    await GoogleFonts.pendingFonts();
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('statement-party')));
    await t.pumpAndSettle();
    await t.tap(find.text('Crescent Test Travels').last);
    await t.pumpAndSettle();
    expect(find.textContaining('MF-VCH-261218-0003'), findsWidgets);
    // The footer keeps the journal apart (review F2): one invoice of
    // 480,000, 25,000 paid back to the agent, 505,000 received.
    expect(find.text('ADJUSTMENTS'), findsOneWidget);
    expect(find.text('Rs 480,000'), findsWidgets);
    expect(find.text('Rs 25,000'), findsWidgets);
    await _shoot(t, 'voucher-3-agent-statement');
  });

  testWidgets('4 a vendor paid by journal: the note under the picker',
      (t) async {
    await _openJournal(t);
    await _pick(t, 'voucher-debit-account', 'ap_vendors');
    await _pick(t, 'voucher-credit-account', 'bank');
    await t.enterText(
        find.widgetWithText(TextField, 'Amount (PKR) *'), '90000');
    await t.tap(_party);
    await t.pumpAndSettle();
    await t.enterText(_party, 'makkah');
    await t.pumpAndSettle();
    await t.tap(find.text('VN-0003 · Test Hotel Makkah').last);
    await t.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('voucher-journal-settlement-note')),
        findsOneWidget);
    await _shoot(t, 'voucher-4-journal-vendor-note');
  });

  testWidgets('5 both accounts belong to parties: the route', (t) async {
    await _openJournal(t);
    await _pick(t, 'voucher-debit-account', 'ap_vendors');
    await _pick(t, 'voucher-credit-account', 'ar_agents');
    expect(find.byKey(const ValueKey('voucher-journal-both')), findsOneWidget);
    await _shoot(t, 'voucher-5-journal-both-parties');
  });
}
