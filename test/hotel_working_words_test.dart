// A hotel stay posted in the Posting Center is priced on the server, and its
// sum is written there, on the invoice line and on the vendor bill. The
// console writes the same sentence and reads it back. Both are held against
// one file, tool/rules/fixtures/hotel-working-words.json: every way to
// charge, in riyals and in rupees, with decimals, millions, one of a thing
// and none of it. The server's half is tool/rules/hotelpricing.test.mjs.
//
// Every name and figure is made up.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/format.dart';
import 'package:mavensfly/data/hotel_pricing.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/visa_travel.dart' show ymdOf;

import 'support/fake_posting_server.dart' show waitingFor;

void main() {
  final file =
      jsonDecode(File('tool/rules/fixtures/hotel-working-words.json').readAsStringSync())
          as Map<String, dynamic>;
  final cases = (file['cases'] as List).cast<Map<String, dynamic>>();

  test('the file has every way to charge, in riyals and in rupees', () {
    for (final mode in HotelRateMode.values) {
      for (final currency in ['SAR', 'PKR']) {
        expect(
            cases.where((c) => c['basis'] == mode.name && c['currency'] == currency),
            isNotEmpty,
            reason: '${mode.name} in $currency');
      }
    }
  });

  // The posting window, the pencil and the entry's window say it as the
  // server holds the row back, and so does the server of their tests.
  for (final c in (file['waits'] as List).cast<Map<String, dynamic>>()) {
    test('what a price waits for: ${c['name']}', () {
      final basis = HotelRateMode.values.byName(c['basis'] as String);
      final fields = c['fields'] as Map<String, dynamic>;
      expect(hotelPriceHolds(basis, HotelStay.of(fields)), c['words']);
      expect(
          waitingFor(
              HotelPrice(basis: basis, rate: '470', currency: 'SAR', roe: '77'),
              fields),
          c['words']);
    });
  }

  for (final c in cases) {
    group(c['name'] as String, () {
      final mode = HotelRateMode.values.byName(c['basis'] as String);
      final currency = c['currency'] as String;
      final words = c['words'] as String;
      final [rate, roe, unitPkr, amountFx, amountPkr] = [
        for (final k in ['rate', 'roe', 'unitPkr', 'amountFx', 'amountPkr'])
          c[k] as num,
      ];
      final [rooms, nights, persons, qty] = [
        for (final k in ['rooms', 'nights', 'persons', 'qty']) c[k] as int,
      ];

      test('the sum: the rate in rupees to the paisa, times the quantity', () {
        num total(num rate) => hotelModeTotal(mode, rate,
            persons: persons, rooms: rooms, nights: nights);
        expect(mode.label, c['label']);
        expect(money2(rate * roe), unitPkr);
        expect(money2(qty * unitPkr), amountPkr);
        expect(total(unitPkr), amountPkr);
        expect(total(rate), amountFx);
      });

      test('the sentence', () {
        expect(
            hotelModeCalculation(mode, currency, rate,
                persons: persons,
                rooms: rooms,
                nights: nights,
                then: c['then'] as String),
            words);
        // What the costing readers split a bill's words on.
        expect(words, isNot(contains(' — ')));
      });

      // The windows' own sum; a stay with a count missing has none.
      test('the sentence under the price in the windows', () {
        final sum = hotelSum(mode, rate,
            currency: currency,
            roe: roe,
            stay: HotelStay(
                checkIn: '2027-01-10',
                checkOut: ymdOf(DateTime.utc(2027, 1, 10 + nights)),
                rooms: rooms,
                persons: persons));
        if (qty == 0) return expect(sum, isNull);
        expect(sum!.words, words);
        expect((sum.unitPkr, sum.amountFx, sum.amountPkr),
            (unitPkr, amountFx, amountPkr));
      });

      test('read back from the vendor bill', () {
        final bill = FinTxn(
          voucher: VoucherType.bill,
          date: DateTime.utc(2027, 1, 10),
          debitAccountId: 'cos_hotels',
          creditAccountId: 'ap',
          amountPkr: amountPkr,
          description: 'Cost of invoice MF-INV-1 — Line 1: Sample Tower '
              'Makkah, Makkah — Test Guest One — Test Vendor One — $words '
              '— Bill 77',
          refNo: 'MF-INV-1-COST-1',
        );
        expect(costWorkingWords(bill), words);
        expect(hotelEntryOf(bill),
            mode == HotelRateMode.total ? isNull : (mode: mode, rate: rate));
      });

      test('on the invoice line, opened in the invoice editor', () {
        // As the server stores the line: a count that is not stated is no
        // fact of it.
        final stored = {
          'title': 'Sample Tower Makkah, Makkah — Test Guest One',
          'qty': qty,
          'unitPkr': unitPkr,
          'details': [
            for (final (label, value) in [
              ('Check-in', ''),
              ('Nights', nights == 0 ? '' : '$nights'),
              ('Rooms', rooms == 0 ? '' : '$rooms'),
              ('Guests', persons == 0 ? '' : '$persons'),
              ('Rate basis', c['label'] as String),
              ('Calculation', words),
            ])
              if (value.isNotEmpty) {'l': label, 'v': value},
          ],
        };
        final line = InvoiceItem.fromMap(stored);
        expect(line.totalPkr, amountPkr);
        expect(hotelModeOfInvoiceLine(line), mode);
        expect(roomsStatedOnInvoiceLine(line), rooms);
        expect(nightsStatedOnInvoiceLine(line), nights);
        expect(personsOnInvoiceLine(line), persons);

        // Opened and saved, nothing on it is another.
        expect(line.toMap(), stored);

        // Its price in rupees is its rate, so the sum worked again at that
        // price is the sum of this very line, never eight times it.
        final again = factsAtPrice(line.details, unitPkr, 'PKR')
            .where((d) => d.label == 'Calculation')
            .map((d) => d.value)
            .firstOrNull;
        expect(again, c['atPrice']);
        if (again != null) {
          expect(again, contains('PKR ${MoneyFormat().format(amountPkr)}'));
        }
      });
    });
  }
}
