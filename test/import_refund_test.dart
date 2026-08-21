// §11 — importing twice must not double the money, and a refund the
// customer received must appear on the customer's statement.
//
// Both were silent. The import simply added every row again; the refund
// posted to two accounts neither of which the party engine looks at, so
// it scored zero everywhere a human would look for it.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/import_dedupe.dart';
import 'package:mavensfly/data/models/finance_models.dart';

FinTxn txn({
  required VoucherType voucher,
  required int amount,
  String? debit,
  String? credit,
  String refNo = 'R1',
  DateTime? date,
}) =>
    FinTxn(
      voucher: voucher,
      date: date ?? DateTime(2026, 3, 1),
      debitAccountId: debit ?? kCashId,
      creditAccountId: credit ?? kAccountsReceivableId,
      amountPkr: amount,
      refNo: refNo,
      partyId: 'party-1',
      createdBy: 'test',
    );

void main() {
  group('an import reference is a function of the row, not the clock', () {
    test('the same row gives the same reference, always', () {
      final a = stableImportRef(
          'MF-IMP', ['2026-03-01', 'Ayesha Ali', 'Umrah visa', '45000']);
      final b = stableImportRef(
          'MF-IMP', ['2026-03-01', 'Ayesha Ali', 'Umrah visa', '45000']);
      expect(a, b);
      // The old fallback was `MF-IMP-<today>-<row number>`: re-import
      // the same sheet tomorrow and every row looked new.
      expect(a, startsWith('MF-IMP-'));
    });

    test('and it is insensitive to the things a spreadsheet changes on '
        'its own', () {
      expect(
        stableImportRef('MF-IMP', ['  Ayesha Ali ', 'UMRAH VISA']),
        stableImportRef('MF-IMP', ['ayesha ali', 'umrah visa']),
      );
    });

    test('but a different row is a different reference', () {
      final base = ['2026-03-01', 'Ayesha Ali', 'Umrah visa', '45000'];
      expect(stableImportRef('MF-IMP', base),
          isNot(stableImportRef('MF-IMP', [...base.take(3), '46000'])));
      expect(stableImportRef('MF-IMP', base),
          isNot(stableImportRef('MF-IMP', ['2026-03-02', ...base.skip(1)])));
      // Field ORDER matters: two rows whose values are the same strings
      // shuffled are not the same row.
      expect(stableImportRef('MF-IMP', ['a', 'bc']),
          isNot(stableImportRef('MF-IMP', ['ab', 'c'])));
    });

    test('a booking keys on the booking, so a re-import is recognisable',
        () {
      // `millisecondsSinceEpoch % 10000` gave the same booking a new
      // file number every time, which is why importing twice made two
      // files and two sale vouchers.
      expect(stableImportRef('MF-FILE', ['bk_abc123']),
          stableImportRef('MF-FILE', ['bk_abc123']));
      expect(stableImportRef('MF-FILE', ['bk_abc123']),
          isNot(stableImportRef('MF-FILE', ['bk_abc124'])));
    });

    test('the reference is short enough to read down a phone', () {
      final ref = stableImportRef('MF-IMP', ['x' * 500]);
      expect(ref.length, lessThanOrEqualTo(16));
      expect(ref, matches(RegExp(r'^MF-IMP-[0-9A-Z]+$')));
    });
  });

  group('what the import reports', () {
    test('says whether it was the first time', () {
      // "400 imported" said nothing about whether those 400 were new.
      final t = ImportTally()
        ..posted = 12
        ..alreadyIn = 388;
      expect(t.summary, '12 posted, 388 already imported (skipped)');
    });

    test('and stays quiet about the categories that are empty', () {
      expect((ImportTally()..posted = 400).summary, '400 posted');
    });

    test('errors are counted separately from skips — one is a problem, '
        'the other is the system working', () {
      final t = ImportTally()
        ..posted = 1
        ..alreadyIn = 2;
      t.errors.addAll(['Row 4: invalid date', 'Row 9: party not found']);
      expect(t.summary, contains('2 already imported'));
      expect(t.summary, contains('2 skipped with errors'));
    });
  });

  group('a refund the customer received', () {
    final customer =
        Party(id: 'party-1', name: 'Ayesha Ali', type: 'customer');

    test('used to score ZERO against the party — the old entry touched '
        'neither side of the receivable', () {
      // Dr 'Sales Refunds' (a name-created income account) Cr Cash.
      final oldStyle = txn(
          voucher: VoucherType.payment,
          amount: 300000,
          debit: 'some-refunds-account',
          credit: kCashId);
      expect(partySignedAmount(customer, oldStyle), 0,
          reason: 'invisible in the balance, the aging, the statement '
              'lines and the statement PDF');
    });

    test('now clears the receivable it was always meant to clear', () {
      final refund = txn(
          voucher: VoucherType.payment,
          amount: 300000,
          debit: kAccountsReceivableId,
          credit: kCashId);
      expect(partySignedAmount(customer, refund), 300000);
    });

    test('and the full lifecycle nets to zero', () {
      // Invoice 300,000 → customer pays → cancelled with a refund.
      //
      // Cancelling voids this invoice's OWN auto vouchers (the sale),
      // but the receipt carries the RCP number and is not among them —
      // so before this fix AR was left at MINUS 300,000 permanently, and
      // the customer's statement said we still owed them the money we
      // had just handed back.
      final receipt = txn(
          voucher: VoucherType.receipt,
          amount: 300000,
          debit: kCashId,
          credit: kAccountsReceivableId,
          refNo: 'MF-RCP-260821-000001');
      final refund = txn(
          voucher: VoucherType.payment,
          amount: 300000,
          debit: kAccountsReceivableId,
          credit: kCashId,
          refNo: 'MF-INV-260821-000001-REFUND');
      // The sale voucher is voided, so it contributes nothing.
      final net = partySignedAmount(customer, receipt) +
          partySignedAmount(customer, refund);
      expect(net, 0, reason: 'the customer owes nothing and is owed '
          'nothing once the money has gone back');
    });

    test('a vendor refund still behaves like a vendor refund', () {
      // The payable side is untouched by any of this.
      final vendor = Party(id: 'v1', name: 'Al Haram', type: 'vendor');
      final bill = txn(
          voucher: VoucherType.bill,
          amount: 50000,
          debit: 'expense',
          credit: kAccountsPayableId);
      final payment = txn(
          voucher: VoucherType.payment,
          amount: 50000,
          debit: kAccountsPayableId,
          credit: kCashId);
      expect(partySignedAmount(vendor, bill), 50000);
      expect(partySignedAmount(vendor, payment), -50000);
    });
  });
}
