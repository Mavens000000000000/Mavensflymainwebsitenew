// What was typed into Receive payment stays when the posting fails
// (release 24, screens review: minor 18; decision B8). The form posts the
// receipt itself. A refusal or a failure keeps it open with every value
// typed and says the reason in the form's own message line, above its
// buttons, where the clerk pressed; the invoice's figures follow the books
// as they stand now. Pressed again once the cause is gone, it posts. While
// it posts, its buttons are off. On a phone at night and on a laptop by
// day, with the console's real fonts, on the real repository and the
// in-memory database.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_payment.dart' show paidMovedText;
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart'
    show deniedWords;

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

/// The CEO's repository on a slow line: a receipt takes 400 ms to post.
class _Slow extends AdminRepo {
  _Slow(super.me);

  @override
  Future<InvoiceDoc> recordInvoicePayment(
    InvoiceDoc invoice, {
    required num amountPkr,
    required String method,
    required DateTime paidAt,
    String reference = '',
    String? accountId,
    String payerName = '',
    String remarks = '',
    String currency = 'PKR',
    double fxRate = 0,
    num amountFx = 0,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    return super.recordInvoicePayment(
      invoice,
      amountPkr: amountPkr,
      method: method,
      paidAt: paidAt,
      reference: reference,
      accountId: accountId,
      payerName: payerName,
      remarks: remarks,
      currency: currency,
      fxRate: fxRate,
      amountFx: amountFx,
    );
  }
}

/// The form's message line, where its own refusals are said too.
final reason = key('entry-shell-error');

/// The form itself: the window around the amount field.
final form = find
    .ancestor(of: key('receive-amount'), matching: find.byType(Dialog))
    .first;

String typed(WidgetTester t, String k) =>
    t.widget<TextField>(key(k)).controller!.text;

bool on(WidgetTester t, Finder f) =>
    t.widget<ButtonStyleButton>(f).onPressed != null;

/// The last button that says [text], whatever its kind.
Finder button(String text) => find
    .ancestor(
      of: find.text(text),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    )
    .last;

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  final ceoRepo = AdminRepo(ceo);

  /// The Invoices list over Gill Travel's books after [before], as the CEO
  /// sees it, then [body].
  Future<void> onBooks(
    WidgetTester t,
    Size size, {
    required Future<void> Function() before,
    required Future<void> Function() body,
    bool dark = false,
    AdminRepo? writer,
  }) async {
    windowSize(t, size);
    night(dark);
    await FakeServer({
      '/admin/books': {'approvalLimitPkr': 100000000, 'canApprove': true},
    }).run(() async {
      await t.runAsync(before);
      await t.pumpWidget(
        consoleWindows(
          const AdminInvoicesSection(),
          me: ceo,
          writer: writer ?? ceoRepo,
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

  /// Opens Gill Travel's invoice, then Receive payment, and types Rs 20,000
  /// by bank with a reference, a payer and a remark.
  Future<void> typeAPayment(WidgetTester t, Size size) async {
    await press(
      t,
      (size == phone ? find.text('Open') : find.byTooltip('Open')).first,
    );
    await press(t, button('Receive payment'));
    expect(key('receive-amount'), findsOneWidget);
    for (final (k, words) in [
      ('receive-amount', '20000'),
      ('receive-reference', 'HBL-9'),
      ('receive-payer', 'Mr Gill'),
      ('receive-remarks', 'counter 2'),
    ]) {
      await t.ensureVisible(key(k));
      await t.enterText(key(k), words);
      await settle(t, 2);
    }
  }

  /// The form is still open with everything typed, no bar and no window
  /// on top, and its message line says [says], all of it readable.
  void keptWith(WidgetTester t, String says) {
    expect(key('receive-amount'), findsOneWidget, reason: 'the form stays');
    expect(key('refusal'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(typed(t, 'receive-amount'), '20000');
    expect(typed(t, 'receive-reference'), 'HBL-9');
    expect(typed(t, 'receive-payer'), 'Mr Gill');
    expect(typed(t, 'receive-remarks'), 'counter 2');
    expect(t.widget<Text>(reason).data, says);
    final painted = t.renderObject<RenderParagraph>(
      find.descendant(of: reason, matching: find.byType(RichText)),
    );
    expect(painted.didExceedMaxLines, isFalse, reason: 'cut off: $says');
    final scroll = Scrollable.of(t.element(reason)).position;
    expect(
      scroll.viewportDimension + scroll.maxScrollExtent,
      greaterThanOrEqualTo(painted.size.height),
      reason: 'all of it can be read',
    );
    // The buttons are back on.
    expect(on(t, key('receive-save')), isTrue);
    expect(on(t, find.widgetWithText(TextButton, 'Cancel')), isTrue);
    expect(t.takeException(), isNull);
  }

  for (final (w, size, dark) in [
    ('phone, night', phone, true),
    ('laptop, light', laptop, false),
  ]) {
    testWidgets(
      '$w: Paid moved meanwhile: the form stays with what was typed, says '
      'why, shows the figures as they stand, and posts when pressed again',
      (t) async {
        late String id;
        await onBooks(
          t,
          size,
          dark: dark,
          before: () async => id = await stepsOneToFour(),
          body: () async {
            await typeAPayment(t, size);
            // The figures as the form was opened.
            expect(
              find.descendant(of: form, matching: find.text('Rs 250,000')),
              findsOneWidget,
            );
            // Money goes off the invoice in the meantime: Paid 250,000
            // becomes 100,000.
            await t.runAsync(
              () => ceoRepo.takeOffExcessAllocation(
                txn: txn('onacc1'),
                invoice: inv(id),
              ),
            );
            await settle(t, 3);
            await press(t, key('receive-save'));
            await settle(t, 20);
            keptWith(t, paidMovedText(kInv, 250000, 100000));
            expect(inv(id).paidPkr, 100000);
            expect(bank(), 250000);
            // The figures follow the books: received 100,000, owing
            // 200,000. (The balance after this payment stands where the
            // reason is said now, and comes back once a field is touched.)
            for (final figure in ['Rs 100,000', 'Rs 200,000']) {
              expect(
                find.descendant(of: form, matching: find.text(figure)),
                findsOneWidget,
                reason: figure,
              );
            }
            final window = find
                .descendant(of: form, matching: find.byType(Material))
                .first;
            debugPrint(
              'RECEIVE KEPT ${size.width.round()} px: form ${t.getRect(window)}, '
              'reason line ${t.getRect(reason)}, Record payment '
              '${t.getRect(key('receive-save'))}',
            );
            // Pressed again, it posts against the figures as they stand.
            await press(t, key('receive-save'));
            await settle(t, 20);
            if (reason.evaluate().isNotEmpty) {
              debugPrint(
                'SECOND PRESS SAID: ${t.widget<Text>(reason).data}; '
                'card: ${posted(t)}; fault: ${t.takeException()}',
              );
            }
            expect(key('receive-amount'), findsNothing);
            expect(inv(id).paidPkr, 120000);
            expect(bank(), 270000);
            final receipts = [
              for (final e in store.col('invoices'))
                if (e.value['kind'] == 'receipt' && e.value['paidPkr'] == 20000)
                  e.value,
            ];
            expect(receipts, hasLength(1));
            expect(receipts.single['paymentReference'] ?? 'HBL-9', 'HBL-9');
          },
        );
      },
    );
  }

  testWidgets(
    'phone, night: denied by the database, the form stays and says the '
    'permission sentence; the right granted, it posts',
    (t) async {
      late String id;
      await onBooks(
        t,
        phone,
        dark: true,
        before: () async => id = await stepsOneToFour(),
        body: () async {
          await typeAPayment(t, phone);
          store.writeFails = (p) =>
              p.startsWith('finTxns/') ? denied(p) : false;
          await press(t, key('receive-save'));
          await settle(t, 20);
          keptWith(t, 'Payment not recorded. $deniedWords');
          expect(inv(id).paidPkr, 250000);
          expect(bank(), 250000);
          store.writeFails = null;
          await press(t, key('receive-save'));
          await settle(t, 20);
          expect(key('receive-amount'), findsNothing);
          expect(inv(id).paidPkr, 270000);
          expect(bank(), 270000);
        },
      );
    },
  );

  testWidgets(
    'laptop, light: the connection fails, the form stays and says so; '
    'Cancel closes it and the invoice window works again',
    (t) async {
      late String id;
      await onBooks(
        t,
        laptop,
        before: () async => id = await stepsOneToFour(),
        body: () async {
          await typeAPayment(t, laptop);
          store.writeFails = (p) =>
              p.startsWith('finTxns/') ? offline(p) : false;
          await press(t, key('receive-save'));
          await settle(t, 20);
          keptWith(
            t,
            // The answer may be what was lost, and not the money.
            'The connection failed, so it is not known whether Rs 20,000 was '
            'recorded. Press Record payment again: what is recorded is not '
            'recorded twice.',
          );
          expect(inv(id).paidPkr, 250000);
          await press(t, find.widgetWithText(TextButton, 'Cancel'));
          await press(t, find.text('Close window'));
          expect(key('receive-amount'), findsNothing);
          // Back on the invoice window, whose buttons are on again.
          expect(find.text('Recording…'), findsNothing);
          expect(on(t, button('Receive payment')), isTrue);
          expect(on(t, button('Delete')), isTrue);
          expect(on(t, button('Cancel invoice')), isTrue);
        },
      );
    },
  );

  testWidgets('laptop: while the form posts on a slow line, its buttons are '
      'off, and it closes once the receipt is posted', (t) async {
    late String id;
    await onBooks(
      t,
      laptop,
      writer: _Slow(ceo),
      before: () async => id = await stepsOneToFour(),
      body: () async {
        await typeAPayment(t, laptop);
        await t.tap(key('receive-save'));
        await t.pump(const Duration(milliseconds: 100));
        expect(key('receive-amount'), findsOneWidget);
        expect(
          find.descendant(
            of: key('receive-save'),
            matching: find.text('Recording…'),
          ),
          findsOneWidget,
        );
        expect(on(t, key('receive-save')), isFalse);
        expect(on(t, find.widgetWithText(TextButton, 'Cancel')), isFalse);
        expect(inv(id).paidPkr, 250000);
        // A second press in that time lands on nothing.
        await t.tap(key('receive-save'), warnIfMissed: false);
        await t.pump(const Duration(milliseconds: 500));
        await settle(t, 20);
        expect(key('receive-amount'), findsNothing);
        expect(inv(id).paidPkr, 270000);
        expect(bank(), 270000);
      },
    );
  });
}
