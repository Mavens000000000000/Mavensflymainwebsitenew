// More came in than the invoice owes, from the form of ONE invoice (owner,
// 23 Dec 2026: money on account). The form still posts nothing above what
// the invoice owes; its refusal has a way now, "Post the rest on account",
// which opens the window for a whole payment with this invoice ticked and
// everything typed. The console's real repository on the in-memory
// database, from the invoice's own window, on a phone and a laptop.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/document_vault.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/invoice_payment.dart' show amountInCurrency;
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/documents/document_widgets.dart';
import 'package:mavensfly/features/admin/receive_payment_dialog.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

/// What the form says of [typed] on this invoice of Rs 50,000: not "reduce the
/// payment", for the rest of the money came in as well.
String _over(String typed) =>
    '$typed is more than this invoice still owes (Rs 50,000). Nothing was '
    'posted. The rest can stay on the account.';

/// Where the form has no such way.
const _reduce =
    'That is more than the amount outstanding. Reduce the payment to the '
    'outstanding amount or less — nothing was posted.';

/// Rs 76 for a riyal today. Another rate needs a reason, as the server has it.
class _Riyal extends FxApi {
  const _Riyal(this.asked);
  final List<String> asked;

  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async => FxStamp(
    currency: currency,
    rate: '76',
    source: 'daily',
    canOverride: true,
  );

  @override
  Future<FxStamp> apply(
    String currency, {
    String date = '',
    String rate = '',
    String reason = '',
    String document = '',
  }) async {
    asked.add('$currency $rate $reason $document');
    if (reason.isEmpty) throw const FxFailure('Say why the rate was changed.');
    return FxStamp(currency: currency, rate: rate, source: 'override');
  }
}

/// Google Drive, as far as a receipt's file goes there.
class _Vault implements DocumentVaultApi {
  final sent = <String>[];

  @override
  Future<VaultDoc> upload(
    PickedDoc file, {
    required String category,
    required DocLink link,
    String bookingId = '',
    String partyId = '',
    String partyName = '',
    String paymentId = '',
    String passengerId = '',
    String replaces = '',
    void Function(double done)? onProgress,
  }) async {
    sent.add('${file.name} › ${link.type} ${link.id}, $bookingId, $partyName');
    return VaultDoc.fromMap(const {'id': 'd1', 'status': 'inDrive'});
  }

  @override
  Future<({List<VaultDoc> docs, DocSummary summary, int hidden})> forLink(
    DocLink link,
  ) async => (
    docs: const <VaultDoc>[],
    summary: const DocSummary('', '', 0),
    hidden: 0,
  );

  @override
  Future<Map<String, DocSummary>> summaries(
    String linkType,
    List<String> ids,
  ) async => const {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  /// The invoice of Rs 50,000, by its id, and one of Rs 300,000 beside it.
  late String id;

  /// The Invoices list over Gill Travel's two invoices, and Receive payment
  /// pressed in the window of the one of Rs 50,000.
  Future<void> onForm(
    WidgetTester t,
    Size size,
    Future<void> Function() body, {
    List overrides = const [],
  }) async {
    windowSize(t, size);
    await FakeServer().run(() async {
      await t.runAsync(() async {
        seed();
        await secondInvoice();
        id = await secondInvoice(number: kInv, unitPkr: 50000);
      });
      await t.pumpWidget(
        consoleWindows(
          const AdminInvoicesSection(),
          me: ceo,
          writer: AdminRepo(ceo),
          overrides: overrides,
        ),
      );
      await settle(t);
      // The list down to this invoice, its window, then Receive payment.
      await t.enterText(
        find.widgetWithText(TextField, 'Search number / name / phone…'),
        kInv,
      );
      await settle(t);
      await press(
        t,
        (size == phone ? find.text('Open') : find.byTooltip('Open')).first,
      );
      await press(t, find.text('Receive payment').last);
      expect(key('receive-amount'), findsOneWidget);
      await body();
      store.writeFails = null;
      await t.pump(const Duration(seconds: 13));
      await settle(t);
      await t.pumpWidget(const SizedBox());
    });
  }

  String typed(WidgetTester t, String k) =>
      t.widget<TextField>(key(k)).controller!.text;
  // Of the window on top: the form is still there behind the other one.
  String words(WidgetTester t, String k) =>
      t.widgetList<Text>(key(k)).last.data ?? '';

  Future<void> fill(WidgetTester t, Map<String, String> fields) async {
    for (final e in fields.entries) {
      await t.ensureVisible(key(e.key));
      await t.enterText(key(e.key), e.value);
      await settle(t, 4);
    }
  }

  /// Rs 80,000 by bank, and Record payment pressed: refused.
  Future<void> typeTooMuch(WidgetTester t) async {
    await fill(t, {
      'receive-amount': '80000',
      'receive-reference': 'HBL-9',
      'receive-payer': 'Mr Gill',
      'receive-remarks': 'counter 2',
    });
    await press(t, key('receive-save'));
    expect(words(t, 'entry-shell-error'), _over('Rs 80,000'));
    expect(txns().where((x) => x.voucher == VoucherType.receipt), isEmpty);
  }

  final rest = key('receive-rest-on-account');

  for (final (where, size) in [('phone', phone), ('laptop', laptop)]) {
    testWidgets('$where: the refusal has a way: the window for a whole '
        'payment, this invoice ticked and everything typed; it posts the '
        'invoice and the rest, once', (t) async {
      await onForm(t, size, () async {
        final day = DateTime.now().subtract(const Duration(days: 3));
        // By cheque, into the till, three days ago.
        await press(t, key('receive-method'));
        await press(t, find.text('Cheque').last);
        await press(t, key('receive-date'));
        await press(
          t,
          find.descendant(
            of: find.byType(DatePickerDialog),
            matching: find.byIcon(Icons.edit_outlined),
          ),
        );
        await t.enterText(
          find.descendant(
            of: find.byType(DatePickerDialog),
            matching: find.byType(TextField),
          ),
          '${day.month}/${day.day}/${day.year}',
        );
        await press(t, find.text('OK'));
        expect(rest, findsNothing, reason: 'nothing is refused yet');
        await typeTooMuch(t);
        expect(rest, findsOneWidget);
        final before = Map.of(store.docs);
        await press(t, rest);

        // Nothing is posted by the button. All of it came along.
        expect(store.docs, before);
        expect(key('combined-post'), findsOneWidget);
        expect(find.text('Gill Travel  ·  2 unpaid invoices'), findsOneWidget);
        expect(t.widget<Checkbox>(key('combined-tick-$id')).value, isTrue);
        expect(
          [
            for (final c in t.widgetList<Checkbox>(find.byType(Checkbox)))
              if (c.value ?? false) c,
          ],
          hasLength(1),
          reason: 'only this invoice is ticked',
        );
        expect(typed(t, 'combined-amount'), '80,000');
        expect(typed(t, 'combined-share-$id'), '50,000');
        expect(words(t, 'combined-on-account-amount'), 'Rs 30,000');
        expect(typed(t, 'combined-reference'), 'HBL-9');
        expect(typed(t, 'combined-payer'), 'Mr Gill');
        expect(typed(t, 'combined-remarks'), 'counter 2');

        await press(t, key('combined-post'));
        expect(
          wordsOf(t, find.byType(AlertDialog).last),
          contains('by Cheque into Bank Account on ${day.day} '),
        );
        await press(t, key('combined-confirm'));
        await settle(t, 20);
        expect((inv(id).paidPkr, inv(id).status), (50000, 'paid'));
        final got = [
          for (final x in txns())
            if (x.voucher == VoucherType.receipt)
              (x.amountPkr, x.onAccount, x.date.day),
        ];
        expect(
          got,
          unorderedEquals([(50000, false, day.day), (30000, true, day.day)]),
        );
        expect([
          for (final e in store.col('invoices'))
            if (e.value['kind'] == 'receipt') e.value['notes'],
        ], everyElement(endsWith('Ref: HBL-9 · Paid by: Mr Gill · counter 2')));
        // Both windows and the invoice's own are closed, and it is said once.
        expect(key('combined-post'), findsNothing);
        expect(key('receive-amount'), findsNothing);
        expect(find.byType(AlertDialog), findsNothing);
        expect(
          posted(t),
          startsWith(
            'Payment received | Rs 80,000 | received into Bank Account: '
            'Rs 50,000 on 1 invoice and Rs 30,000 on account | ',
          ),
        );
        expect(t.takeException(), isNull);
      });
    });

    testWidgets('$where: closed without posting, the form is there again with '
        'everything typed', (t) async {
      await onForm(t, size, () async {
        await typeTooMuch(t);
        final before = Map.of(store.docs);
        await press(t, rest);
        await press(t, find.widgetWithText(TextButton, 'Cancel').last);
        expect(key('combined-post'), findsNothing);
        expect(typed(t, 'receive-amount'), '80000');
        expect(typed(t, 'receive-reference'), 'HBL-9');
        expect(typed(t, 'receive-payer'), 'Mr Gill');
        expect(typed(t, 'receive-remarks'), 'counter 2');
        expect(words(t, 'entry-shell-error'), _over('Rs 80,000'));
        expect(store.docs, before);
        // The amount changed: the refusal goes, and its way with it.
        await fill(t, {'receive-amount': '50000'});
        expect(rest, findsNothing);
        expect(t.takeException(), isNull);
      });
    });
  }

  for (final (where, size, scale, keyboard) in [
    ('the smallest phone at large text', const Size(360, 640), 1.3, 0.0),
    ('a phone with the keyboard open', phone, 1.0, 336.0),
  ]) {
    testWidgets('the refusal and its way fit $where', (t) async {
      windowSize(t, size);
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.runAsync(() async {
        seed();
        id = await secondInvoice(number: kInv, unitPkr: 50000);
      });
      await t.pumpWidget(
        consoleWindows(
          ReceivePaymentForm(
            invoice: inv(id),
            post: (_, _) async => fail('posted'),
          ),
          writer: AdminRepo(ceo),
          me: ceo,
        ),
      );
      await settle(t);
      await typeTooMuch(t);
      t.view.viewInsets = FakeViewPadding(bottom: keyboard);
      await settle(t);
      expect(t.takeException(), isNull);
      // All of it is on the screen: nobody has to look for the way out.
      final screen = Offset.zero & Size(size.width, size.height - keyboard);
      for (final part in [key('entry-shell-error'), rest]) {
        expect(screen.expandToInclude(t.getRect(part)), screen);
        expect(part.hitTestable(), findsOneWidget);
      }
      await press(t, rest);
      expect(typed(t, 'combined-amount'), '80,000');
      expect(t.takeException(), isNull);
      t.view.viewInsets = FakeViewPadding.zero;
      await press(t, find.widgetWithText(TextButton, 'Cancel').last);
      await t.pump(const Duration(seconds: 13));
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('riyals stay riyals, at the rate of the form', (t) async {
    final asked = <String>[];
    await onForm(
      t,
      laptop,
      overrides: [fxApiProvider.overrideWithValue(_Riyal(asked))],
      () async {
        await press(t, key('receive-currency'));
        await press(t, find.text('SAR').last);
        await fill(t, {'receive-amount': '1000', 'receive-reference': 'HBL-9'});
        await press(t, key('receive-save'));
        expect(words(t, 'entry-shell-error'), _over('Rs 76,000'));
        await press(t, rest);
        expect(typed(t, 'combined-amount'), '76,000');
        expect(typed(t, 'fx-convert-Payment-amount'), '1000');
        expect(typed(t, 'fx-convert-Payment-roe'), '76');
        await press(t, key('combined-post'));
        await press(t, key('combined-confirm'));
        await settle(t, 20);
        expect(
          [
            for (final x in txns())
              if (x.voucher == VoucherType.receipt)
                '${x.amountPkr} ${x.currency} ${x.amountFx} at ${x.fxRate}',
          ],
          unorderedEquals([
            '50000 SAR ${amountInCurrency(50000, 76)} at 76.0',
            '26000 SAR ${amountInCurrency(26000, 76)} at 76.0',
          ]),
        );
        expect(asked, isEmpty, reason: 'the rate is the one of the day');
      },
    );
  });

  testWidgets('another rate than the day\'s is asked of the server first, as '
      'the form does', (t) async {
    final asked = <String>[];
    await onForm(
      t,
      laptop,
      overrides: [fxApiProvider.overrideWithValue(_Riyal(asked))],
      () async {
        await press(t, key('receive-currency'));
        await press(t, find.text('SAR').last);
        await fill(t, {
          'receive-amount': '1000',
          'receive-fx-rate': '80',
          'receive-reference': 'HBL-9',
        });
        await press(t, key('receive-save'));
        expect(words(t, 'entry-shell-error'), _over('Rs 80,000'));
        await press(t, rest);
        expect(asked, ['SAR 80  Payment on $kInv']);
        expect(words(t, 'entry-shell-error'), 'Say why the rate was changed.');
        expect(key('combined-post'), findsNothing);
      },
    );
  });

  testWidgets('the bank slip that was picked goes with the receipt of the '
      'invoice', (t) async {
    final vault = _Vault();
    await onForm(
      t,
      laptop,
      overrides: [documentVaultProvider.overrideWithValue(vault)],
      () async {
        t
            .widget<AttachDocumentsField>(find.byType(AttachDocumentsField))
            .files
            .add(PickedDoc('slip.pdf', Uint8List(4)));
        await typeTooMuch(t);
        await press(t, rest);
        expect(vault.sent, isEmpty);
        await press(t, key('combined-post'));
        await press(t, key('combined-confirm'));
        await settle(t, 30);
        final receipt = store
            .col('invoices')
            .singleWhere((e) => e.value['relatedNumber'] == kInv)
            .value['number'];
        expect(vault.sent, ['slip.pdf › receipt $receipt, $kInv, Gill Travel']);
        expect(key('receive-amount'), findsNothing);
      },
    );
  });

  testWidgets('it stops after the invoice and the window is closed: the form '
      'closes too, so its amount is not posted once more', (t) async {
    await onForm(t, laptop, () async {
      await typeTooMuch(t);
      await press(t, rest);
      store.writeFails = (p) => p.contains('MF-CRV-') ? offline(p) : false;
      await press(t, key('combined-post'));
      await press(t, key('combined-confirm'));
      await settle(t, 20);
      expect(find.text('Gill Travel  ·  1 of 2 parts posted'), findsOneWidget);
      await press(t, find.widgetWithText(TextButton, 'Cancel').last);
      await press(t, find.text('Close window'));
      await settle(t);
      expect(key('combined-post'), findsNothing);
      expect(key('receive-amount'), findsNothing);
      expect(inv(id).paidPkr, 50000);
    });
  });

  testWidgets('its answer never came and the window was closed: handed over '
      'again it has the same number, and nothing is posted twice', (t) async {
    await onForm(t, laptop, () async {
      await typeTooMuch(t);
      await press(t, rest);
      // Rs 50,000 lands on the invoice, and then the line is dead.
      store.answerLost = (paths, transaction) {
        if (!transaction || !paths.contains('invoices/$id')) return false;
        store.readFails = (p) => true;
        store.writeFails = (p) => true;
        return true;
      };
      await press(t, key('combined-post'));
      await press(t, key('combined-confirm'));
      await settle(t, 20);
      store
        ..answerLost = null
        ..readFails = null
        ..writeFails = null;
      expect(inv(id).paidPkr, 50000);
      expect(
        words(t, 'entry-shell-error'),
        'The connection failed, so it is not known whether Rs 80,000 was '
        'posted. Press Post payment again; what is posted is not posted '
        'twice.',
      );
      await press(t, find.widgetWithText(TextButton, 'Cancel').last);
      await press(t, find.text('Close window'));
      expect(typed(t, 'receive-amount'), '80000');

      // The invoice is paid now: the same Rs 80,000 would all go on account.
      await press(t, rest);
      expect(words(t, 'combined-on-account-amount'), 'Rs 80,000');
      await press(t, key('combined-post'));
      await press(t, key('combined-confirm'));
      await settle(t, 20);
      expect(
        words(t, 'entry-shell-error'),
        contains('is already posted on $kInv'),
      );
      expect(
        [
          for (final x in txns())
            if (x.voucher == VoucherType.receipt) x.amountPkr,
        ],
        [50000],
      );
      await press(t, find.widgetWithText(TextButton, 'Cancel').last);
      await press(t, find.widgetWithText(TextButton, 'Cancel').last);
    });
  });

  testWidgets('the invoice was paid by somebody else meanwhile: all of it can '
      'stay on the account', (t) async {
    await onForm(t, laptop, () async {
      await fill(t, {'receive-amount': '50000', 'receive-reference': 'HBL-9'});
      await t.runAsync(
        () => repo.recordInvoicePayment(
          inv(id),
          amountPkr: 50000,
          method: 'Cash',
          paidAt: DateTime.now(),
        ),
      );
      await settle(t);
      await press(t, key('receive-save'));
      await settle(t);
      await press(t, key('receive-save'));
      expect(
        words(t, 'entry-shell-error'),
        'Nothing is outstanding on this invoice. Nothing was posted. '
        'Rs 50,000 can stay on the account.',
      );
      await press(t, rest);
      expect(words(t, 'combined-on-account-amount'), 'Rs 50,000');
      await press(t, key('combined-post'));
      await press(t, key('combined-confirm'));
      await settle(t, 20);
      expect(
        [
          for (final x in txns())
            if (x.onAccount) x.amountPkr,
        ],
        [50000],
      );
    });
  });

  testWidgets('no such way for another refusal, for an invoice in riyals, or '
      'where the form does not post by itself', (t) async {
    await onForm(t, laptop, () async {
      await fill(t, {'receive-amount': '50000'});
      await press(t, key('receive-save'));
      expect(
        words(t, 'entry-shell-error'),
        startsWith('Write the reference number'),
      );
      expect(rest, findsNothing);
    });

    Future<void> alone(
      InvoiceDoc doc,
      String says, {
      PostInvoicePayment? post,
    }) async {
      await t.pumpWidget(
        consoleWindows(
          ReceivePaymentForm(key: UniqueKey(), invoice: doc, post: post),
        ),
      );
      await settle(t);
      await fill(t, {'receive-amount': '900000', 'receive-reference': 'HBL-9'});
      await press(t, key('receive-save'));
      expect(words(t, 'entry-shell-error'), says);
    }

    await alone(inv(id), _reduce);
    expect(rest, findsNothing);
    final riyals = InvoiceDoc.fromMap(id, {
      ...inv(id).toMap(),
      'currency': 'SAR',
      'fxRate': '75',
      'totalFx': 666,
    });
    expect(riyals.isForeign, isTrue);
    await alone(riyals, _reduce, post: (_, _) async => fail('posted'));
    expect(rest, findsNothing);
    await alone(
      inv(id),
      _over('Rs 900,000'),
      post: (_, _) async => fail('posted'),
    );
    expect(rest, findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
