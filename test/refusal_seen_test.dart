// Refusals are seen where the person is looking (release 24, screens
// review: major 4, minors 8 and 15). Inside a window (the invoice, a
// voucher, the payments panel, the full-screen statement) the words come
// in a small window on top with one OK button, never in a bar at the
// bottom of the page that the window hid. On a page the bar stays, and at
// night its letters are dark on the red or green ground. While one money
// button of the invoice window works, the others are off.
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/design/tokens.dart' show ConsoleDark;
import 'package:mavensfly/data/invoice_cancel.dart' show CancelResult;
import 'package:mavensfly/data/ledger_entry.dart' show EntryWords;
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/payment_submissions.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/safeguards.dart' show showApprovals;
import 'package:mavensfly/features/admin/transaction_panel.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

const _pay = 'MF-PAY-261221-0001';

/// Sales submitted one payment on Gill Travel's invoice; the server
/// always answers that the ledger has to post it first.
class _Payments implements PaymentApi {
  _Payments({required this.amountPkr});
  final num amountPkr;

  PaymentSubmission get one => PaymentSubmission(
    id: _pay,
    invoice: kInv,
    customer: 'Gill Travel',
    amountPkr: amountPkr,
    paidOn: '2026-12-21',
    method: 'Bank Transfer',
    reference: 'HBL-9',
    status: 'pending',
    submittedByName: 'Umrah Desk',
  );

  @override
  Future<({bool needsPosting, bool verified})> decide(
    String id,
    String action, {
    String note = '',
  }) async => (verified: false, needsPosting: true);

  @override
  Future<({List<PaymentSubmission> payments, bool canVerify})> list({
    String invoice = '',
    bool open = false,
  }) async => (payments: [one], canVerify: true);

  @override
  Future<
    ({
      List<PaymentSubmission> payments,
      TransactionStatus status,
      bool canVerify,
    })
  >
  status(String invoice) async => (
    status: TransactionStatus(
      invoice: kInv,
      totalPkr: 300000,
      paidPkr: 250000,
      outstandingPkr: 50000,
      pendingPkr: amountPkr,
      badges: const {
        'invoice': 'Invoice generated',
        'payment': 'Partially paid',
      },
    ),
    payments: [one],
    canVerify: true,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The CEO's repository on a slow line: cancelling takes two seconds.
class _Slow extends AdminRepo {
  _Slow(super.me);

  @override
  Future<CancelResult> cancelInvoiceDoc(
    InvoiceDoc doc, {
    bool refund = false,
    num refundPkr = 0,
  }) async {
    await Future<void>.delayed(const Duration(seconds: 2));
    return super.cancelInvoiceDoc(doc, refund: refund, refundPkr: refundPkr);
  }
}

final refusal = key('refusal');

/// How many sampled points of the refusal's words answer a press with the
/// words themselves, against how many were sampled: all of them when the
/// window lies on top of everything else.
(int hit, int all) onTop(WidgetTester t) {
  var hit = 0, all = 0;
  for (final e
      in find
          .descendant(of: refusal, matching: find.byType(RichText))
          .evaluate()) {
    final para = e.renderObject!;
    final r = t.getRect(find.byWidget(e.widget));
    for (var y = r.top + 6; y < r.bottom; y += 10) {
      for (var x = r.left + 4; x < r.right; x += 20) {
        all++;
        RenderObject? o = t
            .hitTestOnBinding(Offset(x, y))
            .path
            .map((h) => h.target)
            .whereType<RenderObject>()
            .firstOrNull;
        while (o != null) {
          if (identical(o, para)) {
            hit++;
            break;
          }
          o = o.parent;
        }
      }
    }
  }
  return (hit, all);
}

bool on(WidgetTester t, Finder f) =>
    t.widget<ButtonStyleButton>(f).onPressed != null;

/// The last button that says [text], whatever its kind.
Finder button(String text) => find
    .ancestor(
      of: find.text(text),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    )
    .last;

double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
}

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  /// [child] over Gill Travel's books after [before], then [body]; the
  /// bars are given their time to go before the next test.
  Future<void> onBooks(
    WidgetTester t,
    Size size, {
    required Future<void> Function() before,
    required Future<void> Function() body,
    bool dark = false,
    Widget child = const AdminInvoicesSection(),
    StaffMember me = ceo,
    AdminRepo? writer,
    List overrides = const [],
    Map<String, Map<String, dynamic>> answers = const {},
  }) async {
    windowSize(t, size);
    night(dark);
    await FakeServer({
      ...answers,
      '/admin/books': {'approvalLimitPkr': 100000000, 'canApprove': true},
    }).run(() async {
      await t.runAsync(before);
      await t.pumpWidget(
        consoleWindows(
          child,
          me: me,
          writer: writer ?? AdminRepo(me),
          overrides: overrides,
        ),
      );
      await settle(t);
      await body();
      store.writeFails = null;
      await t.pump(const Duration(seconds: 11));
      await settle(t);
      await t.pumpWidget(const SizedBox());
    });
  }

  Future<void> openInvoice(WidgetTester t, Size size) => press(
    t,
    (size == phone ? find.text('Open') : find.byTooltip('Open')).first,
  );

  /// The refusal stands on top, says [words] and goes with OK.
  Future<String> seenOnTop(WidgetTester t, List<String> words) async {
    expect(refusal, findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    final said = wordsOf(t, refusal);
    expect(said, startsWith('Not done | '));
    expect(said, endsWith(' | OK'));
    for (final w in words) {
      expect(said, contains(w));
    }
    final (hit, all) = onTop(t);
    debugPrint(
      'REFUSAL ${t.view.physicalSize.width.round()} px: on top at '
      '$hit of $all points, ${t.getRect(refusal)}',
    );
    expect(all, greaterThan(20));
    expect(hit, all, reason: 'every word can be pressed: the window is on top');
    await press(t, find.widgetWithText(FilledButton, 'OK'));
    expect(refusal, findsNothing);
    return said;
  }

  for (final (w, size, dark) in [
    ('phone, light', phone, false),
    ('phone, night', phone, true),
    ('laptop, light', laptop, false),
    ('laptop, night', laptop, true),
  ]) {
    testWidgets('$w: Delete inside the invoice window is refused on top', (
      t,
    ) async {
      late String id;
      await onBooks(
        t,
        size,
        dark: dark,
        before: () async => id = await stepsOneToFour(),
        body: () async {
          await openInvoice(t, size);
          await press(t, find.widgetWithText(TextButton, 'Delete').last);
          await press(t, find.widgetWithText(FilledButton, 'Delete').last);
          await seenOnTop(t, ['$kInv cannot be deleted yet']);
          // The invoice window is still open and the invoice still there.
          expect(find.widgetWithText(TextButton, 'Delete'), findsWidgets);
          expect(on(t, find.widgetWithText(TextButton, 'Delete').last), isTrue);
          expect(store.docs.containsKey('invoices/$id'), isTrue);
        },
      );
    });
  }

  for (final (w, size, dark) in [
    ('phone, night', phone, true),
    ('laptop, light', laptop, false),
  ]) {
    testWidgets('$w: Cancel invoice in a closed month is refused on top', (
      t,
    ) async {
      late String id;
      await onBooks(
        t,
        size,
        dark: dark,
        before: () async {
          id = await stepsOneToFour();
          store.docs['settings/books'] = {
            'closedUntilIso': '2026-12-31T19:00:00.000Z',
          };
        },
        body: () async {
          await openInvoice(t, size);
          await press(
            t,
            find.widgetWithText(TextButton, 'Cancel invoice').last,
          );
          await press(t, find.widgetWithText(FilledButton, 'Cancel invoice'));
          await settle(t, 20);
          await seenOnTop(t, [
            '$kInv was not cancelled',
            'is closed',
            'Ask the CEO to reopen the month.',
          ]);
          expect(inv(id).status, isNot('cancelled'));
          expect(bank(), 250000);
          // The buttons are back on.
          expect(
            on(t, find.widgetWithText(TextButton, 'Cancel invoice').last),
            isTrue,
          );
        },
      );
    });

    testWidgets('$w: Post now on the full-screen statement, refused on top', (
      t,
    ) async {
      late String id;
      await onBooks(
        t,
        size,
        dark: dark,
        me: manager,
        writer: repo,
        child: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showPartyStatementDialog(context, gill),
              child: const Text('Statement'),
            ),
          ),
        ),
        before: () async {
          id = await stepsOneToFour();
          // Its sale never reached the ledger.
          store.docs.removeWhere(
            (k, v) => k.startsWith('finTxns/') && v['voucher'] == 'sale',
          );
          store.docs['invoices/$id']!['ledgerPending'] = true;
        },
        body: () async {
          await press(t, find.text('Statement'));
          final post = key('statement-waiting-post-$kInv');
          expect(post, findsOneWidget);
          store.writeFails = (p) =>
              p.startsWith('finTxns/') ? offline(p) : false;
          await press(t, post);
          await press(t, find.widgetWithText(FilledButton, 'Post now').last);
          await settle(t, 20);
          await seenOnTop(t, ['NOT posted', kInv]);
          // Still waiting, still on the statement.
          expect(post, findsOneWidget);
          expect(store.docs['invoices/$id']!['ledgerPending'], isTrue);
        },
      );
    });

    testWidgets(
      '$w: Verify of a payment on a cancelled invoice, refused on top',
      (t) async {
        late InvoiceDoc shown;
        await onBooks(
          t,
          size,
          dark: dark,
          overrides: [
            paymentApiProvider.overrideWithValue(_Payments(amountPkr: 20000)),
          ],
          child: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showTransaction(context, shown),
                child: const Text('Transaction'),
              ),
            ),
          ),
          before: () async {
            final id = await stepsOneToFour();
            // The panel was opened before somebody cancelled the invoice.
            shown = inv(id);
            store.docs['invoices/$id']!['status'] = 'cancelled';
          },
          body: () async {
            await press(t, find.text('Transaction'));
            await press(t, key('payment-verify-$_pay'));
            await settle(t, 20);
            await seenOnTop(t, ['cancelled', 'Nothing was posted']);
            expect(bank(), 250000);
          },
        );
      },
    );

    testWidgets('$w: Verify of more than is owed says the way out, on top', (
      t,
    ) async {
      late InvoiceDoc shown;
      await onBooks(
        t,
        size,
        dark: dark,
        overrides: [
          paymentApiProvider.overrideWithValue(_Payments(amountPkr: 60000)),
        ],
        child: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showTransaction(context, shown),
              child: const Text('Transaction'),
            ),
          ),
        ),
        before: () async => shown = inv(await stepsOneToFour()),
        body: () async {
          await press(t, find.text('Transaction'));
          await press(t, key('payment-verify-$_pay'));
          await settle(t, 20);
          final said = await seenOnTop(t, []);
          expect(
            said,
            'Not done | Rs 60,000 is more than the Rs 50,000 still owed on '
            '$kInv. Nothing was posted. Reject it and ask for a new '
            'submission of the right amount. | OK',
          );
          expect(bank(), 250000);
          expect(inv(shown.id).paidPkr, 250000);
        },
      );
    });

    testWidgets(
      '$w: Void entry in the voucher window, denied, refused on top',
      (t) async {
        await onBooks(
          t,
          size,
          dark: dark,
          child: const VouchersScreen(),
          before: () async {
            final id = await stepsOneToFour();
            await repo.takeOffExcessAllocation(
              txn: txn('onacc1'),
              invoice: inv(id),
            );
          },
          body: () async {
            store.writeFails = (p) =>
                p.startsWith('finTxns/') ? denied(p) : false;
            await press(t, key('voucher-info-onacc1'));
            await press(t, key('voucher-detail-void'));
            await press(t, find.widgetWithText(FilledButton, 'Void entry'));
            await settle(t, 20);
            // Release 3: the database's denial is said in the entry's own
            // words (the month, the permission, or a line that disagrees
            // with itself).
            await seenOnTop(t, [EntryWords.denied]);
            expect(txn('onacc1').voided, isFalse);
            // The voucher window stays, its button on again.
            expect(on(t, key('voucher-detail-void')), isTrue);
            expect(find.text('Void entry'), findsOneWidget);
          },
        );
      },
    );
  }

  testWidgets('a refusal on a page is a bar; in a window it is on top', (
    t,
  ) async {
    const words = 'Not saved: the connection failed.';
    await onBooks(
      t,
      phone,
      dark: true,
      me: manager,
      writer: repo,
      child: Builder(
        builder: (context) => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton(
              onPressed: () => showFailure(context, words),
              child: const Text('On the page'),
            ),
            TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  content: TextButton(
                    onPressed: () => showFailure(context, words),
                    child: const Text('Try'),
                  ),
                ),
              ),
              child: const Text('In a window'),
            ),
          ],
        ),
      ),
      before: () async {},
      body: () async {
        expect(inWindow(t.element(find.text('On the page'))), isFalse);
        await press(t, find.text('On the page'));
        expect(refusal, findsNothing);
        expect(find.byType(SnackBar), findsOneWidget);
        final letters = t.widget<Text>(
          find.descendant(
            of: find.byType(SnackBar),
            matching: find.text(words),
          ),
        );
        // Night: dark letters on the light red ground.
        expect(letters.style?.color, ConsolePalette.night.onAlert);
        expect(letters.style?.color, ConsoleDark.paper);
        expect(
          t.widget<SnackBar>(find.byType(SnackBar)).backgroundColor,
          ConsolePalette.night.error,
        );
        await t.pump(const Duration(seconds: 11));
        await settle(t);
        expect(find.byType(SnackBar), findsNothing);

        await press(t, find.text('In a window'));
        expect(inWindow(t.element(find.text('Try'))), isTrue);
        await press(t, find.text('Try'));
        await seenOnTop(t, [words]);
        expect(find.text('Try'), findsOneWidget);
      },
    );
  });

  test('the red and green bars of these screens are built by failureBar and '
      'successBar, so their letters read at night', () {
    // A bar built by hand (SnackBar(backgroundColor: cc.error, content:
    // Text(…))) wears the body text's near-white letters at night: 1.85 to
    // 1 on the red, 1.61 to 1 on the green. Every bar of these files goes
    // through the two helpers.
    final byHand = <String>[];
    for (final path in const [
      'lib/features/admin/admin_invoices.dart',
      'lib/features/admin/admin_finance.dart',
      'lib/features/admin/combined_receipt_dialog.dart',
      'lib/features/admin/excess_allocation_dialog.dart',
      'lib/features/admin/invoice_posting_queue.dart',
      'lib/features/admin/transaction_panel.dart',
      'lib/features/admin/receive_payment_dialog.dart',
    ]) {
      final lines = File(path).readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (!RegExp(
          r'backgroundColor:.*cc\.(error|success)',
        ).hasMatch(lines[i])) {
          continue;
        }
        final above = lines.sublist(max(0, i - 4), i + 1).join('\n');
        if (above.contains('SnackBar(')) byHand.add('$path:${i + 1}');
      }
    }
    expect(byHand, isEmpty, reason: 'bars built by hand, without onAlert');
    // The helpers are the one place that paints a bar red or green.
    final helpers = File(
      'lib/features/admin/widgets/admin_ui.dart',
    ).readAsStringSync();
    expect(helpers, contains('SnackBar failureBar('));
    expect(helpers, contains('SnackBar successBar('));
  });

  test(
    'night bars: letters at least 4.5 to 1 on the red and green grounds',
    () {
      final n = ConsolePalette.night, d = ConsolePalette.light;
      expect(contrast(n.onAlert, n.error), greaterThanOrEqualTo(4.5));
      expect(contrast(n.onAlert, n.success), greaterThanOrEqualTo(4.5));
      expect(contrast(d.onAlert, d.error), greaterThanOrEqualTo(4.5));
      expect(contrast(d.onAlert, d.success), greaterThanOrEqualTo(4.5));
      // What the bars wore before at night: the body text, unreadable.
      expect(contrast(n.textPrimary, n.error), lessThan(2));
      expect(contrast(n.textPrimary, n.success), lessThan(2));
      // The bars themselves carry those letters.
      night(true);
      expect((failureBar('x').content as Text).style?.color, n.onAlert);
      expect((successBar('x').content as Text).style?.color, n.onAlert);
      expect(failureBar('x').backgroundColor, n.error);
      expect(successBar('x').backgroundColor, n.success);
      night(false);
      expect((failureBar('x').content as Text).style?.color, d.onAlert);
      expect(successBar('x').backgroundColor, d.success);
    },
  );

  testWidgets('laptop: while one money button works, the others are off', (
    t,
  ) async {
    late String id;
    await onBooks(
      t,
      laptop,
      writer: _Slow(ceo),
      before: () async => id = await stepsOneToFour(),
      body: () async {
        await openInvoice(t, laptop);
        final delete = button('Delete');
        final cancel = button('Cancel invoice');
        final receive = button('Receive payment');
        expect(
          [on(t, delete), on(t, cancel), on(t, receive)],
          [true, true, true],
        );

        // Taking a payment: a second tap cannot land on Delete behind the
        // form.
        await press(t, receive);
        expect(key('receive-amount'), findsOneWidget);
        expect(
          [on(t, delete), on(t, cancel), on(t, button('Recording…'))],
          [false, false, false],
        );
        await press(t, find.widgetWithText(TextButton, 'Cancel').last);
        expect(key('receive-amount'), findsNothing);
        expect(
          [on(t, delete), on(t, cancel), on(t, receive)],
          [true, true, true],
        );

        // Cancelling on a slow line: off until the answer comes.
        await press(t, cancel);
        await press(t, find.widgetWithText(FilledButton, 'Cancel invoice'));
        await settle(t, 3);
        expect(
          [on(t, button('Cancelling…')), on(t, delete), on(t, receive)],
          [false, false, false],
        );
        expect(inv(id).status, isNot('cancelled'));
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 2400)),
        );
        await settle(t, 20);
        expect(inv(id).status, 'cancelled');
        expect(find.text('Cancelling…'), findsNothing);
      },
    );
  });

  // The Approvals window (safeguards.dart): Apply the change on an approved
  // refund whose Paid moved after the approval was asked. The refusal used
  // to be a bar at the bottom of the page, behind the window (the screens
  // review's major for the Apply path).
  for (final (w, size) in [('phone', phone), ('laptop', laptop)]) {
    testWidgets(
      '$w: Apply of an approved refund, refused, is said on top of the '
      'Approvals window',
      (t) async {
        late String id;
        final answers = <String, Map<String, dynamic>>{'/admin/approvals': {}};
        await onBooks(
          t,
          size,
          child: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showApprovals(context),
                child: const Text('approvals'),
              ),
            ),
          ),
          answers: answers,
          before: () async {
            id = await stepsOneToFour();
            final asked = inv(id).toMap();
            // Paid moved after the approval was asked: Rs 250,000 to
            // Rs 270,000.
            await repo.recordInvoicePayment(
              inv(id),
              amountPkr: 20000,
              method: 'Bank Transfer',
              paidAt: DateTime(2026, 12, 21),
            );
            answers['/admin/approvals']!['approvals'] = [
              {
                'id': 'ap1',
                'type': 'refund',
                'status': 'approved',
                'mine': true,
                'canDecide': false,
                'number': kInv,
                'summary': 'Refund of PKR 250,000 on $kInv for Gill Travel',
                'requestedByName': 'Nida Akram',
                'at': '2026-12-21T08:00:00.000Z',
                'decidedBy': 'ceo@example.test',
                'payload': {'docId': id, 'doc': asked, 'refundPkr': 250000},
              },
            ];
          },
          body: () async {
            await press(t, find.text('approvals'));
            await press(t, key('apply-ap1'));
            await settle(t, 20);
            await seenOnTop(t, [
              'Paid on $kInv is Rs 270,000 now, not Rs 250,000',
              'Nothing was refunded and the invoice was not cancelled',
            ]);
            // The Approvals window is still there with the approval, and
            // nothing was paid back.
            expect(find.text('Apply the change'), findsOneWidget);
            expect(inv(id).status, isNot('cancelled'));
            expect(inv(id).paidPkr, 270000);
            expect(bank(), 270000);
          },
        );
      },
    );
  }

  // The voucher's window (admin_finance.dart): bringing back the lines of a
  // voided journal of a closed month is refused in words before the
  // database refuses it, and nothing is written (A9, the un-void half: one
  // line was already refused by the repository; several lines, written in
  // one batch, were told as a missing permission).
  for (final (w, size) in [('phone', phone), ('laptop', laptop)]) {
    testWidgets(
      '$w: Un-void of a two-line journal of a closed month is refused on top '
      'of the voucher window, in words',
      (t) async {
        const jv = 'MF-JV-261120-0003';
        await onBooks(
          t,
          size,
          child: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showVoucherDetail(context, txn('jv1')),
                child: const Text('voucher'),
              ),
            ),
          ),
          before: () async {
            seed();
            // A journal of November 2026, voided: one row per line.
            for (final (id, debit, credit) in [
              ('jv1', 'bank', 'ar_agents'),
              ('jv2', 'ar_agents', 'cash'),
            ]) {
              put(
                id,
                FinTxn(
                  id: id,
                  voucher: VoucherType.journal,
                  date: DateTime(2026, 11, 20),
                  debitAccountId: debit,
                  creditAccountId: credit,
                  amountPkr: 45000,
                  partyId: 'AG1',
                  refNo: jv,
                  description: 'Gill Travel: bank to cash',
                  voided: true,
                ),
              );
            }
            store.docs['settings/books'] = {
              'closedThrough': '2026-11',
              'closedUntilIso': '2026-11-30T19:00:00.000Z',
            };
          },
          body: () async {
            await press(t, find.text('voucher'));
            expect(find.textContaining(jv), findsWidgets);
            await press(t, key('voucher-detail-unvoid'));
            await settle(t, 20);
            // Release 3 plans before it asks: the closed month is refused
            // in the plan's own words, on top of the window, before any
            // question, and the lines stay voided.
            expect(refusal, findsOneWidget);
            expect(find.byType(SnackBar), findsNothing);
            expect(
              wordsOf(t, refusal),
              'November 2026 is closed | November 2026 is closed, so $jv '
              'cannot be un-voided. Ask the CEO to reopen the month. Nothing '
              'was changed. | OK',
            );
            final (hit, all) = onTop(t);
            expect(all, greaterThan(20));
            expect(hit, all, reason: 'every word can be pressed: on top');
            await press(t, find.widgetWithText(FilledButton, 'OK'));
            expect(refusal, findsNothing);
            expect(find.textContaining('permission'), findsNothing);
            expect(txn('jv1').voided, isTrue);
            expect(txn('jv2').voided, isTrue);
            expect(find.text('Un-void entry'), findsOneWidget);
          },
        );
      },
    );
  }
}
