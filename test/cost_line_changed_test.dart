// An invoice that changed after its costs were posted: a name is typed into a
// line, a room is made another, a service is taken off and another stands in
// its place. Every cost stays with the service it paid for, a service that
// has its cost is never shown without one, and nobody's bill is taken back
// unasked (test/cost_line_of_bill_test.dart holds the rule).
//
// The REAL windows, lists and papers run over an in-memory Firestore that
// refuses what firestore.rules refuses (support/cost_desks.dart); every case
// reads the ledger back. Made-up names only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_costs.dart' show invoiceCostLines;
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/finance_statement.dart'
    show StatementBody;
import 'package:mavensfly/features/admin/general_ledger.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/widgets/recent_entries.dart';

import 'support/cost_desks.dart';

const _n = 'MF-INV-261222-0001';
const _visaOf = 'Umrah visa';
const _visa = '$_visaOf — ZZ Test One';
const _other = '$_visaOf — ZZ Test Two';
const _ticket = 'Air ticket LHE to JED — ZZ Test One';
const _quad = 'Hotel · Sample Tower Hotel, Makkah, Quad · 5 nights';
const _triple = 'Hotel · Sample Tower Hotel, Makkah, Triple · 5 nights';

/// An invoice with these lines; a visa with a name in it has its traveller.
InvoiceDoc _invoice(List<String> titles, {String dept = 'umrah'}) =>
    invoice('0001', [
      for (final t in titles)
        InvoiceItem(
          title: t,
          unitPkr: 240000,
          details: [
            if (t.startsWith('$_visaOf — '))
              ItemDetail('Traveller', t.split(' — ').last),
          ],
        ),
    ], dept: dept);

/// Gives cost [n], as it lies in the books, other words.
void _reword(int n, String Function(String words) to) {
  final path = 'finTxns/$_n-COST-$n';
  store.docs[path] = {
    ...store.docs[path]!,
    'description': to('${store.docs[path]!['description']}'),
  };
}

/// The cost of line [line] of [inv], written with its working as every entry
/// window writes it today.
void _cost(
  InvoiceDoc inv,
  int line,
  num amount, {
  String service = 'visas',
  Party vendor = vendorA,
}) {
  final n = line + 1;
  put(inv, '$n', amount, line: line, service: service, party: vendor.id);
  _reword(
    n,
    (words) => '$words — PKR $amount per person × 1 person = PKR $amount',
  );
}

/// What the invoice form does with the vendor cost of a line when the
/// invoice is saved. Gives the references posted.
Future<List<String>> _savedWithTheForm(
  WidgetTester t,
  Desk ceo,
  InvoiceDoc inv,
  int line,
  num amount, {
  String service = 'hotels',
  Party vendor = vendorA,
}) async =>
    await t.runAsync(
      () => postServiceCostLinks(
        writer: freshWriter(ceo),
        invoice: inv,
        invoiceId: inv.id,
        costs: [
          (
            lineIndex: line,
            link: (
              vendorId: vendor.id,
              vendorName: vendor.name,
              service: service,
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
        before: {
          for (final l in invoiceCostLines(inv.number, txns())) l.bill.refNo,
        },
        by: ceo.email,
        approved: true,
      ),
    ) ??
    const [];

void main() {
  setUpAll(() async => store = await installMemFirestore());
  setUp(() => store.clear());

  late Desk ceo;

  Future<void> desk(WidgetTester t, InvoiceDoc inv) async {
    houseRules();
    ceo = Desk('ceo', ceo: true);
    await office(t, [ceo], invoices: [inv]);
  }

  String said(WidgetTester t, String key) =>
      has(ceo, key) ? t.widget<Text>(byKey(ceo, key)).data ?? '' : '';
  Finder words(String part) => on(ceo, find.textContaining(part));

  for (final (what, service, before, after, marks) in [
    (
      'names typed into two of three visas',
      'visas',
      ['Umrah visa', 'Umrah visa', 'Umrah visa'],
      ['Umrah visa', 'Umrah visa — ZZ Test Two', 'Umrah visa — ZZ Test Three'],
      ['', 'ZZ Test Two', 'ZZ Test Three'],
    ),
    (
      'the second of two rooms alike made another room',
      'hotels',
      [_quad, _quad],
      [_quad, _triple],
      ['Quad', 'Triple'],
    ),
  ]) {
    group('$what:', () {
      late InvoiceDoc inv;
      Party vendorOf(int line) => line.isOdd ? vendorB : vendorA;

      /// Every service costed, by turns to two vendors, and the titles typed
      /// over since.
      Future<void> changed(WidgetTester t) async {
        final was = _invoice(before, dept: service);
        for (var i = 0; i < before.length; i++) {
          _cost(was, i, 150000 + i, service: service, vendor: vendorOf(i));
        }
        inv = _invoice(after, dept: service);
        await desk(t, inv);
      }

      testWidgets('every service has its own cost, and none is asked for', (
        t,
      ) async {
        await changed(t);
        await costsWindow(t, ceo, inv);
        expect(said(t, 'cost-progress'), '${after.length} of ${after.length}');
        expect(words('Add cost'), findsNothing);
        expect(words('costs stand on this service'), findsNothing);
        expect(words('is posted for'), findsNothing);
        for (final (i, title) in after.indexed) {
          expect(
            find.descendant(
              of: byKey(ceo, 'cost-line-row-$i'),
              matching: find.textContaining(
                '${vendorOf(i).name} · PKR 150,00$i per person',
              ),
            ),
            findsOneWidget,
            reason: title,
          );
        }
        await missingCosts(t, ceo);
        expect(words('Missing costs (0)'), findsOneWidget);
        expect(words('Every service on every invoice has'), findsOneWidget);
        expect(has(ceo, 'costs-to-check'), isFalse);
      });

      testWidgets('each bill names its own service on the statement, in the '
          'ledger, in Recent entries and in its window', (t) async {
        await changed(t);

        /// Bill [n], as it stands on the screen now, names its own service.
        void namesItsOwn(int n, String where) {
          bool bill(String x) =>
              x.contains('Vendor bill $_n-COST-$n · Against');
          // A statement says it all when the mouse rests on the row.
          final hint = t
              .widgetList<Tooltip>(on(ceo, find.byType(Tooltip)))
              .map((w) => w.message ?? '')
              .where(bill)
              .firstOrNull;
          final texts = [
            for (final w in t.widgetList<Text>(on(ceo, find.byType(Text))))
              w.data ?? '',
          ];
          final it =
              hint ?? texts.skipWhile((x) => !bill(x)).take(3).join(' / ');
          expect(it, isNotEmpty, reason: 'bill $n is not in $where');
          expect(
            [
              for (final m in marks)
                if (m.isNotEmpty && it.contains(m)) m,
            ],
            [if (marks[n - 1].isNotEmpty) marks[n - 1]],
            reason: 'bill $n in $where: $it',
          );
        }

        ceo.screen.value = const SizedBox(
          height: 1800,
          child: SingleChildScrollView(child: RecentEntriesCard()),
        );
        await settle(t);
        for (var n = 1; n <= after.length; n++) {
          namesItsOwn(n, 'Recent entries');
        }
        for (final vendor in [vendorA, vendorB]) {
          final bills = [
            for (var i = 0; i < after.length; i++)
              if (vendorOf(i).id == vendor.id) i + 1,
          ];
          ceo.screen.value = SizedBox(
            key: ValueKey('statement-${vendor.id}'),
            height: 1800,
            child: StatementBody(fixedParty: vendor),
          );
          await settle(t);
          for (final n in bills) {
            namesItsOwn(n, 'the statement of ${vendor.name}');
          }
          for (final (i, who) in marks.indexed) {
            if (!who.startsWith('ZZ')) continue;
            expect(
              on(ceo, find.text(who)),
              bills.contains(i + 1) ? findsOneWidget : findsNothing,
              reason: 'the traveller in the statement of ${vendor.name}',
            );
          }
          ceo.screen.value = GeneralLedgerScreen(
            key: ValueKey('ledger-${vendor.id}'),
          );
          await settle(t);
          await press(t, ceo, 'gl-party');
          await t.tap(on(ceo, find.text(vendor.name)).last);
          await settle(t);
          for (final n in bills) {
            namesItsOwn(n, 'the ledger of ${vendor.name}');
          }
        }
        await entry(t, ceo, '$_n-COST-2');
        expect(on(ceo, find.text('VENDOR COST — TO PAY')), findsOneWidget);
        namesItsOwn(2, 'its window');
      });
    });
  }

  group('a ticket taken off the invoice, and a hotel in its place:', () {
    late InvoiceDoc inv;
    const gone = '“$_ticket”, which is not on this invoice now.';

    /// A visa and a ticket, each with its cost posted to its own vendor.
    Future<void> replaced(WidgetTester t) async {
      final was = _invoice([_visa, _ticket]);
      _cost(was, 0, 36100);
      _cost(was, 1, 185000, service: 'ticketing', vendor: vendorB);
      inv = _invoice([_visa, _triple]);
      await desk(t, inv);
    }

    testWidgets('the hotel is a missing cost, and the cost of the ticket is '
        'said by its name until somebody has looked at it', (t) async {
      await replaced(t);
      await missingCosts(t, ceo);
      expect(words('Missing costs (1)'), findsOneWidget);
      expect(words('1 of 2 costed'), findsOneWidget);
      expect(words('• $_triple'), findsOneWidget);
      expect(words('PKR 185,000 is posted for $gone'), findsOneWidget);
      expect(words('${vendorB.name} · $_n-COST-2'), findsOneWidget);
      expect(has(ceo, 'costs-to-check'), isFalse, reason: 'said once');

      await costsWindow(t, ceo, inv);
      expect(said(t, 'cost-progress'), '1 of 2');
      expect(words('PKR 185,000 is posted for $gone'), findsOneWidget);
      await fill(t, ceo, 'cost-line-1', '150000');
      await press(t, ceo, 'cost-post');
      expect(await yes(t, ceo), startsWith('Post this cost?'));
      expect(entries(), ['COST-1', 'COST-2', 'COST-3']);
      expect(owed(vendorA.id), 186100);
      expect(owed(vendorB.id), 185000);
      expect(said(t, 'cost-progress'), '2 of 2');

      await missingCosts(t, ceo);
      expect(words('Missing costs (0)'), findsOneWidget);
      expect(words('Costs to look at (1)'), findsOneWidget);
      expect(words('PKR 185,000 is posted for $gone'), findsOneWidget);
      expect(has(ceo, 'costs-open-$_n'), isTrue);
    });

    testWidgets('saved in the invoice form with the cost of the hotel, the '
        'vendor of the ticket is owed the same', (t) async {
      await replaced(t);
      expect(await _savedWithTheForm(t, ceo, inv, 1, 150000), ['$_n-COST-3']);
      expect(entries(), ['COST-1', 'COST-2', 'COST-3']);
      expect(owed(vendorB.id), 185000);
      expect(owed(vendorA.id), 186100);
    });
  });

  testWidgets('the cost of a visa saved in the invoice form for another '
      'vendor leaves an old extra that names no service', (t) async {
    final inv = _invoice([_visa]);
    put(inv, '1', 5000, line: null);
    _reword(
      1,
      (_) =>
          'Cost of invoice $_n — Visa — ${vendorA.name} — Visa extension fee',
    );
    await desk(t, inv);
    await _savedWithTheForm(
      t,
      ceo,
      inv,
      0,
      36100,
      service: 'visas',
      vendor: vendorB,
    );
    expect(entries(), ['COST-1', 'COST-2']);
    expect(owed(vendorA.id), 5000);
    expect(owed(vendorB.id), 36100);
  });

  // The form takes a bill back when it says the very title of the line it
  // adds: the same service was typed in again, wherever it stood before.
  for (final (what, after, line, standing) in [
    (
      'a visa taken off and typed in again behind the other: its bill is '
          'corrected, not joined',
      [_other, _visa],
      1,
      ['COST-1', 'COST-1-REV', 'COST-2', 'COST-3'],
    ),
    (
      'a visa for nobody in the place of a traveller\'s: the bill for the '
          'traveller stays',
      [_visaOf, _other],
      0,
      ['COST-1', 'COST-2', 'COST-3'],
    ),
  ]) {
    testWidgets(what, (t) async {
      final was = _invoice([_visa, _other]);
      _cost(was, 0, 36100);
      _cost(was, 1, 36200);
      final inv = _invoice(after);
      await desk(t, inv);
      await _savedWithTheForm(t, ceo, inv, line, 37000, service: 'visas');
      expect(entries(), standing);
    });
  }

  testWidgets('one bill for two visas is not taken back when one of them is '
      'typed in again', (t) async {
    final inv = _invoice([_visa, _other]);
    _cost(inv, 0, 72200);
    _reword(
      1,
      (words) => words.replaceFirst(' — PKR', ' — Line 2: $_other — PKR'),
    );
    await desk(t, inv);
    await _savedWithTheForm(t, ceo, inv, 0, 37000, service: 'visas');
    expect(entries(), ['COST-1', 'COST-2']);
  });

  // The bill of the room that stays says "Line 2", and so does the new line:
  // no word tells the two apart. So the cost of the room that is gone is one
  // too many, and the list says where to look.
  for (final (amount, vendor) in [
    (150000, vendorA),
    (155000, vendorA),
    (155000, vendorB),
  ]) {
    testWidgets('one of two rooms alike taken off in the form, and a like one '
        'added for $amount of ${vendor.name}: it is posted, no bill is taken '
        'back, and the list says that one is too many', (t) async {
      final inv = _invoice([_quad, _quad], dept: 'hotels');
      _cost(inv, 0, 140000, service: 'hotels', vendor: vendorB);
      _cost(inv, 1, 150000, service: 'hotels');
      await desk(t, inv);
      expect(await _savedWithTheForm(t, ceo, inv, 1, amount, vendor: vendor), [
        '$_n-COST-3',
      ]);
      expect(entries(), ['COST-1', 'COST-2', 'COST-3']);
      expect(owed(vendorA.id) + owed(vendorB.id), 290000 + amount);
      expect(owed(vendorB.id), vendor == vendorB ? 140000 + amount : 140000);
      await missingCosts(t, ceo);
      expect(words('Missing costs (0)'), findsOneWidget);
      expect(words('Costs to look at (1)'), findsOneWidget);
      expect(words('2 costs stand on one service'), findsOneWidget);
    });
  }
}
