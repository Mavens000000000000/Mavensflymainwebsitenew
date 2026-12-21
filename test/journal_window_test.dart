// New Voucher > Journal opens the journal screen in a window (22 Dec).
// What the two-field dialog before it did must still hold: it cannot be
// left while a post is on its way, one entry is never posted twice, the
// paper lies beside the ledger row, a rate that is not the daily one has
// a reason on record, and a login that may not approve is told so.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show showVoucherDialog;
import 'package:mavensfly/features/admin/admin_journal.dart';
import 'package:mavensfly/features/admin/admin_providers.dart'
    show AdminRepo, adminRepoProvider, finPermsProvider;

import 'support/held_ledger.dart';

const _accounts = [
  FinAccount(id: 'bank_one', name: 'Sample Bank', type: AccountType.asset,
      group: 'Cash & Bank', isCash: true),
  FinAccount(id: 'rent', name: 'Office Rent', type: AccountType.expense),
  FinAccount(id: 'clear_b', name: 'Journal Clearing',
      type: AccountType.equity, group: 'System'),
  FinAccount(id: 'clear_a', name: 'Journal Clearing',
      type: AccountType.equity, group: 'System'),
];
const _agent = Party(id: 'p1', name: 'Sample Agent', type: 'agent',
    code: 'AG-9001');

class _Repo extends AdminRepo {
  _Repo() : super(null);
}

class _Fx extends FxApi {
  _Fx(this.byDay);
  final Map<String, String> byDay;
  final kept = <String>[];
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async => FxStamp(
      currency: currency, rate: byDay[date] ?? '',
      missing: byDay[date] == null, canOverride: true);
  @override
  Future<FxStamp> apply(String currency,
      {String date = '', String rate = '', String reason = '',
      String document = ''}) async {
    kept.add('$date $rate "$reason"');
    return FxStamp(currency: currency, rate: rate);
  }
}

late HeldLedger led;

List<FinTxn> get _rows => [
      for (final e in led.col('finTxns'))
        FinTxn.fromMap(e.key.split('/').last, e.value),
    ];

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

final _window = find.byKey(const ValueKey('voucher-journal-dialog'));
final _cross = find.byKey(const ValueKey('voucher-journal-close'));
Finder get _narration => find
    .descendant(
        of: find.byKey(const ValueKey('journal-entry-header')),
        matching: find.byType(TextField))
    .first;

Future<void> _open(WidgetTester t,
    {Size size = const Size(1440, 1000),
    FinanceUser user = const FinanceUser(email: 'a@x.test', admin: true),
    List<FinAccount> accounts = _accounts,
    FxApi? fx}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      adminRepoProvider.overrideWithValue(_Repo()),
      finPermsProvider.overrideWithValue(user),
      finAccountsProvider.overrideWith((ref) => Stream.value(accounts)),
      partiesProvider.overrideWith((ref) => Stream.value(const [_agent])),
      fxApiProvider.overrideWithValue(fx ?? _Fx(const {})),
      fxCurrenciesProvider.overrideWith((ref) async => const <FxCurrency>[]),
    ],
    child: MaterialApp(
      theme: consoleTheme(ConsolePalette.light, AppTheme.console),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showVoucherDialog(context, VoucherType.journal),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await _settle(t);
  await t.tap(find.text('open'));
  await _settle(t);
}

Future<void> _line(WidgetTester t, int i, String name, String amount) async {
  final field = find.byKey(ValueKey('journal-account-field-$i'));
  await t.ensureVisible(field);
  await _settle(t);
  await t.enterText(field, name);
  await _settle(t);
  await t.tap(find.text(name).last);
  await _settle(t);
  final box = find.byKey(ValueKey('journal-amount-$i'));
  await t.ensureVisible(box);
  await t.enterText(
      find.descendant(
          of: box, matching: find.byType(EditableText), matchRoot: true),
      amount);
  await _settle(t);
}

Future<void> _fill(WidgetTester t, {String amount = '5000'}) async {
  await t.enterText(_narration, 'Sample adjustment');
  await _line(t, 0, 'Sample Agent', amount);
  await _line(t, 1, 'Sample Bank', amount);
}

Future<void> _post(WidgetTester t, {int presses = 1}) async {
  await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  for (var i = 0; i < presses; i++) {
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
  }
  await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await _settle(t);
  for (var i = 0; i < presses; i++) {
    if (find.text('Post this journal voucher?').evaluate().isEmpty) break;
    await t.tap(find.text('Post journal').last);
    await _settle(t);
  }
}

void main() {
  setUpAll(() async => led = await installHeldLedger());
  setUp(() => led.clear());

  for (final how in ['cross', 'back', 'esc', 'beside']) {
    testWidgets('$how during a post: the window waits and says posted',
        (t) async {
      await _open(t);
      await _fill(t);
      led.hold();
      await _post(t);
      switch (how) {
        case 'cross':
          await t.tap(_cross);
        case 'back':
          await t.binding.handlePopRoute();
        case 'esc':
          await t.sendKeyEvent(LogicalKeyboardKey.escape);
        case 'beside':
          await t.tapAt(const Offset(4, 4));
      }
      await _settle(t);
      expect(_window, findsOneWidget);
      led.release();
      await _settle(t);
      expect(find.textContaining(RegExp(r'^Journal JV-.* posted$')),
          findsOneWidget);
      expect(_rows, hasLength(2));
      await t.tap(find.byKey(const ValueKey('journal-done')));
      await _settle(t);
      expect(_window, findsNothing);
    });
  }

  testWidgets('typed lines: the cross asks; an empty form just closes',
      (t) async {
    await _open(t);
    await t.enterText(_narration, 'Sample adjustment');
    await _settle(t);
    await t.tap(_cross);
    await _settle(t);
    expect(find.text('Close without posting?'), findsOneWidget);
    await t.tap(find.text('Cancel').last);
    await _settle(t);
    expect(find.text('Sample adjustment'), findsOneWidget);
    await t.tap(_cross);
    await _settle(t);
    await t.tap(find.text('Close without posting'));
    await _settle(t);
    expect(_window, findsNothing);
    await t.tap(find.text('open'));
    await _settle(t);
    await t.tap(_cross);
    await _settle(t);
    expect(_window, findsNothing);
  });

  testWidgets('turning the phone keeps every line, also during a post',
      (t) async {
    await _open(t, size: const Size(390, 844));
    await _fill(t);
    t.view.physicalSize = const Size(844, 390);
    await _settle(t);
    expect(t.widget<TextField>(_narration).controller!.text,
        'Sample adjustment');
    led.hold();
    await _post(t);
    t.view.physicalSize = const Size(390, 844);
    await _settle(t);
    led.release();
    await _settle(t);
    expect(find.textContaining(' posted'), findsWidgets);
    expect(_rows, hasLength(2));
    expect(t.takeException(), isNull);
  });

  for (final size in const [
    Size(360, 740), Size(390, 844), Size(820, 1180), Size(1024, 768),
    Size(1440, 900),
  ]) {
    testWidgets('the cross never lies over a line at ${size.width.round()} px',
        (t) async {
      await _open(t, size: size);
      for (var i = 0; i < 4; i++) {
        final add = find.byKey(const ValueKey('journal-add-debit'));
        await t.ensureVisible(add);
        await _settle(t);
        await t.tap(add);
        await _settle(t);
      }
      final cross = t.getRect(_cross);
      final remove = find.byTooltip('Remove line').first;
      final view = Scrollable.of(t.element(remove)).position;
      view.jumpTo((view.pixels + t.getCenter(remove).dy - cross.center.dy)
          .clamp(0.0, view.maxScrollExtent));
      await _settle(t);
      final line = t.getRect(find.byKey(const ValueKey('journal-line-0')));
      final form = t.getRect(find.byType(JournalEntryScreen));
      expect(cross.overlaps(line.intersect(form)), isFalse);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('one clearing account for every journal; the next is today',
      (t) async {
    await _open(t);
    for (var i = 0; i < 3; i++) {
      await _fill(t, amount: '${1000 + i}');
      await _post(t);
      await t.tap(find.text('New journal voucher'));
      await _settle(t);
    }
    expect(led.col('finAccounts'), isEmpty,
        reason: 'the chart already has one');
    expect(_rows, hasLength(6));
    for (final r in _rows) {
      expect([r.debitAccountId, r.creditAccountId], contains('clear_a'));
    }
    expect(find.text(DateFormat('d MMM yyyy').format(DateTime.now())),
        findsOneWidget);
  });

  testWidgets('no clearing account yet: one, under a fixed id', (t) async {
    await _open(t, accounts: _accounts.take(2).toList());
    await _fill(t);
    await _post(t);
    expect(led.col('finAccounts').single.key, 'finAccounts/journal_clearing');
  });

  testWidgets('Ctrl+Enter twice in one moment is one entry', (t) async {
    await _open(t);
    await _fill(t);
    await _post(t, presses: 2);
    expect(_rows, hasLength(2));
    expect(partyBalance(_agent, _rows), 5000);
  });

  test('a number in the ledger is "posted" only for the same lines', () {
    FinTxn row(num amount, {String party = 'p1'}) => FinTxn(
        voucher: VoucherType.journal, date: DateTime(2026, 12, 21),
        debitAccountId: 'ar_agents', creditAccountId: 'clear_a',
        amountPkr: amount, partyId: party);
    expect(sameJournalRows([row(5000)], [row(5000)]), isTrue);
    expect(sameJournalRows([row(5000)], [row(7000)]), isFalse);
    expect(sameJournalRows([row(5000)], [row(5000, party: 'p2')]), isFalse);
    expect(sameJournalRows([row(5000)], [row(5000), row(5000)]), isFalse);
  });

  testWidgets('who may not approve is told before and after', (t) async {
    await _open(t, user: const FinanceUser(email: 'a@x.test', perms: {
      'view': true, 'post': true,
    }));
    expect(find.byKey(const ValueKey('journal-pending-note')), findsOneWidget);
    await _fill(t);
    await _post(t);
    expect(find.byKey(const ValueKey('journal-waits')), findsOneWidget);
    expect(_rows.every((r) => !r.approved), isTrue);
  });

  testWidgets('foreign: the rate of the date; another needs a reason kept '
      'on record', (t) async {
    String day(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, 1);
    final fx = _Fx({day(now): '75', day(first): '80'});
    await _open(t, fx: fx);
    String roe() => t
        .widget<TextField>(find.byKey(const ValueKey('journal-roe')))
        .controller!
        .text;
    await t.tap(find.byKey(const ValueKey('journal-currency')));
    await _settle(t);
    await t.tap(find.text('SAR').last);
    await _settle(t);
    await t.tap(find.byIcon(Icons.event));
    await _settle(t);
    await t.tap(find.text('1').last);
    await _settle(t);
    await t.tap(find.text('OK'));
    await _settle(t);
    expect(roe(), '80');
    await _fill(t, amount: '1000');
    await t.enterText(find.byKey(const ValueKey('journal-roe')), '79');
    await _settle(t);
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await _settle(t);
    expect(find.textContaining('not the daily rate of'), findsOneWidget);
    expect(_rows, isEmpty);
    await t.pump(const Duration(seconds: 5));
    await _settle(t);
    await t.enterText(
        find.byKey(const ValueKey('journal-roe-reason')), 'bank rate');
    await _settle(t);
    await _post(t);
    expect(fx.kept, ['${day(first)} 79 "bank rate"']);
    expect(_rows.map((r) => r.amountPkr), everyElement(79000));
  });
}
