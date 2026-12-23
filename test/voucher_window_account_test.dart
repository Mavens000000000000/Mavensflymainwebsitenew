// The window of a voucher and the account it is for (owner, 23 Dec 2026:
// money on account). New Voucher › Customer Receipt takes money from agents
// as well as customers, but its button for a new account made customers only:
// the money of an agent who had no account yet landed on a customer. And a
// voucher dated in a month the CEO has closed is refused in words, the CEO's
// own too, before anything is asked or written: it read as a missing right.
// The console's real repository on the in-memory database.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/safeguards_api.dart' show monthKey, monthName;
import 'package:mavensfly/features/admin/admin_finance.dart'
    show showVoucherDialog;
import 'package:mavensfly/features/admin/admin_providers.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

/// An account takes a moment to be saved, as over a line.
class _Saves extends AdminRepo {
  _Saves(super.me);

  @override
  Future<String> addDoc(
    String collection,
    Map<String, dynamic> data, {
    String? logAs,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    return super.addDoc(collection, data, logAs: logAs);
  }
}

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  /// New Voucher for [type], opened over Gill Travel's books.
  Future<void> onVoucher(
    WidgetTester t,
    Size size,
    VoucherType type,
    Future<void> Function() body, {
    String? partyType,
    String? partyId,
    StaffMember me = ceo,
  }) async {
    windowSize(t, size);
    await FakeServer().run(() async {
      await t.pumpWidget(
        consoleWindows(
          Builder(
            builder: (context) => FilledButton(
              onPressed: () => showVoucherDialog(
                context,
                type,
                partyType: partyType,
                partyId: partyId,
              ),
              child: const Text('Open it'),
            ),
          ),
          me: me,
          writer: _Saves(me),
        ),
      );
      await settle(t);
      await press(t, find.text('Open it'));
      await body();
      store.readFails = null;
      await t.pump(const Duration(seconds: 11));
      await settle(t);
      await t.pumpWidget(const SizedBox());
    });
  }

  final add = key('voucher-party-new');

  for (final (where, size) in [('phone', phone), ('laptop', laptop)]) {
    testWidgets('$where: a customer receipt from an agent without an account: '
        'the agent is added there, chosen, and the money is his', (t) async {
      seed();
      await onVoucher(t, size, VoucherType.receipt, () async {
        await press(t, add);
        expect(find.text('New customer'), findsOneWidget);
        await press(t, find.text('New travel agent'));
        expect(find.text('New Agent'), findsOneWidget);
        await t.enterText(
          find.widgetWithText(TextField, 'Agent / sub-agent name *'),
          'Register Travels',
        );
        await press(t, find.text('Save'));
        final made = store
            .col('parties')
            .singleWhere((e) => e.value['name'] == 'Register Travels');
        expect(made.value['type'], 'agent');
        expect(
          t
              .widget<TextField>(find.widgetWithText(TextField, 'Customer *'))
              .controller!
              .text,
          'Register Travels',
        );
        await t.enterText(key('voucher-amount-pkr'), '80000');
        await press(t, key('voucher-save'));
        expect(
          wordsOf(t, find.byType(AlertDialog)),
          contains(' · Rs 80,000 · Register Travels · '),
        );
        await press(t, find.text('Post voucher'));
        expect(
          [for (final x in txns()) (x.voucher, x.partyId, x.amountPkr)],
          [(VoucherType.receipt, made.key.split('/').last, 80000)],
        );
        expect(t.takeException(), isNull);
      });
    });

    testWidgets('$where: a day in a closed month is refused in words, to the '
        'CEO and to Accounts, before the question', (t) async {
      final now = DateTime.now();
      for (final me in [ceo, manager]) {
        seed();
        // Closed up to tomorrow: today is in it, the day after next is not.
        store.docs['settings/books'] = {
          'closedThrough': monthKey(now),
          'closedUntilIso': now
              .add(const Duration(days: 1))
              .toUtc()
              .toIso8601String(),
        };
        final before = Map.of(store.docs);
        final said =
            'Not posted: ${monthName(monthKey(now))} is closed. Ask the CEO '
            'to reopen the month.';
        await onVoucher(
          t,
          size,
          VoucherType.receipt,
          () async {
            // Opened on an account: its name is in the box.
            expect(
              t
                  .widget<TextField>(
                    find.widgetWithText(TextField, 'Customer *'),
                  )
                  .controller!
                  .text,
              'Gill Travel',
            );
            await t.enterText(key('voucher-amount-pkr'), '80000');
            await press(t, key('voucher-save'));
            expect(find.text(said), findsOneWidget, reason: me.name);
            expect(find.byType(AlertDialog), findsNothing);
            expect(store.docs, before);

            // A day of an open month: asked, as before.
            final day = now.add(const Duration(days: 3));
            await press(t, key('voucher-date'));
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
            await press(t, key('voucher-save'));
            expect(find.text(said), findsNothing);
            expect(find.text('Post voucher'), findsOneWidget);
            await press(t, find.text('Cancel').last);

            // The lock cannot be read: the database has the last word.
            store.readFails = (p) => p == 'settings/books';
            await press(t, key('voucher-save'));
            expect(find.text('Post voucher'), findsOneWidget);
            await press(t, find.text('Cancel').last);
          },
          me: me,
          partyId: 'AG1',
        );
      }
    });
  }

  testWidgets('a window for one kind of account makes that kind, and says '
      'which', (t) async {
    for (final (type, only, words, title) in [
      (VoucherType.receipt, 'agent', 'New travel agent', 'New Agent'),
      (VoucherType.receipt, 'customer', 'New customer', 'New Customer'),
      (VoucherType.payment, null, 'New vendor', 'New Vendor'),
    ]) {
      seed();
      await onVoucher(t, laptop, type, () async {
        await press(t, find.byTooltip(words));
        expect(find.text(title), findsOneWidget);
        await press(t, find.text('Cancel').last);
      }, partyType: only);
    }
  });
}
