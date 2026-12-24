// The owner, 23 Dec: from every window of the Posting Center one goes back
// to the Posting Center, and what is typed is not lost unasked. Until then
// Cancel and the cross of every one of them but the journal threw it away.
// Made-up names only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart'
    show PostingCenterScreen;
import 'package:mavensfly/features/admin/admin_invoices.dart'
    show AdminInvoicesSection;
import 'package:mavensfly/features/admin/admin_providers.dart'
    show staffListProvider;

import 'support/accounts_desk.dart';

final question = find.textContaining(
  RegExp(r'^Close without (posting|saving)\?$'),
);
final windows = find.byType(Dialog);

/// What stands in a box; some of them group the thousands as they are typed.
String typed(WidgetTester t, String k) =>
    t.widget<TextField>(key(k)).controller!.text.replaceAll(',', '');

void main() {
  setUpAll(installDesk);
  setUp(seedDesk);

  // Each window: how it is opened, what is typed, and where that is seen.
  final all =
      <
        String,
        (
          Future<void> Function(WidgetTester),
          Future<void> Function(WidgetTester),
          void Function(WidgetTester),
        )
      >{
        'Receive payment': (
          (t) async {
            await openDoor(t, 'Receive payment');
            await press(t, key('combined-account-a:${alNoor.id}'));
          },
          (t) async {
            await t.enterText(key('combined-amount'), '200000');
            await settle(t, 4);
          },
          (t) => expect(typed(t, 'combined-amount'), '200000'),
        ),
        'Pay a vendor': (
          (t) async {
            await openDoor(t, 'Pay a vendor');
            await press(t, key('vpay-vendor-${makkahRooms.id}'));
          },
          (t) => press(t, key('vpay-tick-bill1')),
          (t) => expect(typed(t, 'vpay-amount'), '180500'),
        ),
        'New invoice of a vendor': (
          (t) async {
            await openDoor(t, 'Pay a vendor');
            await press(t, key('vpay-vendor-${makkahRooms.id}'));
            await press(t, key('vpay-new-invoice'));
          },
          (t) async {
            await t.enterText(key('entry-amount'), '95000');
            await settle(t, 4);
          },
          (t) => expect(typed(t, 'entry-amount'), '95000'),
        ),
        for (final door in [
          'Vendor bill without a sale',
          'Office expense',
          'Bank or cash transfer',
        ])
          door: (
            (t) => openDoor(t, door),
            (t) async {
              // Nothing the window draws anew for: the narration alone.
              await t.enterText(
                find.widgetWithText(TextField, 'Description / narration'),
                'Office power',
              );
              await settle(t, 2);
            },
            (t) => expect(find.text('Office power'), findsOneWidget),
          ),
        for (final door in ['Credit note', 'Debit note'])
          door: (
            (t) => openDoor(t, door),
            (t) async {
              await t.enterText(key('note-against'), 'MF-INV-20261203-0007');
              await settle(t, 2);
            },
            (t) => expect(typed(t, 'note-against'), 'MF-INV-20261203-0007'),
          ),
        'Journal voucher': (
          (t) => openDoor(t, 'Journal voucher'),
          (t) async {
            await t.enterText(journalNarration, 'Ticket cancelled');
            await settle(t, 2);
          },
          (t) => expect(find.text('Ticket cancelled'), findsOneWidget),
        ),
        'The invoice of a booking that waits': (
          (t) async {
            final post = key('waiting-post-$kWaiting');
            await t.scrollUntilVisible(
              post,
              200,
              scrollable: find.byType(Scrollable).first,
            );
            await press(t, post);
          },
          (t) async {
            await t.enterText(
              find.widgetWithText(TextField, 'Notes (shown on the PDF)'),
              'Passport by Friday',
            );
            await settle(t, 2);
          },
          (t) => expect(find.text('Passport by Friday'), findsOneWidget),
        ),
      };

  for (final MapEntry(key: name, value: (open, type, there)) in all.entries) {
    testWidgets('$name: the cross, Cancel and the way back of the phone ask '
        'before what is typed is lost', (t) async {
      await FakeServer().run(() async {
        await openDesk(t, const PostingCenterScreen());
        await open(t);
        final open_ = windows.evaluate().length;
        expect(open_, greaterThan(0));
        await type(t);

        Future<void> asked(String how, Future<void> Function() leave) async {
          await leave();
          await settle(t);
          expect(question, findsOneWidget, reason: '$how lost it unasked');
          // The journal has had its question since 22 Dec, with its words.
          await t.tap(
            find.text(name == 'Journal voucher' ? 'Cancel' : 'Stay here').last,
          );
          await settle(t);
          expect(question, findsNothing);
          expect(windows, findsNWidgets(open_), reason: how);
          there(t);
        }

        await asked('The cross', () => t.tap(find.byTooltip('Close').last));
        if (name != 'Journal voucher') {
          await asked('Cancel', () => t.tap(find.text('Cancel').last));
        }
        await asked('Back', () => t.binding.handlePopRoute());

        await t.tap(find.byTooltip('Close').last);
        await settle(t);
        await t.tap(find.textContaining(RegExp(r'^Close without \w+$')).last);
        await settle(t);
        expect(windows, findsNWidgets(open_ - 1));
        expect(desk.writes, isEmpty, reason: 'nothing was posted');
      });
    });

    testWidgets('$name: with nothing typed it just closes', (t) async {
      await FakeServer().run(() async {
        await openDesk(t, const PostingCenterScreen());
        await open(t);
        final open_ = windows.evaluate().length;
        await t.tap(find.byTooltip('Close').last);
        await settle(t);
        expect(question, findsNothing);
        expect(windows, findsNWidgets(open_ - 1));
      });
    });
  }

  // The longest typing on that form is not in its boxes: hotel, transport and
  // flight for the Umrah voucher, and who deals with the customer.
  Future<void> openUmrah(WidgetTester t) async {
    desk.docs['confirmedBookings/$kWaiting']!['dept'] = 'umrah';
    await openDesk(
      t,
      const PostingCenterScreen(),
      overrides: [
        staffListProvider.overrideWith(
          (ref) => Stream.value(const [
            StaffMember(
              email: 'sales@example.test',
              name: 'Sara Test',
              department: Department.sales,
            ),
          ]),
        ),
      ],
    );
    final post = key('waiting-post-$kWaiting');
    await t.scrollUntilVisible(
      post,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await press(t, post);
  }

  testWidgets('the hotel typed for an Umrah voucher is not lost unasked; a row '
      'left empty is nothing', (t) async {
    await FakeServer().run(() async {
      await openUmrah(t);
      await press(t, key('invoice-travel-details'));
      await press(t, key('travel-add-hotels'));
      await t.enterText(key('travel-hotels-0-hotel'), 'Hotel Dar Test');
      await settle(t, 4);
      await t.tap(find.text('Cancel').last);
      await settle(t);
      expect(question, findsOneWidget, reason: 'six boxes thrown away');
      await t.tap(find.text('Stay here'));
      await settle(t);
      expect(find.text('Hotel Dar Test'), findsOneWidget);

      await t.enterText(key('travel-hotels-0-hotel'), '');
      await settle(t, 4);
      await t.tap(find.text('Cancel').last);
      await settle(t);
      expect(question, findsNothing);
      expect(windows, findsNothing);
    });
  });

  testWidgets('who deals with the customer, chosen alone, is asked about too', (
    t,
  ) async {
    await FakeServer().run(() async {
      await openUmrah(t);
      final who = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key as ValueKey<String>).value.startsWith('invoice-dealt-by-'),
      );
      await press(t, who);
      await t.tap(find.text('Sara Test').last);
      await settle(t);
      await t.tap(find.text('Cancel').last);
      await settle(t);
      expect(question, findsOneWidget);
    });
  });

  testWidgets('a payment on an invoice asks too', (t) async {
    await FakeServer().run(() async {
      await openDesk(t, const AdminInvoicesSection());
      await press(t, find.byTooltip('Open').first);
      await press(t, find.text('Receive payment').last);
      await t.enterText(key('receive-payer'), 'Mr Test');
      await settle(t, 2);
      await t.tap(find.text('Cancel').last);
      await settle(t);
      expect(question, findsOneWidget);
      await t.tap(find.text('Stay here'));
      await settle(t);
      expect(typed(t, 'receive-payer'), 'Mr Test');
    });
  });
}
