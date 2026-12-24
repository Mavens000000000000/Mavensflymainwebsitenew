// An approved change that is refused when it is applied, and what becomes of
// its approval (review of the night's doors, 24 December 2026, DOORS-2).
//
// The books moved on while it waited: the approval is of no use any more and
// the refusal says so. It stayed "approved" all the same, so the button
// Approvals stood above the seller's invoices for ever, with nothing to do
// behind it. Now it is withdrawn together with the refusal.
//
// What passes leaves it good: a month the CEO can open again, a database that
// does not answer just now. There the words used to say the same, "this one
// cannot be used any more", and sent the person to the CEO for nothing.
//
// The real AdminRepo on the in-memory Firestore; the server is made up.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_allocation.dart';
import 'package:mavensfly/data/invoice_cancel.dart';
import 'package:mavensfly/data/invoice_money_move.dart';
import 'package:mavensfly/data/invoice_payment.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/safeguards.dart';

import 'support/gill_ledger.dart';
import 'support/signed_in.dart';

const _noUse = 'Ask for a new approval; this one cannot be used any more.';
const _kept = 'The approval is kept.';

/// Rs 3,000,000 for Gill Travel, Rs 1,500,000 of it received by bank.
Future<String> _invoice() async {
  seed();
  final id = (await repo.saveInvoice(
    InvoiceDoc(
      number: kInv,
      partyType: 'b2b',
      agentId: 'AG1',
      customerName: 'Gill Travel',
      agencyName: 'Gill Travel',
      phone: '0300-7777777',
      dept: 'umrah',
      items: const [InvoiceItem(title: 'Umrah package', unitPkr: 3000000)],
      createdAt: DateTime.utc(2026, 12, 19, 5),
    ),
  )).id;
  await _receive(id, 1500000);
  return id;
}

Future<void> _receive(String id, num amountPkr) => repo.recordInvoicePayment(
  inv(id),
  amountPkr: amountPkr,
  method: 'Bank Transfer',
  paidAt: DateTime(2026, 12, 20),
);

/// The approved request of [type] on [d] as it stands now.
Map<String, dynamic> _approved(String type, InvoiceDoc d) => {
  'id': 'ap1',
  'type': type,
  'number': d.number,
  'status': 'approved',
  'mine': true,
  'payload': type == 'refund'
      ? {'docId': d.id, 'doc': d.toMap(), 'refundPkr': d.paidPkr}
      : {
          'docId': d.id,
          'existingId': d.id,
          'doc': edited(d, {'discountPkr': 1200000}).toMap(),
          'opened': d.toMap(),
          'paidWhenOpened': d.paidPkr,
        },
};

/// Pressed "Apply the change": what was said, whether the request was marked
/// as applied, and what the server was asked to withdraw.
Future<(String, bool, List<Object?>)> _apply(
  WidgetTester t,
  Map<String, dynamic> a, {
  void Function(String path)? onSent,
}) async {
  late WidgetRef ref;
  await t.pumpWidget(
    ProviderScope(
      overrides: [adminRepoProvider.overrideWithValue(repo)],
      child: MaterialApp(
        home: Consumer(
          builder: (_, r, _) {
            ref = r;
            return const SizedBox();
          },
        ),
      ),
    ),
  );
  final server = FakeServer()..onSent = onSent;
  final said = await t.runAsync(
    () => server.run(() async {
      try {
        return await applyApproved(ref, a);
      } on StateError catch (e) {
        return 'REFUSED ${e.message}';
      }
    }),
  );
  return (
    said!,
    server.sent.any((s) => s.$1.endsWith('/admin/approvals/applied')),
    [
      for (final (path, body) in server.sent)
        if (path.endsWith('/admin/approvals/decide')) body,
    ],
  );
}

void main() {
  setUpAll(installLedger);
  setUp(() => store.clear());

  for (final type in ['refund', 'discount']) {
    testWidgets('$type: more was received since, so it is refused and '
        'withdrawn', (t) async {
      late String id;
      late Map<String, dynamic> a;
      await t.runAsync(() async {
        id = await _invoice();
        a = _approved(type, inv(id));
        await _receive(id, 50000);
      });
      final before = Map.of(store.docs);
      final (said, applied, withdrawn) = await _apply(t, a);
      expect(said, startsWith('REFUSED '));
      expect(said, contains('1,550,000'));
      expect(said, endsWith(_noUse));
      expect(applied, isFalse, reason: 'nothing was applied');
      expect(withdrawn, [
        {'id': 'ap1', 'withdraw': true},
      ]);
      expect(store.docs, before);
    });
  }

  testWidgets('the refusal is said although the server does not answer', (
    t,
  ) async {
    late Map<String, dynamic> a;
    await t.runAsync(() async {
      final id = await _invoice();
      a = _approved('refund', inv(id));
      await _receive(id, 50000);
    });
    final (said, _, withdrawn) = await _apply(
      t,
      a,
      onSent: (path) {
        if (path.endsWith('/admin/approvals/decide')) {
          throw Exception('no line');
        }
      },
    );
    expect(said, endsWith(_noUse));
    expect(withdrawn, hasLength(1));
  });

  testWidgets('a closed month: the approval is kept, and it is applied once '
      'the CEO opened the month again', (t) async {
    late String id;
    late Map<String, dynamic> a;
    await t.runAsync(() async {
      id = await _invoice();
      a = _approved('refund', inv(id));
    });
    store.docs['settings/books'] = {
      'closedThrough': '2026-12',
      'closedUntilIso': '2026-12-31T19:00:00.000Z',
    };
    final (said, applied, withdrawn) = await _apply(t, a);
    expect(said, contains('December 2026 is closed'));
    expect(said, endsWith('Ask the CEO to reopen the month. $_kept'));
    expect(applied, isFalse);
    expect(withdrawn, isEmpty);
    expect(inv(id).status, isNot('cancelled'));

    store.docs['settings/books'] = {'closedThrough': '', 'closedUntilIso': ''};
    final (then, used, _) = await _apply(t, a);
    expect(then, startsWith('Applied.'));
    expect(used, isTrue);
    expect(inv(id).status, 'cancelled');
  });

  testWidgets('an earlier refund was voided: the approval is kept while '
      'somebody brings it back', (t) async {
    late String id;
    late Map<String, dynamic> a;
    await t.runAsync(() async {
      id = await _invoice();
      a = _approved('refund', inv(id));
    });
    FinTxn refund({required bool voided}) => FinTxn(
      voucher: VoucherType.payment,
      date: DateTime(2026, 12, 21),
      debitAccountId: 'ar_agents',
      creditAccountId: 'bank',
      amountPkr: 1500000,
      partyId: 'AG1',
      invoiceId: id,
      refNo: '$kInv-REFUND',
      description: 'AUTO · Refund — $kInv Gill Travel',
      voided: voided,
    );
    put('refund1', refund(voided: true));
    final (said, applied, withdrawn) = await _apply(t, a);
    expect(said, endsWith('then cancel the invoice. $_kept'));
    expect(applied, isFalse);
    expect(withdrawn, isEmpty);

    put('refund1', refund(voided: false));
    final (then, used, _) = await _apply(t, a);
    expect(then, startsWith('Applied.'));
    expect(used, isTrue);
    expect(inv(id).status, 'cancelled');
  });

  testWidgets('the database does not answer in the middle of the save: the '
      'approval is kept, and works a minute later', (t) async {
    late String id;
    late Map<String, dynamic> a;
    await t.runAsync(() async {
      id = await _invoice();
      a = _approved('discount', inv(id));
    });
    var reads = 0;
    store.readFails = (path) => path == 'invoices/$id' && ++reads > 1;
    final (said, applied, withdrawn) = await _apply(t, a);
    expect(said, startsWith('REFUSED Nothing was saved:'));
    expect(said, endsWith('Try again in a minute. $_kept'));
    expect(applied, isFalse);
    expect(withdrawn, isEmpty);
    expect(inv(id).discountPkr, 0);

    store.readFails = null;
    final (then, used, _) = await _apply(t, a);
    expect(then, startsWith('Applied'));
    expect(used, isTrue);
    expect(inv(id).discountPkr, 1200000);
  });

  // The sentences as the console builds them. Another wording in one of the
  // first four would withdraw an approval that is still good.
  test('which refusals pass', () {
    final deposit = onAccount();
    for (final why in [
      closedMonthText('Not corrected', 'December 2026'),
      moneyMonthClosed('December 2026', kInv, 50000),
      allocationsUnreadText(deposit),
      amountLockText(deposit, const [(invoiceNumber: kInv, amountPkr: 50000)]),
    ]) {
      expect(approvalStillGood(why), isTrue, reason: why);
    }
    const gone = InvoiceDoc(
      number: kInv,
      customerName: 'Noor Tours',
      phone: '',
      dept: 'umrah',
      items: [],
    );
    for (final why in [
      discountPaidMovedText(kInv, 100000, 150000),
      cancelPaidMovedText(kInv, 100000, 150000),
      cancelMovedText(gone),
      invoiceMovedMeanwhile(gone),
      priceChangedMeanwhile(kInv, 300000, 350000),
      paidChangedText(kInv, 100000, 150000),
      moneyChangedMeanwhile(kInv),
      cancelledMeanwhileText(kInv),
    ]) {
      expect(approvalStillGood(why), isFalse, reason: why);
    }
  });
}
