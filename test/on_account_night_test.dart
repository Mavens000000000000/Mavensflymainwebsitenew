// What is typed can be read at night, in every window that takes money on
// account or leads to it (owner, 23 Dec 2026). The advance window used to be
// opened from outside the console: at night its near-white letters stood on
// white (1.16 to 1). Measured on the picture: the colour of the letters
// against the ground they stand on, at least 4.5 to 1, with the console's
// look laid as the app lays it.
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/combined_receipt_dialog.dart';
import 'package:mavensfly/features/admin/excess_allocation_dialog.dart';
import 'package:mavensfly/features/admin/receipt_edit_dialog.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

const _frame = ValueKey('night-frame');

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
}

/// The colour most of [rect] has on the picture: what the letters stand on.
Future<Color> _ground(WidgetTester t, Rect rect) async {
  late Color ground;
  await t.runAsync(() async {
    final image = await t
        .renderObject<RenderRepaintBoundary>(find.byKey(_frame))
        .toImage();
    final bytes = (await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    ))!;
    final seen = <int, int>{};
    for (var y = rect.top.ceil(); y < rect.bottom.floor(); y++) {
      for (var x = rect.left.ceil(); x < rect.right.floor(); x++) {
        if (x < 0 || y < 0 || x >= image.width || y >= image.height) continue;
        final c = bytes.getUint32((y * image.width + x) * 4);
        seen[c] = (seen[c] ?? 0) + 1;
      }
    }
    image.dispose();
    final most = seen.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    ground = Color((most & 0xFF) << 24 | most >> 8);
  });
  return ground;
}

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  // Material's purple on the bar of the night was 2.3 to 1, and the cursor of
  // the day in the box of the night 1.1 to 1.
  for (final p in [ConsolePalette.night, ConsolePalette.light]) {
    final when = p.dark ? 'at night' : 'by day';
    test('$when the button of a message, and the cursor where one types, are '
        'seen', () {
      final theme = consoleTheme(p, AppTheme.console);
      final bar = theme.snackBarTheme;
      expect(
        _contrast(bar.actionTextColor!, bar.backgroundColor!),
        greaterThanOrEqualTo(4.5),
      );
      final box = theme.inputDecorationTheme.fillColor!;
      final cursor =
          theme.textSelectionTheme.cursorColor ?? theme.colorScheme.primary;
      expect(_contrast(cursor, box), greaterThanOrEqualTo(3));
    });
  }

  /// How well every letter of [words] can be read. An empty box says nothing.
  Future<void> readable(WidgetTester t, String window, Finder words) async {
    var measured = 0;
    for (final e in words.evaluate().toList()) {
      final w = e.widget;
      final (said, ink) = switch (w) {
        EditableText() => (w.controller.text, w.style.color),
        Text() => (
          w.data ?? '',
          (find
                      .descendant(
                        of: find.byElementPredicate((x) => x == e),
                        matching: find.byType(RichText),
                      )
                      .evaluate()
                      .first
                      .renderObject!
                  as RenderParagraph)
              .text
              .style
              ?.color,
        ),
        _ => ('', null),
      };
      if (said.isEmpty) continue;
      final at = find.byElementPredicate((x) => x == e);
      await t.ensureVisible(at);
      await t.pump(const Duration(milliseconds: 300));
      final ground = await _ground(t, t.getRect(at));
      final ratio = _contrast(ink!, ground);
      expect(
        ratio,
        greaterThanOrEqualTo(4.5),
        reason:
            '$window: "$said" is $ink on $ground, '
            '${ratio.toStringAsFixed(2)} to 1',
      );
      measured++;
    }
    expect(measured, greaterThan(0), reason: '$window: nothing was measured');
  }

  /// All that is typed in the window on top, and the values of [also].
  Future<void> typedIsReadable(
    WidgetTester t,
    String window, {
    List<String> also = const [],
  }) async {
    final top = find.byType(Dialog).last;
    await readable(
      t,
      window,
      find.descendant(of: top, matching: find.byType(EditableText)),
    );
    for (final value in also) {
      await readable(
        t,
        window,
        find.descendant(of: top, matching: find.textContaining(value)),
      );
    }
  }

  Future<void> atNight(
    WidgetTester t,
    Size size,
    void Function(BuildContext context, WidgetRef ref) open,
    Future<void> Function() body,
  ) async {
    windowSize(t, size);
    night(true);
    await FakeServer().run(() async {
      await t.pumpWidget(
        RepaintBoundary(
          key: _frame,
          child: consoleWindows(
            Consumer(
              builder: (context, ref, _) {
                ref.watch(staffSelfProvider);
                ref.watch(invoicesProvider);
                ref.watch(finTxnsProvider);
                return Center(
                  child: FilledButton(
                    onPressed: () => open(context, ref),
                    child: const Text('Open it'),
                  ),
                );
              },
            ),
            me: ceo,
            writer: AdminRepo(ceo),
            lookInside: true,
          ),
        ),
      );
      await settle(t);
      await press(t, find.text('Open it'));
      await body();
      await t.pump(const Duration(seconds: 13));
      await settle(t);
      await t.pumpWidget(const SizedBox());
    });
  }

  Future<void> type(WidgetTester t, Map<String, String> fields) async {
    for (final e in fields.entries) {
      await t.ensureVisible(key(e.key));
      await t.enterText(key(e.key), e.value);
      await settle(t, 3);
    }
  }

  /// Two unpaid invoices of Gill Travel; the id of the first, of Rs 50,000.
  Future<String> books(WidgetTester t) async {
    late String id;
    await t.runAsync(() async {
      seed();
      id = await secondInvoice(number: kInv, unitPkr: 50000);
      await secondInvoice();
    });
    return id;
  }

  for (final (where, size) in [('phone', phone), ('laptop', laptop)]) {
    testWidgets('$where: Receive payment, its list, its question and the '
        'window that adds an account', (t) async {
      final id = await books(t);
      await atNight(t, size, (c, _) => showCombinedReceipt(c), () async {
        await type(t, {'combined-search': 'Gill'});
        await typedIsReadable(t, 'the list', also: ['Gill Travel']);
        await press(t, key('combined-add-account'));
        await typedIsReadable(t, 'the new account');
        await press(t, find.text('Cancel').last);
        await press(t, key('combined-account-a:AG1'));
        await type(t, {
          'combined-amount': '400000',
          'combined-reference': 'HBL-9',
          'combined-payer': 'Mr Gill',
          'combined-remarks': 'counter 2',
        });
        expect(find.text('50,000'), findsWidgets, reason: 'share of $id');
        await typedIsReadable(
          t,
          'the form',
          also: ['Bank Account', '${DateTime.now().year}', 'Rs 50,000'],
        );
        await press(t, key('combined-post'));
        await readable(
          t,
          'the question',
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.textContaining('Rs '),
          ),
        );
        await press(t, find.text('Go back'));
        await press(t, find.text('Cancel').last);
      });
    });

    testWidgets('$where: Receive payment on one invoice, and the window it '
        'hands the rest to', (t) async {
      final id = await books(t);
      await atNight(
        t,
        size,
        (c, ref) => receivePaymentOn(c, ref, inv(id)),
        () async {
          await type(t, {
            'receive-amount': '80000',
            'receive-reference': 'HBL-9',
            'receive-payer': 'Mr Gill',
            'receive-remarks': 'counter 2',
          });
          await typedIsReadable(
            t,
            'the form of one invoice',
            also: ['Bank Account', '${DateTime.now().year}'],
          );
          await press(t, key('receive-save'));
          await readable(t, 'its refusal', key('entry-shell-error'));
          await press(t, key('receive-rest-on-account'));
          await typedIsReadable(t, 'the window it opens', also: ['Rs 30,000']);
          await press(t, find.text('Cancel').last);
          await press(t, find.text('Cancel').last);
        },
      );
    });

    testWidgets('$where: New Voucher › Customer Receipt', (t) async {
      await books(t);
      await atNight(
        t,
        size,
        (c, _) => showVoucherDialog(c, VoucherType.receipt, partyId: 'AG1'),
        () async {
          await type(t, {'voucher-amount-pkr': '80000'});
          await typedIsReadable(
            t,
            'the voucher',
            also: ['Cash in Hand', 'Money received'],
          );
          await press(t, find.text('Cancel').last);
        },
      );
    });

    testWidgets('$where: afterwards: Edit receipt, Excess Amount and the '
        'advance of the invoice form', (t) async {
      final id = await books(t);
      const crv = 'MF-CRV-261222-101500';
      await t.runAsync(
        () => repo.recordCombinedPayment(
          const [],
          group: crv,
          method: 'Bank Transfer',
          paidAt: DateTime.now(),
          reference: 'HBL-9',
          receivedPkr: 80000,
          onAccount: (account: gill, amountPkr: 80000),
        ),
      );
      await atNight(
        t,
        size,
        (c, ref) => showReceiptEditor(c, ref, inv(crv)),
        () async {
          await typedIsReadable(t, 'Edit receipt');
          await press(t, find.text('Cancel').last);
        },
      );
      await atNight(
        t,
        size,
        (c, _) => showExcessAllocation(c, inv(id)),
        () async {
          await typedIsReadable(t, 'Excess Amount', also: ['Rs 80,000']);
          await press(t, find.text('Close').last);
        },
      );
      await atNight(
        t,
        size,
        (c, _) => showInvoiceEditor(
          c,
          ProviderScope.containerOf(c),
          existing: inv(id),
          partyType: 'b2b',
        ),
        () async {
          await readable(t, 'the invoice form', key('invoice-on-account'));
          await press(t, find.text('Cancel').last);
        },
      );
    });
  }
}
