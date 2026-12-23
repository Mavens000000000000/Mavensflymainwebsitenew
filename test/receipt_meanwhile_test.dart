// A receipt corrected or deleted while something else happens to it, or to
// its invoice (release 24 repairs: papers majors 4 and 5, minor 10; money
// findings 3, 7 and 20).
//
// A correction window hands over what it SAW when it opened; a receipt that
// is not that any more was corrected by another desk meanwhile, and the
// older window is refused instead of writing that correction over. Deleting
// a receipt works Paid out from the entries that remain, inside the one
// step, and starts afresh when Paid moved under it. After either, the invoice
// shows the method and day of the latest receipt that remains.
//
// The real AdminRepo on the in-memory Firestore.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_payment.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/receipt_edit_dialog.dart';
import 'package:mavensfly/features/admin/safeguards.dart';

import 'support/gill_ledger.dart';
import 'support/signed_in.dart';

final _day = DateTime(2026, 12, 20);
final _later = DateTime(2026, 12, 21);

const _corrected = 'This receipt was corrected in the meantime';

Future<String> _invoice({num total = 300000, num paid = 0}) async {
  seed();
  return (await repo.saveInvoice(
    InvoiceDoc(
      number: kInv,
      partyType: 'b2b',
      agentId: 'AG1',
      customerName: 'Gill Travel',
      agencyName: 'Gill Travel',
      phone: '0300-7777777',
      dept: 'umrah',
      items: [InvoiceItem(title: 'Umrah package', unitPkr: total)],
      paidPkr: paid,
      status: paid > 0 ? 'partial' : 'unpaid',
      paymentMethod: paid > 0 ? 'Bank Transfer' : null,
      createdAt: DateTime.utc(2026, 12, 19, 5),
    ),
  )).id;
}

Future<InvoiceDoc> _receive(
  String id,
  num amountPkr, {
  String method = 'Bank Transfer',
  String ref = '',
  DateTime? on,
}) => repo.recordInvoicePayment(
  inv(id),
  amountPkr: amountPkr,
  method: method,
  paidAt: on ?? _day,
  reference: ref,
  accountId: method == 'Cash' ? 'cash' : 'bank',
);

/// The receipt as a correction window finds it when it opens.
ReceiptSeen _opened(String number) {
  final e = live(number).single;
  return receiptSeen(
    inv(number),
    amountPkr: e.amountPkr,
    accountId: e.debitAccountId,
  );
}

Future<void> _correct(
  InvoiceDoc window, {
  required num amountPkr,
  String method = 'Bank Transfer',
  DateTime? on,
  String reference = '',
  required ReceiptSeen seen,
}) => repo.editReceipt(
  window,
  amountPkr: amountPkr,
  method: method,
  paidAt: on ?? _day,
  reference: reference,
  seen: seen,
);

num _cash() => txns()
    .where((t) => !t.voided)
    .fold<num>(
      0,
      (a, t) =>
          a +
          (t.debitAccountId == 'cash' ? t.amountPkr : 0) -
          (t.creditAccountId == 'cash' ? t.amountPkr : 0),
    );

/// What [party] owes, by the receivable side of its live entries.
num _owes(String party) => txns()
    .where((t) => !t.voided && t.partyId == party)
    .fold<num>(
      0,
      (a, t) =>
          a +
          (t.debitAccountId.startsWith('ar') ? t.amountPkr : 0) -
          (t.creditAccountId.startsWith('ar') ? t.amountPkr : 0),
    );

/// Paid on the invoice against what the ledger holds for it, by hand: its
/// live receipts and the money applied to it. '' when they agree.
String _agrees(String id) {
  final i = store.docs['invoices/$id'];
  if (i == null) return 'the invoice is gone';
  num held = 0;
  for (final t in txns()) {
    if (t.voided) continue;
    if (t.voucher.name == 'receipt' && t.invoiceId == id) held += t.amountPkr;
    for (final a in t.invoiceAllocations) {
      if (a.invoiceNumber == kInv) held += a.amountPkr;
    }
  }
  final paid = i['paidPkr'] as num;
  return paid == held ? '' : 'Paid $paid, the ledger holds $held';
}

Future<String> _said(Future<Object?> Function() step) async {
  try {
    await step();
    return 'ok';
  } on StateError catch (e) {
    return e.message;
  }
}

/// Two desks in the same moment: [second] starts when [first] has made its
/// [k]th read. What each said, or null when [first] makes fewer reads.
Future<(String, String)?> _crossAt(
  int k,
  Future<Object?> Function() first,
  Future<Object?> Function() second,
) async {
  var reads = 0;
  Future<String>? other;
  store.onRead = (_) {
    if (other == null && ++reads == k) other = _said(second);
  };
  final one = await _said(first);
  store.onRead = null;
  if (other == null) return null;
  return (one, await other!);
}

/// [make] sets the books and gives the two steps with the windows both
/// desks have open; [check] looks at the books after both, told where the
/// second step started and what each step said.
Future<void> _cross(
  Future<(Future<Object?> Function(), Future<Object?> Function())> Function()
  make,
  void Function(String where, String saidA, String saidB) check,
) async {
  for (final (name, swap) in [
    ('one after the other', false),
    ('the other way round', true),
  ]) {
    final (a, b) = await make();
    final one = await _said(swap ? b : a);
    final two = await _said(swap ? a : b);
    check(name, swap ? two : one, swap ? one : two);
  }
  var any = false;
  for (var k = 1; k < 80; k++) {
    final (a, b) = await make();
    final both = await _crossAt(k, a, b);
    if (both == null) break;
    any = true;
    check(
      'the second step started at read $k: said "${both.$1}" and '
      '"${both.$2}"',
      both.$1,
      both.$2,
    );
  }
  expect(any, isTrue, reason: 'the first step reads the store');
}

DateTime? _shownDay(String id) => inv(id).paidAt?.toUtc();

void main() {
  setUpAll(installLedger);
  setUp(() => store.clear());

  group('A correction never overwrites a newer one', () {
    test('B corrects the amount; A, with the same window open, changes only '
        'the reference: refused, nothing changes', () async {
      final id = await _invoice();
      final r = (await _receive(id, 100000, ref: 'HBL-1')).number;
      final a = inv(r), seenA = _opened(r);
      // B saves first.
      await _correct(
        inv(r),
        amountPkr: 90000,
        reference: 'HBL-1',
        seen: _opened(r),
      );
      expect((bank(), inv(id).paidPkr), (90000, 90000));
      final before = Map.of(store.docs);
      await expectLater(
        _correct(a, amountPkr: 100000, reference: 'HBL-2', seen: seenA),
        refusal(
          '$_corrected (now Rs 90,000 by Bank Transfer). Nothing '
          'was changed. Open it again.',
        ),
      );
      expect(store.docs, before, reason: 'the older window wrote nothing');
      expect(referenceInNotes(inv(r).notes), 'HBL-1');
    });

    test('B moves it to Cash; A changes only the reference: refused, and the '
        'money stays in cash', () async {
      final id = await _invoice();
      final r = (await _receive(id, 100000, ref: 'HBL-1')).number;
      final a = inv(r), seenA = _opened(r);
      await _correct(
        inv(r),
        amountPkr: 100000,
        method: 'Cash',
        reference: 'HBL-1',
        seen: seenA,
      );
      expect((bank(), _cash()), (0, 100000));
      await expectLater(
        _correct(a, amountPkr: 100000, reference: 'HBL-2', seen: seenA),
        refusal('$_corrected (now Rs 100,000 by Cash).'),
      );
      expect((bank(), _cash()), (0, 100000));
      expect(inv(r).paymentMethod, 'Cash');
      expect(live(r).single.description, contains('via Cash'));
    });

    test('a caller with only the paper (an older approval, a correction made '
        'without the window) is refused the same way', () async {
      final id = await _invoice();
      final r = (await _receive(id, 100000, ref: 'HBL-1')).number;
      final a = inv(r);
      await _correct(
        inv(r),
        amountPkr: 90000,
        reference: 'HBL-1',
        seen: _opened(r),
      );
      await expectLater(
        repo.editReceipt(
          a,
          amountPkr: 100000,
          method: 'Bank Transfer',
          paidAt: _day,
          reference: 'HBL-2',
        ),
        refusal(
          '$_corrected (now Rs 90,000 by Bank Transfer). Nothing '
          'was changed. Open it again.',
        ),
      );
      await expectLater(
        repo.checkApproved('receipt', a, amountPkr: 100000, paidAt: _day),
        refusal(_corrected),
      );
      expect(
        (bank(), inv(id).paidPkr, referenceInNotes(inv(r).notes)),
        (90000, 90000, 'HBL-1'),
      );
    });

    test('a window opened afresh corrects it', () async {
      final id = await _invoice();
      final r = (await _receive(id, 100000, ref: 'HBL-1')).number;
      await _correct(
        inv(r),
        amountPkr: 100000,
        method: 'Cash',
        reference: 'HBL-1',
        seen: _opened(r),
      );
      await _correct(
        inv(r),
        amountPkr: 100000,
        method: 'Cash',
        reference: 'HBL-2',
        seen: _opened(r),
      );
      expect(referenceInNotes(inv(r).notes), 'HBL-2');
      expect((bank(), _cash(), inv(id).paidPkr), (0, 100000, 100000));
    });

    test('the day and the reference count too, and a receipt in riyals is '
        'refused the same way', () async {
      final id = await _invoice();
      final r = (await _receive(id, 100000, ref: 'HBL-1')).number;
      final seenA = _opened(r);
      await _correct(
        inv(r),
        amountPkr: 100000,
        on: _later,
        reference: 'HBL-1',
        seen: _opened(r),
      );
      await expectLater(
        _correct(inv(r), amountPkr: 100000, reference: 'HBL-1', seen: seenA),
        refusal(_corrected),
      );
      // The window that was opened before the day changed is refused even
      // when it asks for nothing new.
      await expectLater(
        _correct(
          inv(r),
          amountPkr: 100000,
          on: _later,
          reference: 'HBL-1',
          seen: seenA,
        ),
        refusal(_corrected),
      );
    });

    // The window asks the server for the month-end lock before it saves:
    // answered by the stand-in, with open books.
    testWidgets(
      'through the window: the correction of another desk is not '
      'written over',
      (t) => FakeServer().run(() async {
        late String id;
        late String r;
        await t.runAsync(() async {
          id = await _invoice();
          r = (await _receive(id, 100000, ref: 'HBL-1')).number;
        });
        await t.pumpWidget(
          consoleOnLedger(
            Consumer(
              builder: (c, ref, _) => TextButton(
                onPressed: () => showReceiptEditor(c, ref, inv(r)),
                child: const Text('open'),
              ),
            ),
          ),
        );
        await t.tap(find.text('open'));
        await _pumps(t);
        expect(
          find.byKey(const ValueKey('receipt-edit-amount')),
          findsOneWidget,
          reason: 'the window opened on the receipt',
        );
        // Another desk corrects it to 90,000 while this window is open.
        await t.runAsync(
          () => _correct(
            inv(r),
            amountPkr: 90000,
            reference: 'HBL-1',
            seen: _opened(r),
          ),
        );
        await t.enterText(
          find.byKey(const ValueKey('receipt-edit-reference')),
          'HBL-2',
        );
        await t.tap(find.byKey(const ValueKey('receipt-edit-save')));
        await _pumps(t);
        expect(
          find.text(
            '$_corrected (now Rs 90,000 by Bank Transfer). Nothing '
            'was changed. Open it again.',
          ),
          findsOneWidget,
        );
        expect(
          (bank(), inv(id).paidPkr, referenceInNotes(inv(r).notes)),
          (90000, 90000, 'HBL-1'),
        );
      }),
    );
  });

  group('A correction that waited for approval', () {
    Map<String, dynamic> asked(String r, {required num amountPkr}) => {
      'id': 'ap1',
      'type': 'receipt',
      'number': r,
      'status': 'approved',
      'mine': true,
      'payload': {
        'docId': r,
        'doc': inv(r).toMap(),
        'amountPkr': amountPkr,
        'method': 'Bank Transfer',
        'paidAt': _day.toIso8601String(),
        'reference': '',
        'seen': receiptSeenToMap(_opened(r)),
      },
    };

    /// Pressed "Apply the change" in Approvals. What was said, and whether
    /// the approval was used up on the server.
    Future<(String, bool)> apply(WidgetTester t, Map<String, dynamic> a) async {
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
      final server = FakeServer({
        '/admin/approvals/applied': {'payload': a['payload']},
      });
      final said = await t.runAsync(
        () => server.run(() async {
          try {
            return await applyApproved(ref, a);
          } on StateError catch (e) {
            return 'REFUSED ${e.message}';
          }
        }),
      );
      final used = server.sent.any(
        (s) => s.$1.endsWith('/admin/approvals/applied'),
      );
      return (said!, used);
    }

    testWidgets('corrected by another desk while it waited: refused in words, '
        'and the approval is kept', (t) async {
      late String id;
      late String r;
      late Map<String, dynamic> a;
      await t.runAsync(() async {
        id = await _invoice(total: 3000000);
        r = (await _receive(id, 1500000)).number;
        a = asked(r, amountPkr: 200000);
        await _correct(
          inv(r),
          amountPkr: 1450000,
          method: 'Cash',
          seen: _opened(r),
        );
      });
      final before = Map.of(store.docs);
      final (said, used) = await apply(t, a);
      expect(
        said,
        'REFUSED $_corrected (now Rs 1,450,000 by Cash). Nothing was '
        'changed. Open it again. Ask for a new approval; this one cannot '
        'be used any more.',
      );
      expect(used, isFalse, reason: 'it used to be used up, with no word');
      expect(store.docs, before);
      expect((_cash(), inv(id).paidPkr), (1450000, 1450000));
    });

    testWidgets('nobody touched it: applied, and used up', (t) async {
      late String id;
      late String r;
      late Map<String, dynamic> a;
      await t.runAsync(() async {
        id = await _invoice(total: 3000000);
        r = (await _receive(id, 1500000)).number;
        a = asked(r, amountPkr: 200000);
      });
      final (said, used) = await apply(t, a);
      expect(said, 'Applied.');
      expect(used, isTrue);
      expect(
        (bank(), inv(id).paidPkr, live(r).single.amountPkr),
        (200000, 200000, 200000),
      );
    });
  });

  group('Deleting a receipt reads what remains in the same step', () {
    test('two receipts deleted by two desks in the same moment: Paid is what '
        'the third one holds', () async {
      late String id;
      await _cross(
        () async {
          id = await _invoice();
          final r1 = (await _receive(id, 100000)).number;
          final r2 = (await _receive(id, 85000)).number;
          await _receive(id, 15000);
          final a = inv(r1), b = inv(r2);
          return (
            () => repo.deleteInvoiceDoc(a),
            () => repo.deleteInvoiceDoc(b),
          );
        },
        (where, a, b) {
          expect((a, b), ('ok', 'ok'), reason: where);
          expect(
            (inv(id).paidPkr, bank(), _agrees(id)),
            (15000, 15000, ''),
            reason: where,
          );
        },
      );
    });

    test('one receipt deleted while another is corrected from 85,000 to '
        '58,000', () async {
      late String id;
      await _cross(
        () async {
          id = await _invoice();
          final r1 = (await _receive(id, 100000)).number;
          final r2 = (await _receive(id, 85000)).number;
          final a = inv(r1), b = inv(r2), seen = _opened(r2);
          return (
            () => repo.deleteInvoiceDoc(a),
            () => _correct(b, amountPkr: 58000, seen: seen),
          );
        },
        (where, a, b) {
          expect((a, b), ('ok', 'ok'), reason: where);
          expect(
            (inv(id).paidPkr, bank(), _agrees(id)),
            (58000, 58000, ''),
            reason: where,
          );
        },
      );
    });

    test(
      'one receipt deleted while Rs 50,000 is applied with Excess Amount',
      () async {
        late String id;
        await _cross(
          () async {
            id = await _invoice();
            final r1 = (await _receive(id, 100000)).number;
            store.docs['finTxns/onacc1'] = onAccount(amountPkr: 50000).toMap();
            final a = inv(r1), d = inv(id), v = txn('onacc1');
            return (
              () => repo.deleteInvoiceDoc(a),
              () => repo.allocateExcessAmount(
                txn: v,
                invoice: d,
                amountPkr: 50000,
              ),
            );
          },
          (where, a, b) {
            // Excess Amount may be refused when the deletion moved Paid first;
            // either way Paid is what the ledger holds.
            expect((bank(), _agrees(id)), (50000, ''), reason: where);
            if (b == 'ok') expect(inv(id).paidPkr, 50000, reason: where);
          },
        );
      },
    );

    test('one receipt deleted while applied money is taken off', () async {
      late String id;
      await _cross(
        () async {
          id = await _invoice();
          final r1 = (await _receive(id, 100000)).number;
          store.docs['finTxns/onacc1'] = onAccount(amountPkr: 50000).toMap();
          await repo.allocateExcessAmount(
            txn: txn('onacc1'),
            invoice: inv(id),
            amountPkr: 50000,
          );
          final a = inv(r1), d = inv(id), v = txn('onacc1');
          return (
            () => repo.deleteInvoiceDoc(a),
            () => repo.takeOffExcessAllocation(txn: v, invoice: d),
          );
        },
        (where, a, b) {
          expect((bank(), _agrees(id)), (50000, ''), reason: where);
          if (b == 'ok') expect(inv(id).paidPkr, 0, reason: where);
        },
      );
    });

    test('Paid moved three times under the deletion: refused in words, '
        'nothing deleted', () async {
      final id = await _invoice();
      final r = (await _receive(id, 100000)).number;
      store.onRead = (path) {
        if (path == 'invoices/$id') {
          final d = store.docs[path]!;
          d['paidPkr'] = (d['paidPkr'] as num) + 1;
        }
      };
      await expectLater(
        repo.deleteInvoiceDoc(inv(r)),
        refusal(
          'Not deleted: Paid on $kInv is being changed by somebody '
          'else. Try again in a minute.',
        ),
      );
      store.onRead = null;
      expect(store.docs.containsKey('invoices/$r'), isTrue);
      expect((bank(), live(r).length), (100000, 1));
    });

    test('the paper of a voided receipt: Paid stays where it was typed down '
        'to, and comes down where it was not', () async {
      for (final typedDown in [true, false]) {
        final id = await _invoice(paid: 50000);
        expect(bank(), 50000, reason: 'the advance is in the bank');
        final r = (await _receive(id, 30000)).number;
        expect((bank(), inv(id).paidPkr), (80000, 80000));
        // Voided in Vouchers; Accounts then types Paid down, or does not.
        store.docs['finTxns/${live(r).single.id}']!['voided'] = true;
        if (typedDown) store.docs['invoices/$id']!['paidPkr'] = 50000;
        await repo.deleteInvoiceDoc(inv(r));
        expect(
          (inv(id).paidPkr, bank(), _owes('AG1')),
          (50000, 50000, 250000),
          reason: 'typed down: $typedDown',
        );
        expect(store.docs.containsKey('invoices/$r'), isFalse);
      }
    });
  });

  group('What the invoice shows after a deletion or a correction', () {
    test('a wrong bank receipt deleted: the invoice says the cash receipt '
        'that remains, and the refund comes out of the cash', () async {
      final id = await _invoice();
      await _receive(id, 40000, method: 'Cash');
      final wrong = (await _receive(id, 60000, on: _later)).number;
      expect(
        (inv(id).paymentMethod, _shownDay(id)),
        ('Bank Transfer', _later.toUtc()),
      );
      await repo.deleteInvoiceDoc(inv(wrong));
      expect(
        (inv(id).paidPkr, inv(id).paymentMethod, _shownDay(id)),
        (40000, 'Cash', _day.toUtc()),
      );
      final d = inv(id);
      await repo.cancelInvoiceDoc(d, refund: true, refundPkr: d.paidPkr);
      expect((bank(), _cash(), _owes('AG1')), (0, 0, 0));
    });

    test(
      'the only receipt deleted: the invoice shows no method and no day',
      () async {
        final id = await _invoice();
        final r = (await _receive(id, 40000)).number;
        await repo.deleteInvoiceDoc(inv(r));
        expect(
          (inv(id).paidPkr, inv(id).paymentMethod, _shownDay(id)),
          (0, null, null),
        );
      },
    );

    test('an older receipt corrected in its reference: the invoice keeps the '
        'later cash receipt', () async {
      final id = await _invoice();
      final one = (await _receive(id, 40000, ref: 'HBL-1')).number;
      await _receive(id, 60000, method: 'Cash', on: _later);
      expect((inv(id).paymentMethod, _shownDay(id)), ('Cash', _later.toUtc()));
      await _correct(
        inv(one),
        amountPkr: 40000,
        reference: 'HBL-9',
        seen: _opened(one),
      );
      expect((inv(id).paymentMethod, _shownDay(id)), ('Cash', _later.toUtc()));
      expect(referenceInNotes(inv(one).notes), 'HBL-9');
    });

    test('the day and method of the only receipt corrected: the invoice '
        'follows', () async {
      final id = await _invoice();
      final r = (await _receive(id, 40000)).number;
      final earlier = DateTime(2026, 12, 18);
      await _correct(
        inv(r),
        amountPkr: 40000,
        method: 'Cash',
        on: earlier,
        seen: _opened(r),
      );
      expect((inv(id).paymentMethod, _shownDay(id)), ('Cash', earlier.toUtc()));
      expect((bank(), _cash()), (0, 40000));
    });
  });
}

/// Lets the store's answers and the window's redraws through.
Future<void> _pumps(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await t.pump(const Duration(milliseconds: 50));
  }
  await t.pumpAndSettle();
}
