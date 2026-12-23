import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/service_entry_types.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/rate_table.dart';
import 'package:mavensfly/data/rate_table_repo.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/traveller_lists.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/service_entry_dialog.dart';

import 'traveller_register_fixtures.dart';

/// Keeps what the entry saves; nothing reaches a database.
class _Repo extends AdminRepo {
  _Repo() : super(null);
  final saved = <InvoiceDoc>[];
  Object? fail;

  @override
  Future<InvoiceSaveResult> saveInvoice(InvoiceDoc doc,
      {String? existingId}) async {
    if (fail != null) throw fail!;
    saved.add(doc);
    return const InvoiceSaveResult(id: 'inv-1', ledgerPosted: true);
  }
}

/// The server's link of an invoice's travellers, as the entry calls it.
class _Links {
  final calls = <({
    String number,
    List<String> ids,
    List<LinkLine> lines,
    String partyType,
    String agentId,
    String customerName,
  })>[];
  Object? fail;

  Future<void> call({
    required String number,
    List<String> ids = const [],
    List<LinkLine> lines = const [],
    required String partyType,
    String agentId = '',
    String agentName = '',
    String customerName = '',
    String service = '',
    Map<String, num> amounts = const {},
    bool reserve = false,
    String booking = '',
    String allowReason = '',
  }) async {
    calls.add((
      number: number,
      ids: ids,
      lines: lines,
      partyType: partyType,
      agentId: agentId,
      customerName: customerName,
    ));
    if (fail != null && lines.isNotEmpty) throw fail!;
  }
}

const _airports = [
  Airport('LHE', 'Lahore', 'Allama Iqbal International Airport', 'PK'),
  Airport('JED', 'Jeddah', 'King Abdulaziz International Airport', 'SA'),
];

Future<void> _pump(WidgetTester t, String service, Size size,
    {EntryTypeBook book = const EntryTypeBook(),
    StaffMember? me,
    List<InvoiceDoc> invoices = const []}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      entryTypeBookProvider.overrideWith((ref) => Stream.value(book)),
      partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      invoicesProvider.overrideWith((ref) => Stream.value(invoices)),
      rateTableProvider.overrideWith((ref) => Stream.value(RateTable.empty)),
    ],
    child: MaterialApp(
        home: Scaffold(
            body: ServiceEntryDialog(
                initialService: service, airports: _airports))),
  ));
  await t.pumpAndSettle();
}

void main() {
  test('seven services built in; staff types and visa types join them', () {
    final book = EntryTypeBook.fromMap({
      'types': [
        {
          'id': 'c1',
          'label': 'Travel insurance',
          'dept': '',
          'fields': [
            {'key': 'f1', 'label': 'Policy number', 'type': 'text'}
          ]
        }
      ],
      'visaTypes': ['Medical visa', 'work VISA'],
    });
    expect(book.types.map((t) => t.id),
        ['ticket', 'visa', 'umrah', 'hajj', 'hotel', 'transport', 'tour', 'c1']);
    expect(book.visaTypes, contains('Medical visa'));
    expect(book.visaTypes.where((v) => v.toLowerCase() == 'work visa'),
        hasLength(1));
    expect(fieldTypeForLabel('Start date'), 'date');
    expect(fieldTypeForLabel('Nights'), 'int');
    expect(fieldTypeForLabel('Policy number'), 'text');
  });

  test('an entry says what is wrong, and sums itself up for the ledger', () {
    final ticket = kBuiltInEntryTypes.first;
    expect(entryProblem(ticket, {'name': 'Ali'}),
        'From (city or code) is missing.');
    final v = {
      'name': 'Ali Raza',
      'from': 'LHE Lahore',
      'to': 'JED Jeddah',
      'travelDate': '2027-01-10',
      'returnDate': '2027-01-05',
    };
    expect(entryProblem(ticket, v),
        'The return date is before the travel date.');
    v['returnDate'] = '2027-01-20';
    expect(entryProblem(ticket, v), '');
    expect(entrySummary(ticket, v),
        'Air ticket: Ali Raza, LHE Lahore, JED Jeddah, 2027-01-10');
    expect(entryDetails(ticket, v).first, (l: 'Passenger name', v: 'Ali Raza'));
    expect(entryNumber(DateTime(2026, 12, 12, 9, 30, 15)),
        'MF-SE-261212-093015');
  });

  test('a saved entry keeps its service and details; old vouchers have none',
      () {
    final t = FinTxn(
        voucher: VoucherType.sale,
        date: DateTime(2026, 12, 12),
        debitAccountId: 'ar',
        creditAccountId: 'sales_visas',
        amountPkr: 1,
        service: 'visa',
        serviceLabel: 'Visa',
        details: const [(l: 'Visa type', v: 'Work visa')]);
    final back = FinTxn.fromMap('x', t.toMap());
    expect(back.service, 'visa');
    expect(back.details.single, (l: 'Visa type', v: 'Work visa'));
    final old = FinTxn.fromMap('y', (t.toMap()
      ..remove('service')
      ..remove('serviceLabel')
      ..remove('details')));
    expect(old.service, '');
    expect(old.details, isEmpty);
    expect(old.toMap().containsKey('service'), isFalse);
  });

  for (final size in const [Size(1400, 900), Size(390, 800)]) {
    for (final type in kBuiltInEntryTypes) {
      testWidgets('${type.label} form lays out at ${size.width.toInt()} wide',
          (t) async {
        await _pump(t, type.id, size);
        for (final f in type.fields) {
          expect(find.byKey(ValueKey('entry-${f.key}')), findsOneWidget,
              reason: f.label);
        }
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('a staff-made service shows its own fields', (t) async {
    await _pump(t, 'c1', const Size(1400, 900),
        book: EntryTypeBook.fromMap({
          'types': [
            {
              'id': 'c1',
              'label': 'Travel insurance',
              'dept': '',
              'fields': [
                {'key': 'f1', 'label': 'Policy number', 'type': 'text'},
                {'key': 'f2', 'label': 'Start date', 'type': 'date'}
              ]
            }
          ]
        }));
    expect(find.text('TRAVEL INSURANCE DETAILS'), findsOneWidget);
    expect(find.byKey(const ValueKey('entry-f1')), findsOneWidget);
    expect(find.byKey(const ValueKey('entry-f2')), findsOneWidget);
  });

  testWidgets('the airport is found by city and by code, and saving without '
      'the required fields says which, without moving the form', (t) async {
    await _pump(t, 'ticket', const Size(1400, 900));
    Finder input(String k) => find.descendant(
        of: find.byKey(ValueKey(k)), matching: find.byType(TextField));
    await t.tap(input('entry-from'));
    await t.pumpAndSettle();
    await t.enterText(input('entry-from'), 'lah');
    await t.pumpAndSettle();
    await t.tap(find.text('LHE Lahore').hitTestable().last);
    await t.pumpAndSettle();
    await t.tap(input('entry-to'));
    await t.pumpAndSettle();
    await t.enterText(input('entry-to'), 'JED');
    await t.pumpAndSettle();
    await t.tap(find.text('JED Jeddah').hitTestable().last);
    await t.pumpAndSettle();
    expect(t.widget<TextField>(input('entry-from')).controller!.text,
        'LHE Lahore');
    expect(t.widget<TextField>(input('entry-to')).controller!.text,
        'JED Jeddah');
    // every box in the form is the same height
    final heights = {
      for (final k in ['entry-name', 'entry-from', 'entry-travelDate',
          'entry-posting-date', 'entry-amount'])
        t.getSize(k != 'entry-from'
            ? find.byKey(ValueKey(k)) : input(k)).height,
    };
    expect(heights, {48.0});
    final before = t.getTopLeft(find.byKey(const ValueKey('entry-save')));
    await t.tap(find.byKey(const ValueKey('entry-save')));
    await t.pump();
    expect(find.text('Enter the customer or agent.'), findsOneWidget);
    expect(t.getTopLeft(find.byKey(const ValueKey('entry-save'))), before);
  });

  testWidgets('the cost is for Accounts only', (t) async {
    await _pump(t, 'hotel', const Size(1400, 1400));
    expect(find.byKey(const ValueKey('entry-cost')), findsNothing);
  });

  testWidgets('a riyal cost at its rate gives the profit in rupees',
      (t) async {
    await _pump(t, 'hotel', const Size(1400, 2400),
        me: const StaffMember(
            email: 'ceo@example.test',
            name: 'Owner',
            department: Department.superAdmin));
    Finder input(String k) => find.descendant(
        of: find.byKey(ValueKey(k)), matching: find.byType(TextField));
    await t.enterText(find.byKey(const ValueKey('entry-amount')), '50000');
    await t.tap(input('entry-currency'));
    await t.pumpAndSettle();
    await t.tap(find.text('SAR  ·  Saudi riyal').hitTestable().last);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('entry-cost')), '500');
    await t.enterText(find.byKey(const ValueKey('entry-rate')), '75');
    await t.pump();
    final profit = find.byKey(const ValueKey('entry-profit'));
    expect(find.descendant(of: profit, matching: find.textContaining('37,500', findRichText: true)),
        findsOneWidget);
    expect(find.descendant(of: profit, matching: find.textContaining('12,500', findRichText: true)),
        findsOneWidget);
    expect(t.takeException(), isNull);
  });

  InvoiceDoc sold(String number, String who, String title, num pkr,
          {String status = 'unpaid', DateTime? at}) =>
      InvoiceDoc(
          id: number, number: number, customerName: who, phone: '',
          dept: '', status: status, createdAt: at,
          items: [InvoiceItem(title: title, unitPkr: pkr)], createdBy: 'x');

  test('a repeat sale is found by client and service; other clients, '
      'cancelled invoices and old look-alikes are not', () {
    final now = DateTime(2026, 12, 17);
    final books = [
      sold('A1', 'Al Noor Travels', 'Hotel: Ali, Swissotel', 90000, at: now),
      sold('A2', 'al noor travels', 'Visa: Sara, Umrah', 40000, at: now),
      sold('A3', 'Al Noor Travels', 'Visa: Omar, Umrah', 40000,
          at: DateTime(2026, 6, 1)),
      sold('A4', 'Al Noor Travels', 'Hotel: Ali, Swissotel', 90000,
          status: 'cancelled', at: now),
      sold('B1', 'Fly Deals', 'Hotel: Ali, Swissotel', 90000, at: now),
    ];
    List<String> dup(String who, String title, num pkr) =>
        possibleDuplicateSales(
            books, who, [InvoiceItem(title: title, unitPkr: pkr)], now: now);
    // The same line for the same client.
    expect(dup('Al Noor Travels', 'hotel: ali, swissotel', 95000),
        [contains('Invoice A1')]);
    // The same kind of service for the same amount this month.
    expect(dup('Al Noor Travels', 'Visa: Bilal, Umrah', 40000),
        [contains('Invoice A2')]);
    expect(dup('Al Noor Travels', 'Visa: Bilal, Umrah', 45000), isEmpty);
    expect(dup('Someone Else', 'Hotel: Ali, Swissotel', 90000), isEmpty);
    // Twice on the one entry.
    expect(
        possibleDuplicateSales(const [], 'X', const [
          InvoiceItem(title: 'Visa: Sara', unitPkr: 1),
          InvoiceItem(title: 'visa: sara', unitPkr: 2),
        ]),
        [contains('on this entry twice')]);
  });

  testWidgets('services are added one by one, each with its own amount; '
      'a repeat is asked about before anything is saved', (t) async {
    await _pump(t, 'c1', const Size(1400, 1200),
        invoices: [
          sold('MF-1', 'Al Noor Travels', 'Travel insurance: P-100', 5000,
              at: DateTime.now()),
        ],
        book: EntryTypeBook.fromMap({
          'types': [
            {
              'id': 'c1',
              'label': 'Travel insurance',
              'dept': '',
              'fields': [
                {'key': 'f1', 'label': 'Policy number', 'type': 'text'}
              ]
            }
          ]
        }));
    Finder field(String k) => find.descendant(
        of: find.byKey(ValueKey(k)), matching: find.byType(TextField));
    Future<void> type(String k, String v) async {
      final f = find.byKey(ValueKey(k));
      await t.enterText(
          t.widget(f) is TextField ? f : field(k).first, v);
      await t.pump();
    }

    // Nothing typed: there is nothing to add.
    await t.tap(find.byKey(const ValueKey('entry-add-line')));
    await t.pump();
    expect(find.byKey(const ValueKey('entry-line-0')), findsNothing);
    expect(find.byKey(const ValueKey('entry-error')), findsOneWidget);

    await type('entry-f1', 'P-100');
    await type('entry-amount', '5000');
    await t.tap(find.byKey(const ValueKey('entry-add-line')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('entry-line-0')), findsOneWidget);
    expect(find.textContaining('Travel insurance: P-100'), findsOneWidget);
    // The form is clear for the next service.
    expect(
        t.widget<TextField>(find.byKey(const ValueKey('entry-amount')))
            .controller!
            .text,
        '');
    await type('entry-f1', 'P-200');
    await type('entry-amount', '7000');
    expect(t.widget<Text>(find.byKey(const ValueKey('entry-total'))).data,
        'PKR 12,000');

    await t.tap(field('entry-customer-').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Add a new customer or agent…').hitTestable().last);
    await t.pumpAndSettle();
    await t.enterText(
        find.byKey(const ValueKey('entry-ask')), 'Al Noor Travels');
    await t.tap(find.byKey(const ValueKey('entry-ask-ok')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('entry-save')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('entry-duplicate')), findsOneWidget);
    expect(find.textContaining('Invoice MF-1'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('entry-duplicate-back')));
    await t.pumpAndSettle();
    // Still open, both services kept.
    expect(find.byKey(const ValueKey('entry-line-0')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('entry-line-remove-0')));
    await t.pump();
    expect(find.byKey(const ValueKey('entry-line-0')), findsNothing);
    expect(t.takeException(), isNull);
  });

  test('an entry line is linked for its own service, whatever its words say',
      () {
    const items = [
      InvoiceItem(
          title: 'Transport: Ali Raza, Jeddah airport, flight SV701',
          unitPkr: 9000,
          travellers: [LineTraveller(key: 'P:AB1000001', ref: 'list:l1')]),
    ];
    // Read from the words alone, "flight" would file it as a ticket.
    expect(linkLinesOf(items).single.serviceKey, 'ticket');
    expect(linkLinesOf(items, serviceOf: (_) => 'transport').single.serviceKey,
        'transport');
  });

  group('passengers from the Traveller Register (P2.3)', () {
    Future<({_Repo repo, _Links links, FakeRegister reg})> open(
        WidgetTester t) async {
      t.view.physicalSize = const Size(1400, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final repo = _Repo();
      final links = _Links();
      final reg = FakeRegister(const [kAli, kBilal]);
      await t.pumpWidget(ProviderScope(
        overrides: [
          entryTypeBookProvider
              .overrideWith((ref) => Stream.value(const EntryTypeBook())),
          partiesProvider.overrideWith((ref) => Stream.value(const <Party>[
                Party(id: 'AG1', name: 'Al Noor Travels', type: 'agent'),
              ])),
          staffSelfProvider.overrideWith((ref) => Stream.value(null)),
          invoicesProvider
              .overrideWith((ref) => Stream.value(const <InvoiceDoc>[])),
          rateTableProvider
              .overrideWith((ref) => Stream.value(RateTable.empty)),
          travellerRegisterLoaderProvider.overrideWithValue(reg.call),
          adminRepoProvider.overrideWithValue(repo),
          finPermsProvider.overrideWithValue(
              const FinanceUser(email: 'accounts@example.test')),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => showDialog<void>(
                    context: c,
                    builder: (_) => ServiceEntryDialog(
                        initialService: 'tour',
                        airports: _airports,
                        linkTravellers: links.call)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      return (repo: repo, links: links, reg: reg);
    }

    Finder field(String k) => find.descendant(
        of: find.byKey(ValueKey(k)), matching: find.byType(TextField));

    Future<void> pickAli(WidgetTester t) async {
      await t.tap(find.byKey(const ValueKey('entry-pick-traveller')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('traveller-register')), findsOneWidget);
      // Bilal's only record is on another invoice: named, not tickable.
      expect(
          t
              .widget<Checkbox>(
                  find.byKey(const ValueKey('register-tick-P:AB1000004')))
              .onChanged,
          isNull);
      await t.tap(find.byKey(const ValueKey('register-row-P:AB1000001')));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('register-use')));
      await t.pumpAndSettle();
    }

    Future<void> fillAndSave(WidgetTester t) async {
      await t.enterText(find.byKey(const ValueKey('entry-destination')), 'Baku');
      await t.enterText(find.byKey(const ValueKey('entry-amount')), '100000');
      await t.pump();
      await t.tap(field('entry-customer-').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Al Noor Travels').hitTestable().last);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('entry-save')));
      await t.pumpAndSettle();
    }

    testWidgets('the passenger is picked, not typed, and the saved line '
        'links their record for the agent', (t) async {
      final f = await open(t);
      await pickAli(t);
      expect(t.widget<TextField>(find.byKey(const ValueKey('entry-name')))
              .controller!
              .text,
          'Ali Raza');
      expect(find.byKey(const ValueKey('entry-traveller-P:AB1000001')),
          findsOneWidget);
      expect(f.reg.queries.single.pick, isTrue);
      await fillAndSave(t);
      expect(t.takeException(), isNull);
      // Linked first, in the server's transaction, for the agent's account.
      final link = f.links.calls.single;
      expect(link.partyType, 'b2b');
      expect(link.agentId, 'AG1');
      expect(link.customerName, 'Al Noor Travels');
      expect([for (final l in link.lines) '${l.ref}/${l.serviceKey}/${l.amountPkr}'],
          ['list:l1/tour/100000']);
      // Then the invoice, whose line carries the traveller.
      final doc = f.repo.saved.single;
      expect(doc.number, link.number);
      final item = doc.items.single;
      expect(item.title, 'International tour: Ali Raza, Baku');
      expect(item.travellers.single.key, 'P:AB1000001');
      expect(item.travellers.single.ref, 'list:l1');
      expect(item.toMap()['rowId'], 'list:l1');
    });

    testWidgets('a traveller another invoice took meanwhile stops the save, '
        'named; nothing is saved', (t) async {
      final f = await open(t);
      f.links.fail = const PostingFailure(
          'Ali Raza is already on MF-INV-20261219-0003 for Karwan Travels '
          '(Tour)',
          status: 409,
          taken: [
            {'id': 'row:r1', 'samePerson': false, 'invoice': 'MF-INV-20261219-0003'},
          ]);
      await pickAli(t);
      await fillAndSave(t);
      expect(f.repo.saved, isEmpty);
      expect(
          find.text('Not saved. Ali Raza is already on MF-INV-20261219-0003 '
              'for Karwan Travels (Tour)'),
          findsOneWidget);
    });

    testWidgets('an invoice that does not save gives its travellers back',
        (t) async {
      final f = await open(t);
      f.repo.fail = StateError('offline');
      await pickAli(t);
      await fillAndSave(t);
      expect(f.repo.saved, isEmpty);
      expect(f.links.calls, hasLength(2));
      expect(f.links.calls.last.lines, isEmpty);
      expect(f.links.calls.last.ids, isEmpty);
      expect(f.links.calls.last.number, f.links.calls.first.number);
    });

    testWidgets('a traveller taken off the entry is not linked', (t) async {
      final f = await open(t);
      await pickAli(t);
      await t.tap(find.byTooltip('Take off this entry'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('entry-traveller-P:AB1000001')),
          findsNothing);
      await fillAndSave(t);
      expect(f.links.calls, isEmpty);
      expect(f.repo.saved.single.items.single.travellers, isEmpty);
    });
  });
}
