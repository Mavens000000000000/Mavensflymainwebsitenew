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

Future<void> _open(WidgetTester t, QuotationConfirmCall call,
    {StaffMember? me,
    List<StaffMember> staff = const [],
    QuotationSaleAgentSuggest? suggest}) async {
  t.view.physicalSize = const Size(1200, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
      home: Scaffold(
          body: ConfirmQuotationDialog(
              number: 'Q-1',
              prefill: _prefill,
              confirm: call,
              suggest: suggest ?? (n, p) async => null,
              me: me,
              staff: staff))));
}

// Made-up people (owner, 19 Dec 2026: only sale agents are credited).
const _nida = StaffMember(
    email: 'nida.accounts@example.test',
    name: 'Nida Akram',
    department: Department.accounts);
const _sana = StaffMember(
    email: 'sana.sales@example.test',
    name: 'Sana Khalid',
    department: Department.sales);
const _omar = StaffMember(
    email: 'Omar.Umrah@example.test',
    name: 'Omar Umrah',
    department: Department.umrah);
const _hina = StaffMember(
    email: 'hina.hr@example.test', name: 'Hina HR', department: Department.hr);
const _gone = StaffMember(
    email: 'gone.sales@example.test',
    name: 'Gone Sales',
    department: Department.sales,
    enabled: false);
const _staff = [_nida, _sana, _omar, _hina, _gone];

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
    expect(body.containsKey('saleAgent'), isFalse,
        reason: 'nothing chosen: the server credits the maker');
  });

  test('a chosen sale agent goes with it, in lower case; the office sale as '
      'empty', () {
    expect(
        quotationConfirmBody('Q-1', _prefill,
            saleAgent: ' Omar.Umrah@Example.test ')['saleAgent'],
        'omar.umrah@example.test');
    expect(quotationConfirmBody('Q-1', _prefill, saleAgent: '')['saleAgent'],
        '');
  });

  testWidgets('the summary is shown; one press confirms once', (t) async {
    var calls = 0;
    await _open(t, (n, p, {saleAgent}) async {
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
        (n, p, {saleAgent}) async => const QuotationConfirmResult(
            invoiceNumber: 'MF-INV-9', existing: true));
    await t.tap(find.byKey(const ValueKey('quotation-confirm-go')));
    await t.pumpAndSettle();
    expect(find.text('Already confirmed'), findsOneWidget);
    expect(find.textContaining('No second invoice'), findsOneWidget);
  });

  testWidgets('a refusal is said and nothing is closed', (t) async {
    await _open(t, (n, p, {saleAgent}) async {
      throw const QuotationConfirmFailure('The amounts no longer match.');
    });
    await t.tap(find.byKey(const ValueKey('quotation-confirm-go')));
    await t.pumpAndSettle();
    expect(find.text('The amounts no longer match.'), findsOneWidget);
    expect(find.byKey(const ValueKey('quotation-confirm-go')), findsOneWidget);
  });

  group('the sale agent box (owner, 19 Dec)', () {
    // Whom the server says the sale would count for (nothing written):
    // the maker, the CEO's link on the travel agent, or nobody.
    QuotationSaleAgentSuggest hint(String? email, [String from = 'link']) =>
        (n, p) async => (saleAgent: email, from: email == null ? '' : from);

    Future<List<String?>> confirmWith(WidgetTester t, StaffMember? me,
        {String? choose,
        QuotationSaleAgentSuggest? suggest,
        bool pressTwice = false}) async {
      final sent = <String?>[];
      await _open(t, (n, p, {saleAgent}) async {
        sent.add(saleAgent);
        return const QuotationConfirmResult(
            invoiceNumber: 'MF-INV-9', existing: false);
      }, me: me, staff: _staff, suggest: suggest ?? hint(null));
      await t.pumpAndSettle();
      if (choose != null) {
        await t.tap(
            find.byKey(const ValueKey('quotation-confirm-sale-agent')));
        await t.pumpAndSettle();
        await t.tap(find.text(choose).last);
        await t.pumpAndSettle();
      }
      await t.tap(find.byKey(const ValueKey('quotation-confirm-go')));
      await t.pumpAndSettle();
      return sent;
    }

    testWidgets('Accounts: the box starts on the sale agent the CEO linked to '
        'the travel agent, and that is what is sent (D3)', (t) async {
      final sent =
          await confirmWith(t, _nida, suggest: hint('sana.sales@example.test'));
      expect(sent, ['sana.sales@example.test']);
    });

    testWidgets('Accounts: it says where the starting choice came from',
        (t) async {
      await _open(t, (n, p, {saleAgent}) async => throw UnimplementedError(),
          me: _nida,
          staff: _staff,
          suggest: hint('omar.umrah@example.test', 'maker'));
      await t.pumpAndSettle();
      expect(find.text('Omar Umrah'), findsOneWidget);
      expect(find.textContaining('Started on whoever made the quotation'),
          findsOneWidget);
    });

    testWidgets('Accounts: with neither a maker nor a link who sells, nothing '
        'is chosen and Confirm asks; nothing is sent', (t) async {
      final sent = await confirmWith(t, _nida);
      expect(sent, isEmpty);
      expect(
          find.text('Choose the sale agent, or "No sale agent (office sale)"'),
          findsOneWidget);
      expect(find.text('Quotation confirmed'), findsNothing);
    });

    testWidgets('Accounts: a link to someone who is not a sale agent is not '
        'started on', (t) async {
      final sent =
          await confirmWith(t, _nida, suggest: hint('hina.hr@example.test'));
      expect(sent, isEmpty);
    });

    testWidgets('Accounts: the server cannot be asked; the box is empty and '
        'asks', (t) async {
      final sent = await confirmWith(t, _nida,
          suggest: (n, p) async => throw Exception('offline'));
      expect(sent, isEmpty);
      expect(find.textContaining('Choose the sale agent'), findsOneWidget);
    });

    testWidgets('it lists sale agents and the office sale only', (t) async {
      await _open(t, (n, p, {saleAgent}) async => throw UnimplementedError(),
          me: _nida, staff: _staff, suggest: hint(null));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('quotation-confirm-sale-agent')),
          findsOneWidget);
      expect(find.text('Whoever made the quotation'), findsNothing);
      await t.tap(find.byKey(const ValueKey('quotation-confirm-sale-agent')));
      await t.pumpAndSettle();
      expect(find.text('Omar Umrah'), findsWidgets);
      expect(find.text('Sana Khalid'), findsWidgets);
      expect(find.text('No sale agent (office sale)'), findsWidgets);
      expect(find.text('Nida Akram'), findsNothing, reason: 'Accounts');
      expect(find.text('Hina HR'), findsNothing, reason: 'HR');
      expect(find.text('Gone Sales'), findsNothing, reason: 'disabled');
    });

    testWidgets('a sale agent chosen by Accounts is sent, in lower case, over '
        'the starting choice', (t) async {
      final sent = await confirmWith(t, _nida,
          choose: 'Omar Umrah', suggest: hint('sana.sales@example.test'));
      expect(sent, ['omar.umrah@example.test']);
    });

    testWidgets('the office sale is sent as empty', (t) async {
      final sent =
          await confirmWith(t, _nida, choose: 'No sale agent (office sale)');
      expect(sent, ['']);
    });

    testWidgets('a sale agent sees no box, asks nothing and sends nothing',
        (t) async {
      var asked = 0;
      await _open(t, (n, p, {saleAgent}) async => throw UnimplementedError(),
          me: _sana, staff: _staff, suggest: (n, p) async {
        asked++;
        return null;
      });
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('quotation-confirm-sale-agent')),
          findsNothing);
      expect(asked, 0);
      final sent = await confirmWith(t, _sana);
      expect(sent, [null]);
    });

    testWidgets('while the login is not known there is no box', (t) async {
      await _open(t, (n, p, {saleAgent}) async => throw UnimplementedError(),
          staff: _staff, suggest: hint(null));
      expect(find.byKey(const ValueKey('quotation-confirm-sale-agent')),
          findsNothing);
    });
  });
}
