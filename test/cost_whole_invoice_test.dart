// A vendor cost that stands in the books and names no service of its
// invoice. The owner's invoice of 22 December: one visa sold for 37,345, its
// cost of 36,100 posted to the vendor, and Costs and vendors said "0 of 1",
// "no cost yet" and "Add cost". The cost had been changed in the Posting
// Center, which wrote the new bill without the line; whoever pressed "Add
// cost" and typed it again owed the vendor 72,200.
//
// Now such a bill is read where it belongs (test/cost_line_of_bill_test.dart
// holds the rule); what nothing tells is said in words, can be put on its
// service, and is asked about before a cost is entered beside it.
//
// The REAL windows and lists run over an in-memory Firestore that refuses
// what firestore.rules refuses (support/cost_desks.dart); every case reads
// the ledger back. Made-up names only.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart' show partiesProvider;
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/safeguards_api.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart'
    show invoiceColumns;
import 'package:mavensfly/features/admin/booking_costing.dart';
import 'package:mavensfly/features/admin/dashboard/ceo_overview.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/uncosted_report.dart';
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

import 'support/cost_desks.dart';

const _n = 'MF-INV-261222-0001';
const _changed = 'COST-Emxy0njle3';

const _visa = InvoiceItem(title: 'Umrah Visa — ZZ Test One', unitPkr: 37345);
const _second = InvoiceItem(title: 'Umrah Visa — ZZ Test Two', unitPkr: 37345);
const _hotel = InvoiceItem(
  title: 'Hotel Makkah, ZZ Test Hotel',
  unitPkr: 90000,
);

/// What the server did until 22 December, 18:28 in Pakistan, when the cost
/// of a posted entry was changed in the Posting Center: the old bill void,
/// and a new one of the same moment with the title of its line and no
/// number.
void _changedInPostingCenter(
  InvoiceDoc inv,
  num amount, {
  String was = '1',
  int line = 0,
}) {
  const moment = '2026-12-22T12:02:47.120Z';
  final old = 'finTxns/$_n-COST-$was';
  store.docs[old] = {
    ...store.docs[old]!,
    'voided': true,
    'voidedAt': moment,
    'voidReason': 'Posted entry edited by ZZ Test Clerk',
  };
  store.docs['finTxns/$_n-$_changed'] = {
    'voucher': 'bill',
    'date': moment,
    'debitAccountId': 'cos_visas',
    'creditAccountId': 'ap',
    'amountPkr': amount,
    'partyId': vendorA.id,
    'dept': inv.dept,
    'invoiceId': inv.id,
    'description':
        'Cost of invoice $_n — ${inv.items[line].title} — '
        '${vendorA.name} — PKR $amount per person × 1 person = PKR $amount',
    'refNo': '$_n-$_changed',
    'currency': 'PKR',
    'fxRate': 1,
    'amountFx': 0,
    'createdBy': 'clerk@example.test',
    'createdAt': moment,
    'voided': false,
    'approved': true,
    'reconciled': false,
  };
}

/// A cost on no service as it was written before the bill said so itself.
void _wordless(InvoiceDoc inv, String n, num amount) {
  put(inv, n, amount, line: null);
  final path = 'finTxns/$_n-COST-$n';
  store.docs[path] = {
    ...store.docs[path]!,
    'description': '${store.docs[path]!['description']}'.replaceFirst(
      ' — For the whole invoice',
      '',
    ),
  };
}

/// The bills that stand: `COST-2 36100 line 1`, `COST-3 5000 whole`.
List<String> _standing() => [
  for (final bills in standingCostBills(txns()).values)
    for (final b in bills)
      '${b.refNo.substring(_n.length + 1)} ${b.amountPkr} '
          '${switch (costLineIndexOf(b.description)) {
            final int i => 'line ${i + 1}',
            null => b.description.contains(' — For the whole invoice') ? 'whole' : 'no words',
          }}',
]..sort();

void main() {
  setUpAll(() async => store = await installMemFirestore());
  setUp(() => store.clear());

  late Desk ceo;

  /// The CEO's desk, with [inv] on the lists.
  Future<void> desk(
    WidgetTester t,
    InvoiceDoc inv, {
    List<Party> vendors = const [vendorA, vendorB],
    Books books = const Books(),
  }) async {
    houseRules();
    ceo = Desk('ceo', ceo: true);
    await office(t, [ceo], invoices: [inv], vendors: vendors, books: books);
  }

  /// The words under [key] on the desk; '' when there are none.
  String said(WidgetTester t, String key) =>
      has(ceo, key) ? t.widget<Text>(byKey(ceo, key)).data ?? '' : '';
  Finder words(String part) => on(ceo, find.textContaining(part));

  group('one visa, its cost changed in the Posting Center to 36,100:', () {
    late InvoiceDoc inv;
    Future<void> owners(WidgetTester t) async {
      inv = invoice('0001', [_visa]);
      put(inv, '1', 77);
      _changedInPostingCenter(inv, 36100);
      await desk(t, inv);
      expect(owed(), 36100);
    }

    testWidgets('1 of 1, and no second cost is invited', (t) async {
      await owners(t);
      await costsWindow(t, ceo, inv);
      expect(said(t, 'cost-progress'), '1 of 1');
      expect(said(t, 'cost-total'), 'PKR 36,100');
      expect(said(t, 'cost-profit'), 'PKR 1,245');
      // The Posting Center wrote "PKR 36100": the screen has the comma.
      expect(
        words(
          'Costing added · ${vendorA.name} · PKR 36,100 per person × 1 '
          'person = PKR 36,100',
        ),
        findsOneWidget,
      );
      expect(words('Add cost'), findsNothing);
      expect(words('no cost'), findsNothing);
      expect(words('whole invoice'), findsNothing);
      // The Posting Center only changes the cost of a service.
      expect(has(ceo, 'cost-line-unsaid-0'), isFalse);
    });

    testWidgets('Service Costing lists no missing cost', (t) async {
      await owners(t);
      await missingCosts(t, ceo);
      expect(words('Missing costs (0)'), findsOneWidget);
      expect(
        words('Every service on every invoice has a vendor cost.'),
        findsOneWidget,
      );
      expect(has(ceo, 'uncosted-$_n'), isFalse);
      expect(has(ceo, 'costs-to-check'), isFalse);
    });

    testWidgets('corrected here, the new bill takes its place and names '
        'the service', (t) async {
      await owners(t);
      await costsWindow(t, ceo, inv);
      final asked = await correct(t, ceo, 'cost-line-edit-0', '36000');
      expect(asked, startsWith('Change this cost?'));
      expect(asked, contains('$_n-$_changed (PKR 36,100) is cancelled'));
      expect(_standing(), ['COST-2 36000 line 1']);
      expect(owed(), 36000);
      expect(said(t, 'cost-progress'), '1 of 1');
    });

    testWidgets('the booking shows it on its service and asks for no '
        'vendor', (t) async {
      await owners(t);
      ceo.screen.value = SingleChildScrollView(
        child: BookingCostingPanel(
          booking: ConfirmedBooking(
            number: 'MF-BKG-261222-0001',
            customerName: inv.customerName,
            invoiceNumber: _n,
            dept: 'visas',
            components: [
              BookingComponent(
                id: 'inv1',
                kind: 'visa',
                sellPkr: 37345,
                fields: {'title': _visa.title},
              ),
            ],
          ),
          canManage: true,
        ),
      );
      await settle(t);
      expect(words('Costing added · ${vendorA.name}'), findsOneWidget);
      expect(has(ceo, 'booking-cost-vendor-inv1'), isFalse);
      expect(words('Posted on the invoice'), findsNothing);
    });

    // The lists hold the newest 250 invoices: Costs and vendors of an older
    // one is opened by the number in its bill.
    testWidgets('its window opens from the bill when the invoice is not on '
        'the lists', (t) async {
      inv = invoice('0001', [_visa]);
      put(inv, '1', 77);
      _changedInPostingCenter(inv, 36100);
      houseRules();
      ceo = Desk('ceo', ceo: true);
      await office(t, [ceo]);
      await entry(t, ceo, '$_n-$_changed');
      await press(t, ceo, 'voucher-detail-costs');
      expect(on(ceo, find.byType(InvoiceCostsDialog)), findsOneWidget);
      expect(said(t, 'cost-progress'), '1 of 1');
    });

    // The invoice form posts the cost named on its line when it is saved.
    // The same vendor and amount is that cost; another amount corrects it.
    for (final (amount, stand) in [
      (36100, ['$_changed 36100 no words']),
      (36500, ['COST-2 36500 line 1']),
    ]) {
      testWidgets('the invoice form with a cost of $amount leaves one bill', (
        t,
      ) async {
        await owners(t);
        await t.runAsync(
          () => postServiceCostLinks(
            writer: freshWriter(ceo),
            invoice: inv,
            invoiceId: inv.id,
            costs: [
              (
                lineIndex: 0,
                link: (
                  vendorId: vendorA.id,
                  vendorName: vendorA.name,
                  service: 'visas',
                  currency: 'PKR',
                  fxAmount: amount,
                  fxRate: 1,
                  amountPkr: amount,
                  persons: 1,
                  perPersonFx: amount,
                  perPersonPkr: amount,
                  perVehicle: false,
                  working: '',
                ),
              ),
            ],
            existingTxns: txns(),
            by: ceo.email,
            approved: true,
          ),
        );
        expect(_standing(), stand);
        expect(owed(), amount);
      });
    }
  });

  testWidgets('a cost read as the one of the service, which it is not, is '
      'put on no service', (t) async {
    // An extra posted before the words existed, on an invoice of one visa.
    final inv = invoice('0001', [_visa]);
    _wordless(inv, '1', 5000);
    await desk(t, inv);
    await costsWindow(t, ceo, inv);
    expect(said(t, 'cost-progress'), '1 of 1');
    expect(
      said(t, 'cost-line-unsaid-0'),
      '$_n-COST-1 does not say which service it was for. If it is an extra '
      'and not the cost of this service, press Edit, then “A cost not listed '
      'above”.',
    );
    await press(t, ceo, 'cost-line-edit-0');
    await press(t, ceo, 'cost-other');
    await press(t, ceo, 'cost-post');
    expect(await yes(t, ceo), startsWith('Change this cost?'));
    expect(_standing(), ['COST-2 5000 whole']);
    expect(owed(), 5000);
    expect(said(t, 'cost-progress'), '0 of 1');
    expect(words('Add cost'), findsOneWidget);
    expect(has(ceo, 'cost-line-unsaid-0'), isFalse);
    // The visa has no cost, and the list says so.
    await missingCosts(t, ceo);
    expect(words('Missing costs (1)'), findsOneWidget);
  });

  testWidgets('"A cost not listed above" says so in the bill, and is never '
      'taken for the cost of the one service', (t) async {
    final inv = invoice('0001', [_visa]);
    await desk(t, inv);
    await costsWindow(t, ceo, inv);
    await fill(t, ceo, 'cost-other', '5000');
    await press(t, ceo, 'cost-post');
    expect(await yes(t, ceo), startsWith('Post this cost?'));
    expect(
      txns().single.description,
      'Cost of invoice $_n — Visa — ${vendorA.name} — For the whole invoice',
    );
    expect(said(t, 'cost-progress'), '0 of 1');
    expect(
      words('PKR 5,000 is posted for the whole invoice, not for one service.'),
      findsOneWidget,
    );
    expect(words('no cost of its own yet'), findsOneWidget);
    expect(words('Add cost'), findsOneWidget);
  });

  group('a cost of the whole invoice', () {
    late InvoiceDoc inv;

    /// Two visas, and a cost of 36,100 nothing tells the traveller of.
    Future<void> twoVisas(
      WidgetTester t, {
      List<Party> vendors = const [vendorA, vendorB],
      Books books = const Books(),
      DateTime? at,
    }) async {
      inv = invoice('0001', [_visa, _second]);
      put(inv, '1', 36100, line: null, at: at);
      await desk(t, inv, vendors: vendors, books: books);
    }

    testWidgets('is said in words, and put on the service it paid for: the '
        'vendor is owed the same', (t) async {
      await twoVisas(t);
      await costsWindow(t, ceo, inv);
      expect(said(t, 'cost-progress'), '0 of 2');
      expect(
        words(
          'PKR 36,100 is posted for the whole invoice, not for one '
          'service.',
        ),
        findsOneWidget,
      );
      expect(words('${vendorA.name} · $_n-COST-1'), findsWidgets);
      expect(words('no cost of its own yet'), findsNWidgets(2));

      await press(t, ceo, 'cost-say-which-$_n-COST-1');
      expect(question(t, ceo), contains('Which service did it pay for?'));
      expect(
        question(t, ceo),
        contains('What the vendor is owed stays the same.'),
      );
      await press(t, ceo, 'cost-which-1');
      final asked = await yes(t, ceo);
      expect(asked, startsWith('Change this cost?'));
      expect(
        asked,
        contains(
          '$_n-COST-1 (PKR 36,100) is cancelled and PKR 36,100 to '
          '${vendorA.name} is posted in its place as $_n-COST-2.',
        ),
      );

      expect(entries(), ['COST-1', 'COST-1-REV', 'COST-2']);
      expect(_standing(), ['COST-2 36100 line 2']);
      expect(owed(), 36100);
      final [was, now] = [
        for (final x in txns().where((x) => x.voucher == VoucherType.bill)) x,
      ]..sort((a, b) => a.refNo.compareTo(b.refNo));
      expect(now.date, was.date, reason: 'it stays on its day');
      expect(said(t, 'cost-progress'), '1 of 2');
      expect(words('whole invoice'), findsNothing);
      expect(words('no cost yet'), findsOneWidget);
    });

    // Money paid on a bill that is corrected stays on the vendor's account
    // and pays no other bill by itself, so "Pay a vendor" offers the new
    // one again.
    testWidgets('and paid already: the question says not to pay it twice', (
      t,
    ) async {
      await twoVisas(t);
      store.docs['finTxns/MF-PV-261223-0001-1'] = FinTxn(
        voucher: VoucherType.payment,
        date: DateTime(2026, 12, 23),
        debitAccountId: 'ap',
        creditAccountId: 'bank',
        amountPkr: 36100,
        partyId: vendorA.id,
        refNo: 'MF-PV-261223-0001',
        billId: '$_n-COST-1',
        approved: true,
      ).toMap();
      store.changes.add(null);
      await settle(t);
      expect(owed(), 0);
      await costsWindow(t, ceo, inv);
      await press(t, ceo, 'cost-say-which-$_n-COST-1');
      await press(t, ceo, 'cost-which-0');
      expect(
        await yes(t, ceo),
        contains(
          'PKR 36,100 is paid on $_n-COST-1 already and stays on the account '
          'of ${vendorA.name}. Pay a vendor lists $_n-COST-2 as not paid all '
          'the same: do not pay it a second time.',
        ),
      );
      expect(_standing(), ['COST-2 36100 line 1']);
      expect(owed(), 0);
    });

    // A total is shared over the persons of a line, and a hotel has ways of
    // its own: the bill that takes the place of the old one is the same.
    testWidgets('of three persons, or for a hotel in riyals: the new bill is '
        'the same to the paisa', (t) async {
      const three = InvoiceItem(title: 'Umrah Visa', qty: 3, unitPkr: 40000);
      const stay = InvoiceItem(
        title: 'Hotel Makkah: ZZ Test Residence - Quad - 10 nights',
        unitPkr: 300000,
        details: [
          ItemDetail('Nights', '10'),
          ItemDetail('Rooms', '1'),
          ItemDetail('Guests', '4'),
        ],
      );
      inv = invoice('0001', [three, stay], dept: 'umrah');
      put(inv, '1', 100000, line: null);
      put(
        inv,
        '2',
        pkrFor(1234.56, 77.35),
        line: null,
        service: 'hotels',
        party: vendorB.id,
      );
      store.docs['finTxns/$_n-COST-2'] = {
        ...store.docs['finTxns/$_n-COST-2']!,
        'currency': 'SAR',
        'amountFx': 1234.56,
        'fxRate': 77.35,
      };
      await desk(t, inv);
      await costsWindow(t, ceo, inv);
      for (final (n, line) in [(1, 0), (2, 1)]) {
        await press(t, ceo, 'cost-say-which-$_n-COST-$n');
        await press(t, ceo, 'cost-which-$line');
        await yes(t, ceo);
        expect(error(t, ceo), '');
      }
      List<Object?> facts(int n) {
        final b = txns().firstWhere((x) => x.refNo == '$_n-COST-$n');
        return [b.amountPkr, b.currency, b.amountFx, b.fxRate, b.partyId];
      }

      expect(facts(3), facts(1));
      expect(facts(4), facts(2));
      expect(said(t, 'cost-progress'), '2 of 2');
    });

    testWidgets('and nothing is written when the question is left', (t) async {
      await twoVisas(t);
      await costsWindow(t, ceo, inv);
      await press(t, ceo, 'cost-say-which-$_n-COST-1');
      await answer(t, ceo, 'Cancel');
      expect(has(ceo, 'cost-post'), isFalse);
      await press(t, ceo, 'cost-say-which-$_n-COST-1');
      await press(t, ceo, 'cost-which-0');
      await answer(t, ceo, 'Cancel');
      expect(entries(), ['COST-1']);
    });

    testWidgets('to a vendor who is switched off since', (t) async {
      const off = Party(
        id: 'VE-A',
        name: 'ZZ Test Desk',
        type: 'vendor',
        services: ['visas'],
        enabled: false,
      );
      await twoVisas(t, vendors: const [off, vendorB]);
      await costsWindow(t, ceo, inv);
      await press(t, ceo, 'cost-say-which-$_n-COST-1');
      await press(t, ceo, 'cost-which-0');
      await yes(t, ceo);
      expect(error(t, ceo), '');
      expect(_standing(), ['COST-2 36100 line 1']);
      expect(owed(), 36100);
    });

    testWidgets('of a month that is closed: refused in words, and put there '
        'on a later day', (t) async {
      closeNovember();
      await twoVisas(
        t,
        at: DateTime(2026, 11, 28, 11),
        books: const Books(closedThrough: '2026-11'),
      );
      await costsWindow(t, ceo, inv);
      await press(t, ceo, 'cost-say-which-$_n-COST-1');
      await press(t, ceo, 'cost-which-0');
      expect(question(t, ceo), '');
      expect(
        error(t, ceo),
        startsWith(
          'November 2026 is closed, so no cost can be dated in it. '
          'Nothing was changed. Choose a later cost date',
        ),
      );
      expect(entries(), ['COST-1']);
      expect(has(ceo, 'cost-post'), isTrue, reason: 'the form stays open');
    });

    group('and "Add cost" on a service asks first:', () {
      testWidgets('left, nothing is opened and nothing posted', (t) async {
        await twoVisas(t);
        await costsWindow(t, ceo, inv);
        await press(t, ceo, 'cost-line-0');
        final asked = question(t, ceo);
        expect(asked, startsWith('Is it a cost that is posted already?'));
        expect(asked, contains('PKR 36,100 is posted for the whole invoice'));
        expect(asked, contains('${vendorA.name} · $_n-COST-1'));
        expect(asked, contains('Service: Umrah Visa — ZZ Test One.'));
        expect(asked, contains('would be owed the cost twice'));
        await answer(t, ceo, 'Cancel');
        expect(has(ceo, 'cost-post'), isFalse);
        expect(entries(), ['COST-1']);
      });

      testWidgets('yes, it paid for this service: it is put there', (t) async {
        await twoVisas(t);
        await costsWindow(t, ceo, inv);
        await press(t, ceo, 'cost-line-0');
        await answer(t, ceo, 'Yes, it paid for this service');
        expect(await yes(t, ceo), startsWith('Change this cost?'));
        expect(_standing(), ['COST-2 36100 line 1']);
        expect(owed(), 36100);
      });

      testWidgets('no, another cost of the same vendor: the question before '
          'the posting names what he is owed already', (t) async {
        await twoVisas(t);
        await costsWindow(t, ceo, inv);
        await press(t, ceo, 'cost-line-0');
        await answer(t, ceo, 'No, add another cost');
        await pickVendor(t, ceo);
        await type(t, ceo, 'cost-amount', '36100');
        await press(t, ceo, 'cost-post');
        final asked = question(t, ceo);
        expect(asked, startsWith('Post one more cost to this vendor?'));
        expect(
          asked,
          contains(
            '${vendorA.name} has PKR 36,100 on this invoice already '
            '($_n-COST-1), posted for the whole invoice and not for one '
            'service. With this cost it is PKR 72,200. Go on only if this is '
            'another cost.',
          ),
        );
        await answer(t, ceo, 'Cancel');
        expect(entries(), ['COST-1']);
        await press(t, ceo, 'cost-post');
        await yes(t, ceo);
        expect(_standing(), ['COST-1 36100 whole', 'COST-2 36100 line 1']);
        // Asked once for each cost, not at every service.
        await press(t, ceo, 'cost-line-1');
        expect(question(t, ceo), '');
        expect(has(ceo, 'cost-post'), isTrue);
      });

      testWidgets('to another vendor the posting is asked as always', (
        t,
      ) async {
        await twoVisas(t);
        await costsWindow(t, ceo, inv);
        await press(t, ceo, 'cost-line-0');
        await answer(t, ceo, 'No, add another cost');
        await pickVendor(t, ceo, name: vendorB.name);
        await type(t, ceo, 'cost-amount', '35000');
        await press(t, ceo, 'cost-post');
        final asked = await yes(t, ceo);
        expect(asked, startsWith('Post this cost?'));
        expect(asked, isNot(contains('already')));
        expect(owed(vendorB.id), 35000);
      });

      testWidgets('a cost of another service is no cost of this one', (
        t,
      ) async {
        inv = invoice('0001', [_visa, _hotel], dept: 'umrah');
        put(inv, '1', 80000, line: null, service: 'hotels');
        put(inv, '2', 9000, line: null, service: 'transport');
        await desk(t, inv);
        await costsWindow(t, ceo, inv);
        await press(t, ceo, 'cost-line-0');
        expect(question(t, ceo), '');
        expect(has(ceo, 'cost-post'), isTrue);
        // The transfer fits neither: it can only be read, not placed here.
        expect(has(ceo, 'cost-say-which-$_n-COST-1'), isTrue);
        expect(has(ceo, 'cost-whole-$_n-COST-2'), isTrue);
        expect(has(ceo, 'cost-say-which-$_n-COST-2'), isFalse);
      });
    });

    // Another desk posts a cost for the whole invoice while the question
    // is open: what the question said is no longer so.
    testWidgets('that comes in while the question is open stops the posting', (
      t,
    ) async {
      inv = invoice('0001', [_visa, _second]);
      await desk(t, inv);
      await costsWindow(t, ceo, inv);
      await fill(t, ceo, 'cost-line-0', '36100');
      await press(t, ceo, 'cost-post');
      expect(question(t, ceo), startsWith('Post this cost?'));
      ceo.behind = true;
      put(inv, '1', 36100, line: null);
      await yes(t, ceo);
      expect(
        error(t, ceo),
        '${vendorA.name} has PKR 36,100 on this invoice already ($_n-COST-1), '
        'posted for the whole invoice and not for one service. Nothing was '
        'posted now. Press again only if this is another cost.',
      );
      expect(entries(), ['COST-1']);
      ceo.catchUp();
      await settle(t);
      await press(t, ceo, 'cost-post');
      expect(
        question(t, ceo),
        startsWith('Post one more cost to this vendor?'),
      );
    });

    testWidgets('"Post same cost on all" names it too', (t) async {
      inv = invoice('0001', [_visa, _second, _hotel], dept: 'umrah');
      put(inv, '1', 36100, line: null);
      await desk(t, inv);
      await costsWindow(t, ceo, inv);
      await press(t, ceo, 'cost-line-0');
      await answer(t, ceo, 'No, add another cost');
      await pickVendor(t, ceo);
      await type(t, ceo, 'cost-amount', '36000');
      await press(t, ceo, 'cost-post-all');
      final asked = question(t, ceo);
      expect(asked, startsWith('Post this cost on 2 services?'));
      expect(asked, contains('With this cost it is PKR 108,100.'));
    });
  });

  // The invoices list: "1/1" beside the state of the cost, and what the
  // profit is worth.
  group('the Cost and Profit columns of the invoices list', () {
    Future<(String, String)> cell(
      WidgetTester t,
      InvoiceDoc inv,
      String column,
      String key,
    ) async {
      final columns = invoiceColumns(
        costStates: costStateByInvoice(txns()),
        costBills: costLinesByInvoice(txns()),
        costTotals: ledgerCostByInvoice(txns()),
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) =>
                  columns.firstWhere((c) => c.id == column).cell!(context, inv),
            ),
          ),
        ),
      );
      final tip = t.widget<Tooltip>(find.byType(Tooltip).first).message ?? '';
      final box = find.byKey(ValueKey(key));
      final texts = box.evaluate().single.widget is Text
          ? [t.widget<Text>(box)]
          : t.widgetList<Text>(
              find.descendant(of: box, matching: find.byType(Text)),
            );
      return ([for (final w in texts) w.data ?? ''].join(' / '), tip);
    }

    testWidgets('a cost changed in the Posting Center: 1/1, and a margin', (
      t,
    ) async {
      final inv = invoice('0001', [_visa]);
      put(inv, '1', 77);
      _changedInPostingCenter(inv, 36100);
      final (progress, meaning) = await cell(
        t,
        inv,
        'cost',
        'invoice-cost-progress-$_n',
      );
      expect(progress, '1/1');
      expect(meaning, isNot(contains('whole invoice')));
      final (profit, worth) = await cell(
        t,
        inv,
        'profit',
        'invoice-profit-$_n',
      );
      expect(profit, endsWith(' / 3.3% margin'));
      expect(worth, isNot(contains('will fall')));
    });

    testWidgets('a cost of the whole invoice is said to be one', (t) async {
      final inv = invoice('0001', [_visa, _second]);
      _wordless(inv, '1', 36100);
      final (progress, meaning) = await cell(
        t,
        inv,
        'cost',
        'invoice-cost-progress-$_n',
      );
      expect(progress, '0/2');
      expect(
        meaning,
        endsWith(
          'PKR 36,100 is posted for the whole invoice, not for one service.',
        ),
      );
      // One cost for two services: at least one of them has none.
      var (profit, worth) = await cell(t, inv, 'profit', 'invoice-profit-$_n');
      expect(profit, endsWith(' / cost incomplete'));
      expect(worth, contains('Some services have no cost yet'));
      // One for each: they may all be there.
      _wordless(inv, '2', 36100);
      (profit, worth) = await cell(t, inv, 'profit', 'invoice-profit-$_n');
      expect(profit, endsWith(' / whole invoice cost'));
      expect(worth, contains('it is not known whether every service has'));
    });
  });

  group('Service Costing', () {
    // The review of this list: 3,000 for a pick-up took an invoice of five
    // services, none of them costed, off the list, both dashboards and the
    // morning notice.
    testWidgets('five services without a cost, and 3,000 for a pick-up: all '
        'five are still missing', (t) async {
      const five = [
        InvoiceItem(title: 'Hotel Madinah, ZZ Test Plaza', unitPkr: 344000),
        InvoiceItem(title: 'Hotel Makkah, ZZ Test Tower', unitPkr: 178600),
        _visa,
        InvoiceItem(title: 'Transport · Jeddah to Makkah', unitPkr: 45000),
        InvoiceItem(title: 'Air ticket LHE to JED', unitPkr: 245000),
      ];
      final inv = invoice('0001', five, dept: 'umrah');
      await desk(t, inv);
      await costsWindow(t, ceo, inv);
      await fill(t, ceo, 'cost-other', '3000');
      await press(t, ceo, 'cost-post');
      expect(await yes(t, ceo), startsWith('Post this cost?'));
      await missingCosts(t, ceo);
      expect(words('Missing costs (1)'), findsOneWidget);
      expect(words('0 of 5 costed'), findsOneWidget);
      expect(words('PKR 849,945 not costed'), findsOneWidget);
      for (final i in five) {
        expect(words('• ${i.title}'), findsOneWidget);
      }
      expect(
        words('PKR 3,000 is posted for the whole invoice'),
        findsOneWidget,
      );
      expect(has(ceo, 'costs-to-check'), isFalse, reason: 'said once');
      expect(
        CeoFigures(
          invoices: [inv],
          txns: txns(),
          accounts: const [],
          now: DateTime(2026, 12, 23),
        ).uncostedSales,
        1,
      );
    });

    testWidgets('two visas and one cost that says nothing: one of them is '
        'missing, and it is put right from the list', (t) async {
      final inv = invoice('0001', [_visa, _second]);
      _wordless(inv, '1', 36100);
      await desk(t, inv);
      await missingCosts(t, ceo);
      expect(words('Missing costs (1)'), findsOneWidget);
      expect(words('0 of 2 costed'), findsOneWidget);
      expect(
        words(
          'PKR 36,100 is posted for the whole invoice, not for one '
          'service.',
        ),
        findsOneWidget,
      );
      expect(words('${vendorA.name} · $_n-COST-1'), findsOneWidget);
      expect(has(ceo, 'costs-to-check'), isFalse, reason: 'said once');

      // The window opens on the question itself.
      await press(t, ceo, 'costs-say-which-$_n-COST-1');
      expect(on(ceo, find.byType(InvoiceCostsDialog)), findsOneWidget);
      expect(question(t, ceo), startsWith('Which service did it pay for?'));
      await press(t, ceo, 'cost-which-0');
      await yes(t, ceo);
      expect(_standing(), ['COST-2 36100 line 1']);
      expect(owed(), 36100);
      await t.tap(on(ceo, find.text('Close')).last);
      await settle(t);

      // Of two visas one has its cost now: the other is a missing cost.
      expect(words('Missing costs (1)'), findsOneWidget);
      expect(words('1 of 2 costed'), findsOneWidget);
      expect(words('is posted for'), findsNothing);
    });

    testWidgets('two visas and two costs that say nothing: nothing is '
        'missing, and it stands under "Costs to look at" until each is on '
        'its visa', (t) async {
      final inv = invoice('0001', [_visa, _second]);
      _wordless(inv, '1', 36100);
      _wordless(inv, '2', 36200);
      await desk(t, inv);
      await missingCosts(t, ceo);
      expect(words('Missing costs (0)'), findsOneWidget);
      expect(
        words(
          'Every invoice has its costs, but 1 has a cost that does not say '
          'which service it paid for: see “Costs to look at” below.',
        ),
        findsOneWidget,
      );
      expect(words('No missing costs'), findsNothing);
      expect(words('Every service on every invoice has'), findsNothing);
      expect(words('Costs to look at (1)'), findsOneWidget);
      expect(words('is posted for the whole invoice'), findsNWidgets(2));
      expect(words('No cost of their own:'), findsOneWidget);
      expect(words('• ${_visa.title}'), findsOneWidget);
      expect(words('• ${_second.title}'), findsOneWidget);

      for (final (n, line) in [(1, 0), (2, 1)]) {
        await press(t, ceo, 'costs-say-which-$_n-COST-$n');
        await press(t, ceo, 'cost-which-$line');
        await yes(t, ceo);
        await t.tap(on(ceo, find.text('Close')).last);
        await settle(t);
        // The first one placed, the other cost can still be that of the
        // other visa.
        expect(words('Missing costs (0)'), findsOneWidget);
      }
      expect(_standing(), ['COST-3 36100 line 1', 'COST-4 36200 line 2']);
      expect(owed(), 72300);
      expect(has(ceo, 'costs-to-check'), isFalse);
      expect(words('Every service on every invoice has'), findsOneWidget);
    });

    testWidgets('one visa costed, one not, and a cost for the whole invoice: '
        'missing, with the word of it', (t) async {
      final inv = invoice('0001', [_visa, _second]);
      put(inv, '1', 36100);
      put(inv, '2', 30000, line: null, party: vendorB.id);
      await desk(t, inv);
      await missingCosts(t, ceo);
      expect(words('Missing costs (1)'), findsOneWidget);
      expect(words('• ${_second.title}'), findsOneWidget);
      expect(
        words(
          'PKR 30,000 is posted for the whole invoice, not for one service.',
        ),
        findsOneWidget,
      );
      expect(words('${vendorB.name} · $_n-COST-2'), findsOneWidget);
      expect(has(ceo, 'costs-to-check'), isFalse, reason: 'said once');
    });

    testWidgets('a cost entered twice is seen, and one of the two removed', (
      t,
    ) async {
      // What pressing "Add cost" left behind before this repair.
      final inv = invoice('0001', [_visa]);
      put(inv, '1', 77);
      _changedInPostingCenter(inv, 36100);
      put(inv, '2', 36100);
      await desk(t, inv);
      expect(owed(), 72200);
      await missingCosts(t, ceo);
      expect(words('Costs to look at (1)'), findsOneWidget);
      expect(
        words('2 costs stand on one service: PKR 36,100 and PKR 36,100.'),
        findsOneWidget,
      );
      await press(t, ceo, 'costs-open-$_n');
      expect(
        words('Remove one below if it was entered twice.'),
        findsOneWidget,
      );
      final asked = await remove(t, ceo, 'cost-reverse-$_n-COST-2');
      expect(asked, contains('$_n-COST-2, PKR 36,100 to ${vendorA.name}'));
      expect(_standing(), ['$_changed 36100 no words']);
      expect(owed(), 36100);
      expect(said(t, 'cost-progress'), '1 of 1');
      expect(words('costs stand on this service'), findsNothing);
      await t.tap(on(ceo, find.text('Close')).last);
      await settle(t);
      expect(has(ceo, 'costs-to-check'), isFalse);
    });

    test('two vendors who shared a service are nothing to look at', () {
      const pack = InvoiceItem(title: 'Umrah package', unitPkr: 400000);
      final inv = invoice('0001', [pack], dept: 'umrah');
      List<String> twice() => [
        for (final r in costsToCheck([inv], txns()))
          for (final bills in r.twice)
            [for (final b in bills) b.refNo.split('-').last].join(' '),
      ];
      // A hotel in Makkah and one in Madinah, and the visas.
      put(inv, '1', 120000, service: 'hotels');
      put(inv, '2', 90000, service: 'hotels', party: vendorB.id);
      put(inv, '3', 60000);
      expect(twice(), isEmpty);
      // The same vendor twice for the visas.
      put(inv, '4', 60000);
      expect(twice(), ['3 4']);
    });

    testWidgets('a login that may not enter costs reads both lists without a '
        'button', (t) async {
      final inv = invoice('0001', [_visa, _second]);
      Future<void> card(Widget w) async {
        await t.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              partiesProvider.overrideWith(
                (ref) => Stream.value(const [vendorA]),
              ),
            ],
            child: MaterialApp(home: Scaffold(body: w)),
          ),
        );
        await t.pump();
      }

      _wordless(inv, '1', 36100);
      final [missing] = uncostedInvoices([inv], txns());
      await card(UncostedCard(missing, canEnter: false));
      expect(find.textContaining('for the whole invoice'), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNothing);
      _wordless(inv, '2', 36200);
      final [check] = costsToCheck([inv], txns());
      await card(CostsToCheckCard(check, canEnter: false));
      expect(find.textContaining('for the whole invoice'), findsNWidgets(2));
      expect(find.byType(OutlinedButton), findsNothing);
    });
  });

  group('Enter all costs', () {
    testWidgets('offers the visa without a cost, not the one whose cost was '
        'changed in the Posting Center', (t) async {
      final inv = invoice('0001', [_visa, _second]);
      put(inv, '1', 77);
      _changedInPostingCenter(inv, 36100);
      await desk(t, inv);
      await costsWindow(t, ceo, inv);
      expect(said(t, 'cost-progress'), '1 of 2');
      await press(t, ceo, 'cost-steps');
      expect(said(t, 'steps-row-title-0'), _second.title);
      expect(has(ceo, 'steps-row-1'), isFalse);
    });

    testWidgets('says what is posted for the whole invoice, and what its '
        'vendor would be owed with these', (t) async {
      final inv = invoice('0001', [_visa, _second]);
      put(inv, '1', 36100, line: null);
      await desk(t, inv);
      await costsWindow(t, ceo, inv);
      await press(t, ceo, 'cost-steps');
      expect(
        said(t, 'steps-whole-$_n-COST-1'),
        'PKR 36,100 is posted for the whole invoice, not for one service: '
        '${vendorA.name}, $_n-COST-1. If it paid for one of these services, '
        'say which in Costs and vendors: entered here it would be owed twice.',
      );
      await type(t, ceo, 'steps-amount-0', '30000');
      await type(t, ceo, 'steps-amount-1', '30000');
      for (final n in [0, 1]) {
        await t.tap(
          on(
            ceo,
            find.byWidgetPredicate(
              (w) =>
                  w is SearchPickerField &&
                  '${w.key}'.contains('steps-vendor-$n-'),
            ),
          ),
        );
        await settle(t);
        await t.tap(on(ceo, find.text(vendorA.name)).last);
        await settle(t);
      }
      await press(t, ceo, 'steps-next');
      expect(
        said(t, 'steps-owed-${vendorA.id}'),
        'has PKR 36,100 on this invoice already, posted for the whole '
        'invoice. With these it is PKR 96,100: post only if these are other '
        'costs.',
      );
      // Said, not stopped: it may be another cost.
      await press(t, ceo, 'steps-post');
      expect(owed(), 96100);
    });
  });
}
