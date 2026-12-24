// New Voucher > Journal opens the journal screen in a window (22 Dec).
// What the two-field dialog before it did must still hold: it cannot be
// left while a post is on its way, one entry is never posted twice, the
// paper lies beside the ledger row, a rate that is not the daily one has
// a reason on record, and a login that may not approve is told so.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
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
  // First by id, but switched off: never used while another one is on.
  FinAccount(id: 'clear_0', name: 'Journal Clearing',
      type: AccountType.equity, group: 'System', enabled: false),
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

  /// A day whose rate is still on its way.
  final slow = <String, Completer<void>>{};

  /// What the server answers to a rate typed by hand when it says no.
  String? refuses;
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async {
    await slow[date]?.future;
    return FxStamp(
        currency: currency, rate: byDay[date] ?? '',
        missing: byDay[date] == null, canOverride: true);
  }

  @override
  Future<FxStamp> apply(String currency,
      {String date = '', String rate = '', String reason = '',
      String document = ''}) async {
    if (refuses != null) throw FxFailure(refuses!);
    kept.add('$document $date $rate "$reason"');
    return FxStamp(currency: currency, rate: rate);
  }
}

/// The paper the file window hands over.
class _Slip extends FileSelectorPlatform {
  @override
  Future<XFile?> openFile({List<XTypeGroup>? acceptedTypeGroups,
          String? initialDirectory, String? confirmButtonText}) async =>
      XFile.fromData(Uint8List(3000), name: 'slip.pdf', path: 'slip.pdf');
}

late HeldLedger led;

String _iso(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
final _now = DateTime.now();

/// Two days of this month that are not today, whatever today is.
final _others = [
  for (var d = 1; d <= 3; d++)
    if (d != _now.day) DateTime(_now.year, _now.month, d),
].take(2).toList();

/// The numbers come from the test: with real ones two journals of the same
/// second drew the same last digit about one run in twelve.
var _drawn = 0;
String _number(DateTime on) =>
    'JV-${DateFormat('yyMMdd').format(on)}-${100000 + _drawn++}';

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
final _question = find.text('Post this journal voucher?');
final _posted = find.textContaining(RegExp(r'^Journal JV-.* posted$'));
final _roe = find.byKey(const ValueKey('journal-roe'));
String _rate(WidgetTester t) => t.widget<TextField>(_roe).controller!.text;

/// Inside one of two forms on the page; everywhere when [form] is null.
Finder _in(Finder? form, Finder f) =>
    form == null ? f : find.descendant(of: form, matching: f);
Finder get _narration => _narrationOf(null);
Finder _narrationOf(Finder? form) => find
    .descendant(
        of: _in(form, find.byKey(const ValueKey('journal-entry-header'))),
        matching: find.byType(TextField))
    .first;

/// The journal in its window, or [page] itself.
Future<void> _open(WidgetTester t,
    {Size size = const Size(1440, 1000),
    FinanceUser user = const FinanceUser(email: 'a@x.test', admin: true),
    List<FinAccount> accounts = _accounts,
    String Function(DateTime) number = _number,
    Widget? page,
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
      journalNumberProvider.overrideWithValue(number),
      fxApiProvider.overrideWithValue(fx ?? _Fx(const {})),
      fxCurrenciesProvider.overrideWith((ref) async => const <FxCurrency>[]),
    ],
    child: MaterialApp(
      theme: consoleTheme(ConsolePalette.light, AppTheme.console),
      home: Scaffold(
        body: page ??
            Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    showVoucherDialog(context, VoucherType.journal),
                child: const Text('open'),
              ),
            ),
      ),
    ),
  ));
  await _settle(t);
  if (page != null) return;
  await t.tap(find.text('open'));
  await _settle(t);
}

Finder _amount(int i, [Finder? form]) => find.descendant(
    of: _in(form, find.byKey(ValueKey('journal-amount-$i'))),
    matching: find.byType(EditableText),
    matchRoot: true);

Future<void> _line(WidgetTester t, int i, String name, String amount,
    [Finder? form]) async {
  final field = _in(form, find.byKey(ValueKey('journal-account-field-$i')));
  await t.ensureVisible(field);
  await _settle(t);
  await t.enterText(field, name);
  await _settle(t);
  await t.tap(find.text(name).last);
  await _settle(t);
  await t.ensureVisible(_amount(i, form));
  await t.enterText(_amount(i, form), amount);
  await _settle(t);
}

Future<void> _fill(WidgetTester t,
    {String amount = '5000', Finder? form}) async {
  await t.enterText(_narrationOf(form), 'Sample adjustment');
  await _line(t, 0, 'Sample Agent', amount, form);
  await _line(t, 1, 'Sample Bank', amount, form);
}

Future<void> _ctrlEnter(WidgetTester t, {int presses = 1}) async {
  await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  for (var i = 0; i < presses; i++) {
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
  }
  await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await _settle(t);
}

Future<void> _yes(WidgetTester t) async {
  await t.tap(find.text('Post journal').last);
  await _settle(t);
}

Future<void> _post(WidgetTester t, {int presses = 1}) async {
  await _ctrlEnter(t, presses: presses);
  for (var i = 0; i < presses; i++) {
    if (_question.evaluate().isEmpty) break;
    await _yes(t);
  }
}

Future<void> _currency(WidgetTester t, String code) async {
  await t.tap(find.byKey(const ValueKey('journal-currency')));
  await _settle(t);
  await t.tap(find.text(code).last);
  await _settle(t);
}

Future<void> _date(WidgetTester t, DateTime day) async {
  await t.tap(find.byIcon(Icons.event));
  await _settle(t);
  await t.tap(find.text('${day.day}').last);
  await _settle(t);
  await t.tap(find.text('OK'));
  await _settle(t);
}

/// Types a rate of one's own, and why.
Future<void> _ownRate(WidgetTester t, String rate, String reason) async {
  await t.enterText(_roe, rate);
  await _settle(t);
  await t.enterText(find.byKey(const ValueKey('journal-roe-reason')), reason);
  await _settle(t);
}

/// A message at the bottom goes away by itself.
Future<void> _snackGone(WidgetTester t) async {
  await t.pump(const Duration(seconds: 5));
  await _settle(t);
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
      expect(_posted, findsOneWidget);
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
    // The box of an account goes to the top of a phone when it is opened, so
    // the head of the form is above the screen now.
    t
        .state<ScrollableState>(find
            .descendant(
                of: find.byType(JournalEntryScreen),
                matching: find.byType(Scrollable))
            .first)
        .position
        .jumpTo(0);
    await _settle(t);
    expect(t.widget<TextField>(_narration).controller!.text,
        'Sample adjustment');
    // The keys go to the box one is in.
    await t.tap(_narration);
    await _settle(t);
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
    Size(1440, 900), Size(844, 390), Size(667, 375),
  ]) {
    testWidgets('the cross never lies over a line at ${size.width.round()} x '
        '${size.height.round()} px', (t) async {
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
      // The last one is dated back, which the next one must not keep.
      if (i == 2) await _date(t, _others.first);
      await _post(t);
      await t.tap(find.byKey(const ValueKey('journal-add-another')));
      await _settle(t);
    }
    expect(led.col('finAccounts'), isEmpty,
        reason: 'the chart already has one');
    expect(_rows, hasLength(6));
    for (final r in _rows) {
      expect([r.debitAccountId, r.creditAccountId], contains('clear_a'),
          reason: 'the first by id that is switched on');
    }
    expect(_iso(_rows.last.date), _iso(_others.first));
    expect(find.text(DateFormat('d MMM yyyy').format(DateTime.now())),
        findsOneWidget);
  });

  testWidgets('no clearing account yet: one, under a fixed id', (t) async {
    await _open(t, accounts: _accounts.take(2).toList());
    await _fill(t);
    await _post(t);
    expect(led.col('finAccounts').single.key, 'finAccounts/journal_clearing');
  });

  testWidgets('Ctrl+Enter posts the form of this moment, and twice in one '
      'moment is one entry', (t) async {
    await _open(t);
    await _fill(t);
    // Typed, and pressed before the screen was drawn again.
    await t.enterText(_amount(1), '50000');
    await _ctrlEnter(t);
    expect(_question, findsNothing);
    expect(find.text('OUT BY PKR 45,000'), findsOneWidget);
    await t.enterText(_amount(1), '5000');
    await _settle(t);
    await _post(t, presses: 2);
    expect(_rows, hasLength(2));
    expect(partyBalance(_agent, _rows), 5000);
  });

  test('a number in the ledger is "posted" only for the same lines', () {
    FinTxn row(num amount, {String party = 'p1', int day = 21}) => FinTxn(
        voucher: VoucherType.journal, date: DateTime(2026, 12, day),
        debitAccountId: 'ar_agents', creditAccountId: 'clear_a',
        amountPkr: amount, partyId: party);
    expect(sameJournalRows([row(5000)], [row(5000)]), isTrue);
    expect(sameJournalRows([row(5000)], [row(7000)]), isFalse);
    expect(sameJournalRows([row(5000)], [row(5000, party: 'p2')]), isFalse);
    expect(sameJournalRows([row(5000)], [row(5000, day: 1)]), isFalse);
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
      'on record with the number', (t) async {
    final day = _others.first;
    final fx = _Fx({_iso(_now): '75', _iso(day): '80'});
    await _open(t, fx: fx);
    await _currency(t, 'SAR');
    expect(_rate(t), '75');
    await _date(t, day);
    expect(_rate(t), '80');
    await _fill(t, amount: '1000');
    await t.enterText(_roe, '79');
    await _settle(t);
    await _ctrlEnter(t);
    expect(find.textContaining('not the daily rate of'), findsOneWidget);
    expect(_rows, isEmpty);
    await _snackGone(t);
    await _ownRate(t, '79', 'bank rate');
    await _post(t);
    expect(fx.kept, ['${_rows.first.refNo} ${_iso(day)} 79 "bank rate"']);
    expect(_rows.map((r) => r.amountPkr), everyElement(79000));
  });

  testWidgets('dated back while the rate is on its way: no old rate, no Post, '
      'and what the question says is posted', (t) async {
    final [a, b] = _others;
    final fx = _Fx({_iso(_now): '75', _iso(a): '80', _iso(b): '81'});
    await _open(t, fx: fx);
    await _currency(t, 'SAR');
    await _fill(t, amount: '1000');
    expect(find.text('BALANCED'), findsOneWidget);
    fx.slow[_iso(a)] = Completer<void>();
    await _date(t, a);
    expect(_rate(t), isEmpty, reason: 'today\'s rate is gone at once');
    expect(find.textContaining('Daily rate of'), findsNothing);
    expect(find.text('LOADING THE RATE'), findsOneWidget);
    await _ctrlEnter(t);
    expect(_question, findsNothing);
    // Another day after all; the answer for the first comes later.
    await _date(t, b);
    expect(_rate(t), '81');
    fx.slow[_iso(a)]!.complete();
    await _settle(t);
    expect(_rate(t), '81');
    await _ctrlEnter(t);
    expect(find.textContaining('SAR 1,000 balanced = PKR 81,000 at 81 per'),
        findsOneWidget);
    // Whatever changes behind the question now.
    t.widget<TextField>(_roe).controller!.text = '99';
    await _yes(t);
    expect(_rows, hasLength(2));
    for (final r in _rows) {
      expect((_iso(r.date), r.fxRate, r.amountPkr), (_iso(b), 81, 81000));
    }
  });

  testWidgets('a rate typed by hand stays when the date changes, and waits '
      'for the daily rate as well', (t) async {
    final day = _others.first;
    final fx = _Fx({_iso(_now): '75', _iso(day): '80'});
    await _open(t, fx: fx);
    await _currency(t, 'SAR');
    await _fill(t, amount: '1000');
    await _ownRate(t, '74', 'bank rate');
    fx.slow[_iso(day)] = Completer<void>();
    await _date(t, day);
    expect(_rate(t), '74');
    await _ctrlEnter(t);
    expect(_question, findsNothing);
    fx.slow[_iso(day)]!.complete();
    await _settle(t);
    led.hold();
    await _post(t);
    // The date is changed while the entry is on its way. The entry keeps
    // its own, and the rate that comes after "Add another voucher" is not
    // for the new form.
    fx.slow[_iso(_others.last)] = Completer<void>();
    await _date(t, _others.last);
    led.release();
    await _settle(t);
    expect(fx.kept.single, contains('${_iso(day)} 74 "bank rate"'));
    expect([for (final r in _rows) _iso(r.date)], [_iso(day), _iso(day)]);
    await t.tap(find.byKey(const ValueKey('journal-add-another')));
    await _settle(t);
    await _fill(t);
    await _ctrlEnter(t);
    expect(_question, findsOneWidget, reason: 'rupees wait for no rate');
    fx.slow[_iso(_others.last)]!.complete();
    await _settle(t);
  });

  testWidgets('no rate for the day: the window points at the rate',
      (t) async {
    final fx = _Fx({_iso(_now): '75'});
    await _open(t, fx: fx);
    await _currency(t, 'SAR');
    await _fill(t, amount: '1000');
    await _date(t, _others.first);
    final open = find.descendant(
        of: find.byKey(const ValueKey('journal-entry-check')),
        matching: find.byIcon(Icons.radio_button_unchecked));
    expect(_rate(t), isEmpty);
    expect(find.text('ENTER THE RATE'), findsOneWidget);
    expect(find.textContaining('No daily rate for'), findsOneWidget);
    expect(open, findsOneWidget, reason: 'the tick "Rate entered"');
    await t.enterText(_roe, '75,5');
    await _settle(t);
    expect(find.textContaining('full stop for the decimals'), findsOneWidget);
    expect(find.text('ENTER THE RATE'), findsOneWidget);
    await t.enterText(_roe, '75.5');
    await _settle(t);
    expect(find.text('BALANCED'), findsOneWidget);
    expect(open, findsNothing);
    // Each line says riyals as riyals, and what it comes to in the books.
    expect(find.text('Will be saved as SAR 1,000'), findsNWidgets(2));
    expect(find.text('In rupees: PKR 75,500'), findsNWidgets(2));
  });

  testWidgets('a rate the server refuses posts nothing', (t) async {
    final fx = _Fx({_iso(_now): '75'})..refuses = 'Your login may not.';
    await _open(t, fx: fx);
    await _currency(t, 'SAR');
    await _fill(t, amount: '1000');
    await _ownRate(t, '74', 'bank rate');
    await _post(t);
    expect(find.text('Nothing was posted. Your login may not.'),
        findsOneWidget);
    expect(_posted, findsNothing);
    expect(_rows, isEmpty);
  });

  testWidgets('the paper lies beside the first row, on no row itself',
      (t) async {
    FileSelectorPlatform.instance = _Slip();
    await _open(t);
    await _fill(t);
    await t.ensureVisible(find.byIcon(Icons.attach_file));
    await _settle(t);
    await t.runAsync(() async {
      await t.tap(find.byIcon(Icons.attach_file));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await _settle(t);
    expect(find.text('Attached: slip.pdf'), findsOneWidget);
    await _post(t);
    final papers = [
      for (final k in led.docs.keys)
        if (k.contains('/blob/')) k,
    ];
    expect(papers, ['finTxns/${_rows.first.id}/blob/main']);
    expect('${led.docs[papers.single]!['data']}',
        startsWith('data:application/pdf;base64,AAAA'));
    expect(_rows.map((r) => r.attachmentData), everyElement(isNull));
    expect(_rows.map((r) => r.attachmentName), ['slip.pdf', '']);
  });

  testWidgets('a number another entry has: nothing is posted, the next press '
      'gets its own', (t) async {
    final numbers = ['JV-1', 'JV-1', 'JV-2'].iterator;
    await _open(t, number: (_) => (numbers..moveNext()).current);
    await _fill(t);
    await _post(t);
    await t.tap(find.byKey(const ValueKey('journal-add-another')));
    await _settle(t);
    // The very same lines, so only the row itself tells the two apart.
    await _fill(t);
    await _post(t);
    expect(find.textContaining('JV-1 is already in the ledger'),
        findsOneWidget);
    expect(_posted, findsNothing);
    expect(_rows, hasLength(2));
    await _snackGone(t);
    await _post(t);
    expect(find.text('Journal JV-2 posted'), findsOneWidget);
    expect([for (final r in _rows) r.refNo], ['JV-1', 'JV-1', 'JV-2', 'JV-2']);
  });

  testWidgets('two people, one number, the same moment: both entries stay',
      (t) async {
    final [one, two] = [
      find.byKey(const ValueKey('one')),
      find.byKey(const ValueKey('two')),
    ];
    await _open(t,
        size: const Size(2400, 1000),
        number: (_) => 'JV-7',
        page: const Row(children: [
          Expanded(child: JournalEntryScreen(key: ValueKey('one'))),
          Expanded(child: JournalEntryScreen(key: ValueKey('two'))),
        ]));
    await _fill(t, amount: '9000', form: one);
    await _fill(t, amount: '700', form: two);
    led
      ..ownWritesSeen = false
      ..hold();
    for (final form in [one, two]) {
      await t.tap(_in(form, find.text('Post journal')));
      await _settle(t);
      await _yes(t);
    }
    // Both have looked, and neither has seen the other.
    expect(_rows, isEmpty);
    led.release();
    await _settle(t);
    expect(_posted, findsNWidgets(2));
    expect(_rows.map((r) => r.amountPkr),
        unorderedEquals([9000, 9000, 700, 700]));
  });

  testWidgets('refused by the database: two presses are one question, and '
      'nothing is called posted', (t) async {
    await _open(t);
    await _fill(t);
    led
      ..refuse = HeldLedger.denied
      ..hold();
    await _ctrlEnter(t, presses: 2);
    expect(_question, findsOneWidget);
    await _yes(t);
    expect(_question, findsNothing);
    expect(_posted, findsNothing);
    led.release();
    await _settle(t);
    // Both reasons: the database does not say which it was.
    expect(
        find.textContaining(RegExp(r'^Nothing was posted\. Either \w+ \d{4} is '
            'closed for new entries, or your login may not post')),
        findsOneWidget);
    expect(_posted, findsNothing);
    expect(_rows, isEmpty);
  });

  testWidgets('the answer is lost: it says so, and the next press finds the '
      'entry instead of posting it again', (t) async {
    final fx = _Fx({_iso(_now): '75'});
    await _open(t, fx: fx);
    await _currency(t, 'SAR');
    await _fill(t, amount: '1000');
    await _ownRate(t, '74', 'bank rate');
    led.loseAnswer = Exception('connection lost');
    await _post(t);
    expect(find.textContaining('We could not confirm this entry'),
        findsOneWidget);
    expect(find.textContaining('nothing was posted'), findsNothing);
    await t.tap(_cross);
    await _settle(t);
    expect(find.textContaining('It may be in the ledger already'),
        findsOneWidget);
    await t.tap(find.text('Cancel').last);
    await _snackGone(t);
    // Still no connection: not one word more than is known.
    led
      ..loseAnswer = null
      ..failLookUp = Exception('no connection');
    await _post(t);
    expect(find.textContaining('We could not confirm this entry'),
        findsOneWidget);
    led.failLookUp = null;
    await _post(t);
    expect(_posted, findsOneWidget);
    expect(_rows, hasLength(2));
    expect(fx.kept, hasLength(1), reason: 'one entry, one rate on record');
  });

  for (final (size, keys) in const [
    (Size(800, 360), 190.0), (Size(844, 340), 200.0), (Size(667, 375), 200.0),
  ]) {
    testWidgets('a phone held sideways, ${size.width.round()} x '
        '${size.height.round()}: the box being typed in stays in view',
        (t) async {
      await _open(t, size: size);
      await t.ensureVisible(_amount(1));
      await _settle(t);
      await t.showKeyboard(_amount(1));
      t.view.viewInsets = FakeViewPadding(bottom: keys);
      await _settle(t);
      final box = t.getRect(_amount(1));
      final list = t.getRect(find
          .descendant(
              of: find.byType(JournalEntryScreen),
              matching: find.byType(ListView))
          .first);
      expect(box.intersect(list).height, greaterThan(box.height * .8));
      expect(t.getRect(_cross).overlaps(box), isFalse);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('the question on a low screen: the total first, and all of it '
      'can be read', (t) async {
    await _open(t, size: const Size(568, 320));
    await _fill(t);
    await _ctrlEnter(t);
    final text = find.textContaining('Posted entries can be voided');
    expect(t.widget<Text>(text).data, startsWith('PKR 5,000 balanced.'));
    final scroll = Scrollable.maybeOf(t.element(text))?.position;
    expect(scroll?.maxScrollExtent ?? 0, greaterThan(0));
    scroll!.jumpTo(scroll.maxScrollExtent);
    await _settle(t);
    expect(t.getRect(text).bottom,
        lessThanOrEqualTo(t.getRect(find.text('Cancel').last).top));
  });

  for (final night in [false, true]) {
    testWidgets('the chosen side can be read ${night ? 'at night' : 'by day'}',
        (t) async {
      consoleBrightness.value = night;
      addTearDown(() => consoleBrightness.value = false);
      await _open(t);
      for (final i in [0, 1]) {
        final style = t
            .widget<SegmentedButton<bool>>(find.descendant(
                of: find.byKey(ValueKey('journal-line-$i')),
                matching: find.byType(SegmentedButton<bool>)))
            .style!;
        final tones = [
          style.backgroundColor!.resolve({WidgetState.selected})!,
          style.foregroundColor!.resolve({WidgetState.selected})!,
        ].map((c) => c.computeLuminance() + .05).toList()
          ..sort();
        expect(tones.last / tones.first, greaterThan(4.5),
            reason: i == 0 ? 'Debit' : 'Credit');
      }
    });
  }
}
