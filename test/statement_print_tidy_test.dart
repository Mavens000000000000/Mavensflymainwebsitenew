// A statement prints each service of an invoice once, tidily: no word
// said twice, no fact the heading already gives.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';

InvoiceItem _visa(String name, String passport) => InvoiceItem(
        title: 'Umrah Visa visa — $name',
        unitPkr: 36500,
        details: [
          ItemDetail('Passenger name', name),
          ItemDetail('Passport number', passport),
          const ItemDetail('Visa type', 'Umrah Visa'),
        ]);

void main() {
  test('a service line says each thing once', () {
    final i = _visa('Test Traveller Six', 'ZZ0000006');
    expect(i.cleanHeading, 'Umrah Visa — Test Traveller Six');
    expect(i.cleanDetails.map((d) => d.label), ['Passport number']);
    expect(i.statementLine,
        'Umrah Visa — Test Traveller Six · Passport: ZZ0000006');
    // Long facts go under the heading; a typed line is left as typed.
    const h = InvoiceItem(title: 'Hotel · Swissotel', qty: 2, unitPkr: 1, details: [
      ItemDetail('Hotel', 'Swissotel Makkah Clock Tower'),
      ItemDetail('Check-in', '20 Dec 2026'),
      ItemDetail('Check-out', '25 Dec 2026'),
      ItemDetail('Travellers', '2 adults, 1 child'),
    ]);
    expect(h.statementLine.split('\n'), hasLength(2));
    expect(h.statementLine, startsWith('2 × Hotel\n   Hotel: Swissotel'));
    expect(const InvoiceItem(title: 'Service fee', unitPkr: 1).statementLine,
        'Service fee');
  });

  test('the statement PDF builds with the services listed', () async {
    final names = [
      ('Test Traveller Six', 'ZZ0000006'),
      ('Test Traveller Seven', 'ZZ0000007'),
      ('Test Traveller Eight', 'ZZ0000008'),
      ('Test Traveller Nine', 'ZZ0000009'),
      ('Test Traveller Ten', 'ZZ0000010'),
    ];
    final inv = InvoiceDoc(
        number: 'MF-INV-20261218-0014',
        customerName: 'Cash Sale - Mukhtar Ali B2C',
        phone: '',
        dept: 'visas',
        items: [for (final (n, p) in names) _visa(n, p)]);
    final bytes = await buildPartyStatementPdfBytes(
        party: const Party(
            id: 'a', name: 'Cash Sale - Mukhtar Ali B2C', type: 'agent'),
        from: DateTime(2026, 12),
        to: DateTime(2026, 12, 18),
        scopeLabel: 'All services',
        opening: 0,
        aging: const [182500, 0, 0, 0],
        lines: [
          StatementLine(
              date: DateTime(2026, 12, 18),
              voucherLabel: 'Sale Invoice',
              ref: inv.number,
              details: [
                'Invoice ${inv.number} — ${inv.customerName}',
                ...inv.detailLines,
              ].join('\n'),
              debit: 182500,
              credit: 0,
              balance: 182500),
        ]);
    expect(bytes.length, greaterThan(1000));
    final out = Platform.environment['PDF_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
  });
}
