// The quotation's record: badges on the list, the progress filter, one
// invoice per quotation, and the detail page as each department sees it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/quotation_link.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/quotation/quotation_conversion.dart';
import 'package:mavensfly/features/admin/quotation/quotation_detail.dart';
import 'package:mavensfly/features/admin/quotation/quotation_draft_store.dart';
import 'package:mavensfly/features/admin/quotation/quotation_profit.dart';

import 'support/quotation_cases.dart';
import 'support/summary_bars.dart';

const _sana = StaffMember(
    email: 'sana@example.test', name: 'Sana Khalid', department: Department.sales);

class _Rows extends UnconnectedQuotationAdapter {
  const _Rows(this.rows);
  final List<QuotationRow> rows;
  @override
  Future<List<QuotationRow>> listQuotations() async => rows;
}

QuotationRow _row(String number, QuotationStatus status) => QuotationRow(
    number: number,
    date: DateTime(2026, 12, 1),
    customer: 'Al Noor Travels',
    type: QuotationType.umrahFullPackage,
    clientType: QuotationClientType.b2b,
    totalPax: 4,
    netTotalPkr: 500000,
    status: status,
    preparedBy: 'Sana Khalid');

Map<String, dynamic> _detail({bool ops = false, bool accounts = false, bool ceo = false}) => {
      'ok': true,
      'quotation': {
        'number': 'Q-1',
        'status': 'Confirmed',
        'customer': 'Al Noor Travels',
        'clientType': 'B2B',
        'date': '2026-12-01',
        'preparedBy': 'Sana Khalid',
        'netTotalPkr': 500000,
        'totalPax': 4,
        'agent': 'Al Noor Travels',
        'agentCode': 'AG-7',
      },
      'lines': [
        {'key': 'h1', 'category': 'HOTEL', 'title': 'Swissotel Makkah, Quad'},
        {'key': 'v1', 'category': 'VISA', 'title': 'Umrah Visa, 30 days'},
      ],
      'badges': {
        'quotation': 'Confirmed',
        'invoice': 'Invoiced',
        'payment': 'Partially paid',
        'operations': 'Booked',
        if (ops || accounts) 'vendor': 'Cost entered',
        if (accounts) 'posting': 'Accounts posted',
        if (accounts) 'reconciliation': 'Pending',
      },
      'invoices': [
        {
          'number': 'MF-INV-1',
          'createdAt': '2026-12-04T05:00:00.000Z',
          'createdBy': 'sana@example.test',
          'status': {
            'invoice': 'MF-INV-1',
            'totalPkr': 500000,
            'paidPkr': 100000,
            'pendingPkr': 50000,
            'outstandingPkr': 400000,
            'badges': {'invoice': 'Accounts posted', 'payment': 'Partially paid'},
            if (accounts) 'costPkr': 0,
            if (accounts) 'profitPkr': 500000,
          },
        },
      ],
      'payments': [
        {
          'id': 'PS-1',
          'invoice': 'MF-INV-1',
          'amountPkr': 50000,
          'paidOn': '2026-12-05',
          'method': 'Bank Transfer',
          'reference': 'TRX-9',
          'status': 'pending',
          'submittedByName': 'Sana Khalid',
        },
      ],
      'costs': ops || accounts
          ? [
              {
                'id': 'QC-AAAA000001',
                'lineKey': 'h1',
                'lineTitle': 'Swissotel Makkah, Quad',
                'vendorId': 'V1',
                'vendorName': 'Swiss Hotels KSA',
                'service': 'hotels',
                'currency': 'SAR',
                'amount': 4000,
                'rate': 75,
                'amountPkr': 300000,
                'status': 'entered',
                'reference': 'HCN-88',
                'enteredBy': 'Omar Farooq',
                'enteredAt': '2026-12-05T06:30:00.000Z',
              },
            ]
          : null,
      'vendors': ops || accounts
          ? [
              {'vendor': 'Swiss Hotels KSA', 'enteredPkr': 300000, 'postedPkr': 0, 'entries': 1},
            ]
          : null,
      'booking': {
        'number': 'BK-1',
        'status': 'Confirmed',
        'voucherStatus': 'Not issued',
        'takeOff': '2026-12-20',
        'returnDate': '2026-12-27',
        'services': [
          {'category': 'HOTEL', 'service': 'Swissotel Makkah', 'checkIn': '2026-12-20', 'checkOut': '2026-12-27', 'confirmationNo': ''},
        ],
      },
      'emails': [
        {'at': '2026-12-04T05:10:00.000Z', 'kind': 'invoice', 'number': 'MF-INV-1', 'to': 'a@x.test', 'by': 'Sana Khalid'},
      ],
      'timeline': [
        {'at': '2026-12-01T04:00:00.000Z', 'what': 'Quotation: saved', 'by': 'sana@example.test', 'dept': 'Sales', 'ref': 'Q-1', 'note': ''},
        {'at': '2026-12-04T05:00:00.000Z', 'what': 'Invoice created', 'by': 'sana@example.test', 'dept': 'Sales', 'ref': 'MF-INV-1', 'note': ''},
      ],
      if (ceo)
        'profit': {
          'invoicedPkr': 500000, 'collectedPkr': 100000, 'postedCostPkr': 200000, 'waitingCostPkr': 300000, //
          'profitPkr': 300000, 'marginPct': 60, 'expectedProfitPkr': 0, 'state': 'Costs waiting',
        },
      'can': {'enterCost': ops || accounts, 'postCost': accounts, 'invoice': !ops, 'money': !ops},
    };

class _Api implements QuotationLinkApi {
  _Api({this.ops = false, this.accounts = false, this.fail = false, this.ceo = false});
  final bool ops;
  final bool accounts;
  final bool fail;
  final bool ceo;

  final profitCalls = <String>[];

  @override
  Future<({List<QuotationProfitRow> rows, QuotationProfit total, List<String> people})> profit(
      {String from = '', String to = '', String by = ''}) async {
    if (!ceo) throw const QuotationLinkFailure('Your account is not allowed to do this.');
    profitCalls.add('$from|$to|$by');
    return (
      people: const ['Bilal Aziz', 'Sana Khalid'],
      rows: const [
        (
          number: 'Q-1',
          customer: 'Al Noor Travels',
          date: '2026-12-01',
          preparedBy: 'Sana Khalid',
          invoiceNumber: 'MF-INV-1',
          profit: QuotationProfit(
              invoicedPkr: 500000, postedCostPkr: 200000, profitPkr: 300000, marginPct: 60, state: 'Profit'),
        ),
        (
          number: 'Q-9',
          customer: 'Madina Travel',
          date: '2026-12-02',
          preparedBy: 'Bilal Aziz',
          invoiceNumber: 'MF-INV-9',
          profit: QuotationProfit(
              invoicedPkr: 100000, postedCostPkr: 125000, profitPkr: -25000, marginPct: -25, state: 'Loss'),
        ),
      ],
      total: const QuotationProfit(
          invoicedPkr: 600000, postedCostPkr: 325000, profitPkr: 275000, marginPct: 45.8, waitingCostPkr: 0),
    );
  }
  final saved = <Map<String, Object>>[];
  final actions = <String>[];
  int badgeCalls = 0;

  @override
  Future<Map<String, QuotationBadges>> badges(List<String> numbers) async {
    badgeCalls++;
    if (fail) throw const QuotationLinkFailure('down');
    return {
      'Q-1': const QuotationBadges({
        'quotation': 'Confirmed',
        'invoice': 'Invoiced',
        'payment': 'Partially paid',
        'operations': 'Booked',
      }, invoiceNumber: 'MF-INV-1'),
      'Q-2': const QuotationBadges({
        'quotation': 'Sent',
        'invoice': 'Not invoiced',
        'payment': 'No invoice',
        'operations': 'Not booked',
      }),
    }..removeWhere((k, _) => !numbers.contains(k));
  }

  @override
  Future<QuotationDetail> detail(String number) async =>
      QuotationDetail.fromMap(_detail(ops: ops, accounts: accounts || ceo, ceo: ceo));

  @override
  Future<List<QuotationVendor>> vendors() async => const [
        (id: 'V1', name: 'Swiss Hotels KSA', services: ['hotels']),
        (id: 'V2', name: 'Yukon Transport', services: <String>[]),
        (id: 'V3', name: 'Visa Desk', services: ['visas']),
      ];

  @override
  Future<String> saveCost({
    required String quotation,
    required String lineKey,
    required String vendorId,
    required String service,
    required String currency,
    required num amount,
    double rate = 1,
    String reference = '',
    String note = '',
  }) async {
    if (amount <= 0) {
      throw const QuotationLinkFailure('Enter the amount as a whole number.');
    }
    saved.add({
      'quotation': quotation, 'lineKey': lineKey, 'vendorId': vendorId, //
      'service': service, 'currency': currency, 'amount': amount, 'rate': rate,
    });
    return 'QC-NEW';
  }

  @override
  Future<({bool posted, bool needsPosting})> costAction(
      String id, String action) async {
    actions.add('$action $id');
    return (posted: false, needsPosting: false);
  }

  @override
  Future<List<QuotationWorkRow>> work() async => const [
        (
          number: 'Q-1',
          customer: 'Al Noor Travels',
          type: 'UMR',
          date: '2026-12-01',
          takeOff: '2026-12-20',
          preparedBy: 'Sana Khalid',
          invoiceNumber: 'MF-INV-1',
          badges: QuotationBadges({'invoice': 'Invoiced', 'vendor': 'Cost entered'}),
          lines: [
            (
              ref: QuotationLineRef('k1', 'HOTEL', 'Swissotel Makkah', 'hotels'),
              costs: <QuotationCost>[],
            ),
          ],
          otherCosts: <QuotationCost>[],
        ),
      ];

  @override
  Future<({List<QuotationPerfRow> rows, bool everyone})> performance(
          {String from = '',
          String to = '',
          String by = '',
          String type = '',
          String client = ''}) async =>
      (
        rows: const [
          QuotationPerfRow(
              name: 'Sana Khalid',
              quotations: 2,
              sent: 1,
              confirmed: 1,
              invoiced: 1,
              quotedPkr: 590000,
              invoicedPkr: 500000,
              collectedPkr: 100000,
              conversionPct: 50),
        ],
        everyone: false,
      );
}

Widget _host(Widget child, _Api api,
        {QuotationAdapter saved = const OneQuotation(null)}) =>
    ProviderScope(
      overrides: [
        quotationLinkApiProvider.overrideWithValue(api),
        quotationAdapterProvider.overrideWithValue(saved),
        invoicesProvider.overrideWith((ref) => Stream.value(const <InvoiceDoc>[])),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    );

Future<void> _openDetail(WidgetTester t, _Api api,
    {Size size = const Size(1500, 1100),
    QuotationAdapter saved = const OneQuotation(null)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(_host(
      Builder(
          builder: (ctx) => FilledButton(
              onPressed: () => showQuotationDetail(ctx, 'Q-1'),
              child: const Text('open'))),
      api,
      saved: saved));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

void main() {
  test('what the server leaves out stays out of the model', () {
    final sales = QuotationDetail.fromMap(_detail());
    expect(sales.costs, isNull);
    expect(sales.vendors, isNull);
    expect(sales.badges['vendor'], isNull);
    expect(sales.invoice!.number, 'MF-INV-1');
    expect(sales.invoice!.status.profitPkr, isNull);
    final acc = QuotationDetail.fromMap(_detail(accounts: true));
    expect(acc.costs!.single.amountPkr, 300000);
    expect(acc.costs!.single.billNote, 'QC-AAAA000001 HCN-88');
    expect(acc.canPostCost, isTrue);
  });

  test('times read on the Pakistan clock', () {
    expect(pkStamp('2026-12-04T05:00:00.000Z'), '2026-12-04 10:00');
    expect(pkStamp('2026-12-04T20:30:00.000Z'), '2026-12-05 01:30');
    expect(pkStamp('2026-12-04'), '2026-12-04');
  });

  testWidgets('Sales: every tab except vendor costs, and nothing about cost',
      (t) async {
    await _openDetail(t, _Api());
    expect(find.text('Quotation Q-1'), findsOneWidget);
    for (final tab in ['Overview', 'Invoice', 'Payments', 'Operations', 'Documents', 'History']) {
      expect(find.text(tab), findsWidgets, reason: tab);
    }
    expect(find.text('Vendor costs'), findsNothing);
    expect(find.text('Vendor cost'), findsNothing);
    expect(find.textContaining('Swiss Hotels'), findsNothing);
    expect(find.text('Al Noor Travels (AG-7)'), findsOneWidget);
    await t.tap(find.text('Invoice').last);
    await t.pumpAndSettle();
    expect(find.text('INVOICE MF-INV-1'), findsOneWidget);
    expect(find.text('PKR 400,000'), findsOneWidget);
    expect(find.text('Sale less cost'), findsNothing);
    await t.tap(find.text('Payments'));
    await t.pumpAndSettle();
    expect(find.textContaining('Ref TRX-9'), findsOneWidget);
    await t.tap(find.text('History'));
    await t.pumpAndSettle();
    expect(find.text('Invoice created'), findsOneWidget);
    expect(find.text('2026-12-04 10:00'), findsOneWidget);
  });

  // The figures of the paper the customer has, worked out from the total
  // the server stored and the saved lines: 500,000 for five at 76.
  for (final (what, size) in const [
    ('a desk', Size(1500, 1100)),
    ('a phone', Size(390, 844)),
  ]) {
    testWidgets('the Summary of the record on $what: four bars, each once',
        (t) async {
      await _openDetail(t, _Api(),
          size: size, saved: OneQuotation(quotationOf(agreedCase)));
      await t.ensureVisible(find.text('SAR 1,316'));
      await t.pumpAndSettle();
      expect(find.text('SUMMARY'), findsOneWidget);
      expectBars(
          t,
          const [
            ('Total amount', 'PKR 500,000'),
            ('Total per person (5 travellers)', 'PKR 100,000'),
            ('Total in SAR', 'SAR 6,579'),
            ('Per person in SAR', 'SAR 1,316'),
          ],
          rate: '1 SAR = PKR 76');
    });
  }

  testWidgets('a record whose lines cannot be read keeps its total',
      (t) async {
    for (final saved in const [
      OneQuotation(null),
      UnconnectedQuotationAdapter(),
    ]) {
      await _openDetail(t, _Api(), saved: saved);
      expectBars(t, const [('Total amount', 'PKR 500,000')], only: true);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('Operations enters a vendor cost against a line', (t) async {
    final api = _Api(ops: true);
    await _openDetail(t, api, saved: OneQuotation(quotationOf(agreedCase)));
    // What the customer pays is not shown to Operations.
    expect(find.text('SUMMARY'), findsNothing);
    expect(find.textContaining('Total'), findsNothing);
    expect(find.textContaining('500,000'), findsNothing);
    await t.tap(find.text('Invoice').last);
    await t.pumpAndSettle();
    expect(find.text('INVOICE MF-INV-1'), findsOneWidget);
    expect(find.text('Invoiced'), findsNothing);
    expect(find.text('Outstanding'), findsNothing);
    await t.tap(find.text('Vendor costs'));
    await t.pumpAndSettle();
    expect(find.textContaining('Swiss Hotels KSA  ·  PKR 300,000'), findsOneWidget);
    expect(find.text('Post to vendor ledger'), findsNothing);
    expect(find.text('Withdraw'), findsOneWidget);
    // Every service of the quotation is listed with its own button.
    expect(find.byKey(const ValueKey('quotation-cost-row-h1')), findsOneWidget);
    expect(find.byKey(const ValueKey('quotation-cost-row-v1')), findsOneWidget);
    expect(find.textContaining('1 OF 2 COSTED'), findsOneWidget);
    // A cost on no listed line: any service may be chosen.
    await t.ensureVisible(find.byKey(const ValueKey('quotation-detail-add-cost')));
    await t.tap(find.byKey(const ValueKey('quotation-detail-add-cost')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('cost-service')), findsOneWidget);
    // Nothing chosen: the server's words are shown and nothing is saved.
    await t.tap(find.byKey(const ValueKey('cost-save')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('cost-error')), findsOneWidget);
    expect(api.saved, isEmpty);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    // The visa line: the service is the line's own, not a choice.
    await t.ensureVisible(find.byKey(const ValueKey('quotation-cost-line-v1')));
    await t.tap(find.byKey(const ValueKey('quotation-cost-line-v1')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('cost-service')), findsNothing);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('cost-service-fixed')),
            matching: find.text('Visa')),
        findsOneWidget);
    // Only the vendors that supply visas are offered, until asked.
    await t.tap(find.byKey(const ValueKey('cost-vendor')));
    await t.pumpAndSettle();
    expect(find.text('Visa Desk'), findsWidgets);
    expect(find.text('Yukon Transport'), findsNothing);
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('cost-all-vendors')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('cost-vendor')));
    await t.pumpAndSettle();
    await t.tap(find.text('Yukon Transport').last);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('cost-amount')), '72000');
    await t.tap(find.byKey(const ValueKey('cost-save')));
    await t.pumpAndSettle();
    expect(api.saved.single, {
      'quotation': 'Q-1', 'lineKey': 'v1', 'vendorId': 'V2', //
      'service': 'visas', 'currency': 'PKR', 'amount': 72000, 'rate': 1.0,
    });
    expect(find.byKey(const ValueKey('cost-save')), findsNothing); // closed
  });

  testWidgets('Accounts posts; with no invoice in reach it says why',
      (t) async {
    final api = _Api(accounts: true);
    await _openDetail(t, api);
    expect(find.text('Accounts'), findsOneWidget);
    expect(find.text('Reconciliation'), findsOneWidget);
    await t.tap(find.text('Invoice').last);
    await t.pumpAndSettle();
    expect(find.text('Sale less cost'), findsOneWidget);
    await t.tap(find.text('Vendor costs'));
    await t.pumpAndSettle();
    expect(find.text('Post to vendor ledger'), findsOneWidget);
    // The invoice list here is empty, so the bill has nowhere to go.
    await t.tap(find.text('Post to vendor ledger'));
    await t.pump();
    expect(api.actions, isEmpty);
  });

  testWidgets('the list shows the badges, filters by them and opens the record',
      (t) async {
    t.view.physicalSize = const Size(2200, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = _Api();
    await t.pumpWidget(_host(
        AdminQuotationList(
            viewer: _sana,
            adapter: _Rows([
              _row('Q-1', QuotationStatus.confirmed),
              _row('Q-2', QuotationStatus.sent),
            ]),
            draftStore: QuotationDraftStore(),
            linkApi: api),
        api));
    await t.pumpAndSettle();
    expect(find.text('INVOICED'), findsOneWidget);
    expect(find.text('PARTIALLY PAID'), findsOneWidget);
    expect(find.text('NOT INVOICED'), findsOneWidget);
    expect(find.text('BOOKED'), findsOneWidget);
    // Sales is offered no posting or vendor filter.
    await t.tap(find.text('Progress: Any progress'));
    await t.pumpAndSettle();
    expect(find.text('Progress: Not posted'), findsNothing);
    expect(find.text('Progress: No cost entered'), findsNothing);
    await t.tap(find.text('Progress: Not invoiced').last);
    await t.pumpAndSettle();
    expect(find.text('Q-2'), findsOneWidget);
    expect(find.text('Q-1'), findsNothing);
    await t.tap(find.byKey(const ValueKey('quotation-progress-Q-2')));
    await t.pumpAndSettle();
    expect(find.text('Quotation Q-2'), findsOneWidget);
  });

  testWidgets('a quotation that has an invoice is not invoiced again',
      (t) async {
    t.view.physicalSize = const Size(2200, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = _Api();
    await t.pumpWidget(_host(
        AdminQuotationList(
            viewer: _sana,
            adapter: _Rows([_row('Q-1', QuotationStatus.confirmed)]),
            draftStore: QuotationDraftStore(),
            linkApi: api),
        api));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('More actions'));
    await t.pumpAndSettle();
    // Confirmed: the only step offered is bringing the invoice that
    // stands to the quotation, never a second invoice.
    expect(find.text('Confirm quotation'), findsNothing);
    await t.tap(find.text('Update invoice'));
    await t.pumpAndSettle();
    expect(find.text('New invoice'), findsNothing);
    expect(find.text('Quotation confirmed'), findsNothing);
  });

  // Audit 29, shell-E14: the top bar's search opened Quotations and put
  // the cursor nowhere, and did nothing when the list was open already.
  testWidgets('the console\'s search puts the cursor in the list\'s box',
      (t) async {
    t.view.physicalSize = const Size(2200, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Widget list(Key key) => _host(
        AdminQuotationList(
            key: key,
            viewer: _sana,
            adapter: _Rows([_row('Q-1', QuotationStatus.sent)]),
            draftStore: QuotationDraftStore(),
            linkApi: _Api()),
        _Api());
    bool inTheBox() {
      final box = find.byWidgetPredicate((w) =>
          w is TextField &&
          (w.decoration?.hintText ?? '').startsWith('Search'));
      return t.widget<TextField>(box).focusNode!.hasFocus;
    }

    // Asked for while another screen is open: taken once the box stands.
    askQuotationSearch();
    await t.pumpWidget(list(const ValueKey('first')));
    await t.pumpAndSettle();
    expect(inTheBox(), isTrue);

    // Opened by itself, the list takes nobody's cursor.
    await t.pumpWidget(list(const ValueKey('second')));
    await t.pumpAndSettle();
    expect(inTheBox(), isFalse);
    // And asked for while it is open.
    askQuotationSearch();
    await t.pumpAndSettle();
    expect(inTheBox(), isTrue);
  });

  testWidgets('a list whose badges cannot be read still lists', (t) async {
    t.view.physicalSize = const Size(2200, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = _Api(fail: true);
    await t.pumpWidget(_host(
        AdminQuotationList(
            viewer: _sana,
            adapter: _Rows([_row('Q-1', QuotationStatus.confirmed)]),
            draftStore: QuotationDraftStore(),
            linkApi: api),
        api));
    await t.pumpAndSettle();
    expect(find.text('Q-1'), findsOneWidget);
    expect(find.text('Progress: Any progress'), findsNothing);
  });

  testWidgets('the work list filters by cost state and opens the record',
      (t) async {
    t.view.physicalSize = const Size(1500, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = _Api(ops: true);
    await t.pumpWidget(_host(
        Builder(
            builder: (ctx) => FilledButton(
                onPressed: () => showQuotationWork(ctx),
                child: const Text('open'))),
        api));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text('Q-1  ·  Al Noor Travels'), findsOneWidget);
    await t.tap(find.text('Posted'));
    await t.pumpAndSettle();
    expect(find.text('No quotation matches this filter.'), findsOneWidget);
    await t.tap(find.text('To post'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('quotation-work-Q-1')));
    await t.pumpAndSettle();
    expect(find.text('Quotation Q-1'), findsOneWidget);
  });

  testWidgets('conversion: the figures the server counted', (t) async {
    t.view.physicalSize = const Size(1500, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_host(const QuotationConversionView(), _Api()));
    await t.pumpAndSettle();
    expect(find.textContaining('Your quotations'), findsOneWidget);
    // QA-15: one conversion figure on the report, in whole percent.
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('PKR 590,000'), findsOneWidget);
    expect(find.text('PKR 100,000'), findsOneWidget);
  });

  testWidgets('Profit: the CEO sees sale against posted cost; nobody else has the tab', (t) async {
    await _openDetail(t, _Api(ceo: true));
    await t.tap(find.text('Profit'));
    await t.pumpAndSettle();
    expect(find.text('WHAT THIS QUOTATION EARNED'), findsOneWidget);
    expect(find.text('PKR 500,000'), findsWidgets);
    expect(find.text('PKR 200,000'), findsOneWidget);
    expect(find.text('60%'), findsOneWidget);
    expect(find.text('COSTS WAITING'), findsOneWidget);
    expect(find.text('Of every PKR 100 invoiced, PKR 40 went to vendors.'), findsOneWidget);
    expect(find.byKey(const ValueKey('quotation-profit-bar')), findsOneWidget);
    // Two fifths of the bar is vendor cost, and it has a height.
    final bar = t.getSize(find.byKey(const ValueKey('quotation-profit-bar')));
    final cost = t.getSize(find.descendant(
        of: find.byKey(const ValueKey('quotation-profit-bar')), matching: find.byType(ColoredBox)).first);
    expect(cost.height, 12);
    expect(cost.width / bar.width, closeTo(0.4, 0.01));
    expect(find.text('Cost entered, not posted'), findsOneWidget);
  });

  for (final who in ['Sales', 'Operations', 'Accounts without costing']) {
    testWidgets('Profit: $who has no profit tab', (t) async {
      await _openDetail(t, _Api(ops: who == 'Operations', accounts: who.startsWith('Accounts')));
      expect(find.text('Profit'), findsNothing);
      expect(find.text('Margin'), findsNothing);
    });
  }

  test('who is offered the profit list', () {
    const ceo = StaffMember(email: 'c@x.test', name: 'CEO', department: Department.superAdmin);
    const acc = StaffMember(
        email: 'a@x.test', name: 'A', department: Department.accounts, perms: {'accounts.costing': true});
    const accNo = StaffMember(
        email: 'b@x.test', name: 'B', department: Department.accounts, perms: {'accounts.view': true});
    expect(canSeeQuotationProfit(ceo), isTrue);
    // Costing alone no longer shows profit: the CEO ticks it by name.
    expect(canSeeQuotationProfit(acc), isFalse);
    expect(
        canSeeQuotationProfit(const StaffMember(
            email: 'p@x.test',
            name: 'P',
            department: Department.accounts,
            perms: {'accounts.costing': true, 'accounts.profit': true})),
        isTrue);
    expect(canSeeQuotationProfit(accNo), isFalse);
    expect(canSeeQuotationProfit(_sana), isFalse);
    expect(canSeeQuotationProfit(null), isFalse);
  });

  testWidgets('the profit list totals, filters to losses and opens the record', (t) async {
    t.view.physicalSize = const Size(1500, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_host(const QuotationProfitDialog(), _Api(ceo: true)));
    await t.pumpAndSettle();
    expect(find.text('PKR 275,000'), findsOneWidget);
    expect(find.text('45.8%'), findsOneWidget);
    expect(find.textContaining('Q-9'), findsOneWidget);
    await t.tap(find.widgetWithText(ChoiceChip, 'Loss'));
    await t.pumpAndSettle();
    expect(find.textContaining('Q-1  ·'), findsNothing);
    expect(find.text('PKR -25,000'), findsOneWidget);
    expect(find.text('-25%'), findsOneWidget);
    await t.tap(find.widgetWithText(ChoiceChip, 'All'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('quotation-profit-Q-1')));
    await t.pumpAndSettle();
    expect(find.text('Quotation Q-1'), findsOneWidget);
  });

  testWidgets('a login the server refuses is told so, with no figures', (t) async {
    await t.pumpWidget(_host(const QuotationProfitDialog(), _Api()));
    await t.pumpAndSettle();
    expect(find.text('Your account is not allowed to do this.'), findsOneWidget);
    expect(find.byKey(const ValueKey('quotation-profit-total')), findsNothing);
  });

  for (final size in const [Size(360, 640), Size(390, 844)]) {
    testWidgets('phone ${size.width.toInt()}: every tab of the record fits, nothing overflows', (t) async {
      await _openDetail(t, _Api(ceo: true), size: size);
      expect(t.getSize(find.byType(Dialog)).width, size.width);
      expect(t.getSize(find.byType(Dialog)).height, size.height);
      for (final tab in ['Overview', 'Invoice', 'Payments', 'Vendor costs', 'Profit', 'Operations', 'Documents', 'History']) {
        await t.ensureVisible(find.text(tab).last);
        await t.pumpAndSettle();
        await t.tap(find.text(tab).last);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: tab);
      }
      // Swiping the page from the first tab to the last: the strip
      // follows, so the selected tab is on screen.
      await t.ensureVisible(find.text('Overview').last);
      await t.tap(find.text('Overview').last);
      await t.pumpAndSettle();
      expect(t.getRect(find.text('History').last).left, greaterThan(size.width));
      for (var i = 0; i < 7; i++) {
        await t.fling(find.byType(TabBarView), const Offset(-300, 0), 1200);
        await t.pumpAndSettle();
      }
      final last = t.getRect(find.text('History').last);
      expect(last.left, greaterThanOrEqualTo(0));
      expect(last.right, lessThanOrEqualTo(size.width));
      // History on a phone: the time and desk sit above the event.
      expect(find.text('2026-12-04 10:00  ·  Sales'), findsOneWidget);
    });

    testWidgets('phone ${size.width.toInt()}: a vendor cost in riyals can be entered', (t) async {
      final api = _Api(ops: true);
      await _openDetail(t, api, size: size);
      await t.ensureVisible(find.text('Vendor costs'));
      await t.tap(find.text('Vendor costs'));
      await t.pumpAndSettle();
      // One costing mechanism (6112c634, owner 20 Dec): the hotel
      // already carries its cost, so its button says so and is off —
      // a second cost for the same service is never entered.
      final hotel = find.byKey(const ValueKey('quotation-cost-line-h1'));
      await t.ensureVisible(hotel);
      expect(find.descendant(of: hotel, matching: find.text('Costing added')),
          findsOneWidget);
      expect(t.widget<OutlinedButton>(hotel).onPressed, isNull);
      // The visa has no cost yet: its own button opens the one form,
      // and the cost goes in per person, in riyals.
      final visa = find.byKey(const ValueKey('quotation-cost-line-v1'));
      await t.scrollUntilVisible(visa, 120,
          scrollable: find
              .ancestor(of: hotel, matching: find.byType(Scrollable))
              .first);
      expect(find.descendant(of: visa, matching: find.text('Enter cost')),
          findsOneWidget);
      await t.tap(visa);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('cost-vendor')));
      await t.pumpAndSettle();
      await t.tap(find.text('Visa Desk').last);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('cost-currency')));
      await t.pumpAndSettle();
      await t.tap(find.text('SAR').last);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      // The rate has a row of its own, under currency and amount.
      expect(t.getTopLeft(find.byKey(const ValueKey('cost-rate'))).dy,
          greaterThan(t.getBottomLeft(find.byKey(const ValueKey('cost-amount'))).dy));
      expect(t.getSize(find.byKey(const ValueKey('cost-rate'))).width, greaterThan(250));
      await t.enterText(find.byKey(const ValueKey('cost-amount')), '500');
      await t.enterText(find.byKey(const ValueKey('cost-rate')), '75');
      await t.ensureVisible(find.byKey(const ValueKey('cost-persons')));
      await t.enterText(find.byKey(const ValueKey('cost-persons')), '4');
      await t.tap(find.byKey(const ValueKey('cost-save')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      // SAR 500 per person x 4 persons = SAR 2,000 at 75.
      expect(api.saved.single, {
        'quotation': 'Q-1', 'lineKey': 'v1', 'vendorId': 'V3', //
        'service': 'visas', 'currency': 'SAR', 'amount': 2000, 'rate': 75.0,
      });
      expect(find.byKey(const ValueKey('cost-save')), findsNothing); // closed
    });

    testWidgets('phone ${size.width.toInt()}: the work list and the profit list stack their rows', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(_host(const QuotationWorkDialog(), _Api(ops: true)));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(t.getTopLeft(find.text('COST ENTERED')).dy, greaterThan(t.getBottomLeft(find.textContaining('Q-1  ·')).dy));
      await t.pumpWidget(_host(const QuotationProfitDialog(key: ValueKey('p')), _Api(ceo: true)));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('PKR 275,000'), findsOneWidget);
    });
  }

  testWidgets('the profit list narrows by period and salesperson, and offers both exports', (t) async {
    t.view.physicalSize = const Size(1500, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = _Api(ceo: true);
    await t.pumpWidget(_host(const QuotationProfitDialog(), api));
    await t.pumpAndSettle();
    expect(api.profitCalls.single, '||');
    await t.tap(find.byKey(const ValueKey('profit-period-year')));
    await t.pumpAndSettle();
    final y = DateTime.now().year;
    expect(api.profitCalls.last, '$y-01-01|$y-12-31|');
    await t.tap(find.byKey(const ValueKey('profit-salesperson')));
    await t.pumpAndSettle();
    await t.tap(find.text('Bilal Aziz').last);
    await t.pumpAndSettle();
    expect(api.profitCalls.last, '$y-01-01|$y-12-31|Bilal Aziz');
    await t.tap(find.byKey(const ValueKey('profit-period-all')));
    await t.pumpAndSettle();
    expect(api.profitCalls.last, '||Bilal Aziz');
    expect(find.byKey(const ValueKey('profit-export-excel')), findsOneWidget);
    expect(find.byKey(const ValueKey('profit-export-pdf')), findsOneWidget);
  });

  test('the board page ranks salespeople by profit and lists what is unpaid', () {
    QuotationProfitRow row(String n, String by, String inv, int sale, int profit, int paid) => (
          number: n,
          customer: 'C $n',
          date: '2026-12-01',
          preparedBy: by,
          invoiceNumber: inv,
          profit: QuotationProfit(invoicedPkr: sale, profitPkr: profit, collectedPkr: paid),
        );
    final s = boardSummary([
      row('Q-1', 'Sana Khalid', 'INV-1', 500000, 100000, 500000),
      row('Q-2', 'Bilal Aziz', 'INV-2', 300000, 200000, 100000),
      row('Q-3', 'Sana Khalid', 'INV-3', 400000, 50000, 0),
      row('Q-4', 'Bilal Aziz', '', 0, 0, 0),
    ]);
    expect([for (final p in s.people) '${p.name} ${p.deals} ${p.invoicedPkr} ${p.profitPkr}'],
        ['Bilal Aziz 2 300000 200000', 'Sana Khalid 2 900000 150000']);
    expect([for (final u in s.unpaid) '${u.invoice} ${u.duePkr}'], ['INV-3 400000', 'INV-2 200000']);
    expect(s.unpaidPkr, 600000);
  });

  test('periods are whole months and years; the export ends in the total', () {
    expect(profitPeriod('month', DateTime(2026, 12, 11)), (from: '2026-12-01', to: '2026-12-31'));
    expect(profitPeriod('last', DateTime(2026, 1, 15)), (from: '2025-12-01', to: '2025-12-31'));
    expect(profitPeriod('month', DateTime(2028, 2, 3)), (from: '2028-02-01', to: '2028-02-29'));
    expect(profitPeriod('all', DateTime(2026, 12, 11)), (from: '', to: ''));
    final table = profitExportTable(const [
      (
        number: 'Q-1',
        customer: 'Al Noor Travels',
        date: '2026-12-01',
        preparedBy: 'Sana Khalid',
        invoiceNumber: 'MF-INV-1',
        profit: QuotationProfit(invoicedPkr: 500000, postedCostPkr: 200000, profitPkr: 300000, marginPct: 60, state: 'Profit'),
      ),
    ], const QuotationProfit(invoicedPkr: 500000, postedCostPkr: 200000, profitPkr: 300000, marginPct: 60));
    expect(table.rows.every((r) => r.length == table.headers.length), isTrue);
    expect(table.rows.first.sublist(0, 9),
        ['Q-1', '2026-12-01', 'Al Noor Travels', 'Sana Khalid', 'MF-INV-1', '500000', '200000', '300000', '60.0']);
    expect(table.rows.last.first, 'TOTAL');
    expect(table.rows.last[7], '300000');
  });
}
