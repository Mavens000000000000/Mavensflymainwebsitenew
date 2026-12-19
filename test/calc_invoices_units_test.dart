// The rules behind the invoice calculation fixes of 19 Dec, one by one
// (made-up figures).
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/traveller_invoice.dart';

void main() {
  group('a quantity is a whole number of at least 1 (INV-7)', () {
    test('what is counted is what is saved', () {
      expect(invoiceQty('3').qty, 3);
      expect(invoiceQty('').qty, 1, reason: 'empty is one, as before');
      expect(invoiceQty('2.0').qty, 2);
      expect(invoiceQty('1,200').qty, 1200);
      for (final bad in ['2.5', '0.4', '0', '-1', 'two']) {
        expect(invoiceQty(bad).qty, isNull, reason: bad);
        expect(invoiceQty(bad).error, contains('whole number'));
      }
    });
  });

  group('a rate of exchange is read as the server reads it (D16, MONEY-7)',
      () {
    test('77,5 is refused, not 775', () {
      expect(parseRateInput('77,5').value, isNull);
      expect(parseRateInput('77,5').error, contains('full stop'));
    });
    test('thousands commas, six decimals, above 0', () {
      expect(parseRateInput('1,234.5').value, 1234.5);
      expect(parseRateInput('75.123457').value, 75.123457);
      expect(parseRateInput('75.1234567').error,
          contains('at most six decimal places'));
      expect(parseRateInput('0').error, contains('above 0'));
      expect(parseRateInput('abc').error, contains('Write the rate'));
      expect(parseRateInput(' ').value, isNull);
      expect(parseRateInput(' ').error, isNull);
    });
    test('a space inside the rate is refused, not read as 775 (RV-INV-2)',
        () {
      for (final s in ['77 5', '7 7', '1 234.5', '77\u00a05']) {
        expect(parseRateInput(s).value, isNull, reason: s);
        expect(parseRateInput(s).error, contains('without spaces'),
            reason: s);
      }
      expect(parseRateInput(' 77.5 ').value, 77.5,
          reason: 'spaces at the ends are only trimmed');
    });
  });

  group('a line priced again prints the sum at its new price (RV-INV-1)', () {
    final line = hotelLine(
        hotel: 'Swissotel Al Maqam',
        city: 'Makkah',
        checkIn: DateTime(2026, 12, 20),
        checkOut: DateTime(2026, 12, 23),
        ratePerNightPkr: 503.25,
        currency: 'SAR');
    String calc(List<ItemDetail> f) =>
        f.firstWhere((d) => d.label == 'Calculation').value;

    test('the hotel sum is worked again from its rooms and nights', () {
      expect(calc(line.details),
          'SAR 503.25 × 1 room × 3 nights = SAR 1,509.75');
      final again = factsAtPrice(line.details, 484.38, 'SAR');
      expect(calc(again), 'SAR 484.38 × 1 room × 3 nights = SAR 1,453.14');
      // Every other fact is as the form wrote it, in its place.
      expect([for (final d in again) d.label],
          [for (final d in line.details) d.label]);
      expect(again.firstWhere((d) => d.label == 'Hotel').value,
          'Swissotel Al Maqam');
    });

    test('a sum that cannot be worked again is left off, never printed '
        'at the old price', () {
      final odd = [
        const ItemDetail('Hotel', 'Hilton'),
        const ItemDetail('Calculation', 'SAR 500 × 2 rooms × 3 nights'),
      ];
      expect([for (final d in factsAtPrice(odd, 480, 'SAR')) d.label],
          ['Hotel']);
    });

    test('facts with no price in them are as they were', () {
      const facts = [ItemDetail('Visa type', 'Umrah')];
      expect(factsAtPrice(facts, 450, 'SAR'), facts);
    });
  });

  group('a SAR line posts qty × SAR × rate, rounded once (MONEY-6, MONEY-8)',
      () {
    test('the paisa is the one of the whole line', () {
      expect(fxLinePkr(450.55, 3, 75.555), 102123.92,
          reason: '450.55 × 3 × 75.555 = 102,123.91575');
      expect(fxLinePkr(402.60, 2, 77), 62000.4);
      expect(fxLinePkr(3246.75, 2, 77), 499999.5);
      expect(fxLinePkr(0, 2, 77), 0);
    });

    test('the line keeps its rupees when saved and read back', () {
      final line = InvoiceItem(
          title: 'Visa',
          qty: 3,
          unitPkr: fxLinePkr(450.55, 3, 75.555) / 3,
          unitFx: 450.55);
      final back = InvoiceItem.fromMap(line.toMap());
      expect(back.totalPkr, 102123.92,
          reason: 'not 34,041.31 × 3 = 102,123.93');
      final doc = InvoiceDoc(
          number: 'MF-INV-20261218-0011',
          customerName: 'Bilal Ahmed',
          phone: '',
          dept: 'visas',
          currency: 'SAR',
          fxRate: '75.555',
          totalFx: 1351.65,
          items: [back]);
      expect(doc.totalPkr, 102123.92);
    });

    test('a rupee line is stored to the paisa, as before', () {
      const line = InvoiceItem(title: 'Hotel', qty: 3, unitPkr: 45000.5);
      expect(line.toMap()['unitPkr'], 45000.5);
      expect(const InvoiceItem(title: 'Hotel', unitPkr: 1000.004)
          .toMap()['unitPkr'], 1000);
    });
  });

  group('a line turned from rupees keeps its rupees (MONEY-4, SCR-1, D3)', () {
    test('turned again at the rate in force', () {
      const s = (pkr: 77000, fx: 0);
      expect(priceFromRupees(s, 77), 1000);
      expect(priceFromRupees(s, 80), 962.5);
      // A rupee cost turned, with charges and margin in SAR.
      expect(priceFromRupees((pkr: 30800, fx: 50), 77), 450);
    });
    test('the note of the rupees travels with the line, and comes off it',
        () {
      const line = InvoiceItem(
          title: 'Umrah package',
          unitPkr: 1000,
          details: [ItemDetail('Package', 'Economy')]);
      final noted = withRupeeSource(line, (pkr: 77000, fx: 0));
      expect(rupeeSourceOf(noted), (pkr: 77000, fx: 0));
      expect(rupeeSourceOf(line), isNull);
      final clean = withoutRupeeSource(noted);
      expect(clean.details.map((d) => d.label), ['Package']);
    });
  });

  group('the day a rate is for', () {
    test('the Pakistan day of a moment', () {
      expect(pkDayOf(DateTime.utc(2026, 12, 18, 20)), '2026-12-19');
      expect(pkDayOf(DateTime.utc(2026, 12, 18, 18)), '2026-12-18');
    });
  });

  group('billing travellers onto an invoice', () {
    test('a SAR invoice is priced in SAR; any other in rupees', () {
      const sar = InvoiceDoc(
          number: 'MF-INV-1',
          customerName: 'Karwan Travels Lahore',
          phone: '',
          dept: 'hotels',
          currency: 'SAR',
          fxRate: '75',
          items: [InvoiceItem(title: 'Hotel', unitPkr: 75000, unitFx: 1000)]);
      const quotationSar = InvoiceDoc(
          number: 'MF-INV-2',
          customerName: 'Karwan Travels Lahore',
          phone: '',
          dept: 'hotels',
          currency: 'SAR',
          fxRate: '75',
          rateSource: 'quotation',
          items: [InvoiceItem(title: 'Hotel', unitPkr: 75000)]);
      expect(billCurrency(sar), 'SAR');
      expect(billCurrency(quotationSar), 'PKR',
          reason: 'its lines are kept in rupees');
      expect(billCurrency(null), 'PKR');
    });
  });
}
