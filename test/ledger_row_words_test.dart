// The words of one row of a party's ledger window (release 23 review,
// minor 4c): the voucher's name, then what the entry says, and the name
// only once when the entry's own words begin with it.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';

void main() {
  test('a cost bill is not called "Vendor Bill — Vendor bill …"', () {
    const said =
        'Vendor bill MF-INV-261219-0001-COST-1 · Against invoice '
        'MF-INV-261219-0001 · Hotel Makkah — 3 nights quad · '
        'Cost: SAR 1,410 at 77 = PKR 108,570';
    expect(ledgerRowWords('Vendor Bill', said), said);
  });

  test('every other entry keeps the voucher\'s name in front', () {
    expect(
      ledgerRowWords('Vendor Payment', 'Bank transfer · Ref: ZZ-0001'),
      'Vendor Payment — Bank transfer · Ref: ZZ-0001',
    );
    expect(
      ledgerRowWords(
        'Vendor Bill',
        'Reversal of vendor bill MF-INV-261219-0001-COST-1',
      ),
      'Vendor Bill — Reversal of vendor bill MF-INV-261219-0001-COST-1',
    );
    expect(ledgerRowWords('Receipt', ''), 'Receipt');
  });
}
