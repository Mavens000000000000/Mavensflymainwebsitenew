/// Accounts on the shared table.
///
/// Stricter than the other migrations, because this is the money
/// surface: a total sorted as text puts 9,000 above 480,000, and an
/// "outstanding" figure computed twice in two places is how a statement
/// and an invoice come to disagree about what somebody owes.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';

InvoiceDoc _doc({
  String number = 'MF-INV-0001',
  String kind = 'invoice',
  String customer = 'Ayesha Khan',
  String agency = '',
  int unit = 100000,
  int qty = 1,
  int paid = 0,
  String status = 'unpaid',
  DateTime? at,
}) =>
    InvoiceDoc(
      id: number,
      number: number,
      kind: kind,
      customerName: customer,
      agencyName: agency,
      phone: '+923001234567',
      dept: 'ticketing',
      items: [InvoiceItem(title: 'Air ticket', qty: qty, unitPkr: unit)],
      paidPkr: paid,
      status: status,
      createdAt: at,
    );

AppColumn<InvoiceDoc> _col(String id) =>
    invoiceColumns().firstWhere((c) => c.id == id);

void main() {
  group('money sorts as money', () {
    test('a total sorted as TEXT would be wrong, and is not', () {
      final small = _doc(number: 'a', unit: 9000);
      final big = _doc(number: 'b', unit: 480000);
      // As text, "480000" < "9000".
      expect('480000'.compareTo('9000'), lessThan(0));

      final sorted = appTableSort([big, small], _col('total'), true);
      expect([for (final d in sorted) d.totalPkr], [9000, 480000]);
    });

    test('EVERY numeric column declares a sortKey', () {
      // Generic, so the next money column added cannot quietly sort as
      // text.
      for (final c in invoiceColumns()) {
        if (!c.numeric) continue;
        expect(c.sortKey, isNotNull,
            reason: '${c.id} is numeric and would sort as text');
      }
    });

    test('the date column sorts by instant, not by its rendered string',
        () {
      final jan = _doc(number: 'jan', at: DateTime.utc(2026, 1, 9));
      final sep = _doc(number: 'sep', at: DateTime.utc(2026, 9, 3));
      // "3 Sep 2026" < "9 Jan 2026" alphabetically.
      expect('3 Sep 2026'.compareTo('9 Jan 2026'), lessThan(0));
      final sorted = appTableSort([sep, jan], _col('date'), true);
      expect([for (final d in sorted) d.number], ['jan', 'sep']);
    });

    test('a document with no date sorts to one end, not into the middle',
        () {
      final undated = _doc(number: 'none');
      final dated = _doc(number: 'has', at: DateTime.utc(2026, 5, 1));
      final sorted = appTableSort([dated, undated], _col('date'), true);
      expect(sorted.first.number, 'none');
    });
  });

  group('outstanding comes from the model, not a second subtraction', () {
    test('it reads balancePkr rather than subtracting again', () {
      // Two places computing what a customer owes is how a statement
      // and an invoice come to disagree.
      final d = _doc(unit: 100000, qty: 3, paid: 120000);
      expect(_col('outstanding').text(d), '${d.balancePkr}');
      expect(_col('outstanding').text(d), '180000');
    });

    test('an overpayment shows as negative rather than clamping to zero',
        () {
      // Clamping hides a real bookkeeping problem.
      final d = _doc(unit: 50000, paid: 60000);
      expect(d.balancePkr, -10000);
      expect(_col('outstanding').text(d), '-10000');
    });
  });

  group('what the row says', () {
    test('an agency name wins over the contact name when there is one', () {
      final b2b = _doc(customer: 'Bilal', agency: 'Skyline Travel');
      expect(_col('customer').text(b2b), 'Skyline Travel');
      expect(_col('customer').text(_doc(customer: 'Bilal')), 'Bilal');
    });

    test('a receipt is labelled a receipt, not by an invoice status', () {
      final r = _doc(kind: 'receipt', status: 'unpaid');
      expect(_col('kind').text(r), 'Receipt');
      // The status column must not report a receipt as UNPAID.
      expect(_col('status').text(r), 'receipt');
    });

    test('an invoice reports its own status', () {
      expect(_col('status').text(_doc(status: 'partial')), 'partial');
    });
  });

  group('search reaches what is hidden', () {
    test('a phone number finds the document even though the column is '
        'hidden by default', () {
      final d = _doc();
      expect(_col('phone').hiddenByDefault, isTrue);
      expect(appTableFilter([d], invoiceColumns(), '923001234567').length, 1);
    });

    test('and the number and customer work', () {
      final rows = [
        _doc(number: 'MF-INV-0001', customer: 'Ayesha Khan'),
        _doc(number: 'MF-INV-0002', customer: 'Bilal Ahmed'),
      ];
      expect(appTableFilter(rows, invoiceColumns(), '0002').single.number,
          'MF-INV-0002');
      expect(appTableFilter(rows, invoiceColumns(), 'ayesha').single.number,
          'MF-INV-0001');
    });
  });

  test('column ids are unique — visibility is remembered by id', () {
    final ids = [for (final c in invoiceColumns()) c.id];
    expect(ids.toSet().length, ids.length);
  });
}
