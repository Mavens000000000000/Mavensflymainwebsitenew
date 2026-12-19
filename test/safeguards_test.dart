import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/quotation_agents.dart';
import 'package:mavensfly/data/safeguards_api.dart';
import 'package:mavensfly/features/admin/safeguards.dart';

InvoiceDoc _inv({int unit = 300000, int discount = 0, String name = 'Ahmed'}) =>
    InvoiceDoc(
        id: 'i1',
        number: 'MF-INV-1',
        customerName: name,
        phone: '0300',
        dept: 'umrah',
        discountPkr: discount,
        items: [InvoiceItem(title: 'Umrah', unitPkr: unit)]);

Future<void> _open(WidgetTester t, Future<void> Function(BuildContext) open) async {
  t.view.physicalSize = const Size(1400, 1200);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
      home: Scaffold(
          body: Builder(
              builder: (c) => TextButton(
                  onPressed: () => open(c), child: const Text('go'))))));
  await t.tap(find.text('go'));
  await t.pumpAndSettle();
}

void main() {
  test('a closed month is closed for every date in or before it', () {
    const b = Books(closedThrough: '2026-11');
    expect(b.isClosed(DateTime.utc(2026, 11, 30, 18)), isTrue);
    expect(b.isClosed(DateTime.utc(2026, 10, 1)), isTrue);
    // 1 December in Pakistan is 19:00 UTC on 30 November.
    expect(b.isClosed(DateTime.utc(2026, 11, 30, 19)), isFalse);
    expect(b.isClosed(DateTime.utc(2026, 12, 5)), isFalse);
    expect(const Books().isClosed(DateTime.utc(2020)), isFalse);
    expect(monthName('2026-11'), 'November 2026');
  });

  test('only a change over the limit waits, and never an approver\'s', () {
    const b = Books(approvalLimitPkr: 1000000);
    expect(b.needsApproval(1000000), isFalse);
    expect(b.needsApproval(1000001), isTrue);
    expect(b.needsApproval(-1500000), isTrue);
    expect(const Books(canApprove: true).needsApproval(9000000), isFalse);
  });

  test('the history says what changed, old and new, and nothing else', () {
    final c = invoiceChanges(_inv(), _inv(unit: 280000, discount: 5000));
    expect([for (final x in c) x.field], ['Total', 'Discount', 'Lines']);
    expect(c.first.from, 'Rs 300,000');
    expect(c.first.to, 'Rs 275,000');
    expect(invoiceChanges(_inv(), _inv()), isEmpty);
  });

  test('WhatsApp numbers and links', () {
    expect(whatsappNumber('0300-1234567'), '923001234567');
    expect(whatsappNumber('+92 300 1234567'), '923001234567');
    expect(whatsappNumber('12'), '');
    expect(whatsappLink('0300-1234567', 'Hi & bye'),
        'https://wa.me/923001234567?text=Hi%20%26%20bye');
  });

  test('the reminder names each invoice and the total', () {
    final m = reminderMessage({
      'name': 'Al Noor Travels',
      'duePkr': 500000,
      'invoices': [
        {'number': 'MF-INV-D1', 'duePkr': 200000, 'days': 40},
        {'number': 'MF-INV-D2', 'duePkr': 300000, 'days': 12},
      ],
    });
    expect(m, contains('Al Noor Travels'));
    expect(m, contains('MF-INV-D1'));
    expect(m, contains('(40 days)'));
    expect(m, contains('invoices are'));
    expect(m, contains('Total due'));
  });

  test('an account and an agent carry the sales agent who deals with them',
      () {
    const p = Party(id: 'a', name: 'Al Noor', type: 'agent', salesAgent: 's@x');
    expect(p.toMap()['salesAgent'], 's@x');
    expect(Party.fromMap('a', p.toMap()).salesAgent, 's@x');
    expect(const Party(id: 'b', name: 'B', type: 'agent').toMap()
        .containsKey('salesAgent'), isFalse);
    expect(QuotationAgent.fromMap({'id': 'a', 'name': 'A', 'salesAgent': 's@x'})
        .salesAgent, 's@x');
  });

  // A re-save replaces the whole invoice (set without merge), so every
  // stored field must come back out of toMap (owner, 19 Dec 2026).
  Map<String, dynamic> storedInvoice([Map<String, dynamic> extra = const {}]) =>
      {
        'number': 'MF-INV-X',
        'kind': 'invoice',
        'customerName': 'C',
        'phone': '',
        'dept': 'visas',
        'items': [
          {'title': 'Visa', 'qty': 1, 'unitPkr': 1}
        ],
        'createdBy': 'a@x',
        ...extra,
      };
  Map<String, dynamic> roundTrip(Map<String, dynamic> m) =>
      InvoiceDoc.fromMap('x', m).toMap();

  test('an old invoice re-saved gets no sale agent and no new keys', () {
    final back = roundTrip(storedInvoice());
    expect(InvoiceDoc.fromMap('x', storedInvoice()).saleAgent, isNull);
    for (final k in [
      'saleAgent',
      'enteredBy',
      'postedBy',
      'postingRef',
      'confirmedBy'
    ]) {
      expect(back.containsKey(k), isFalse, reason: k);
    }
    expect(back['createdBy'], 'a@x');
  });

  test('the office sale ("") stays "", a sale agent stays', () {
    expect(roundTrip(storedInvoice({'saleAgent': ''}))['saleAgent'], '');
    expect(roundTrip(storedInvoice({'saleAgent': ''})).containsKey('saleAgent'),
        isTrue);
    expect(roundTrip(storedInvoice({'saleAgent': 's@x'}))['saleAgent'], 's@x');
    expect(
        InvoiceDoc.fromMap('x', roundTrip(storedInvoice({'saleAgent': ''})))
            .saleAgent,
        '');
  });

  test('who entered, posted and confirmed survive a re-save', () {
    final back = roundTrip(storedInvoice({
      'saleAgent': 'd@x',
      'enteredBy': 'e@x',
      'postedBy': 'b@x',
      'postingRef': 'MF-PST-1',
      'confirmedBy': 'c@x',
    }));
    expect(back['saleAgent'], 'd@x');
    expect(back['enteredBy'], 'e@x');
    expect(back['postedBy'], 'b@x');
    expect(back['postingRef'], 'MF-PST-1');
    expect(back['confirmedBy'], 'c@x');
    expect(back['createdBy'], 'a@x');
    // And again: nothing is lost on a second save either.
    final again = roundTrip(back)..remove('createdAt');
    expect(again, {...back}..remove('createdAt'));
  });

  test('a booking carries its sale agent through every copy', () {
    const old = {'number': 'MF-BKG-1', 'createdBy': 'a@x'};
    final none = ConfirmedBooking.fromMap('MF-BKG-1', old);
    expect(none.saleAgent, isNull);
    expect(none.toMap().containsKey('saleAgent'), isFalse);
    expect(none.copyWith(notes: 'n').toMap().containsKey('saleAgent'), isFalse);
    final office = ConfirmedBooking.fromMap('MF-BKG-1', {...old, 'saleAgent': ''});
    expect(office.saleAgent, '');
    expect(office.toMap()['saleAgent'], '');
    final sold =
        ConfirmedBooking.fromMap('MF-BKG-1', {...old, 'saleAgent': 's@x'});
    expect(sold.copyWith(notes: 'n').saleAgent, 's@x');
    expect(sold.rollUp().toMap()['saleAgent'], 's@x');
    expect(none.copyWith(saleAgent: 's@x').toMap()['saleAgent'], 's@x');
    expect(ConfirmedBooking.fromMap('MF-BKG-1', {...old, 'saleAgent': 7})
        .saleAgent, isNull);
  });

  testWidgets('the overdue list shows each party with a reminder button',
      (t) async {
    await _open(
        t,
        (c) => showOverdue(c,
            load: () async => {
                  'days': 7,
                  'invoices': 1,
                  'totalPkr': 200000,
                  'parties': [
                    {
                      'name': 'Al Noor Travels',
                      'agent': true,
                      'phone': '0300-1112223',
                      'duePkr': 200000,
                      'oldestDays': 40,
                      'invoices': [
                        {
                          'number': 'MF-INV-D1',
                          'date': '2026-11-05',
                          'duePkr': 200000,
                          'totalPkr': 300000,
                          'days': 40
                        },
                      ],
                    },
                  ],
                }));
    expect(find.textContaining('1 invoices unpaid for 7 days or more'),
        findsOneWidget);
    expect(find.textContaining('Agent: Al Noor Travels'), findsOneWidget);
    expect(find.textContaining('MF-INV-D1'), findsOneWidget);
    expect(find.byKey(const ValueKey('overdue-remind-Al Noor Travels')),
        findsOneWidget);
  });

  testWidgets('the history lists who, what, old and new', (t) async {
    await _open(
        t,
        (c) => showRecordHistory(c,
            recordId: 'i1',
            number: 'MF-INV-1',
            load: (_) async => [
                  {
                    'at': '2026-12-15T06:00:00Z',
                    'byName': 'Sana',
                    'action': 'edited',
                    'note': '',
                    'changes': [
                      {'field': 'Total', 'from': 'Rs 300,000', 'to': 'Rs 280,000'},
                    ],
                  },
                ]));
    expect(find.text('History of MF-INV-1'), findsOneWidget);
    expect(find.textContaining('Sana · edited'), findsOneWidget);
    expect(find.text('Total: Rs 300,000  ›  Rs 280,000'), findsOneWidget);
  });

  testWidgets('a record with no history says since when it is kept',
      (t) async {
    await _open(
        t,
        (c) => showRecordHistory(c,
            recordId: 'x', number: 'MF-INV-2', load: (_) async => []));
    expect(find.byKey(const ValueKey('history-empty')), findsOneWidget);
  });
}
