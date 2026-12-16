// Confirm quotation: the summary, one press, and what staff are told.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/quotation_confirm.dart';
import 'package:mavensfly/features/admin/quotation/quotation_to_invoice.dart';

const _prefill = QuotationInvoicePrefill(
  partyType: 'b2b',
  customerName: 'Al Noor Travels',
  agencyName: 'Al Noor Travels',
  agentId: 'AG1',
  phone: '0300',
  email: '',
  dept: 'visa',
  serviceCategory: 'Umrah Visa',
  items: [
    InvoiceItem(title: 'Umrah visa · Ali', unitPkr: 45000),
    InvoiceItem(title: 'Umrah visa · Sara', unitPkr: 45000),
  ],
  discountPkr: 0,
  notes: 'Quotation Q-1',
  subtotalPkr: 90000,
  totalPkr: 90000,
  quotationNetPkr: 90000,
);

Future<void> _open(WidgetTester t, QuotationConfirmCall call) async {
  t.view.physicalSize = const Size(1200, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
      home: Scaffold(
          body: ConfirmQuotationDialog(
              number: 'Q-1', prefill: _prefill, confirm: call))));
}

void main() {
  test('the lifecycle: Confirmed is never set by hand, Shared is stored as Sent',
      () {
    expect(QuotationStatus.lifecycle.contains(QuotationStatus.confirmed),
        isFalse);
    expect(QuotationStatus.lifecycle.contains(QuotationStatus.rejected), isTrue);
    expect(QuotationStatus.sent.label, 'Shared');
    expect(QuotationStatus.sent.wire, 'Sent');
    expect(QuotationStatus.underDiscussion.wire, 'Under Discussion');
  });

  test('the server is sent the agent account and every line', () {
    final body = quotationConfirmBody('Q-1', _prefill);
    final inv = body['invoice'] as Map<String, dynamic>;
    expect(body['number'], 'Q-1');
    expect(inv['agentId'], 'AG1');
    expect((inv['items'] as List).length, 2);
  });

  testWidgets('the summary is shown; one press confirms once', (t) async {
    var calls = 0;
    await _open(t, (n, p) async {
      calls++;
      return const QuotationConfirmResult(
          invoiceNumber: 'MF-INV-9', existing: false, bookingNo: 'BK-1');
    });
    expect(find.text('Confirm quotation'), findsOneWidget);
    expect(find.textContaining('Al Noor Travels'), findsWidgets);
    expect(find.text('Umrah visa · Ali'), findsOneWidget);
    expect(find.textContaining('Payment is recorded later'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('quotation-confirm-go')));
    await t.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('Quotation confirmed'), findsOneWidget);
    expect(find.text('MF-INV-9'), findsOneWidget);
    expect(find.byKey(const ValueKey('quotation-confirm-go')), findsNothing);
  });

  testWidgets('a quotation confirmed before shows its invoice', (t) async {
    await _open(
        t,
        (n, p) async => const QuotationConfirmResult(
            invoiceNumber: 'MF-INV-9', existing: true));
    await t.tap(find.byKey(const ValueKey('quotation-confirm-go')));
    await t.pumpAndSettle();
    expect(find.text('Already confirmed'), findsOneWidget);
    expect(find.textContaining('No second invoice'), findsOneWidget);
  });

  testWidgets('a refusal is said and nothing is closed', (t) async {
    await _open(t, (n, p) async {
      throw const QuotationConfirmFailure('The amounts no longer match.');
    });
    await t.tap(find.byKey(const ValueKey('quotation-confirm-go')));
    await t.pumpAndSettle();
    expect(find.text('The amounts no longer match.'), findsOneWidget);
    expect(find.byKey(const ValueKey('quotation-confirm-go')), findsOneWidget);
  });
}
