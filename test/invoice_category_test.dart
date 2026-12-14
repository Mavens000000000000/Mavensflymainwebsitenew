import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';

void main() {
  test('an invoice is filed by category, never by an office department', () {
    expect(kInvoiceCategories.values,
        ['Umrah / Hajj', 'Visa', 'Hotel', 'Air ticket', 'Transport', 'Tour']);
    for (final label in kInvoiceCategories.values) {
      expect(label.contains('Department'), isFalse);
    }
    // The keys are the six sales accounts the ledger posts to.
    expect(kInvoiceCategories.keys.toSet(),
        {'umrah', 'visas', 'hotels', 'ticketing', 'transport', 'tours'});
  });

  test('anything else reads Other', () {
    expect(invoiceCategoryLabel('visas'), 'Visa');
    for (final d in ['sales', 'hr', 'accounts', 'website', 'operations', '']) {
      expect(invoiceCategoryLabel(d), 'Other');
    }
  });

  test('every ready service form has a category with a sales account', () {
    for (final s in InvoiceService.values) {
      expect(kInvoiceCategories.containsKey(categoryOfService(s)), isTrue,
          reason: s.name);
    }
    expect(categoryOfService(InvoiceService.airTicket), 'ticketing');
  });

  test('the invoice editor offers no Department box', () {
    final src = File('lib/features/admin/admin_invoices.dart').readAsStringSync();
    expect(src.contains("labelText: 'Department'"), isFalse);
    expect(src.contains("labelText: 'Category'"), isTrue);
    expect(src.contains('for (final d in Department.values)'), isFalse);
  });
}
