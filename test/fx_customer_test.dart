// A customer invoiced in dollars: the invoice keeps its currency and
// rate, and the statement shows the dollar side and the exchange result.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';

final _now = DateTime.now();
DateTime _ago(int d) => _now.subtract(Duration(days: d));
const _cust = Party(id: 'c1', name: 'Bilal Hussain', type: 'customer');

FinTxn _t(String id, VoucherType v, int daysAgo, int pkr, int usd, double rate) =>
    FinTxn(
        id: id,
        voucher: v,
        date: _ago(daysAgo),
        debitAccountId: v == VoucherType.sale ? kAccountsReceivableId : kBankId,
        creditAccountId:
            v == VoucherType.sale ? 'sales_hotels' : kAccountsReceivableId,
        amountPkr: pkr,
        partyId: 'c1',
        dept: 'hotels',
        refNo: '$id-REF',
        description: 'entry $id',
        currency: 'USD',
        fxRate: rate,
        amountFx: usd);

void main() {
  test('a foreign invoice keeps its currency, rate and typed prices', () {
    const doc = InvoiceDoc(
        number: 'MF-INV-1',
        customerName: 'Bilal',
        phone: '0300',
        dept: 'hotels',
        items: [InvoiceItem(title: 'Hotel', qty: 2, unitPkr: 28000, unitFx: 100)],
        discountPkr: 2800,
        discountFx: 10,
        paidPkr: 14000,
        currency: 'USD',
        fxRate: '280',
        totalFx: 190,
        rateSource: 'daily',
        amendments: [
          {'reason': 'one more night'}
        ]);
    final back = InvoiceDoc.fromMap('x', doc.toMap());
    expect([back.currency, back.fxRate, back.totalFx, back.rateSource],
        ['USD', '280', 190, 'daily']);
    expect(back.items.single.unitFx, 100);
    expect(back.discountFx, 10);
    expect(back.amendments.length, 1);
    expect(back.isForeign, isTrue);
    // 56,000 - 2,800 - 14,000 paid = 39,200 = USD 140 still owed.
    expect(back.balanceFx, 140);
    // A rupee invoice writes none of it.
    const pkr = InvoiceDoc(
        number: 'MF-INV-2', customerName: 'A', phone: '', dept: 'hotels',
        items: [InvoiceItem(title: 'Hotel', unitPkr: 1000)]);
    expect(pkr.toMap().containsKey('currency'), isFalse);
    expect(pkr.isForeign, isFalse);
    expect(pkr.balanceFx, 0);
  });

  testWidgets('a customer billed in dollars has the dollar side and the gain',
      (t) async {
    t.view.physicalSize = const Size(1500, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(const StaffMember(
            email: 'ceo@x.com', name: 'CEO', department: Department.superAdmin))),
        finTxnsProvider.overrideWith((ref) => Stream.value([
              _t('1', VoucherType.sale, 20, 280000, 1000, 280),
              // Paid USD 1,000 when the dollar was 283: Rs 3,000 more.
              _t('2', VoucherType.receipt, 5, 283000, 1000, 283),
            ])),
        partiesProvider.overrideWith((ref) => Stream.value(const [_cust])),
        invoicesProvider.overrideWith((ref) => Stream.value(const <InvoiceDoc>[])),
        docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
      ],
      child: const MaterialApp(
          home: Scaffold(body: StatementBody(fixedParty: _cust))),
    ));
    await t.pumpAndSettle();
    expect(find.text('USD balance'), findsOneWidget);
    expect(find.text('USD 1,000'), findsNWidgets(2)); // billed and paid
    expect(find.text('EXCHANGE GAIN'), findsOneWidget);
    expect(find.text('Rs 3,000'), findsWidgets);
    expect(
        find.textContaining('USD received came to more rupees than they '
            'were billed for'),
        findsOneWidget);
    expect(find.textContaining('Post exchange gain of Rs 3,000'),
        findsOneWidget);
  });
}
