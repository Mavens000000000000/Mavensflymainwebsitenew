// Two doors to the card that no lasting test posted through (review of the
// card after a posting, POST-7): what a vendor billed together with the sale
// it belongs to, and a payment in riyals, which the server posts. The card is
// held against the books. Made-up names only.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart'
    show PostingCenterScreen;
import 'package:mavensfly/features/admin/admin_invoices.dart'
    show showInvoiceWindow;

import 'support/accounts_desk.dart';

final card = key('posted-card');
String said(WidgetTester t) => wordsIn(t, card);

const _riyalInvoice = 'MF-INV-20261215-0009';
const _riyalReceipt = 'MF-RCP-20261215-0009-F1';

/// The server's half of a riyal payment: it posts the receipt at the rate of
/// the invoice and the difference to the day's rate beside it.
class _Riyals extends FxApi {
  const _Riyals();

  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async => FxStamp(
    currency: currency,
    rate: '78',
    source: 'daily',
    canOverride: true,
  );

  @override
  Future<Map<String, dynamic>> settle(
    String invoiceId, {
    required num receivedFx,
    required String method,
    String rate = '',
    String reason = '',
    String accountId = '',
    String date = '',
    String pressKey = '',
  }) async {
    final invoice = desk.docs['invoices/$invoiceId']!;
    final billed = receivedFx * 75, today = receivedFx * 78;
    final at = DateTime.now().toIso8601String();
    final into = accountId.isEmpty ? kBankId : accountId;
    final db = FirebaseFirestore.instance;
    Map<String, dynamic> row(Map<String, dynamic> more) => {
      'date': at,
      'debitAccountId': into,
      'approved': true,
      'voided': false,
      'createdBy': 'accounts@example.test',
      'createdAt': at,
      ...more,
    };
    await db
        .collection('finTxns')
        .doc('rcp_${invoiceId}_1')
        .set(
          row({
            'voucher': 'receipt',
            'refNo': _riyalReceipt,
            'amountPkr': billed,
            'creditAccountId': kAgentsSubHeadId,
            'partyId': alNoor.id,
            'currency': 'SAR',
            'amountFx': receivedFx,
            'fxRate': 75,
            'description': 'Payment $_riyalInvoice',
            'invoiceId': invoiceId,
          }),
        );
    await db
        .collection('finTxns')
        .doc('fxd_${invoiceId}_1')
        .set(
          row({
            'voucher': 'journal',
            'refNo': 'FXD-$_riyalReceipt',
            'amountPkr': today - billed,
            'creditAccountId': kFxGainId,
            'description': 'Exchange gain on $_riyalInvoice',
          }),
        );
    await db.collection('invoices').doc(_riyalReceipt).set({
      'number': _riyalReceipt,
      'kind': 'receipt',
      'partyType': 'b2b',
      'customerName': invoice['customerName'],
      'agentId': alNoor.id,
      'phone': invoice['phone'],
      'dept': invoice['dept'],
      'items': [
        {
          'title': 'Payment against $_riyalInvoice',
          'qty': 1,
          'unitPkr': billed,
        },
      ],
      'paidPkr': billed,
      'status': 'paid',
      'notes': '',
      'createdAt': at,
      'paidAt': at,
      'paymentMethod': method,
      'relatedNumber': _riyalInvoice,
      'currency': 'SAR',
      'fxRate': '75',
      'totalFx': receivedFx,
      'rateSource': 'invoice',
      'createdBy': 'accounts@example.test',
    });
    await db.collection('invoices').doc(invoiceId).update({
      'paidPkr': billed,
      'status': 'partial',
    });
    return {
      'ok': true,
      'receipt': _riyalReceipt,
      'currency': 'SAR',
      'receivedFx': receivedFx,
      'rate': '78',
      'bookPkr': billed,
      'actualPkr': today,
      'differencePkr': today - billed,
      'remainingFx': 1000 - receivedFx,
      'paid': false,
    };
  }
}

void main() {
  setUpAll(installDesk);
  setUp(seedDesk);

  testWidgets('Pay a vendor › New invoice: the sale and what it costs us on '
      'one card, both in the books, and the vendor\'s window under it', (
    t,
  ) async {
    await FakeServer({
      '/admin/next-invoice-number': {'number': 'MF-INV-20261224-0001'},
    }).run(() async {
      await openDesk(t, const PostingCenterScreen());
      await billFromMakkahRooms(t);
      expect(card, findsOneWidget);
      for (final w in [
        'Invoice posted',
        'Rs 95,000',
        'MF-INV-20261224-0001',
        'Al Noor Travels',
        'WHAT IT COSTS US',
        'Makkah Rooms Co.',
        'MF-INV-20261224-0001-COST-1',
        'Rs 80,000',
      ]) {
        expect(said(t), contains(w));
      }
      expect(statementOf(alNoor), 200000 + 95000);
      expect(statementOf(makkahRooms), 180500 + 80000);
      // The bill behind its line, and the card again.
      await press(t, key('posted-part-0'));
      expect(wordsIn(t, key('voucher-detail-dialog')), contains('80,000'));
      await t.tap(find.text('Close').last);
      await settle(t);
      await press(t, key('posted-close'));
      expect(card, findsNothing);
      expect(find.text('Pay a vendor'), findsWidgets);
      expect(find.textContaining('2 unpaid bills'), findsOneWidget);
    });
  });

  testWidgets('a payment in riyals: the riyals that came in, the rupees they '
      'clear, and the exchange difference', (t) async {
    desk.docs['invoices/sar1'] = {
      'number': _riyalInvoice,
      'kind': 'invoice',
      'partyType': 'b2b',
      'customerName': alNoor.name,
      'agencyName': alNoor.name,
      'agentId': alNoor.id,
      'phone': alNoor.phone,
      'dept': 'hotels',
      'currency': 'SAR',
      'fxRate': '75',
      'totalFx': 1000,
      'rateSource': 'daily',
      'status': 'unpaid',
      'paidPkr': 0,
      'items': [
        {'title': 'Hotel Makkah', 'qty': 1, 'unitPkr': 75000, 'unitFx': 1000},
      ],
      'createdAt': DateTime(2026, 12, 15).toIso8601String(),
    };
    await FakeServer().run(() async {
      await openDesk(
        t,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showInvoiceWindow(context, 'sar1'),
            child: const Text('open'),
          ),
        ),
        overrides: [fxApiProvider.overrideWithValue(const _Riyals())],
      );
      await press(t, find.text('open'));
      await press(t, find.textContaining('Receive payment').last);
      final amount = find.byWidgetPredicate(
        (w) =>
            w is TextField && (w.controller?.text.startsWith('1000') ?? false),
      );
      await t.enterText(amount.first, '500');
      await settle(t, 4);
      await press(t, key('fx-payment-post'));
      await settle(t, 20);
      expect(card, findsOneWidget);
      for (final w in [
        'Payment received',
        'SAR 500',
        '= Rs 37,500 at the invoice rate 75',
        _riyalInvoice,
        _riyalReceipt,
        'Exchange gain of Rs 1,500',
        'SAR 500 is still owed',
        'Al Noor Travels',
      ]) {
        expect(said(t), contains(w));
      }
      expect(standsAt(kBankId), 1000000 + 39000);
      expect(standsAt(kFxGainId), 1500);
      expect(key('posted-send'), findsOneWidget);
      await press(t, key('posted-close'));
      expect(card, findsNothing);
    });
  });
}
