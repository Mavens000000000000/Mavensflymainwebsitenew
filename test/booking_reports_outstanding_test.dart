// Outstanding is gross against gross.
//
// The per-booking margin report fed Selling from `invoiceSellingTotals`
// (revenuePkr — total MINUS tax) and Received from `invoicePaidTotals`
// (paidPkr — the tax-INCLUSIVE cash that actually arrived), then printed
// `selling - received`. So a 100,000 + 5,000 tax invoice, paid in full,
// reported Outstanding -5,000 — and lib/core/utils/format.dart calls a
// negative balance "an overpayment, and a bookkeeping problem worth
// seeing". The report invented one on every taxed invoice that was
// simply settled, and understated the chase by the tax on every partly
// paid one, so an operator working from the CSV under-collected.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/booking_reports.dart';

/// `totalPkr` is derived — subtotal - discount + margin + tax — so the
/// fixture states the net line and the tax, and the total follows.
InvoiceDoc inv({
  String number = 'MF-INV-0042',
  int net = 100000,
  int tax = 5000,
  int paid = 0,
  String status = 'sent',
}) =>
    InvoiceDoc(
      id: number,
      number: number,
      customerName: 'Bilal Ahmed',
      phone: '03211234567',
      dept: 'umrah',
      items: [InvoiceItem(title: 'Umrah package', unitPkr: net)],
      taxPkr: tax,
      paidPkr: paid,
      status: status,
    );

void main() {
  group('the three columns are measured the same way', () {
    test('a fully settled taxed invoice owes nothing — not a negative', () {
      final invoices = [inv(paid: 105000)];
      expect(invoiceSellingTotals(invoices)['MF-INV-0042'], 100000,
          reason: 'Selling stays net of tax — revenue is not the tax');
      expect(invoicePaidTotals(invoices)['MF-INV-0042'], 105000,
          reason: 'Received is the cash that actually arrived');
      expect(invoiceOutstandingTotals(invoices)['MF-INV-0042'], 0,
          reason: 'the old report printed -5,000 here');
    });

    test('a partly paid invoice owes the FULL remainder', () {
      // Paid 50,000 of 105,000. The old arithmetic said 100,000 - 50,000
      // = 50,000, so anyone chasing balances from the CSV under-collected
      // by the tax on every invoice.
      final invoices = [inv(paid: 50000)];
      expect(invoiceOutstandingTotals(invoices)['MF-INV-0042'], 55000);
    });

    test('an untaxed invoice is unaffected', () {
      final invoices = [inv(net: 100000, tax: 0, paid: 40000)];
      expect(invoiceOutstandingTotals(invoices)['MF-INV-0042'], 60000);
    });

    test('a cancelled invoice is excluded, like the other two maps', () {
      final invoices = [inv(paid: 105000, status: 'cancelled')];
      expect(invoiceOutstandingTotals(invoices).containsKey('MF-INV-0042'),
          isFalse);
      expect(invoiceSellingTotals(invoices).containsKey('MF-INV-0042'),
          isFalse);
    });
  });
}
