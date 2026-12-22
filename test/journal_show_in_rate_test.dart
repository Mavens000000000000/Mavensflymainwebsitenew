// A PKR journal line "also shown in" another currency (22 Dec): the saved
// pair is tested with the database's own arithmetic before anyone is asked
// to confirm, and the line's rate follows the rule of the voucher's own
// rate: the daily rate of the voucher's date, refilled when the date
// changes, a reason on record with the number and the line when another
// one is typed. The real screen runs against a small ledger in memory.
// Made-up names and addresses only.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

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
import 'package:mavensfly/features/admin/admin_journal.dart';
import 'package:mavensfly/features/admin/admin_providers.dart'
    show AdminRepo, adminRepoProvider, finPermsProvider;

import 'support/held_ledger.dart';

const _accounts = [
  FinAccount(id: 'bank_one', name: 'Sample Bank', type: AccountType.asset,
      group: 'Cash & Bank', isCash: true),
  FinAccount(id: 'clear_a', name: 'Journal Clearing',
      type: AccountType.equity, group: 'System'),
];
const _agent = Party(id: 'p1', name: 'Sample Agent', type: 'agent',
    code: 'AG-9001');

class _Repo extends AdminRepo {
  _Repo() : super(null);
}

/// Daily rates by "currency@day"; a day can be slow to answer.
class _Fx extends FxApi {
  _Fx(this.rates);
  final Map<String, String> rates;
  final asked = <String>[];
  final kept = <String>[];
  final slow = <String, Completer<void>>{};
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async {
    asked.add('$currency@$date');
    await slow[date]?.future;
    final r = rates['$currency@$date'];
    return FxStamp(
        currency: currency, rate: r ?? '', missing: r == null,
        canOverride: true);
  }

  @override
  Future<FxStamp> apply(String currency,
      {String date = '', String rate = '', String reason = '',
      String document = ''}) async {
    kept.add('$document $date $rate "$reason"');
    return FxStamp(currency: currency, rate: rate);
  }
}

late HeldLedger led;

String _iso(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
final _now = DateTime.now();

/// A day of this month that is not today, whatever today is.
final _other = [
  for (var d = 1; d <= 2; d++)
    if (d != _now.day) DateTime(_now.year, _now.month, d),
].first;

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

final _question = find.text('Post this journal voucher?');
final _posted = find.textContaining(RegExp(r'^Journal JV-.* posted$'));
final _narration = find
    .descendant(
        of: find.byKey(const ValueKey('journal-entry-header')),
        matching: find.byType(TextField))
    .first;
Finder _roeBox(int i) => find.byKey(ValueKey('journal-show-roe-$i'));
String _roe(WidgetTester t, int i) =>
    t.widget<TextField>(_roeBox(i)).controller!.text;

Future<void> _open(WidgetTester t, {required FxApi fx}) async {
  t.view.physicalSize = const Size(1440, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      adminRepoProvider.overrideWithValue(_Repo()),
      finPermsProvider.overrideWithValue(
          const FinanceUser(email: 'ceo@example.test', admin: true)),
      finAccountsProvider.overrideWith((ref) => Stream.value(_accounts)),
      partiesProvider.overrideWith((ref) => Stream.value(const [_agent])),
      finTxnsProvider.overrideWith((ref) => Stream.value(_rows)),
      journalNumberProvider.overrideWithValue(_number),
      fxApiProvider.overrideWithValue(fx),
      fxCurrenciesProvider.overrideWith((ref) async => const <FxCurrency>[]),
    ],
    child: MaterialApp(
      theme: consoleTheme(ConsolePalette.light, AppTheme.console),
      home: const Scaffold(body: JournalEntryScreen()),
    ),
  ));
  await _settle(t);
}

Finder _amount(int i) => find.descendant(
    of: find.byKey(ValueKey('journal-amount-$i')),
    matching: find.byType(EditableText),
    matchRoot: true);

Future<void> _line(WidgetTester t, int i, String name, String amount) async {
  final field = find.byKey(ValueKey('journal-account-field-$i'));
  await t.ensureVisible(field);
  await _settle(t);
  await t.enterText(field, name);
  await _settle(t);
  await t.tap(find.text(name).last);
  await _settle(t);
  await t.ensureVisible(_amount(i));
  await t.enterText(_amount(i), amount);
  await _settle(t);
}

Future<void> _fill(WidgetTester t, String amount) async {
  await t.enterText(_narration, 'Sample vendor settlement');
  await _line(t, 0, 'Sample Agent', amount);
  await _line(t, 1, 'Sample Bank', amount);
}

/// Line [i] is also shown in [code].
Future<void> _showIn(WidgetTester t, int i, String code) async {
  final box = find.byKey(ValueKey('journal-show-cur-$i'));
  await t.ensureVisible(box);
  await _settle(t);
  await t.tap(box);
  await _settle(t);
  await t.tap(find.text(code).last);
  await _settle(t);
}

Future<void> _ctrlEnter(WidgetTester t) async {
  await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await t.sendKeyEvent(LogicalKeyboardKey.enter);
  await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await _settle(t);
}

Future<void> _post(WidgetTester t) async {
  await _ctrlEnter(t);
  if (_question.evaluate().isEmpty) return;
  await t.tap(find.text('Post journal').last);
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

/// A message at the bottom goes away by itself.
Future<void> _snackGone(WidgetTester t) async {
  await t.pump(const Duration(seconds: 5));
  await _settle(t);
}

JournalLineSpec _spec(String account, String? party, bool debit, num amount,
        {String show = 'PKR', double rate = 1}) =>
    (
      accountId: account,
      partyId: party,
      debit: debit,
      amount: amount,
      showCurrency: show,
      showRate: rate,
    );

List<FinTxn> _built(List<JournalLineSpec> lines) => buildJournalTxns(
      lines: lines,
      clearingId: 'clear_a',
      date: DateTime(2026, 12, 22),
      narration: 'Sample',
      refNo: 'JV-1',
      approved: true,
      createdBy: 'ceo@example.test',
    );

void main() {
  setUpAll(() async => led = await installHeldLedger());
  setUp(() => led.clear());

  test('the database\'s check of a saved pair, in Dart: a rupee of slack '
      'either way, both figures above zero', () {
    expect(fxAgrees(108570, fxFromPkr(108570, 77)!, 77), isTrue);
    // The audit's example pair lands 0.705 inside the slack (201.13 at
    // 278.5 is 56,014.705), so the rule takes it.
    expect(fxAgrees(56014, fxFromPkr(56014, 278.5)!, 278.5), isTrue);
    // 179.54 at 278.5 is 50,001.89: more than a rupee under 50,003.
    expect(fxAgrees(50003, fxFromPkr(50003, 278.5)!, 278.5), isFalse);
    expect(fxAgrees(100, 0, 77), isFalse);
    expect(fxAgrees(100, 1.3, 0), isFalse);
    // At a high rate about a quarter of whole-rupee amounts fail; riyal
    // and dirham rates fail none.
    var usd = 0, sar = 0;
    for (var pkr = 1; pkr <= 200000; pkr++) {
      if (!fxAgrees(pkr, fxFromPkr(pkr, 278.5)!, 278.5)) usd++;
      if (!fxAgrees(pkr, fxFromPkr(pkr, 77)!, 77)) sar++;
    }
    expect(usd, 56015);
    expect(sar, 0);
  });

  test('the fault names the line and the pair in the operator\'s words, '
      'and a rate prints as written', () {
    final rows = _built([
      _spec('bank_one', null, true, 50003),
      _spec(kAgentsSubHeadId, 'p1', false, 50003, show: 'USD', rate: 278.5),
    ]);
    expect(journalFxFault(rows), (
      line: 2,
      message: 'Line 2: PKR 50,003 at 278.5 cannot be written as a '
          'two-decimal USD amount; round the rupees or the rate.',
    ));
    final fine = _built([
      _spec(kAgentsSubHeadId, 'p1', true, 108570, show: 'SAR', rate: 77),
      _spec('bank_one', null, false, 108570),
    ]);
    expect(journalFxFault(fine), isNull);
    expect(fine.first.description, contains('= SAR 1,410 at ROE 77'));
    expect(fine.first.description, isNot(contains('77.0')));
    expect(fxRateText(77), '77');
    expect(fxRateText(278.5), '278.5');
    expect(fxRateText(77.37), '77.37');
  });

  testWidgets(
      'a pair the database would refuse is refused here first, by its line, '
      'before the question; the riyal pair posts at the rate as written',
      (t) async {
    final fx = _Fx({'USD@${_iso(_now)}': '278.5', 'SAR@${_iso(_now)}': '77'});
    await _open(t, fx: fx);
    await _fill(t, '50003');
    await _showIn(t, 0, 'USD');
    expect(_roe(t, 0), '278.5', reason: 'the daily rate fills in');
    expect(find.text('BALANCED'), findsOneWidget);
    await _ctrlEnter(t);
    expect(_question, findsNothing, reason: 'refused before anyone is asked');
    expect(
        find.text('Nothing was posted. Line 1: PKR 50,003 at 278.5 cannot be '
            'written as a two-decimal USD amount; round the rupees or the '
            'rate.'),
        findsOneWidget);
    expect(find.textContaining('login may not post'), findsNothing);
    expect(_rows, isEmpty);
    await _snackGone(t);

    await t.enterText(_amount(0), '108570');
    await t.enterText(_amount(1), '108570');
    await _settle(t);
    await _showIn(t, 0, 'SAR');
    expect(_roe(t, 0), '77');
    await _post(t);
    expect(_posted, findsOneWidget);
    expect(_rows, hasLength(2));
    final sar = _rows.singleWhere((r) => r.currency == 'SAR');
    expect((sar.fxRate, sar.amountFx, sar.amountPkr), (77, 1410, 108570));
    expect(sar.description, contains('PKR 108,570 = SAR 1,410 at ROE 77'));
    expect(sar.description, isNot(contains('77.0')));
    expect(_rows.singleWhere((r) => r.currency == 'PKR').amountFx, 0);
    expect(fx.kept, isEmpty, reason: 'the daily rate needs no record');
    expect(find.text('Dr Sample Agent — PKR 108,570 = SAR 1,410 at ROE 77'),
        findsOneWidget, reason: 'the card speaks from the rows');
  });

  testWidgets(
      'a line shown in riyals takes the daily rate of the voucher\'s date, '
      'waits for it when the date changes, and another rate needs a reason '
      'kept on record with the number and the line', (t) async {
    final fx = _Fx({'SAR@${_iso(_now)}': '75', 'SAR@${_iso(_other)}': '80'});
    await _open(t, fx: fx);
    await _fill(t, '108570');
    await _showIn(t, 0, 'SAR');
    expect(_roe(t, 0), '75');
    expect(fx.asked, ['SAR@${_iso(_now)}']);
    expect(find.text('BALANCED'), findsOneWidget);

    // Dated back: the old rate goes at once, Post waits for the new one.
    fx.slow[_iso(_other)] = Completer<void>();
    await _date(t, _other);
    expect(_roe(t, 0), isEmpty, reason: 'today\'s rate is gone at once');
    expect(find.text('LOADING THE RATE'), findsOneWidget);
    await _ctrlEnter(t);
    expect(_question, findsNothing);
    fx.slow[_iso(_other)]!.complete();
    await _settle(t);
    expect(_roe(t, 0), '80', reason: 'the daily rate of the 1st, not today\'s');
    expect(fx.asked.last, 'SAR@${_iso(_other)}');
    expect(find.textContaining('Daily rate of'), findsOneWidget);
    expect(find.text('BALANCED'), findsOneWidget);

    // Another rate: a reason, or nothing is posted.
    await t.enterText(_roeBox(0), '79');
    await _settle(t);
    expect(find.byKey(const ValueKey('journal-show-reason-0')), findsOneWidget);
    await _ctrlEnter(t);
    expect(_question, findsNothing);
    expect(find.textContaining('Line 1: this rate is not the daily rate of'),
        findsOneWidget);
    expect(_rows, isEmpty);
    expect(fx.kept, isEmpty);
    await _snackGone(t);
    await t.enterText(
        find.byKey(const ValueKey('journal-show-reason-0')), 'bank rate');
    await _settle(t);
    await _post(t);
    expect(_posted, findsOneWidget);
    expect(_rows, hasLength(2));
    final sar = _rows.singleWhere((r) => r.currency == 'SAR');
    expect(sar.fxRate, 79);
    expect(sar.amountFx, fxFromPkr(108570, 79));
    expect(sar.amountPkr, 108570, reason: 'the rupees stay as typed');
    expect(_iso(sar.date), _iso(_other));
    expect(fx.kept, ['${sar.refNo}-L1 ${_iso(_other)} 79 "bank rate"']);
    // The card speaks from the row: the saved pair and the rate as written.
    expect(
        find.textContaining(
            RegExp(r'^Dr Sample Agent — PKR 108,570 = SAR 1,374\.30? at ROE 79$')),
        findsOneWidget);
  });
}
