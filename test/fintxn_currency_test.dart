// A Makkah hotel bills in SAR. The ledger only ever held rupees.
//
// Every FinTxn carried exactly one number, `amountPkr`. So when accounts
// posted a supplier bill for SAR 12,000, somebody converted it in their
// head and the rate they used was recorded NOWHERE. Months later nobody
// can reconcile the supplier's SAR statement against the PKR ledger, and
// nobody can say whether a difference is a rate move or a missing
// payment.
//
// The rule these tests defend: `amountPkr` stays the single
// authoritative number — every report, balance, statement and P&L reads
// it and only it. `currency` / `fxRate` / `amountFx` RECORD what it was
// converted from. They never replace it, and a voucher whose two halves
// disagree is refused by firestore.rules (see fxAgrees, and
// tool/rules/fintxnfx.test.mjs, which asserts the same arithmetic on the
// server).
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/finance_models.dart';

FinTxn txn({
  int amountPkr = 900000,
  String currency = 'PKR',
  double fxRate = 1,
  int amountFx = 0,
}) =>
    FinTxn(
      voucher: VoucherType.bill,
      date: DateTime(2026, 8, 21),
      debitAccountId: 'cos_hotels',
      creditAccountId: 'ap',
      amountPkr: amountPkr,
      currency: currency,
      fxRate: fxRate,
      amountFx: amountFx,
      refNo: 'MF-BILL-1',
    );

void main() {
  group('a rupee voucher is unchanged', () {
    test('it is not foreign', () {
      expect(txn().isForeign, isFalse);
    });

    test('and writes NONE of the three new keys — nothing that reads '
        'finTxns has to learn them to stay correct', () {
      final m = txn().toMap();
      expect(m.containsKey('currency'), isFalse);
      expect(m.containsKey('fxRate'), isFalse);
      expect(m.containsKey('amountFx'), isFalse);
      expect(m['amountPkr'], 900000);
    });

    test('a voucher written before any of this existed reads back as '
        'PKR', () {
      final old = FinTxn.fromMap('t1', {
        'voucher': 'bill',
        'date': '2026-01-01T00:00:00.000Z',
        'debitAccountId': 'cos_hotels',
        'creditAccountId': 'ap',
        'amountPkr': 500000,
      });
      expect(old.currency, 'PKR');
      expect(old.fxRate, 1);
      expect(old.amountFx, 0);
      expect(old.isForeign, isFalse);
    });
  });

  group('a foreign voucher records what it was converted from', () {
    final sar = txn(
        amountPkr: 900000, currency: 'SAR', fxRate: 75, amountFx: 12000);

    test('SAR 12,000 at 75 is PKR 900,000', () {
      expect(sar.isForeign, isTrue);
      expect(sar.impliedPkr, 900000);
      expect(sar.amountPkr, sar.impliedPkr);
    });

    test('and it survives the round trip', () {
      final back = FinTxn.fromMap('t1', sar.toMap());
      expect(back.currency, 'SAR');
      expect(back.fxRate, 75);
      expect(back.amountFx, 12000);
      expect(back.amountPkr, 900000);
    });

    test('a fractional rate rounds to whole rupees', () {
      // USD at 278.35 — a real rate has paisa in it, and the ledger
      // does not.
      final usd = txn(
          amountPkr: 139175,
          currency: 'USD',
          fxRate: 278.35,
          amountFx: 500);
      expect(usd.impliedPkr, 139175);
    });

    test('a voucher whose halves disagree is detectable — which is '
        'exactly what the firestore rule refuses to store', () {
      final wrong = txn(
          amountPkr: 500, currency: 'SAR', fxRate: 75, amountFx: 12000);
      expect(wrong.impliedPkr, 900000);
      expect(wrong.amountPkr, isNot(wrong.impliedPkr));
    });

    test('a zero foreign amount is not a foreign voucher — a currency '
        'label on its own says nothing', () {
      expect(txn(currency: 'SAR', fxRate: 75).isForeign, isFalse);
    });
  });

  group('amountPkr remains the only number the books are kept in', () {
    test('a foreign voucher still reports its PKR amount to reports', () {
      // Stated as a test because it is the property the whole design
      // rests on: nothing downstream branches on currency. If a report
      // ever starts reading amountFx, a foreign bill silently enters
      // the P&L as 12,000 rupees instead of 900,000.
      final sar = txn(
          amountPkr: 900000,
          currency: 'SAR',
          fxRate: 75,
          amountFx: 12000);
      expect(sar.amountPkr, 900000);
      expect(sar.toMap()['amountPkr'], 900000);
    });

    test('an unknown currency code is stored, not corrected', () {
      // The list of currencies this agency deals in is not the app's
      // to police, and silently rewriting one to PKR would be the
      // worst of the options.
      final aed = txn(
          amountPkr: 68000, currency: 'AED', fxRate: 68, amountFx: 1000);
      expect(FinTxn.fromMap('t', aed.toMap()).currency, 'AED');
    });
  });

  group('the client boundary IS the rule\'s boundary', () {
    // The client used to round the product first. fx 1 at 75.499: PKR
    // 74 rounded to 75, passed the client, and was refused by
    // firestore.rules — which the screen reported as "needs finance
    // posting rights", to an accountant who had them.
    test('a rounded-down figure on a fractional rate is refused on both '
        'sides', () {
      expect(fxAgreesPkr(fx: 1, rate: 75.499, pkr: 74), isFalse);
    });
    test('within one rupee of the unrounded product agrees', () {
      expect(fxAgreesPkr(fx: 1, rate: 75.499, pkr: 75), isTrue);
      expect(fxAgreesPkr(fx: 100, rate: 75.5, pkr: 7550), isTrue);
      expect(fxAgreesPkr(fx: 100, rate: 75.5, pkr: 7551), isTrue);
    });
    test('further than that does not', () {
      expect(fxAgreesPkr(fx: 100, rate: 75.5, pkr: 7552), isFalse);
    });
    test('a zero amount or rate never agrees', () {
      expect(fxAgreesPkr(fx: 0, rate: 75.5, pkr: 0), isFalse);
      expect(fxAgreesPkr(fx: 100, rate: 0, pkr: 0), isFalse);
    });
  });
}
