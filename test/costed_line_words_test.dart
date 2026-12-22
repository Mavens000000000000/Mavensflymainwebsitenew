// One rule for the words of an invoice line a vendor may read, pinned by
// one table: tool/rules/fixtures/costed-line-words.json. This test holds
// the console's side (lib/data/invoice_costs.dart, the vendor statement);
// the server's side (functions/booking-costs.js, the Vendor bills sheet
// and the Costing report) reads the same file in its own rig.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';

final _table = json.decode(
    File('tool/rules/fixtures/costed-line-words.json')
        .readAsStringSync()) as Map<String, dynamic>;
final _cases = [
  for (final c in _table['cases'] as List) c as Map<String, dynamic>,
];

InvoiceItem _item(String title, [Map<String, String> facts = const {}]) =>
    InvoiceItem(title: title, unitPkr: 50000, details: [
      for (final MapEntry(key: l, value: v) in facts.entries) ItemDetail(l, v),
    ]);

/// The service line of the vendor's statement for a bill of [item], which
/// stands under the lines [above] on its invoice.
String _statementLine(InvoiceItem item, [List<InvoiceItem> above = const []]) {
  final inv = InvoiceDoc(
      id: 'inv1',
      number: 'MF-INV-1',
      customerName: 'Sample Agency',
      phone: '',
      dept: 'visas',
      items: [...above, item]);
  final bill = buildCostBill(
      invoice: inv,
      n: 1,
      vendorId: 'VE-1',
      vendorName: 'ZZ Test Desk',
      service: 'visas',
      amountPkr: 36190,
      by: 'acc@example.test',
      approved: true,
      now: DateTime(2026, 12, 22),
      note: costLineTag(above.length, item.title));
  expect(bill.voucher, VoucherType.bill);
  return costStatementDetails(bill, [inv])[1];
}

void main() {
  test('the table has the lines of every writer', () {
    expect(_cases.length, greaterThanOrEqualTo(45));
  });

  for (final c in _cases) {
    test('${c['about']}', () {
      final item = InvoiceItem.fromMap(c);
      final clean = c['clean'] as String;
      final names = [for (final n in c['names'] as List) '$n'];
      final above = [
        for (final m in c['above'] as List? ?? const [])
          InvoiceItem.fromMap(m as Map<String, dynamic>),
      ];
      // A line's facts may stand on the line above it: the statement finds
      // them, the words of the line alone cannot.
      if (above.isEmpty) expect(costedLineWords(item), clean);
      expect(passengerNamesOnLine(item), names);
      // The statement keeps its form: heading, a long dash, the next two
      // parts, then the names not already said.
      final [heading, ...rest] = clean.split(' · ');
      final said = [
        heading,
        if (rest.isNotEmpty) rest.take(2).join(' · '),
      ].join(' — ');
      expect(
          _statementLine(item, above),
          [
            said,
            if (names.any((n) => !said.contains(n)))
              names.where((n) => !said.contains(n)).join(', '),
          ].join(' — '));
    });
  }

  for (final MapEntry(key: group, value: forms)
      in (_table['typed'] as Map<String, dynamic>).entries) {
    test('typed names: $group', () {
      final said = {
        for (final typed in (forms as Map<String, dynamic>).keys)
          typed: passengerNamesOnLine(_item('Visa', {'Traveller names': typed}))
              .join(' | '),
      };
      expect(said, forms);
    });
  }

  test('a passport typed into a name stays out of the title too', () {
    for (final (typed, name) in [
      ('Test Traveller One - ZZ1000001', 'Test Traveller One'),
      ('Test Traveller One ZZ1000001', 'Test Traveller One'),
      ('Test Traveller One (ZZ1000001)', 'Test Traveller One'),
      ('Test Traveller One Passport No: ZZ1000001', 'Test Traveller One'),
      ('Test Traveller One 123456789', 'Test Traveller One'),
    ]) {
      // Add travellers, the ticket form, the Posting Center and its import.
      expect(_statementLine(_item('Umrah visa · $typed', {'Traveller': typed})),
          'Umrah visa — $name');
      expect(
          _statementLine(_item('Air ticket · $typed · Airblue (PA)',
              {'Passenger': typed, 'Airline': 'Airblue (PA)'})),
          'Air ticket — $name · Airblue (PA)');
      expect(
          _statementLine(_item('Visa: $typed, ZZ1000001, Pakistani, 2031-01-01',
              {
                'Traveller name': typed,
                'Passport number': 'ZZ1000001',
                'Nationality': 'Pakistani',
                'Passport expiry': '2031-01-01',
              })),
          'Visa: $name');
      expect(
          _statementLine(
              _item('Umrah visa — $typed', {'Passenger name': typed})),
          'Umrah visa — $name');
    }
    // The editor drops a line's facts when its title is typed over.
    expect(_statementLine(_item('Umrah visa · Test Traveller One - ZZ1000001')),
        'Umrah visa — Test Traveller One');
    expect(
        _statementLine(_item('Umrah visa Test Traveller One ZZ1000001 18 days')),
        'Umrah visa Test Traveller One 18 days');
    expect(
        _statementLine(
            _item('Visa: Test Traveller Two, ZZ1000002, Pakistani, 2031-02-02')),
        'Visa: Test Traveller Two');
    // Nothing left to say: the service of the cost, and who it is for.
    expect(_statementLine(_item('Passport ZZ1000001')), 'Visa');
    expect(
        _statementLine(_item('ZZ1000001', {'Traveller': 'Test Traveller One'})),
        'Visa — Test Traveller One');
  });

  test('what is not private stays as it was written', () {
    for (final (title, line) in [
      ('Air ticket · Test Traveller One · Airblue (PA) · Flight PA470',
          'Air ticket — Test Traveller One · Airblue (PA)'),
      ('Hotel · Sample Hotel, Makkah · Double · 5 nights × 2 rooms',
          'Hotel — Sample Hotel, Makkah · Double'),
      ('Umrah & Hajj', 'Umrah & Hajj'),
      ('Transport · Jeddah Airport › Makkah Hotel · HiAce · 24 Dec 2026',
          'Transport — Jeddah Airport › Makkah Hotel · HiAce'),
      ('Visa · Dubai Visa · UAE · 30 Days · 2 adults (per adult)',
          'Visa — Dubai Visa · UAE'),
      ('Umrah Visa visa · Saudia', 'Umrah Visa — Saudia'),
      ('Air ticket PNR X12345 · Saudia', 'Air ticket PNR X12345 — Saudia'),
    ]) {
      expect(_statementLine(_item(title)), line);
    }
  });
}
