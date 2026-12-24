// The owner, 23 Dec: "in the journal only agent accounts show; every account
// made in the whole console must show, expense, loss, sub-head". With nothing
// typed the box offered the first twelve of all accounts by name, and people
// came before the chart, so those twelve were agents; typing cut the list at
// thirty. Neither said so.
//
// The box of the real journal window, over a whole chart. Made-up names only.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show showVoucherDialog;

import 'support/accounts_desk.dart';

const laptop = Size(1366, 900);
const phone = Size(390, 844);

/// The keyboard of a phone, with the bar over it.
const keyboard = 336.0;

final box = key('journal-account-field-0');

/// The journal of New Voucher, which is the one of the Posting Center.
Future<void> openJournal(WidgetTester t, {Size size = laptop}) async {
  await openDesk(
    t,
    Builder(
      builder: (context) => TextButton(
        onPressed: () => showVoucherDialog(context, VoucherType.journal),
        child: const Text('open'),
      ),
    ),
    size: size,
  );
  await press(t, find.text('open'));
}

Future<void> openBox(WidgetTester t) async {
  await t.ensureVisible(box);
  await settle(t, 4);
  await t.tap(box);
  await settle(t);
}

/// The list the box has open, and what it scrolls in.
final list = key('account-list');
ScrollPosition scrollOf(WidgetTester t) => t
    .state<ScrollableState>(
      find.descendant(of: list, matching: find.byType(Scrollable)).first,
    )
    .position;

String? _nameOf(Element e) {
  final k = e.widget.key;
  if (k is! ValueKey<String>) return null;
  for (final mark in ['journal-option-', 'account-heading-']) {
    if (k.value.startsWith(mark)) return k.value;
  }
  return null;
}

/// Goes through the open list from its top to its end, and [look]s at what it
/// shows on the way.
Future<void> walk(
  WidgetTester t,
  void Function() look, {
  num step = 400,
}) async {
  final at = scrollOf(t)..jumpTo(0);
  await t.pump();
  while (true) {
    look();
    if (at.pixels >= at.maxScrollExtent) return;
    at.jumpTo((at.pixels + step).clamp(0, at.maxScrollExtent).toDouble());
    await t.pump();
  }
}

/// Every row of the list from the first to the last, in order: headings as
/// `account-heading-…`, accounts and people as `journal-option-…`.
Future<List<String>> allRows(WidgetTester t, {num step = 120}) async {
  final seen = <String>{};
  await walk(t, step: step, () {
    final here = <(double, String)>[
      for (final e
          in find
              .descendant(
                of: list,
                matching: find.byWidgetPredicate((w) => w.key is ValueKey),
              )
              .evaluate())
        if (_nameOf(e) case final name?)
          ((e.renderObject! as RenderBox).localToGlobal(Offset.zero).dy, name),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    seen.addAll([for (final (_, name) in here) name]);
  });
  return [...seen];
}

String headingWords(WidgetTester t, String id) => [
  for (final e
      in find
          .descendant(
            of: key('account-heading-$id'),
            matching: find.byType(Text),
          )
          .evaluate())
    (e.widget as Text).data ?? '',
].join(' ');

Future<void> reveal(WidgetTester t, String rowKey) async {
  await t.scrollUntilVisible(
    key(rowKey),
    160,
    scrollable: find
        .descendant(of: list, matching: find.byType(Scrollable))
        .first,
  );
  await settle(t, 2);
}

void main() {
  setUpAll(installDesk);
  setUp(seedDesk);

  testWidgets('nothing typed: every account of the console stands in the box, '
      'under its heading, in the order it is looked for', (t) async {
    await openJournal(t);
    await openBox(t);
    // The two that a journal is most often about, at once and unscrolled.
    expect(
      find.text('Bank Account'),
      findsOneWidget,
      reason: 'only agents show until something is typed',
    );
    expect(find.text('Cost of Sales — Umrah'), findsOneWidget);

    final rows = await allRows(t);
    expect(
      [
        for (final r in rows)
          if (r.startsWith('account-heading-'))
            r.substring('account-heading-'.length),
      ],
      [
        'cash', 'expenses', 'income', 'results', 'assets', 'liabilities', //
        'equity', 'agents', 'customers', 'vendors',
      ],
    );
    final options = [
      for (final r in rows)
        if (r.startsWith('journal-option-'))
          r.substring('journal-option-'.length),
    ];
    expect(options.toSet(), {
      ...deskChart().keys,
      for (final p in deskParties()) p.id,
    }, reason: 'every account of the chart and every person');
    expect(options, hasLength(options.toSet().length));

    // What stands under which heading.
    List<String> under(String heading) {
      final from = rows.indexOf('account-heading-$heading') + 1;
      final to = rows.indexWhere((r) => r.startsWith('account-heading-'), from);
      return [
        for (final r in rows.sublist(from, to < 0 ? rows.length : to))
          r.substring('journal-option-'.length),
      ];
    }

    expect(under('cash'), ['cash', 'bank', 'cb_meezan', 'cb_old']);
    expect(under('results').toSet(), {'fx_loss', 'fx_gain', 'loss_cancelled'});
    expect(under('expenses'), contains('utilities'));
    expect(under('expenses'), isNot(contains('loss_cancelled')));
    expect(under('income'), contains('sales_umrah'));
    expect(under('assets'), containsAll(['ar', 'office_equipment']));
    expect(under('liabilities'), containsAll(['ap', 'taxes_payable']));
    expect(under('equity').last, 'journal_clearing');
    // People stand behind the sub-head they are filed under.
    expect(under('agents').first, 'ar_agents');
    expect(under('agents'), hasLength(1 + 16));
    expect(under('customers'), [
      'ar_customers', 'CU2', 'CU1', 'ar_corporate', 'CU3', //
    ]);
    expect(under('vendors'), ['ap_vendors', 'VN1', 'VN2']);
  });

  testWidgets('each heading says how many it has, and what is switched off is '
      'grey, with the way to switch it on', (t) async {
    await openJournal(t);
    await openBox(t);
    expect(headingWords(t, 'cash'), 'BANK & CASH 3 · 1 switched off');
    await reveal(t, 'account-heading-agents');
    expect(headingWords(t, 'agents'), 'TRAVEL AGENTS 15 · 1 switched off');
    await reveal(t, 'journal-option-AG99');
    final off = key('journal-option-AG99');
    expect(
      find.descendant(
        of: off,
        matching: find.text('Switched off. Switch it on under Travel Agents.'),
      ),
      findsOneWidget,
    );
    await t.tap(off, warnIfMissed: false);
    await settle(t, 4);
    expect(list, findsOneWidget, reason: 'nothing was chosen');
    expect(t.widget<TextField>(box).controller!.text, isEmpty);

    scrollOf(t).jumpTo(0);
    await t.pump();
    await reveal(t, 'journal-option-cb_old');
    expect(
      find.descendant(
        of: key('journal-option-cb_old'),
        matching: find.text('Switched off. Switch it on in Chart of Accounts.'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('typing narrows it over everything, and nothing is cut', (
    t,
  ) async {
    for (var i = 1; i <= 45; i++) {
      final n = '$i'.padLeft(2, '0');
      desk.docs['parties/ZZ$n'] = Party(
        name: 'Cut Test $n',
        type: 'agent',
        code: 'AG-9$n',
        phone: '0300-00009$n',
      ).toMap();
    }
    await openJournal(t);
    await openBox(t);
    await t.enterText(box, 'cut test');
    await settle(t, 4);
    final rows = await allRows(t);
    expect(
      rows.where((r) => r.startsWith('journal-option-ZZ')),
      hasLength(45),
      reason: 'it was cut at thirty, unsaid',
    );
    // By a word of the account, by the kind, by code and by phone.
    for (final (typed, option) in [
      ('loss cancelled', 'loss_cancelled'),
      ('meezan', 'cb_meezan'),
      ('expense marketing', 'marketing'),
      ('AG-0001', 'AG1'),
      ('0000201', 'CU1'),
    ]) {
      await t.enterText(box, typed);
      await settle(t, 4);
      expect(key('journal-option-$option'), findsOneWidget, reason: typed);
    }
    // Nothing found is said, not shown as no list at all.
    await t.enterText(box, 'zzz nobody');
    await settle(t, 4);
    expect(find.text('Nothing matches "zzz nobody".'), findsOneWidget);
  });

  testWidgets('a sub-head that holds accounts opens them; an entry on the bare '
      'one would be on nobody\'s statement', (t) async {
    await openJournal(t);
    await openBox(t);
    await t.enterText(box, 'Payable - Vendors');
    await settle(t, 4);
    await t.tap(key('journal-option-$kVendorsSubHeadId'));
    await settle(t);
    // Still choosing: its accounts, and no other.
    expect(list, findsOneWidget);
    expect(
      {
        for (final r in await allRows(t))
          if (r.startsWith('journal-option-'))
            r.substring('journal-option-'.length),
      },
      {kVendorsSubHeadId, 'VN1', 'VN2'},
    );
    expect(find.text('An account on every line'), findsOneWidget);
    // More typed behind it narrows inside it.
    final now = t.widget<TextField>(box).controller!.text;
    await t.enterText(box, '${now}sky');
    await settle(t, 4);
    expect(key('journal-option-VN1'), findsNothing);
    await t.tap(key('journal-option-VN2'));
    await settle(t);
    expect(list, findsNothing);
    expect(t.widget<TextField>(box).controller!.text, 'Sky Consolidators');

    // The head over it is no account of an entry either.
    await t.tap(find.byTooltip('Clear').first);
    await settle(t);
    await openBox(t);
    await reveal(t, 'journal-option-$kAccountsPayableId');
    await t.tap(key('journal-option-$kAccountsPayableId'));
    await settle(t);
    expect(list, findsOneWidget);
    expect(key('journal-option-VN1'), findsOneWidget);
  });

  testWidgets('the big card behind the magnifier has the same list and jumps '
      'to a heading', (t) async {
    await openJournal(t);
    await press(t, key('journal-browse-0'));
    expect(key('picker-search'), findsOneWidget);
    expect(find.text('Bank Account'), findsOneWidget);
    expect(key('account-heading-cash'), findsOneWidget);
    // A sub-head of people shows them here too.
    await t.enterText(key('picker-search'), 'Payable - Vendors');
    await settle(t, 4);
    await t.tap(key('picker-option-$kVendorsSubHeadId'));
    await settle(t);
    expect(key('picker-option-VN2'), findsOneWidget);
    expect(key('picker-option-AG1'), findsNothing);
    await t.enterText(key('picker-search'), '');
    await settle(t, 4);
    await t.tap(key('picker-heading-results'));
    await settle(t);
    expect(key('picker-option-loss_cancelled'), findsOneWidget);
    expect(find.text('Bank Account'), findsNothing);
    await t.tap(key('picker-option-loss_cancelled'));
    await settle(t);
    expect(key('picker-search'), findsNothing);
    expect(
      t.widget<TextField>(box).controller!.text,
      'Loss on Cancelled Tickets',
    );
  });

  testWidgets('from the keyboard: down marks an account, Enter takes it, Esc '
      'closes the list; with nothing marked Enter takes none', (t) async {
    await openJournal(t);
    await openBox(t);
    Future<void> hit(LogicalKeyboardKey k) async {
      await t.sendKeyEvent(k);
      await settle(t, 2);
    }

    await t.enterText(box, 'loss');
    await settle(t, 4);
    // Losses first, then the accounts that only carry the word.
    await hit(LogicalKeyboardKey.arrowDown);
    await hit(LogicalKeyboardKey.arrowUp);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    expect(list, findsNothing);
    expect(t.widget<TextField>(box).controller!.text, 'Exchange Loss');

    // Opened again, the whole list shows, to choose another.
    await openBox(t);
    expect(find.text('Bank Account'), findsOneWidget);
    await hit(LogicalKeyboardKey.escape);
    expect(list, findsNothing);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    expect(t.widget<TextField>(box).controller!.text, 'Exchange Loss');
  });

  // The amount of line 1, where typing goes on. With the focus on nothing it
  // was fourteen presses of Tab away (review POST-6).
  bool inAmount(WidgetTester t, int line) => find
      .descendant(
        of: key('journal-amount-$line'),
        matching: find.byElementPredicate(
          (e) => e == FocusManager.instance.primaryFocus?.context,
        ),
      )
      .evaluate()
      .isNotEmpty;

  testWidgets('an account chosen, by Enter or by a click: typing goes on in '
      'the amount of its line', (t) async {
    await openJournal(t);
    await openBox(t);
    await t.enterText(box, 'loss on');
    await settle(t, 4);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t, 4);
    expect(
      t.widget<TextField>(box).controller!.text,
      'Loss on Cancelled Tickets',
    );
    expect(list, findsNothing);
    expect(inAmount(t, 0), isTrue);

    final second = key('journal-account-field-1');
    await t.ensureVisible(second);
    await t.tap(second);
    await settle(t);
    await t.enterText(second, 'Al Noor');
    await settle(t, 4);
    await t.tap(key('journal-option-AG1'));
    await settle(t, 4);
    expect(t.widget<TextField>(second).controller!.text, 'Al Noor Travels');
    expect(inAmount(t, 1), isTrue);
  });

  testWidgets('left with Tab: the whole name of one account is that account, '
      'a name that two have is neither of them', (t) async {
    desk.docs['parties/TWIN'] = const Party(
      name: 'Al Noor Travels',
      type: 'vendor',
      code: 'VN-7777',
      phone: '0333-7777777',
    ).toMap();
    await openJournal(t);
    String helper(Finder box) =>
        t.widget<TextField>(box).decoration!.helperText!;
    final none = helper(box);
    Future<void> leave(Finder box, String typed) async {
      await t.ensureVisible(box);
      await t.tap(box);
      await settle(t, 4);
      await t.enterText(box, typed);
      await settle(t, 4);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await settle(t, 4);
      expect(list, findsNothing);
    }

    await leave(box, 'office rent ');
    expect(t.widget<TextField>(box).controller!.text, 'Office Rent');
    expect(helper(box), isNot(none), reason: 'no account stood on the line');
    await leave(key('journal-account-field-1'), 'Al Noor Travels');
    expect(helper(key('journal-account-field-1')), none);
    await leave(key('journal-account-field-1'), 'Office Re');
    expect(helper(key('journal-account-field-1')), none);
  });

  // The live books have some 120 accounts and 900 people. A list that is cut
  // without a word was the owner's complaint; it may not come back unseen.
  testWidgets('at the size of the live books: scrolled to its end the box has '
      'shown every one of them', (t) async {
    const kinds = ['agent', 'customer', 'vendor'];
    for (var i = desk.col('parties').length; i < 900; i++) {
      final n = '$i'.padLeft(4, '0');
      desk.docs['parties/P$n'] = Party(
        name: 'Person Test $n',
        type: kinds[i % 3],
        code: 'PT-$n',
        phone: '0321-100$n',
      ).toMap();
    }
    const types = [
      AccountType.expense,
      AccountType.income,
      AccountType.asset,
      AccountType.liability,
    ];
    for (var i = desk.col('finAccounts').length; i < 120; i++) {
      desk.docs['finAccounts/x$i'] = FinAccount(
        name: 'Test Head No $i',
        type: types[i % 4],
        group: 'Group ${i % 7}',
        order: 100 + i,
      ).toMap();
    }
    await openJournal(t);
    await openBox(t);
    const option = 'journal-option-';
    final seen = {
      for (final row in await allRows(t, step: 400))
        if (row.startsWith(option)) row.substring(option.length),
    };
    expect(seen, {
      for (final a in deskAccounts()) a.id,
      for (final p in deskPeople()) p.id,
    });
    expect(seen, hasLength(120 + 900));
    // And typed, all that are meant.
    await t.enterText(box, 'person test');
    await settle(t, 4);
    final people = deskPeople().where((p) => p.name.startsWith('Person'));
    final counted = <String, int>{};
    await walk(t, () {
      for (final h in ['agents', 'customers', 'vendors']) {
        if (key('account-heading-$h').evaluate().isNotEmpty) {
          counted[h] = int.parse(headingWords(t, h).split(' ').last);
        }
      }
    });
    expect(counted.values.reduce((a, b) => a + b), people.length);
  });

  for (final (line, least) in [(0, 240.0), (1, 150.0)]) {
    testWidgets('on a phone with the keyboard open, line ${line + 1}: the list '
        'stands above it, down to the last account', (t) async {
      await openJournal(t, size: phone);
      final box = key('journal-account-field-$line');
      await t.ensureVisible(box);
      await settle(t, 4);
      await t.tap(box);
      await t.pump();
      t.view.viewInsets = const FakeViewPadding(bottom: keyboard);
      addTearDown(t.view.resetViewInsets);
      await settle(t);
      final room = Rect.fromLTWH(0, 0, phone.width, phone.height - keyboard);
      final at = t.getRect(list);
      expect(at.bottom, lessThanOrEqualTo(room.bottom), reason: 'list at $at');
      expect(at.top, greaterThanOrEqualTo(0));
      expect(at.overlaps(t.getRect(box)), isFalse, reason: 'it hides the box');
      expect(at.height, greaterThanOrEqualTo(least), reason: 'list at $at');
      expect(at.right, lessThanOrEqualTo(room.right));
      expect(find.text('Bank Account'), findsOneWidget);
      // To its end, as a thumb does it.
      final inList = scrollOf(t);
      inList.jumpTo(inList.maxScrollExtent);
      await settle(t, 2);
      final last = t.getRect(key('journal-option-VN2'));
      expect(last.bottom, lessThanOrEqualTo(room.bottom));
      await t.tap(key('journal-option-VN2'));
      await settle(t);
      expect(t.widget<TextField>(box).controller!.text, 'Sky Consolidators');
      expect(t.testTextInput.isVisible, isFalse, reason: 'the keyboard closes');
      expect(t.takeException(), isNull);
    });
  }

  testWidgets(
    'the customer of a voucher too: the whole list, also with nothing '
    'typed',
    (t) async {
      await openDesk(
        t,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showVoucherDialog(context, VoucherType.receipt),
            child: const Text('open'),
          ),
        ),
      );
      await press(t, find.text('open'));
      final who = find.widgetWithText(TextField, 'Customer *');
      await t.tap(who);
      await settle(t);
      // Eighteen are switched on; the first twelve were shown.
      final last = find.widgetWithText(ListTile, 'Zara Test');
      await t.scrollUntilVisible(
        last,
        120,
        scrollable: find
            .ancestor(
              of: find.byType(ListTile).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await t.tap(last);
      await settle(t);
      expect(t.widget<TextField>(who).controller!.text, 'Zara Test');
    },
  );
}
