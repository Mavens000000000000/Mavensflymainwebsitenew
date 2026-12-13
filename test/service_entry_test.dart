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
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/service_entry_dialog.dart';

const _airports = [
  Airport('LHE', 'Lahore', 'Allama Iqbal International Airport', 'PK'),
  Airport('JED', 'Jeddah', 'King Abdulaziz International Airport', 'SA'),
];

Future<void> _pump(WidgetTester t, String service, Size size,
    {EntryTypeBook book = const EntryTypeBook(), StaffMember? me}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      entryTypeBookProvider.overrideWith((ref) => Stream.value(book)),
      partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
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
    await _pump(t, 'hotel', const Size(1400, 1400),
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
}
