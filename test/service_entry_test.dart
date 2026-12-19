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
import 'package:mavensfly/data/sale_agent.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/service_entry_dialog.dart';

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

final _saleBox = find.byWidgetPredicate((w) =>
    w is DropdownButtonFormField<String> &&
    w.key is ValueKey<String> &&
    (w.key! as ValueKey<String>).value.startsWith('entry-sale-agent-'));

Future<void> _pickSaleAgent(WidgetTester t, String label) async {
  await t.ensureVisible(_saleBox);
  await t.tap(_saleBox);
  await t.pumpAndSettle();
  await t.tap(find.text(label).last);
  await t.pumpAndSettle();
}

StaffMember _person(String e, String n, Department d) => StaffMember(
    email: e, name: n, department: d, perms: const {}, permsConfigured: true);
final _sana = _person('sana.sales@example.test', 'Sana Khalid', Department.sales);
final _nida =
    _person('nida.accounts@example.test', 'Nida Akram', Department.accounts);
final _hina = _person('hina.hr@example.test', 'Hina Malik', Department.hr);

/// Saves into a list instead of the database.
class _Repo extends AdminRepo {
  _Repo() : super(null);
  final saved = <InvoiceDoc>[];
  @override
  Future<InvoiceSaveResult> saveInvoice(InvoiceDoc doc,
      {String? existingId}) async {
    saved.add(doc);
    return InvoiceSaveResult(id: 'id-${saved.length}', ledgerPosted: true);
  }
}

/// Add entry opened by [me], with the staff and the saved accounts given.
Future<_Repo> _openEntry(WidgetTester t, StaffMember me,
    {List<Party> parties = const []}) async {
  t.view.physicalSize = const Size(1400, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final repo = _Repo();
  await t.pumpWidget(ProviderScope(
    overrides: [
      entryTypeBookProvider.overrideWith((ref) => Stream.value(
          EntryTypeBook.fromMap({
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
          }))),
      partiesProvider.overrideWith((ref) => Stream.value(parties)),
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      staffListProvider
          .overrideWith((ref) => Stream.value([_sana, _nida, _hina])),
      invoicesProvider.overrideWith((ref) => Stream.value(const <InvoiceDoc>[])),
      rateTableProvider.overrideWith((ref) => Stream.value(RateTable.empty)),
      adminRepoProvider.overrideWithValue(repo),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const ServiceEntryDialog(
                    initialService: 'c1', airports: _airports)),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await t.pumpAndSettle();
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
  return repo;
}

/// Fills the form with one priced service.
Future<void> _visa(WidgetTester t) async {
  Finder input(String k) => find.descendant(
      of: find.byKey(ValueKey(k)), matching: find.byType(TextField));
  final box = find.byKey(const ValueKey('entry-f1'));
  await t.enterText(
      t.widget(box) is TextField ? box : input('entry-f1').first, 'P-300');
  await t.enterText(find.byKey(const ValueKey('entry-amount')), '40000');
  await t.pumpAndSettle();
}

Future<void> _customer(WidgetTester t, String name) async {
  await t.tap(find.descendant(
          of: find.byWidgetPredicate((w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('entry-customer-')),
          matching: find.byType(TextField))
      .first);
  await t.pumpAndSettle();
  await t.tap(find.text(name).hitTestable().last);
  await t.pumpAndSettle();
}

void main() {
  group('the Sale agent box (owner, 19 Dec 2026)', () {
    testWidgets('Accounts sees the sale agents only; the customer\'s linked '
        'sale agent is offered and credited', (t) async {
      final repo = await _openEntry(t, _nida, parties: const [
        Party(
            id: 'a1',
            name: 'Al Noor Travels',
            type: 'agent',
            salesAgent: 'Sana.Sales@example.test'),
      ]);
      expect(find.text('Sale agent *'), findsOneWidget);
      expect(find.text('Choose the sale agent'), findsOneWidget);
      await t.ensureVisible(_saleBox);
      await t.tap(_saleBox);
      await t.pumpAndSettle();
      expect(find.text(kOfficeSaleLabel), findsWidgets);
      expect(find.text('Sana Khalid'), findsWidgets);
      expect(find.text('Nida Akram'), findsNothing);
      expect(find.text('Hina Malik'), findsNothing);
      await t.tap(find.text(kOfficeSaleLabel).last);
      await t.pumpAndSettle();
      await _customer(t, 'Al Noor Travels');
      // A choice made by hand stays; a fresh form takes the link.
      expect(
          t.widget<DropdownButtonFormField<String>>(_saleBox).initialValue,
          '');
      await _visa(t);
      await _pickSaleAgent(t, 'Sana Khalid');
      await t.tap(find.byKey(const ValueKey('entry-save')));
      await t.pumpAndSettle();
      final d = repo.saved.single;
      expect(d.saleAgent, 'sana.sales@example.test');
      expect(d.createdBy, 'sana.sales@example.test');
      expect(d.enteredBy, 'nida.accounts@example.test');
      expect(t.takeException(), isNull);
    });

    testWidgets('a linked customer pre-fills the sale agent', (t) async {
      await _openEntry(t, _nida, parties: const [
        Party(
            id: 'a1',
            name: 'Al Noor Travels',
            type: 'agent',
            salesAgent: 'sana.sales@example.test'),
        Party(
            id: 'a2',
            name: 'Hira Tours',
            type: 'agent',
            salesAgent: 'nida.accounts@example.test'),
      ]);
      await _customer(t, 'Al Noor Travels');
      expect(
          t.widget<DropdownButtonFormField<String>>(_saleBox).initialValue,
          'sana.sales@example.test');
      // Linked to an Accounts login: nobody is offered.
      await _customer(t, 'Hira Tours');
      expect(
          t.widget<DropdownButtonFormField<String>>(_saleBox).initialValue,
          isNull);
    });

    testWidgets('Save asks for the sale agent, and the office sale is filed '
        'under the login', (t) async {
      final repo = await _openEntry(t, _nida, parties: const [
        Party(id: 'c1', name: 'Rafiq Ahmed'),
      ]);
      await _customer(t, 'Rafiq Ahmed');
      await _visa(t);
      await t.tap(find.byKey(const ValueKey('entry-save')));
      await t.pumpAndSettle();
      expect(find.textContaining('Choose the sale agent: the sale counts'), findsOneWidget);
      expect(repo.saved, isEmpty);
      await _pickSaleAgent(t, kOfficeSaleLabel);
      await t.tap(find.byKey(const ValueKey('entry-save')));
      await t.pumpAndSettle();
      final d = repo.saved.single;
      expect(d.saleAgent, '');
      expect(d.createdBy, 'nida.accounts@example.test');
      expect(d.enteredBy, 'nida.accounts@example.test');
    });

    testWidgets('a sale agent is locked to themselves', (t) async {
      await _openEntry(t, _sana);
      expect(find.text('Sale agent'), findsOneWidget);
      final box = t.widget<DropdownButtonFormField<String>>(_saleBox);
      expect(box.initialValue, 'sana.sales@example.test');
      expect(box.onChanged, isNull);
    });
  });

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
    // Owner, 19 Dec 2026: the sale agent is answered before Save goes
    // on (a step added to this test; what it checks is unchanged).
    await t.tap(find.byKey(const ValueKey('entry-save')));
    await t.pumpAndSettle();
    expect(find.textContaining('Choose the sale agent: the sale counts'), findsOneWidget);
    expect(find.byKey(const ValueKey('entry-duplicate')), findsNothing);
    await _pickSaleAgent(t, kOfficeSaleLabel);
    await t.tap(find.byKey(const ValueKey('entry-save')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('entry-duplicate')), findsOneWidget);
    expect(find.textContaining('Invoice MF-1'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('entry-duplicate-back')));
    await t.pumpAndSettle();
    // Still open, both services kept.
    expect(find.byKey(const ValueKey('entry-line-0')), findsOneWidget);
    // Choosing the sale agent scrolled the form: bring the line back.
    await t.ensureVisible(find.byKey(const ValueKey('entry-line-remove-0')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('entry-line-remove-0')));
    await t.pump();
    expect(find.byKey(const ValueKey('entry-line-0')), findsNothing);
    expect(t.takeException(), isNull);
  });
}
