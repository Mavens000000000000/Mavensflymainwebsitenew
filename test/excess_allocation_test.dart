// Owner, 20 Dec: payment received from Posting Center (bank + agent)
// moved the ledger/statement but the invoice stayed unpaid — nothing
// allocated it. Excess Amount on the invoice shows ONLY that agent
// account's unallocated receipts/vouchers and allocates them, partial
// or full, never twice, until remaining is zero.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_allocation.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/excess_allocation_dialog.dart';

import 'support/test_output.dart';

const _gill = Party(id: 'gill', name: 'Gill Travel', type: 'agent', code: 'AG-0001');
const _other = Party(id: 'other', name: 'Al Noor Travels', type: 'agent', code: 'AG-0002');

FinTxn _receipt(String id, String partyId, num amount,
        {String ref = '',
        List<({String invoiceNumber, num amountPkr})> alloc = const []}) =>
    FinTxn(
      id: id,
      voucher: VoucherType.receipt,
      date: DateTime(2026, 12, 19),
      debitAccountId: 'bank_ubl',
      creditAccountId: 'accounts_receivable',
      amountPkr: amount,
      partyId: partyId,
      refNo: ref,
      description: 'Payment received into UBL Bank',
      invoiceAllocations: alloc,
    );

final _txns = [
  // Gill excess: 500,000 received, 100,000 already allocated.
  _receipt('t1', 'gill', 500000,
      ref: 'JV-100', alloc: [(invoiceNumber: 'MF-INV-1', amountPkr: 100000)]),
  // Gill second excess.
  _receipt('t2', 'gill', 10000, ref: 'JV-101'),
  // Fully allocated: must not show.
  _receipt('t3', 'gill', 50000,
      ref: 'JV-102', alloc: [(invoiceNumber: 'MF-INV-2', amountPkr: 50000)]),
  // Numbered invoice receipt: allocated by construction, must not show.
  _receipt('t4', 'gill', 250000, ref: 'RCP-261219-112439'),
  // Another agent's excess: must never show on Gill's invoice.
  _receipt('t5', 'other', 900000, ref: 'JV-200'),
];

const _invoice = InvoiceDoc(
  id: 'inv1',
  number: 'MF-INV-261219-112439',
  partyType: 'b2b',
  agentId: 'gill',
  customerName: 'Gill Travel',
  phone: '0300 1234567',
  dept: 'accounts',
  items: [InvoiceItem(title: 'Umrah package', unitPkr: 656040)],
  paidPkr: 250000,
  status: 'partial',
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
  await load('Inter_w400', 'Inter-Regular.ttf');
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
  await loadMaterialIconsFont();
}

void main() {
  test('only this agent unallocated, allocated hidden, hand math', () {
    final sources = excessSources(_gill, _txns);
    expect([for (final s in sources) s.txn.id], ['t1', 't2']);
    expect(sources.first.remainingPkr, 400000); // 500,000 - 100,000
    expect(excessTotalPkr(_gill, _txns), 410000);
    expect(partyForInvoice(_invoice, const [_gill, _other])?.id, 'gill');
    // Invoice: 656,040 - 250,000 paid = 406,040 remaining.
    expect(_invoice.balancePkr, 406040);
    // Allocate 400,000: paid 650,000, partial, 6,040 left.
    expect(statusAfterAllocation(_invoice, 400000), 'partial');
    expect(
        allocationError(
            source: sources.first, invoice: _invoice, amountPkr: 400001),
        isNotNull); // double allocation refused
    expect(
        allocationError(
            source: sources[1], invoice: _invoice, amountPkr: 406041),
        isNotNull); // more than invoice owes refused
    // Then 6,040 from the second voucher: paid in full, remaining zero.
    const after = InvoiceDoc(
      id: 'inv1',
      number: 'MF-INV-261219-112439',
      partyType: 'b2b',
      agentId: 'gill',
      customerName: 'Gill Travel',
      phone: '',
      dept: 'accounts',
      items: [InvoiceItem(title: 'Umrah package', unitPkr: 656040)],
      paidPkr: 650000,
      status: 'partial',
    );
    expect(after.balancePkr, 6040);
    expect(statusAfterAllocation(after, 6040), 'paid');
  });

  test('two accounts of one name: the invoice belongs to the account its '
      'sale stands on (money review, finding 11)', () {
    const first = Party(
        id: 'CU1', name: 'Bilal Ahmed', type: 'customer', phone: '0301-1111111');
    const second = Party(
        id: 'CU2', name: 'Bilal Ahmed', type: 'customer', phone: '0302-2222222');
    const invoice = InvoiceDoc(
        id: 'inv2',
        number: 'MF-INV-261222-0002',
        partyType: 'b2c',
        customerName: 'Bilal Ahmed',
        phone: '0302-2222222',
        dept: 'umrah',
        items: [InvoiceItem(title: 'Umrah package', unitPkr: 200000)]);
    final sale = FinTxn(
        id: 'sale2',
        voucher: VoucherType.sale,
        date: DateTime(2026, 12, 22),
        debitAccountId: 'ar',
        creditAccountId: 'sales_umrah',
        amountPkr: 200000,
        partyId: 'CU2',
        invoiceId: 'inv2',
        refNo: 'MF-INV-261222-0002');
    // By the name alone the first namesake was taken, and its money
    // offered on the second one's invoice.
    expect(partyForInvoice(invoice, [first, second])?.id, 'CU1');
    // With the ledger, the sale decides.
    expect(saleEntryOf(invoice, [sale])?.id, 'sale2');
    expect(partyForInvoice(invoice, [first, second], txns: [sale])?.id, 'CU2');
    // The sale stands on an account not in the list: nobody's money is
    // offered rather than a namesake's.
    expect(partyForInvoice(invoice, [first], txns: [sale]), isNull);
    // A voided sale, or another invoice's, decides nothing; the name does.
    final voided = FinTxn.fromMap('v', {...sale.toMap(), 'voided': true});
    expect(
        partyForInvoice(invoice, [first, second], txns: [voided])?.id, 'CU1');
    final other = FinTxn.fromMap('o', {
      ...sale.toMap(),
      'invoiceId': 'inv9',
      'refNo': 'MF-INV-261222-0009',
    });
    expect(
        partyForInvoice(invoice, [first, second], txns: [other])?.id, 'CU1');
    // An agent's invoice: its sale on the agent, as its agentId says too.
    final agentSale = FinTxn.fromMap('s', {
      ...sale.toMap(),
      'partyId': 'gill',
      'invoiceId': 'inv1',
      'refNo': _invoice.number,
    });
    expect(
        partyForInvoice(_invoice, const [_gill, _other], txns: [agentSale])?.id,
        'gill');
    // Without a sale in the ledger the saved agent account still decides.
    expect(partyForInvoice(_invoice, const [_gill, _other], txns: const [])?.id,
        'gill');
  });

  testWidgets('Excess Amount dialog: only Gill, screenshot', (t) async {
    await t.runAsync(_loadFonts);
    t.view.physicalSize = const Size(1100, 850);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [
        partiesProvider.overrideWith((ref) => Stream.value(const [_gill, _other])),
        finTxnsProvider.overrideWith((ref) => Stream.value(_txns)),
        invoicesProvider.overrideWith((ref) => Stream.value(const [_invoice])),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: const Scaffold(
              body: ExcessAllocationDialog(invoice: _invoice)),
        ),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.textContaining('JV-100'), findsOneWidget);
    expect(find.textContaining('JV-101'), findsOneWidget);
    expect(find.textContaining('JV-102'), findsNothing); // allocated
    expect(find.textContaining('JV-200'), findsNothing); // other agent
    expect(find.textContaining('Excess Amount'), findsOneWidget);
    final boundary =
        t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      testOutputFile('statements-agents-2026-12-20/screenshots/'
              '08-excess-amount-allocation.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  });
}
