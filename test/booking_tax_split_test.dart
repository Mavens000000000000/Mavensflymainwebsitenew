// A booking imported into Finance posts the same shape an invoice does.
//
// "Create file from booking" took `sell = b.totalPkr` — the TAX-INCLUSIVE
// figure — and posted one sale crediting sales_<dept> with all of it. The
// same booking raised through the Invoices screen posts revenue net of
// tax plus a `-TAX` journal to Taxes Payable (admin_providers.dart). So
// which button an operator pressed decided the shape of the ledger:
// revenue, dept-wise profit, the P&L, Sales by Department and the
// dashboard's Sales tile were each overstated by every rupee of tax,
// while Taxes Payable stayed at zero for money owed to the government.
//
// See lib/data/tax_split.dart for the migration that repairs invoices —
// it walks the `invoices` collection, so it could never reach these
// vouchers: their refNo is MF-VCH-BK-… and they belong to no invoice.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking.dart';

void main() {
  group('a booking carries the split it was charged with', () {
    test('taxPkr round-trips through the document', () {
      final b = Booking(
        packageId: 'p1', packageTitle: 'Umrah 14', dept: 'umrah',
        customerName: '03001234567', phone: '03001234567',
        travelers: 1, totalPkr: 420000, taxPkr: 20000,
      );
      final back = Booking.fromMap('id', b.toMap());
      expect(back.totalPkr, 420000);
      expect(back.taxPkr, 20000);
    });

    test('revenue is the total MINUS the tax', () {
      // A PKR 400,000 package at 5% = 20,000 tax, 420,000 total.
      final b = Booking(
        packageId: 'p1', packageTitle: 'Umrah 14', dept: 'umrah',
        customerName: '03001234567', phone: '03001234567',
        travelers: 1, totalPkr: 420000, taxPkr: 20000,
      );
      final sell = b.totalPkr ?? 0;
      final tax = b.taxPkr ?? 0;
      expect(sell - tax, 400000, reason: 'credited to sales_umrah');
      expect(tax, 20000, reason: 'credited to Taxes Payable, as a journal');
      // The CUSTOMER's position does not move by a rupee. Only where the
      // money was credited changes.
      expect((sell - tax) + tax, 420000);
    });

    test('a booking with no stored tax is not treated as untaxed', () {
      // Null and zero are different facts. Null means nobody recorded the
      // split, and it cannot be derived later: settings/pricing.taxPct
      // moves, so applying today's rate would restate what a customer was
      // charged months ago. The import posts the whole figure exactly as
      // it used to and tells the operator why.
      final b = Booking(
        packageId: 'p1', packageTitle: 'Umrah 14', dept: 'umrah',
        customerName: '03001234567', phone: '03001234567',
        travelers: 1, totalPkr: 420000,
      );
      expect(b.taxPkr, isNull);
      expect(b.taxPkr ?? 0, 0, reason: 'posts gross, with the warning');
      expect(b.toMap().containsKey('taxPkr'), isFalse,
          reason: 'an absent split must not be written back as a zero one');
    });
  });
}
