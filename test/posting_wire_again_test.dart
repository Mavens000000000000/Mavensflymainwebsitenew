// The third day of the wire (test/support/posting_wire.dart says how it is
// written down and held): the same bookings come a second time. A fuller
// sheet, a passport number typed with the pencil and one with Edit that make
// a row somebody else's booking, a traveller of a name that is on another
// invoice, and the CEO's file with two visas that are posted already. Each
// is asked about once, and each answer is the next request.
//
// The api classes of the live console speak here, without their windows: what
// a window asks and shows is held in the tests of that window.
//
// Every traveller, account and price is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/admin_api.dart' show syncPostingInvoice;
import 'package:mavensfly/data/posting_full_import.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/traveller_lists.dart';

import 'support/posting_wire.dart';

const _sales = 'sales@example.test';
const _visaDesk = 'visa.desk@example.test';
const _out = '2027-01-10', _home = '2027-01-24';
const _typed = 'MF-INV-20261222-0901', _picked = 'MF-INV-20261222-0902';

const _headings = [
  'Passenger name', 'Passport number', 'Visa type', 'Gender', 'Travel date', //
  'Return date', 'Agent',
];

List<String> _visa(
  String name,
  int passport, {
  bool dates = true,
  String agent = 'AG-0001',
  bool man = true,
}) => [
  'Test Traveller $name', 'ZZ100000$passport', 'Umrah',
  man ? 'Male' : 'Female', //
  ...dates ? [_out, _home] : ['', ''], agent,
];

/// The desk's first sheet: who travels on which day is not known of three.
final _december = [
  _headings,
  _visa('One', 1, dates: false),
  _visa('Two', 2, man: false),
  _visa('Three', 3, agent: ''),
  _visa('Four', 4, dates: false, man: false),
  _visa('Five', 5, dates: false),
];

/// The first one again, now with his dates, and somebody new.
final _january = [_headings, _visa('One', 1), _visa('Six', 6)];

/// The CEO's file: Four and Five are posted without a day of travel.
final _file = FullImportFile(
  name: 'full-detail-jan.xlsx',
  size: 20480,
  tabs: [
    FullImportTab(
      'Visa',
      [
        [
          ..._headings.take(6), 'Agent account', 'Selling rate', //
          'Selling currency',
        ],
        for (final (row, rate) in [
          (_visa('Four', 4, man: false), '45000'),
          (_visa('Five', 5), '47000'),
          (_visa('Seven', 7), '48000'),
        ])
          [...row, rate, 'PKR'],
      ],
      const [1, 2, 3, 4],
    ),
  ],
);

/// An invoice as the console's editor writes it, with one line for Three.
Map<String, dynamic> _invoice(
  String number,
  String customer,
  num price, {
  String agentId = '',
  String rowId = '',
}) => {
  'number': number, 'kind': 'invoice', //
  'partyType': agentId.isEmpty ? 'b2c' : 'b2b',
  'customerName': customer, 'agentId': agentId, 'dept': 'visas',
  'items': [
    {
      'title': 'Umrah visa · Test Traveller Three', 'qty': 1, //
      'unitPkr': price,
      'details': [
        {'l': 'Traveller', 'v': 'Test Traveller Three'},
      ],
      if (rowId.isNotEmpty) 'rowId': rowId,
    },
  ],
  'discountPkr': 0, 'discountPct': 0, 'marginPkr': 0, 'taxPkr': 0, //
  'paidPkr': 0, 'status': 'unpaid', 'notes': '', 'terms': '',
  'createdBy': _sales, 'createdAt': '2026-12-22T07:12:00.000Z',
  'paidAt': null, 'paymentMethod': null, 'relatedNumber': null, //
};

void main() {
  setUpAll(PostingWire.signIn);

  test('again: the same bookings a second time, asked once and answered', () async {
    final wire = PostingWire('again', also: '/admin/travellers/post-use');
    const api = HttpServicePostingApi();
    Future<Map<String, PostingRow>> rows(String who) async {
      wire.who = who;
      return {
        for (final r in (await api.board('visa')).rows)
          r.text('name').split(' ').last +
                  (r.source == _file.name ? ' again' : ''):
              r,
      };
    }

    /// The refusal of [work], which asks a question.
    Future<PostingFailure> asked(Future<Object?> Function() work) async {
      try {
        await work();
      } on PostingFailure catch (e) {
        return e;
      }
      return fail('nobody was asked');
    }

    await wire.run(() async {
      wire.who = _visaDesk;
      final first = await api.import(
        'visa',
        'visa-dec.xlsx',
        _december,
        dryRun: false,
      );
      expect((first.valid, first.duplicates), (5, 0));

      // Three visas on one invoice, one of them with what the vendor gets.
      var r = await rows(kWireAccounts);
      final ids = {for (final e in r.entries) e.key: e.value.id};
      final [two, four, five] = [ids['Two']!, ids['Four']!, ids['Five']!];
      final posted = await api.post(
        [two, four, five],
        rates: {
          for (final id in [two, four, five]) id: 45000,
        },
        costs: {two: (vendorId: 'V1', costPkr: 35000)},
      );
      expect(
        [for (final p in posted.postings) (p.rows, p.totalPkr)],
        [(3, 135000)],
      );

      // The fuller sheet: is it the one that waits? "Fill it in".
      wire.who = _visaDesk;
      final check = await api.import(
        'visa',
        'visa-jan.xlsx',
        _january,
        dryRun: true,
      );
      final like = check.rows.first.like!;
      expect((check.asked, like.id, like.answer), (1, ids['One'], ''));
      expect(
        [for (final a in like.adds) '${a.label}: ${a.value}'],
        ['Travel date: 10 Jan 2027', 'Return date: 24 Jan 2027'],
      );
      final filled = await api
          .withAnswers(rows: {2: like.id})
          .import('visa', 'visa-jan.xlsx', _january, dryRun: false);
      expect((filled.valid, filled.filled, filled.left.length), (1, 1, 0));

      // The pencil: Six gets the passport number of One, and is another
      // booking all the same.
      r = await rows(_visaDesk);
      final six = r['Six']!.id;
      const his = {'passportNumber': 'ZZ1000001'};
      final pencil = await asked(() => api.update(six, his));
      expect(pencil.twins, [ids['One']]);
      expect(
        pencil.message,
        startsWith(
          'This is the same booking as row 2 of '
          'visa-dec.xlsx (Test Traveller One, ZZ1000001, Umrah, 10 Jan 2027)',
        ),
      );
      expect(
        await api.withAnswers(different: pencil.twins).update(six, his),
        isEmpty,
      );

      // One visa posted, home a day later than its sheet says.
      wire.who = kWireAccounts;
      final one = ids['One']!;
      final alone = await api.post(
        [one],
        agentId: 'AG1',
        rates: {one: 46000},
        returnDate: '2027-01-25',
        datesOver: ['return'],
      );
      expect(alone.postings.single.totalPkr, 46000);

      // Edit, on an invoice: Two gets the passport number of Three.
      const hers = {'passportNumber': 'ZZ1000003'};
      final edit = await asked(
        () => api.editPosted(two, agentId: '', fields: hers),
      );
      expect(edit.twins, [ids['Three']]);
      final saved = await api
          .withAnswers(different: edit.twins)
          .editPosted(two, agentId: '', fields: hers);
      expect(
        (saved.invoice, saved.amountPkr),
        (posted.postings.single.invoice, 45000),
      );

      // Sales pick Three by name on an invoice of their own; his row is the
      // same name, and may be somebody else. It is.
      wire.who = _sales;
      wire.put('invoices/$_typed', _invoice(_typed, 'Test Customer', 44000));
      await syncPostingInvoice(_typed);
      await const HttpTravellerListApi().postUse(
        const [ListedTraveller(id: '', name: 'Test Traveller Three')],
        invoice: _typed,
        service: 'Umrah',
        accountName: 'Test Customer',
        accountType: 'customer',
      );
      final three = (await fetchEligibleTravellers()).firstWhere(
        (t) => t.name == 'Test Traveller Three',
      );
      expect(three.linkInvoice, _typed);
      expect(
        three.linkCheck,
        startsWith(
          'Same name as Test Traveller Three '
          'on invoice $_typed (Test Customer)',
        ),
      );
      Future<void> link(Iterable<String> different) => linkInvoiceTravellers(
        number: _picked,
        ids: [three.id],
        partyType: 'b2b',
        agentId: 'AG2',
        agentName: 'Test Agent Two',
        customerName: 'Test Agent Two',
        service: 'Umrah',
        amounts: {three.id: 45500},
        different: different,
      );
      final name = await asked(() => link(const []));
      final taken = name.answer['taken'] as List;
      expect(
        [for (final t in taken) (t['id'], t['sameName'])],
        [(three.id, true)],
      );
      await link({three.id});
      wire.put(
        'invoices/$_picked',
        _invoice(
          _picked,
          'Test Agent Two',
          45500,
          agentId: 'AG2',
          rowId: three.id,
        ),
      );
      await syncPostingInvoice(_picked);

      // The CEO's file knows the days of two visas that are posted without
      // one: Four is the same one, Five travels a second time.
      wire.who = kWireCeo;
      const full = HttpFullImportApi();
      var seen = await full.check(_file, const FullImportChoices());
      final sheet = seen.sheets.single.rows;
      expect([for (final x in sheet) x.asks], [true, true, false]);
      final said = const FullImportChoices()
          .answered('Visa', sheet[0].line, sheet[0].like!.id)
          .answered('Visa', sheet[1].line, SheetTwin.isNew);
      seen = await full.check(_file, said);
      expect(
        [for (final x in seen.sheets.single.rows) x.like?.answer],
        [SheetTwin.fill, SheetTwin.isNew, null],
      );
      final done = await full.run(_file, said, post: true, digest: seen.digest);
      expect(
        [for (final p in done.postings) (p.rows, p.totalPkr)],
        [(2, 95000)],
      );
      expect([for (final l in done.left) l.line], [2]);

      // What stands at the end, and what was said, by whom.
      r = await rows(kWireAccounts);
      expect(
        {
          for (final e in r.entries)
            e.key:
                '${e.value.salePkr}'
                '${e.value.posted ? ' on ${e.value.invoice.split('-').last}' : ''}'
                '${[for (final h in e.value.history) ' · ${h.by}: ${h.words.split(' ').take(4).join(' ')}'].join()}',
        },
        {
          'One': '46000 on 0002 · Test Visa Desk: Filled in from row',
          'Two': '45000 on 0001 · Test Accounts: A different booking from',
          'Three': '45500 on 0902 · Test Sales: A different person from',
          'Four': '45000 on 0001 · CEO: The same booking as',
          'Five': '45000 on 0001',
          'Six': '0 · Test Visa Desk: A different booking from',
          'Five again': '47000 on 0003 · CEO: A different booking from',
          'Seven again': '48000 on 0003',
        },
      );
    });
  });
}
