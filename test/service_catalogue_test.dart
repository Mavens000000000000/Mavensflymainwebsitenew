// The service catalogue as a selling desk reads it, and the doors of
// the three departments.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/permissions.dart';
import 'package:mavensfly/data/payment_submissions.dart';
import 'package:mavensfly/data/service_catalogue.dart';
import 'package:mavensfly/features/admin/portal/department_portal.dart';
import 'package:mavensfly/features/admin/service_catalogue.dart';

CatalogueItem _item(String id, String category, String name,
        {List<RateLine> rates = const [],
        String state = 'current',
        String availability = 'available',
        String destination = ''}) =>
    CatalogueItem(
        id: id,
        state: state,
        postedBy: 'Omar Farooq',
        sourceDept: 'operations',
        publishedAt: '2026-12-10T08:00:00Z',
        content: RateContent(
            category: category,
            name: name,
            destination: destination,
            rates: rates,
            validFrom: '2026-12-01',
            validTo: '2027-02-28',
            availability: availability));

void main() {
  group('rates', () {
    test('a rate reads as currency, grouped amount and unit', () {
      expect(
          const RateLine(
                  label: 'Double', amount: 1250, currency: 'SAR', unit: 'per night')
              .words,
          'SAR 1,250 per night');
      expect(const RateLine(label: 'Adult', amount: 245000).words,
          'PKR 245,000');
      expect(
          const RateLine(label: 'Fee', amount: 12.5, currency: 'USD').words,
          'USD 12.50');
    });

    test('the card shows the lowest rate of the first currency', () {
      final c = _item('a', 'makkahHotels', 'Swissotel', rates: const [
        RateLine(label: 'Triple', amount: 780, currency: 'SAR'),
        RateLine(label: 'Double', amount: 650, currency: 'SAR'),
        RateLine(label: 'Package', amount: 100, currency: 'USD'),
      ]).content;
      expect(c.fromRate!.label, 'Double');
      expect(c.validity, '2026-12-01 to 2027-02-28');
      expect(const RateContent(category: 'other', name: 'X').validity,
          'No end date');
    });

    test('what the form sends carries no files: they are uploaded apart', () {
      expect(
          const RateContent(category: 'other', name: 'X')
              .toMap()
              .containsKey('files'),
          isFalse);
    });
  });

  group('the catalogue a selling desk searches', () {
    final items = [
      _item('a', 'makkahHotels', 'Swissotel Makkah',
          destination: 'Makkah',
          rates: const [RateLine(label: 'Double room', amount: 650)]),
      _item('b', 'umrahVisa', 'Umrah Visa', state: 'expired'),
      _item('c', 'transportRates', 'GMC Yukon', availability: 'soldOut'),
    ];

    test('by name, city, category or rate label', () {
      expect(filterCatalogue(items, query: 'swiss').single.id, 'a');
      expect(filterCatalogue(items, query: 'makkah').single.id, 'a');
      expect(filterCatalogue(items, query: 'transport').single.id, 'c');
      expect(filterCatalogue(items, query: 'double').single.id, 'a');
      expect(filterCatalogue(items, category: 'umrahVisa').single.id, 'b');
    });

    test('an expired or sold-out rate is not sellable', () {
      expect(filterCatalogue(items, sellableOnly: true).single.id, 'a');
      expect(items[1].sellable, isFalse);
      expect(items[2].sellable, isFalse);
    });

    test('the brochure words name the rate and its last day', () {
      final words = catalogueShareText(items.first);
      expect(words, contains('Swissotel Makkah'));
      expect(words, contains('From PKR 650'));
      expect(words, contains('Valid until 2027-02-28'));
    });

    testWidgets('an expired card says so and still opens', (t) async {
      var opened = 0;
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SizedBox(
                  width: 360,
                  child: SingleChildScrollView(
                    child: CatalogueCard(
                        item: items[1],
                        compared: false,
                        onCompare: (_) {},
                        onOpen: () => opened++,
                        onBrochure: () {},
                        onShare: () {}),
                  )))));
      expect(find.text('EXPIRED'), findsOneWidget);
      expect(find.text('Rate on request'), findsOneWidget);
      expect(find.text('By Omar Farooq, Operations Department'),
          findsOneWidget);
      await t.tap(find.text('View details'));
      expect(opened, 1);
      expect(t.takeException(), isNull);
    });
  });

  group('a rate desk item', () {
    test('its stage is the working copy first, then published', () {
      DeskItem d(Map<String, dynamic> m) => DeskItem.fromMap({'id': 'x', ...m});
      final live = {'category': 'other', 'name': 'X', 'version': 2};
      expect(d({'live': live, 'draftStatus': 'none'}).stage, 'published');
      expect(
          d({'live': live, 'draft': live, 'draftStatus': 'submitted'}).stage,
          'submitted');
      expect(d({'live': live, 'archived': true}).stage, 'archived');
    });

    test('a login that only views is not a rate desk', () {
      expect(const Catalogue(can: {'rates.view': true}).isDesk, isFalse);
      expect(
          const Catalogue(can: {'rates.view': true, 'rates.add': true}).isDesk,
          isTrue);
    });
  });

  group('rate permissions', () {
    StaffMember who(Department d, {String role = ''}) =>
        StaffMember(email: 'x@example.test', name: 'X', department: d, role: role);

    test('Sales reads rates and changes none', () {
      final sales = who(Department.sales);
      expect(staffCan(sales, 'rates.view'), isTrue);
      for (final p in ['add', 'edit', 'upload', 'submit', 'approve', 'publish']) {
        expect(staffCan(sales, 'rates.$p'), isFalse, reason: p);
      }
    });

    test('Operations reads the rates; the Website department maintains '
        'and publishes them', () {
      final ops = who(Department.operations);
      expect(staffCan(ops, 'rates.view'), isTrue);
      for (final p in ['add', 'edit', 'upload', 'submit', 'publish', 'archive']) {
        expect(staffCan(ops, 'rates.$p'), isFalse, reason: p);
      }
      final web = who(Department.digitalMarketing);
      for (final p in ['view', 'add', 'edit', 'upload', 'publish', 'archive']) {
        expect(staffCan(web, 'rates.$p'), isTrue, reason: p);
      }
    });

    test('the manager and the CEO approve and publish', () {
      expect(staffCan(who(Department.sales, role: 'systemAdmin'), 'rates.publish'),
          isTrue);
      expect(staffCan(who(Department.superAdmin), 'rates.approve'), isTrue);
    });

    test('every rate action needs the view permission', () {
      final saved = withPermPrerequisites({'rates.publish': true});
      expect(saved['rates.view'], isTrue);
    });
  });

  group('the three departments', () {
    StaffMember who(Department d) =>
        StaffMember(email: 'x@example.test', name: 'X', department: d);

    test('Sales, Operations and Accounts each have their own door', () {
      expect(workspacesFor(who(Department.sales)), [Workspace.sales]);
      expect(workspacesFor(who(Department.operations)), [Workspace.operations]);
      expect(workspacesFor(who(Department.accounts)), [Workspace.finance]);
    });

    test('a door remembered from before the split opens Sales', () {
      expect(Workspace.byId('salesOps'), Workspace.sales);
      expect(Workspace.byId('operations'), Workspace.operations);
    });
  });

  group('a submitted payment', () {
    test('reads as waiting until Accounts decides', () {
      PaymentSubmission p(String status) => PaymentSubmission.fromMap({
            'id': 'PS-1',
            'invoice': 'INV',
            'amountPkr': 200000,
            'paidOn': '2026-12-01',
            'method': 'Bank Transfer',
            'status': status
          });
      expect(p('pending').statusLabel, 'Verification pending');
      expect(p('pending').open, isTrue);
      expect(p('evidence').open, isTrue);
      expect(p('verified').open, isFalse);
      expect(p('rejected').statusLabel, 'Rejected');
    });

    test('a status hides what the server did not send', () {
      final sales = TransactionStatus.fromMap({
        'invoice': 'INV',
        'totalPkr': 500000,
        'paidPkr': 200000,
        'pendingPkr': 0,
        'outstandingPkr': 300000,
        'badges': {'invoice': 'Accounts posted', 'payment': 'Partially paid'},
      });
      expect(sales.vendors, isNull);
      expect(sales.costPkr, isNull);
      expect(sales.problems, isNull);
      expect(sales.badges.containsKey('vendor'), isFalse);
    });
  });
}
