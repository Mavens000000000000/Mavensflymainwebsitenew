// Finance stays with Accounts (owner, 23 December 2026).
//
// Above the invoice list a seller met five buttons that only refused him or
// showed what he does nothing with, and two totals of the company's money.
// Now they are drawn for Accounts and the CEO, by one rule (showsFinance).
// A selling desk keeps its own work: New Invoice, its list with what every
// invoice still owes, the agent and customer statements, Submit a payment,
// Excel and PDF; and the rate inside its forms works as before.
//
// The real console, one login after the other, on made-up records.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/notifications.dart';
import 'package:mavensfly/data/safeguards_api.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/portal/department_portal.dart';
import 'package:mavensfly/features/admin/safeguards.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart'
    show StatusChip;
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

import 'support/console_as.dart';
import 'support/mem_firestore.dart';
import 'support/signed_in.dart';

const _page = 'Invoices & Receipts';

/// A selling desk's own work, and nothing else.
const _sellingDesk = [
  'Refresh booking details',
  'Agent statements',
  'Excel',
  'PDF',
  'New Invoice',
];

/// The Manager also reads who is late and who sold.
const _manager = [
  'Refresh booking details',
  'Overdue',
  'Agent statements',
  'Sales performance',
  'Excel',
  'PDF',
  'New Invoice',
];

const _accounts = [
  'Daily ROE Management',
  'Payments to verify',
  'Vendor costs to post',
  'Refresh booking details',
  'Services not costed',
  'Overdue',
  'Approvals',
  'Month-end',
  'Shared numbers',
  'Agent statements',
  'Sales performance',
  'Excel',
  'PDF',
  'Receive for several invoices',
  'New Invoice',
];

/// A request for approval as the server lists it for one login.
Map<String, dynamic> _request(
  String status, {
  bool mine = true,
  bool canDecide = false,
  Map<String, dynamic>? payload,
}) => {
  'id': 'ap1',
  'type': 'discount',
  'number': 'MF-INV-20261222-0001',
  'summary': 'Discount of Rs 1,200,000 on MF-INV-20261222-0001',
  'status': status,
  'mine': mine,
  'canDecide': canDecide,
  'requestedByName': 'Sara Khan',
  'at': '2026-12-22T09:00:00.000Z',
  'payload': ?payload,
};

/// A hand-in window's answer: Rs 150,000 still open on the invoice.
const _status = {
  'ok': true,
  'status': {
    'invoice': 'MF-INV-20261222-0001',
    'totalPkr': 250000,
    'paidPkr': 100000,
    'outstandingPkr': 150000,
    'badges': {'invoice': 'Invoiced', 'payment': 'Partially paid'},
  },
  'payments': <Object>[],
  'can': {'verify': false},
};

/// An imported visa, complete, with its account and its rate.
PostingRow _sheetRow({String agentId = ''}) => PostingRow.fromJson({
  'id': 'r1',
  'service': 'visa',
  'fields': {'name': 'Bilal Aslam', 'salePkr': 45000},
  'state': 'imported',
  'block': agentId.isEmpty ? 'Agent not selected' : '',
  'agentId': agentId,
  'agentName': agentId.isEmpty ? '' : 'Al Noor Travels',
  'errors': const <Object>[],
});

/// The same sheet with the counters of its one row that is not posted.
class _CountedSheets extends SheetServer {
  _CountedSheets({super.rows});
  @override
  Future<PostingSummary> summary() async => const PostingSummary(
    all: PostingCount(
      total: 2,
      posted: 1,
      unposted: 1,
      noAgent: 1,
      noVendor: 1,
    ),
    services: {},
    labels: {},
  );
}

void main() {
  late MemStore store;
  setUpAll(() async {
    store = await installMemFirestore();
    await installSignedIn();
  });

  /// Opens the console as [me] on a made-up server, with [body] inside.
  Future<void> console(
    WidgetTester t,
    StaffMember me,
    Future<void> Function(FakeServer server) body, {
    Workspace door = Workspace.sales,
    Size size = laptopScreen,
    List<Map<String, dynamic>> approvals = const [],
    Map<String, Map<String, dynamic>> answers = const {},
    List<AppNotification> bell = const [],
    List<FinTxn> alsoInLedger = const [],
    ServicePostingApi? sheets,
  }) {
    final server = FakeServer({
      '/admin/approvals': {'ok': true, 'approvals': approvals},
      ...answers,
    });
    return server.run(() async {
      await pumpConsoleAs(
        t,
        me,
        door: door,
        size: size,
        bell: bell,
        alsoInLedger: alsoInLedger,
        sheets: sheets,
      );
      await body(server);
      await leaveConsole(t);
    });
  }

  group('above the invoice list', () {
    for (final (who, me, door, bar) in [
      ('Sales', salesLogin, Workspace.sales, _sellingDesk),
      ('the head of Sales', salesHead, Workspace.sales, _sellingDesk),
      ('the visa desk', visaLogin, Workspace.sales, _sellingDesk),
      ('the Manager', managerLogin, Workspace.admin, _manager),
      ('Accounts', accountsLogin, Workspace.finance, _accounts),
      // The CEO's tick "Also: work as Accounts" keeps everything; only the
      // sales figures were never part of it.
      (
        'Sales with the tick "work as Accounts"',
        tickedLogin,
        Workspace.sales,
        [
          for (final b in _accounts)
            if (b != 'Sales performance') b,
        ],
      ),
      (
        'the CEO',
        ceoLogin,
        Workspace.finance,
        [
          for (final b in _accounts) ...[
            b,
            if (b == 'Services not costed') 'Quotation profit',
          ],
        ],
      ),
    ]) {
      testWidgets(who, (t) async {
        await console(t, me, door: door, (_) async {
          await openSection(t, _page);
          expect(toolbarOf(t, _page), bar);
          final all = bar.contains('Month-end');
          for (final total in ['OUTSTANDING', 'COLLECTED']) {
            expect(
              find.text(total),
              all ? findsOneWidget : findsNothing,
              reason: total,
            );
          }
          expect(
            find.text('INVOICES'),
            findsOneWidget,
            reason: 'the number of invoices stays for everybody',
          );
          expect(
            find.text('Rs 150,000'),
            findsWidgets,
            reason: 'what the invoice still owes stands on its row',
          );
        });
      });
    }

    // Money that lies on an account is put on an invoice by Accounts.
    for (final (who, me, door, stands) in [
      ('a seller', salesLogin, Workspace.sales, false),
      ('Accounts', accountsLogin, Workspace.finance, true),
    ]) {
      testWidgets('Excess Amount on a row: $who', (t) async {
        await console(t, me, door: door, alsoInLedger: [moneyOnAccount], (
          _,
        ) async {
          await openSection(t, _page);
          expect(
            k('invoice-excess-MF-INV-20261222-0001'),
            stands ? findsOneWidget : findsNothing,
          );
        });
      });
    }

    testWidgets('a seller on a phone meets the same five', (t) async {
      await console(t, salesLogin, size: phoneScreen, (_) async {
        await openSection(t, _page);
        expect(toolbarOf(t, _page), _sellingDesk);
        expect(find.text('COLLECTED'), findsNothing);
        expect(find.text('INVOICES'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    });

    testWidgets('Operations has no invoice list at all, as before', (t) async {
      await console(t, operationsLogin, door: Workspace.operations, (_) async {
        final names = await menuNames(t);
        expect(names, isNot(contains(_page)));
        expect(names, isNot(contains('Posting Center')));
      });
    });
  });

  group('Approvals, for a login outside Accounts', () {
    for (final (what, list, stands) in [
      ('nothing asked', <Map<String, dynamic>>[], false),
      ('its own request waits', [_request('pending')], true),
      (
        'its own request was approved: it applies it there',
        [_request('approved')],
        true,
      ),
      ('its own request is applied', [_request('applied')], false),
      ('its own request was rejected', [_request('rejected')], false),
      ('it withdrew its own request', [_request('withdrawn')], false),
    ]) {
      testWidgets('$what: the button ${stands ? 'stands' : 'is not there'}', (
        t,
      ) async {
        await console(t, salesLogin, approvals: list, (_) async {
          await openSection(t, _page);
          expect(
            k('invoices-approvals'),
            stands ? findsOneWidget : findsNothing,
          );
          if (!stands) return;
          await t.tap(k('invoices-approvals'));
          await settle(t);
          expect(
            find.text('Discount of Rs 1,200,000 on MF-INV-20261222-0001'),
            findsOneWidget,
          );
          expect(
            k('apply-ap1'),
            list.single['status'] == 'approved' ? findsOneWidget : findsNothing,
          );
        });
      });
    }

    testWidgets('the Manager has it while something waits for his answer', (
      t,
    ) async {
      await console(
        t,
        managerLogin,
        door: Workspace.admin,
        approvals: [_request('pending', mine: false, canDecide: true)],
        (server) async {
          await openSection(t, _page);
          await t.tap(k('invoices-approvals'));
          await settle(t);
          // Answered: nothing waits any more, and the button goes.
          server.answers['/admin/approvals']!['approvals'] = [
            _request('approved', mine: false),
          ];
          await t.tap(k('approve-ap1'));
          await settle(t);
          await t.tap(find.text('Close'));
          await settle(t);
          expect(k('invoices-approvals'), findsNothing);
        },
      );
    });

    // Approved and never applied, a request kept the button above his list
    // for ever, with nothing to do behind it. Two ways end it.
    List<Map<String, dynamic>> withdrawnOf(FakeServer server) => [
      for (final (path, body) in server.sent)
        if (path.endsWith('/admin/approvals/decide')) body,
    ];

    for (final (where, size) in [
      ('laptop', laptopScreen),
      ('phone', phoneScreen),
    ]) {
      testWidgets('approved, and the customer went elsewhere: he withdraws it '
          'and the button goes, $where', (t) async {
        await console(
          t,
          salesLogin,
          size: size,
          approvals: [_request('approved')],
          (server) async {
            await openSection(t, _page);
            await t.ensureVisible(k('invoices-approvals'));
            await t.tap(k('invoices-approvals'));
            await settle(t);
            // Asked first: the approval is gone after it.
            await t.tap(k('withdraw-ap1'));
            await settle(t);
            await t.tap(find.text('Cancel'));
            await settle(t);
            expect(withdrawnOf(server), isEmpty);
            expect(k('apply-ap1'), findsOneWidget);

            await t.tap(k('withdraw-ap1'));
            await settle(t);
            server.answers['/admin/approvals']!['approvals'] = [
              _request('withdrawn'),
            ];
            await t.tap(find.widgetWithText(FilledButton, 'Withdraw request'));
            await settle(t);
            expect(withdrawnOf(server), [
              {'id': 'ap1', 'withdraw': true},
            ]);
            expect(find.textContaining('WITHDRAWN'), findsOneWidget);
            expect(k('apply-ap1'), findsNothing);
            expect(k('withdraw-ap1'), findsNothing);
            await t.tap(find.text('Close'));
            await settle(t);
            expect(k('invoices-approvals'), findsNothing);
            expect(t.takeException(), isNull);
          },
        );
      });
    }

    testWidgets('an approval that cannot be used any more goes by itself', (
      t,
    ) async {
      Map<String, dynamic> invoice(num paidPkr, num discountPkr) => {
        'number': 'MF-INV-20261222-0001',
        'kind': 'invoice',
        'partyType': 'b2b',
        'agentId': 'AG7',
        'customerName': 'Al Noor Travels',
        'dept': 'sales',
        'items': [
          {'title': 'Umrah package x 40', 'qty': 1, 'unitPkr': 9000000},
        ],
        'discountPkr': discountPkr,
        'paidPkr': paidPkr,
        'status': 'partial',
        'createdBy': 'sara@example.test',
      };
      // Asked for with Rs 100,000 paid; Accounts received Rs 50,000 since.
      store.docs['invoices/inv1'] = invoice(150000, 0);
      addTearDown(() => store.docs.remove('invoices/inv1'));
      await console(
        t,
        salesLogin,
        approvals: [
          _request(
            'approved',
            payload: {
              'docId': 'inv1',
              'existingId': 'inv1',
              'paidWhenOpened': 100000,
              'doc': invoice(100000, 1200000),
            },
          ),
        ],
        (server) async {
          await openSection(t, _page);
          await t.tap(k('invoices-approvals'));
          await settle(t);
          server.onSent = (path) {
            if (path.endsWith('/admin/approvals/decide')) {
              server.answers['/admin/approvals']!['approvals'] = [
                _request('withdrawn'),
              ];
            }
          };
          await t.tap(k('apply-ap1'));
          await settle(t);
          expect(
            find.textContaining(
              'was Rs 100,000 when it was asked for and is Rs 150,000 now',
            ),
            findsOneWidget,
          );
          expect(
            find.textContaining('this one cannot be used any more.'),
            findsOneWidget,
          );
          expect(withdrawnOf(server), [
            {'id': 'ap1', 'withdraw': true},
          ]);
          await t.tap(find.text('OK'));
          await settle(t);
          expect(k('apply-ap1'), findsNothing);
          await t.tap(find.text('Close'));
          await settle(t);
          expect(k('invoices-approvals'), findsNothing);
          expect(store.docs['invoices/inv1'], invoice(150000, 0));
        },
      );
    });

    testWidgets('it comes up the moment a request is sent', (t) async {
      await console(t, salesLogin, (server) async {
        await openSection(t, _page);
        expect(k('invoices-approvals'), findsNothing);
        server.answers['/admin/approvals']!['approvals'] = [
          _request('pending'),
        ];
        final waits = await queueIfOverLimit(
          t.element(k('invoice-type-filter')),
          books: const Books(),
          type: 'discount',
          amountPkr: 1200000,
          recordId: 'inv1',
          number: 'MF-INV-20261222-0001',
          summary: 'Discount of Rs 1,200,000',
          payload: const {},
        );
        expect(waits, isTrue);
        await settle(t);
        expect(k('invoices-approvals'), findsOneWidget);
      });
    });

    testWidgets('the bell still opens the window', (t) async {
      // The bell marks a message as read in the database.
      store.docs['notifications/n1'] = {};
      await console(
        t,
        salesLogin,
        bell: [
          AppNotification(
            id: 'n1',
            title: 'Not approved: MF-INV-20261222-0001',
            type: 'approval',
            event: 'approval.decided',
            toEmail: salesLogin.email,
            refPath: 'approvals/ap1',
            at: DateTime(2026, 12, 22, 10),
          ),
        ],
        approvals: [_request('rejected')],
        (_) async {
          await t.tap(find.byTooltip('1 unread notifications'));
          await settle(t);
          await t.tap(find.text('Not approved: MF-INV-20261222-0001'));
          await settle(t);
          expect(find.text('Approvals'), findsOneWidget);
          expect(find.textContaining('REJECTED'), findsOneWidget);
        },
      );
    });
  });

  group('on a paper', () {
    /// Opens the one paper of [kind], `Invoices` or `Receipts`.
    Future<void> openThe(WidgetTester t, String kind) async {
      await openSection(t, _page);
      await t.tap(k('invoice-type-filter'));
      await settle(t);
      await t.tap(find.text('Type: $kind').last);
      await settle(t);
      final open = find.byTooltip('Open').first;
      await t.ensureVisible(open);
      await settle(t);
      await t.tap(open);
      await settle(t);
      expect(k('invoice-detail-actions'), findsOneWidget);
    }

    testWidgets('a receipt has no Edit that only refuses', (t) async {
      await console(t, salesLogin, (_) async {
        await openThe(t, 'Receipts');
        expect(k('receipt-detail-edit'), findsNothing);
      });
    });

    testWidgets('and Accounts corrects it as before', (t) async {
      await console(t, accountsLogin, door: Workspace.finance, (_) async {
        await openThe(t, 'Receipts');
        expect(k('receipt-detail-edit'), findsOneWidget);
      });
    });

    // The one way a seller's money reaches Accounts, by its name.
    testWidgets('a seller submits a payment on his invoice', (t) async {
      await console(
        t,
        salesLogin,
        answers: const {
          '/admin/transaction-status': _status,
          '/admin/payments/submit': {'ok': true, 'id': 'PS-1'},
        },
        (server) async {
          await openThe(t, 'Invoices');
          await t.tap(k('invoice-transaction'));
          await settle(t);
          final submit = k('payment-submit');
          expect(
            find.descendant(
              of: submit,
              matching: find.text('Submit a payment'),
            ),
            findsOneWidget,
          );
          await t.tap(submit);
          await settle(t);
          expect(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.text('Submit a payment'),
            ),
            findsOneWidget,
          );
          await t.enterText(k('payment-amount'), '150000');
          await t.tap(k('payment-send'));
          await settle(t);
          final (_, asked) = server.sent.lastWhere(
            (e) => e.$1.endsWith('/admin/payments/submit'),
          );
          expect(asked['amountPkr'], 150000);
          expect(asked['invoice'], 'inv1');
        },
      );
    });
  });

  // Daily ROE Management is Accounts' window. The rate itself still comes
  // to every form: 77.5 is what the server says for today.
  testWidgets('the rate inside a seller\'s invoice works as before', (t) async {
    await console(
      t,
      salesLogin,
      answers: const {
        '/admin/fx/rate': {
          'ok': true,
          'fxRate': '77.5',
          'rateSource': 'daily',
          'rateDate': '2026-12-23',
        },
      },
      (_) async {
        await openSection(t, _page);
        await t.tap(find.text('New Invoice'));
        await settle(t);
        await t.ensureVisible(k('invoice-currency'));
        await t.tap(k('invoice-currency'));
        await settle(t);
        await t.tap(find.text('SAR').last);
        await settle(t);
        expect(t.widget<Text>(k('invoice-fx-note')).data, contains('77.5'));
      },
    );
  });

  // No rate stands for the day: only a login that may add one is sent to
  // that window, the others are told whom to ask.
  for (final (who, mayAdd, words) in [
    (
      'a seller',
      false,
      'Ask the accounts manager or the CEO to add it in Daily ROE '
          'Management first.',
    ),
    ('one who may add it', true, 'Add it in Daily ROE Management first.'),
  ]) {
    testWidgets('a service rate in dollars without a daily rate: $who', (
      t,
    ) async {
      await console(
        t,
        salesLogin,
        answers: {
          '/admin/service-rates': const {
            'ok': true,
            'rows': [
              {
                'id': 'R1',
                'name': 'Imaginary Shuttle Baku',
                'currency': 'USD',
                'b2cAdult': 100,
                'b2bAdult': 90,
                'standing': 'Current',
              },
            ],
          },
          '/admin/fx/rate': {
            'ok': true,
            'missing': true,
            'can': {'manage': mayAdd},
          },
        },
        (_) async {
          await openSection(t, _page);
          await t.tap(find.text('New Invoice'));
          await settle(t);
          await t.ensureVisible(k('invoice-add-from-rates'));
          await t.tap(k('invoice-add-from-rates'));
          await settle(t);
          await t.tap(k('rate-pick-R1').first);
          await settle(t);
          for (final box
              in find
                  .byWidgetPredicate(
                    (w) => w is TextField && '${w.key}'.contains("'rate-qty-"),
                  )
                  .evaluate()
                  .toList()) {
            await t.enterText(find.byKey(box.widget.key!), '1');
          }
          await settle(t);
          await t.tap(k('rate-qty-add'));
          await settle(t);
          expect(
            find.text('There is no USD rate for today. $words'),
            findsOneWidget,
          );
        },
      );
    });
  }

  group('Import & Posting', () {
    const sheet = 'Import & Posting';

    testWidgets('the Manager imports and allocates; Accounts posts', (t) async {
      // The server itself would let him post: it says canPost.
      final server = SheetServer(rows: [_sheetRow(agentId: 'AG7')]);
      await console(t, managerLogin, door: Workspace.admin, sheets: server, (
        _,
      ) async {
        await openSection(t, sheet);
        for (final gone in [
          'posting-post', 'posting-stuck-rows', //
        ]) {
          expect(k(gone), findsNothing, reason: gone);
        }
        expect(find.text('Accounts posts allocated rows.'), findsOneWidget);
        for (final stays in [
          'posting-template', 'posting-import', 'posting-agent', //
          'posting-allocate', 'posting-reject',
        ]) {
          expect(k(stays), findsOneWidget, reason: stays);
        }
        expect(find.text('1 ready for Accounts'), findsOneWidget);
        expect(find.textContaining('Next: post'), findsNothing);
        await t.tap(k('posting-view-more'));
        await settle(t);
        expect(k('posting-full-post'), findsNothing);
        expect(k('posting-full-costing'), findsNothing);
        expect(k('posting-full-allocate'), findsOneWidget);
      });
    });

    testWidgets('his Save keeps the account and posts nothing', (t) async {
      final server = SheetServer(rows: [_sheetRow()]);
      await console(t, managerLogin, door: Workspace.admin, sheets: server, (
        _,
      ) async {
        await openSection(t, sheet);
        await t.tap(k('posting-view-r1'));
        await settle(t);
        await t.tap(k('posting-entry-edit'));
        await settle(t);
        t.widget<SearchPickerField>(k('posting-entry-agent')).onChanged!('AG7');
        await settle(t);
        final save = k('posting-entry-save');
        expect(
          find.descendant(of: save, matching: find.text('Save changes')),
          findsOneWidget,
        );
        await t.tap(save);
        await settle(t);
        expect(server.asked, ['save r1', 'allocate r1 to AG7']);
        expect(
          find.text('Saved. Al Noor Travels is chosen; Accounts posts it.'),
          findsOneWidget,
        );
      });
    });

    /// A visa taken off its invoice: it came back by itself.
    PostingRow cameBack(String id, String name) => PostingRow.fromJson({
      'id': id,
      'service': 'visa',
      'fields': {'name': name, 'salePkr': 45000},
      'state': 'imported',
      'block': 'Agent not selected',
      'errors': const <Object>[],
      'reversals': [
        {
          'invoice': 'MF-INV-20261220-0004',
          'agentName': 'Madina Travel',
          'rows': 1,
          'totalPkr': 45000,
          'by': 'nida@example.test',
          'at': '2026-12-22T09:00:00.000Z',
          'reason':
              'Taken off invoice MF-INV-20261220-0004: back to '
              'Unposted',
        },
      ],
    });

    // Three sentences told the Manager that he posts: above the rows, in the
    // notice on rows that came back, and in its window, where "save" was to
    // post into the account at once. He chooses the account; Accounts posts.
    for (final (who, me, door, rows, words) in [
      (
        'the Manager, one row',
        managerLogin,
        Workspace.admin,
        [cameBack('r1', 'Bilal Aslam')],
        (
          'Tick rows, then allocate them.',
          'came back Unposted by itself. Choose its account again; Accounts '
              'posts it.',
          'choose the right account and save. Accounts posts it.',
        ),
      ),
      (
        'the Manager, two rows',
        managerLogin,
        Workspace.admin,
        [cameBack('r1', 'Bilal Aslam'), cameBack('r2', 'Hina Aslam')],
        (
          'Tick rows, then allocate them.',
          'came back Unposted by themselves. Choose their accounts again; '
              'Accounts posts them.',
          'choose the right account and save. Accounts posts it.',
        ),
      ),
      (
        'Accounts',
        accountsLogin,
        Workspace.finance,
        [cameBack('r1', 'Bilal Aslam')],
        (
          'Tick rows, then allocate or post them.',
          'came back Unposted by itself — ready to post to the right '
              'account.',
          'choose the right account and save — it posts into that account '
              'at once.',
        ),
      ),
    ]) {
      testWidgets('what the page says a save does: $who', (t) async {
        await console(t, me, door: door, sheets: SheetServer(rows: rows), (
          _,
        ) async {
          final posts = me == accountsLogin;
          await openSection(t, posts ? 'Posting Center' : sheet);
          if (posts) {
            await t.tap(k('posting-tab-bulk'));
            await settle(t);
          }
          final (step, notice, window) = words;
          expect(find.text(step), findsOneWidget);
          expect(
            find.descendant(
              of: k('posting-sync-alert'),
              matching: find.textContaining(notice),
            ),
            findsOneWidget,
          );
          await t.tap(k('posting-sync-alert-view'));
          await settle(t);
          expect(
            find.descendant(
              of: k('returned-dialog'),
              matching: find.textContaining(window),
            ),
            findsOneWidget,
          );
        });
      });
    }

    // Whether a posted sheet is paid, and which rows have no vendor yet, is
    // followed by Accounts, with the posting. How a row is paid stands on the
    // row, for everybody.
    for (final (who, me, door, stands) in [
      ('the Manager', managerLogin, Workspace.admin, false),
      ('Accounts', accountsLogin, Workspace.finance, true),
    ]) {
      testWidgets('Payment pending, Fully paid, Vendor not entered: $who', (
        t,
      ) async {
        final posted = PostingRow.fromJson({
          'id': 'r8',
          'service': 'visa',
          'fields': {'name': 'Bilal Aslam', 'salePkr': 45000},
          'state': 'imported',
          'agentId': 'AG7',
          'agentName': 'Al Noor Travels',
          'status': {
            'posting': 'Posted to Agent Account',
            'payment': 'Payment Pending',
          },
          'errors': const <Object>[],
          'posting': {'ref': 'P-1', 'invoice': 'MF-INV-20261222-0001'},
        });
        final server = _CountedSheets(rows: [posted, _sheetRow()]);
        await console(t, me, door: door, sheets: server, (_) async {
          await openSection(t, stands ? 'Posting Center' : sheet);
          if (stands) {
            await t.tap(k('posting-tab-bulk'));
            await settle(t);
          }
          for (final gone in [
            k('posting-view-pending'), k('posting-view-paid'), //
            find.text('Vendor not entered  1'),
          ]) {
            expect(gone, stands ? findsOneWidget : findsNothing);
          }
          for (final stays in [
            k('posting-view-unposted'), k('posting-view-allocated'), //
            k('posting-view-posted'), find.text('Agent missing  1'),
          ]) {
            expect(stays, findsOneWidget);
          }
          await t.tap(k('posting-view-posted'));
          await settle(t);
          expect(
            find.descendant(
              of: k('posting-row-r8'),
              matching: find.byWidgetPredicate(
                (w) => w is StatusChip && w.text == 'Payment Pending',
              ),
            ),
            findsOneWidget,
          );
        });
      });
    }

    testWidgets('Accounts posts from the Posting Center as before', (t) async {
      final server = SheetServer(rows: [_sheetRow(agentId: 'AG7')]);
      await console(t, accountsLogin, door: Workspace.finance, sheets: server, (
        _,
      ) async {
        await openSection(t, 'Posting Center');
        await t.tap(k('posting-tab-bulk'));
        await settle(t);
        expect(k('posting-post'), findsOneWidget);
        expect(k('posting-stuck-rows'), findsOneWidget);
        expect(find.text('Next: post 1 ready'), findsOneWidget);
      });
    });
  });
}
