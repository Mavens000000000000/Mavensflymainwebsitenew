// The journal has one door (owner, 23 December 2026).
//
// "Journal Entry" in the menu and "Journal voucher" in the Posting Center
// opened the same form, so Accounts met two buttons for one job. The menu
// entry is gone. The tile stays, and so does New Voucher › Journal. Nobody
// loses the journal by it, typed work is still asked for before it goes,
// and nothing in the console points at the page that is no longer there.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart';
import 'package:mavensfly/features/admin/admin_journal.dart';
import 'package:mavensfly/features/admin/portal/department_portal.dart';
import 'package:mavensfly/features/admin/widgets/admin_nav_config.dart';

import 'support/console_as.dart';
import 'support/signed_in.dart';

/// The journal's narration box.
final _narration = find.byWidgetPredicate(
  (w) =>
      w is TextField && (w.decoration?.labelText ?? '').startsWith('Narration'),
);

final _tile = k('posting-action-Journal voucher');
final _window = k('voucher-journal-dialog');

/// What the window asks before typed lines go.
const _question = 'Close without posting?';

/// The doors of the Posting Center a login sees, by their names.
List<String> _tiles(WidgetTester t) => [
  for (final e
      in find
          .byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith(
                  'posting-action-',
                ),
          )
          .evaluate())
    (e.widget.key! as ValueKey<String>).value.substring(
      'posting-action-'.length,
    ),
];

/// The kinds of voucher New Voucher offers.
Future<List<String>> _newVoucher(WidgetTester t) async {
  await openSection(t, 'Vouchers');
  if (k('voucher-new').evaluate().isEmpty) return const [];
  await t.tap(k('voucher-new'));
  await settle(t);
  final kinds = [
    for (final e in find.byType(PopupMenuItem<VoucherType>).evaluate())
      (e.widget as PopupMenuItem<VoucherType>).value!.label,
  ];
  await t.tapAt(const Offset(4, 4));
  await settle(t);
  return kinds;
}

void main() {
  setUpAll(installSignedIn);

  Future<void> console(
    WidgetTester t,
    StaffMember me,
    Future<void> Function() body, {
    Workspace door = Workspace.finance,
    Size size = laptopScreen,
    FinanceUser? finance,
    Map<String, Map<String, dynamic>> answers = const {},
  }) => FakeServer(answers).run(() async {
    await pumpConsoleAs(t, me, door: door, size: size, finance: finance);
    await body();
    await leaveConsole(t);
  });

  for (final (who, me, door) in [
    ('Accounts', accountsLogin, Workspace.finance),
    ('the CEO', ceoLogin, Workspace.finance),
    ('Sales with the tick "work as Accounts"', tickedLogin, Workspace.finance),
    ('the Manager', managerLogin, Workspace.admin),
  ]) {
    testWidgets('$who: no Journal Entry in the menu', (t) async {
      await console(t, me, door: door, () async {
        final names = await menuNames(t);
        expect(names, isNot(contains('Journal Entry')));
        if (door == Workspace.finance) {
          expect(
            names,
            containsAllInOrder(['General Ledger', 'Posting Center']),
          );
          expect(names, contains('Vouchers'));
        }
      });
    });
  }

  test('no list of the menu names it any more', () {
    expect(
      kAdminNavItems.map((i) => i.label),
      isNot(contains('Journal Entry')),
    );
    expect(
      kAdminNavItems.map((i) => i.builderKey),
      isNot(contains('journalEntry')),
    );
  });

  testWidgets('Accounts still writes a journal: the tile, and New Voucher', (
    t,
  ) async {
    await console(t, accountsLogin, () async {
      await openSection(t, 'Posting Center');
      expect(_tiles(t), contains('Journal voucher'));
      await t.ensureVisible(_tile);
      await t.tap(_tile);
      await settle(t);
      expect(
        find.descendant(of: _window, matching: find.byType(JournalEntryScreen)),
        findsOneWidget,
      );
      // Nothing typed: it closes without a question.
      await t.tap(k('voucher-journal-close'));
      await settle(t);
      expect(find.text(_question), findsNothing);
      expect(_window, findsNothing);
      expect(await _newVoucher(t), contains('Journal'));
    });
  });

  // The page asked before the menu took it away, on a phone too. The window
  // asks as well, whatever way it is left, and the Posting Center stands
  // behind it as it was.
  for (final size in [phoneScreen, laptopScreen]) {
    testWidgets('typed lines ask before the window goes, at ${size.width}', (
      t,
    ) async {
      await console(t, accountsLogin, size: size, () async {
        await openSection(t, 'Posting Center');
        await t.ensureVisible(_tile);
        await t.tap(_tile);
        await settle(t);
        await t.ensureVisible(_narration);
        await t.enterText(_narration, 'Rent of December, wrong account');
        await settle(t);

        for (final (how, leave) in [
          ('the cross', () => t.tap(k('voucher-journal-close'))),
          ('Back', () => t.binding.handlePopRoute()),
        ]) {
          await leave();
          await settle(t);
          expect(find.text(_question), findsOneWidget, reason: how);
          await t.tap(find.widgetWithText(TextButton, 'Cancel'));
          await settle(t);
          expect(_window, findsOneWidget, reason: how);
          expect(
            find.text('Rent of December, wrong account'),
            findsOneWidget,
            reason: '$how, Cancel: every word is still there',
          );
        }
        await t.tap(k('voucher-journal-close'));
        await settle(t);
        await t.tap(find.widgetWithText(FilledButton, 'Close without posting'));
        await settle(t);
        expect(_window, findsNothing);
        expect(find.byType(PostingCenterScreen), findsOneWidget);
        expect(pageTitle(t), 'Posting Center');
      });
    });
  }

  group('a login that may write journals and nothing else', () {
    final journals = financeRecord(accountsLogin, const [
      'view',
      'journal',
      'reports',
    ]);

    for (final size in [phoneScreen, laptopScreen]) {
      testWidgets(
        'keeps its journal, in the Posting Center, at ${size.width}',
        (t) async {
          await console(
            t,
            accountsLogin,
            finance: journals,
            size: size,
            () async {
              await openSection(t, 'Posting Center');
              expect(_tiles(t), ['Journal voucher']);
              expect(k('posting-tab-bulk'), findsNothing);
              expect(k('kpi-cash'), findsNothing);
              await t.tap(_tile);
              await settle(t);
              expect(
                find.descendant(
                  of: _window,
                  matching: find.byType(JournalEntryScreen),
                ),
                findsOneWidget,
              );
              expect(
                _narration,
                findsOneWidget,
                reason: 'the form, not a refusal',
              );
            },
          );
        },
      );
    }

    testWidgets('and New Voucher offers it the journal alone', (t) async {
      await console(t, accountsLogin, finance: journals, () async {
        expect(await _newVoucher(t), ['Journal']);
      });
    });
  });

  testWidgets('a login that may only look posts nothing, as before', (t) async {
    await console(
      t,
      accountsLogin,
      finance: financeRecord(accountsLogin, const [
        'view',
        'reports',
      ], role: 'viewOnly'),
      () async {
        await openSection(t, 'Posting Center');
        expect(_tiles(t), isEmpty);
        expect(await _newVoucher(t), isEmpty);
      },
    );
  });

  testWidgets('a login that posts has every door it had', (t) async {
    await console(
      t,
      accountsLogin,
      finance: financeRecord(accountsLogin, const [
        'view',
        'post',
        'invoice',
      ], role: 'posting'),
      () async {
        await openSection(t, 'Posting Center');
        expect(_tiles(t), [
          'Receive payment',
          'Pay a vendor',
          'Vendor bills and their bookings',
          'Vendor bill without a sale',
          'Office expense',
          'Credit note',
          'Debit note',
          'Bank or cash transfer',
          'Journal voucher',
        ]);
        expect(k('posting-tab-bulk'), findsOneWidget);
        expect(await _newVoucher(t), [
          'Customer Receipt',
          'Vendor Bill',
          'Vendor Payment',
          'Expense',
          'Transfer',
          'Journal',
        ]);
      },
    );
  });

  // Collections and Vendor Bills & Payments sent their reader to "Journal",
  // a page the menu never had: the button closed the report and nothing
  // opened.
  test('every report opens a page that is in the menu', () {
    final js = File('functions/management-reports.js').readAsStringSync();
    final pages = {
      for (final m in RegExp(r'section: "([^"]+)"').allMatches(js)) m[1]!,
    };
    expect(pages, isNotEmpty);
    expect(
      pages.difference({for (final i in kAdminNavItems) i.label}),
      isEmpty,
    );
  });

  // The Manager reads both reports and has no Vouchers.
  for (final (who, me, door, goesOn) in [
    ('Accounts goes on to Vouchers', accountsLogin, Workspace.finance, true),
    ('the Manager gets no dead button', managerLogin, Workspace.admin, false),
  ]) {
    testWidgets('a line of Collections: $who', (t) async {
      await console(
        t,
        me,
        door: door,
        answers: const {
          '/admin/reports/catalog': {
            'ok': true,
            'reports': [
              {
                'key': 'collections',
                'title': 'Collections',
                'category': 'Accounts & Finance',
                'section': 'Vouchers',
              },
            ],
          },
          '/admin/reports/views': {'ok': true, 'views': <Object>[]},
          '/admin/reports/summary': {'ok': true, 'summary': <String, Object>{}},
          '/admin/reports/run': {
            'ok': true,
            'title': 'Collections',
            'columns': [
              {'key': 'number', 'label': 'Receipt', 'type': 'text'},
            ],
            'rows': [
              {'id': 'r1', 'number': 'MF-RCP-20261222-0001-P100000'},
            ],
            'total': 1,
          },
        },
        () async {
          await openSection(t, 'Reports');
          await t.ensureVisible(k('report-live-collections'));
          await t.tap(k('report-live-collections'));
          await settle(t);
          await t.tap(find.text('MF-RCP-20261222-0001-P100000'));
          await settle(t);
          expect(
            k('report-open-section'),
            goesOn ? findsOneWidget : findsNothing,
          );
          if (!goesOn) return;
          await t.tap(find.text('Open Vouchers'));
          await settle(t);
          expect(pageTitle(t), 'Vouchers');
        },
      );
    });
  }
}
