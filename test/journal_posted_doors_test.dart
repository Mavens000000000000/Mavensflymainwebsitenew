// The doors on a posted journal after the live chain and the window repair
// met (22 Dec): the posted card's Open, the Recent 10 row, the Statements
// screen and the Vouchers register never edit, void or approve ONE leg of a
// journal; a journal with one leg already voided is not edited either; a
// vendor payment of several shares is left as it was; the card opens its
// voucher at the first press in a fresh session; a chain of posts uses one
// Journal Clearing; a colliding number is refused and never enters the
// chain. The real screens run against a small ledger in memory. Made-up
// names and addresses only.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/export/file_ready_sheet.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show
        VouchersScreen,
        editVoucherEntry,
        showVoucherDetail,
        showVoucherDialog,
        voidVoucherEntry;
import 'package:mavensfly/features/admin/admin_journal.dart';
import 'package:mavensfly/features/admin/admin_providers.dart'
    show
        AdminRepo,
        adminRepoProvider,
        finPermsProvider,
        invoicesProvider,
        staffSelfProvider;
import 'package:mavensfly/features/admin/finance_statement.dart'
    show PartyStatementsScreen;
import 'package:mavensfly/features/admin/ledger_entry_actions.dart'
    show entryActionReadsProvider, entryInvoiceReaderProvider;
import 'package:mavensfly/features/admin/widgets/recent_entries.dart';

import 'support/entry_fakes.dart';
import 'support/held_ledger.dart';

const _accounts = [
  FinAccount(id: 'bank_one', name: 'Sample Bank', type: AccountType.asset,
      group: 'Cash & Bank', isCash: true),
  FinAccount(id: 'rent', name: 'Office Rent', type: AccountType.expense),
  FinAccount(id: 'clear_a', name: 'Journal Clearing',
      type: AccountType.equity, group: 'System'),
  FinAccount(id: kAccountsPayableId, name: 'Payable - Vendors',
      type: AccountType.liability),
];
const _agent = Party(id: 'p1', name: 'Sample Agent', type: 'agent',
    code: 'AG-9001');
const _vendor = Party(id: 'v1', name: 'ZZ Test Vendor', type: 'vendor',
    code: 'VN-ZZ001');
const _ceo = StaffMember(
    email: 'ceo@example.test',
    name: 'Sample CEO',
    department: Department.superAdmin);

class _Repo extends AdminRepo {
  _Repo() : super(null);
}

class _Fx extends FxApi {
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      FxStamp(currency: currency, missing: true, canOverride: true);
}

late HeldLedger led;

/// The numbers come from the test: two posts of one second could draw the
/// same one, and the window would (rightly) refuse the second.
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
final _window = find.byKey(const ValueKey('voucher-detail-dialog'));
final _refused = find.byKey(const ValueKey('voucher-edit-refused'));
final _narration = find
    .descendant(
        of: find.byKey(const ValueKey('journal-entry-header')),
        matching: find.byType(TextField))
    .first;

Widget _app(Widget child,
        {List<FinAccount> accounts = _accounts,
        String Function(DateTime) number = _number,
        List extra = const []}) =>
    ProviderScope(
      overrides: [
        adminRepoProvider.overrideWithValue(_Repo()),
        finPermsProvider.overrideWithValue(
            const FinanceUser(email: 'ceo@example.test', admin: true)),
        staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
        finAccountsProvider.overrideWith((ref) => Stream.value(accounts)),
        partiesProvider
            .overrideWith((ref) => Stream.value(const [_agent, _vendor])),
        invoicesProvider.overrideWith((ref) => Stream.value(const [])),
        docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
        // The ledger stream, as the console has it: whatever is in the
        // ledger, again after every write. Nothing here listens to it
        // until a screen does.
        finTxnsProvider.overrideWith((ref) {
          final c = StreamController<List<FinTxn>>();
          c.add(_rows);
          final sub = led.changes.stream.listen((_) => c.add(_rows));
          ref.onDispose(() {
            sub.cancel();
            c.close();
          });
          return c.stream;
        }),
        journalNumberProvider.overrideWithValue(number),
        fxApiProvider.overrideWithValue(_Fx()),
        fxCurrenciesProvider.overrideWith((ref) async => const <FxCurrency>[]),
        ...extra,
      ],
      child: MaterialApp(
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(body: child),
      ),
    );

/// The journal in the New Voucher window.
Future<void> _openWindow(WidgetTester t,
    {List<FinAccount> accounts = _accounts,
    String Function(DateTime) number = _number}) async {
  t.view.physicalSize = const Size(1440, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(_app(
    Builder(
      builder: (context) => TextButton(
        onPressed: () => showVoucherDialog(context, VoucherType.journal),
        child: const Text('open'),
      ),
    ),
    accounts: accounts,
    number: number,
  ));
  await _settle(t);
  await t.tap(find.text('open'));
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
  await t.enterText(_narration, 'Sample adjustment');
  await _line(t, 0, 'Sample Agent', amount);
  await _line(t, 1, 'Sample Bank', amount);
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

/// A message at the bottom goes away by itself.
Future<void> _snackGone(WidgetTester t) async {
  await t.pump(const Duration(seconds: 5));
  await _settle(t);
}

/// The entry window on [txn], opened from a button, as the register's (i)
/// and the Recent 10 row open it.
Future<void> _openEntry(WidgetTester t, FinTxn txn) async {
  t.view.physicalSize = const Size(1440, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(_app(Builder(
    builder: (context) => TextButton(
      onPressed: () => showVoucherDetail(context, txn),
      child: const Text('open'),
    ),
  )));
  await _settle(t);
  await t.tap(find.text('open'));
  await _settle(t);
}

/// A vendor payment of several shares under one number, one `payment` row
/// per bill, as Pay a vendor writes it: each share is its own balanced
/// entry (Dr payable / Cr bank).
void _seedPayment(String group, List<num> amounts) {
  for (final (i, amount) in amounts.indexed) {
    final id = '$group-${i + 1}';
    led.docs['finTxns/$id'] = FinTxn(
      id: id,
      voucher: VoucherType.payment,
      date: DateTime.now(),
      debitAccountId: kAccountsPayableId,
      creditAccountId: 'bank_one',
      amountPkr: amount,
      partyId: 'v1',
      description: 'Payment to ZZ Test Vendor against BILL-ZZ${i + 1}',
      refNo: group,
      createdBy: 'ceo@example.test',
      billId: 'bill-zz${i + 1}',
      payGroup: group,
    ).toMap();
  }
  led.changes.add(null);
}

/// A journal of two lines already in the ledger, as the window writes it.
void _seedJournal(String ref, num amount, {bool approved = true}) {
  final rows = buildJournalTxns(
    lines: [
      (
        accountId: kAgentsSubHeadId,
        partyId: 'p1',
        debit: true,
        amount: amount,
        showCurrency: 'PKR',
        showRate: 1,
      ),
      (
        accountId: 'bank_one',
        partyId: null,
        debit: false,
        amount: amount,
        showCurrency: 'PKR',
        showRate: 1,
      ),
    ],
    clearingId: 'clear_a',
    date: DateTime.now(),
    narration: 'Sample adjustment',
    refNo: ref,
    approved: approved,
    createdBy: 'ceo@example.test',
  );
  for (final (i, r) in rows.indexed) {
    led.docs['finTxns/$ref-L${i + 1}-seed'] = r.toMap();
  }
  led.changes.add(null);
}

/// Catches what a download hands over, as the browser would.
class _Papers extends FileHandOver {
  final files = <String, Uint8List>{};
  @override
  bool get needsFreshTap => false;
  @override
  Future<void> download(Uint8List bytes, String name, String mime) async =>
      files[name.split('.').last] = bytes;
}

/// The words of a PDF on one line; '' when nothing was handed over, null
/// where pdftotext is missing.
String? _pdfText(Uint8List? bytes, String name) {
  if (bytes == null) return '';
  final f = File('${Directory.systemTemp.path}/$name.pdf')
    ..writeAsBytesSync(bytes);
  try {
    final r = Process.runSync('pdftotext', ['-raw', f.path, '-']);
    return r.exitCode == 0
        ? '${r.stdout}'.replaceAll(RegExp(r'\s+'), ' ')
        : null;
  } catch (_) {
    return null;
  } finally {
    f.deleteSync();
  }
}

void main() {
  setUpAll(() async => led = await installHeldLedger());
  setUp(() => led.clear());

  testWidgets(
      'the posted card opens the entry window; Edit entry opens the narration '
      'of the pressed line under the whole-voucher box (no amount), and Void '
      'takes both legs together in one write', (t) async {
    await _openWindow(t);
    await _fill(t, '45000');
    await _post(t);
    expect(_posted, findsOneWidget);
    // The door promises no edit.
    expect(find.text('Open this voucher'), findsOneWidget);
    expect(find.textContaining('edit this voucher'), findsNothing);
    await t.tap(find.byKey(const ValueKey('journal-chain-edit')));
    await _settle(t);
    expect(_window, findsOneWidget);
    expect(find.textContaining('Still loading'), findsNothing);

    // The window's own Edit entry (Release 3): the narration of this line
    // only, under the "Edit the whole voucher" box; no amount, no date.
    await t.tap(find.byKey(const ValueKey('voucher-detail-edit')));
    await _settle(t);
    expect(_refused, findsNothing);
    expect(find.byKey(const ValueKey('voucher-edit-whole')), findsOneWidget);
    expect(find.textContaining('is one entry of 2 lines'), findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-edit-narration')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-edit-amount')), findsNothing);
    expect(find.byKey(const ValueKey('voucher-edit-date')), findsNothing);
    await t.tap(find.text('Cancel').last);
    await _settle(t);
    expect(find.byKey(const ValueKey('voucher-edit-whole')), findsNothing);
    expect(_rows.map((r) => r.amountPkr), everyElement(45000));
    expect(_rows.map((r) => r.voided), everyElement(isFalse));

    // Void: the confirm lists every line, and every line goes in ONE write.
    final before = led.commits;
    await t.tap(find.byKey(const ValueKey('voucher-detail-void')));
    await _settle(t);
    expect(find.textContaining('This voids the whole entry: all 2 lines.'),
        findsOneWidget);
    expect(find.textContaining('Rs 45,000 (Sample Agent)'), findsOneWidget);
    expect(find.textContaining('Cr Sample Bank Rs 45,000'), findsOneWidget,
        reason: 'one side of the entry, not both legs added up');
    expect(find.textContaining('90,000'), findsNothing);
    await t.tap(find.text('Void all 2 lines').last);
    await _settle(t);
    expect(_rows, hasLength(2));
    expect(_rows.map((r) => r.voided), everyElement(isTrue));
    expect(_rows.map((r) => r.amountPkr), everyElement(45000));
    expect(led.commits - before, 1, reason: 'both legs in one write');
    expect(find.textContaining('voided (2 lines'), findsOneWidget);
  });

  testWidgets(
      'the Recent 10 row: Edit opens the narration of the line under the '
      'whole-voucher box (no amount), Void voids both legs in one write and '
      'the entry leaves the list whole', (t) async {
    _seedJournal('JV-77', 45000);
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(const Padding(
        padding: EdgeInsets.all(16), child: RecentEntriesCard())));
    await _settle(t);
    expect(find.byKey(const ValueKey('posting-recent-0')), findsOneWidget);
    expect(find.text('Journal'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('posting-recent-edit-0')));
    await _settle(t);
    expect(_refused, findsNothing);
    expect(find.byKey(const ValueKey('voucher-edit-whole')), findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-edit-amount')), findsNothing);
    await t.tap(find.text('Cancel').last);
    await _settle(t);
    expect(find.byKey(const ValueKey('voucher-edit-whole')), findsNothing);
    expect(_rows.map((r) => r.amountPkr), everyElement(45000));
    expect(_rows.map((r) => r.voided), everyElement(isFalse));

    final before = led.commits;
    await t.tap(find.byKey(const ValueKey('posting-recent-void-0')));
    await _settle(t);
    expect(find.textContaining('This voids the whole entry: all 2 lines.'),
        findsOneWidget);
    await t.tap(find.text('Void all 2 lines').last);
    await _settle(t);
    expect(_rows, hasLength(2));
    expect(_rows.map((r) => r.voided), everyElement(isTrue));
    expect(led.commits - before, 1, reason: 'both legs in one batch');
    // Whole, so it is gone from the recent list; a half-voided journal
    // used to stay as one leg of 45,000.
    expect(find.byKey(const ValueKey('posting-recent-0')), findsNothing);
    expect(find.text('Nothing posted yet.'), findsOneWidget);
  });

  testWidgets(
      'from the menu page in a fresh session, nothing else watching the '
      'ledger, the first press of Open opens the voucher', (t) async {
    t.view.physicalSize = const Size(1440, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(const JournalEntryScreen()));
    await _settle(t);
    await _fill(t, '1000');
    await _post(t);
    expect(_posted, findsOneWidget);
    await t.tap(find.byKey(const ValueKey('journal-chain-edit')));
    await _settle(t);
    expect(_window, findsOneWidget, reason: 'the first press, no retry');
    expect(find.textContaining('Still loading'), findsNothing);
    // The window then watches the ledger and shows every line.
    expect(find.text('ALL LINES OF THIS ENTRY'), findsOneWidget);
  });

  testWidgets(
      'a chain of three posts with no clearing account in the chart makes '
      'one, under a fixed id, and every post of the chain lands on it',
      (t) async {
    await _openWindow(t, accounts: _accounts.take(2).toList());
    for (var i = 0; i < 3; i++) {
      await _fill(t, '${1000 + i}');
      await _post(t);
      expect(_posted, findsOneWidget);
      if (i > 0) {
        expect(
            find.textContaining('voucher ${i + 1} of ${i + 1} this sitting'),
            findsOneWidget);
      }
      if (i < 2) {
        await t.tap(find.byKey(const ValueKey('journal-add-another')));
        await _settle(t);
      }
    }
    expect([for (final e in led.col('finAccounts')) e.key],
        ['finAccounts/journal_clearing']);
    expect(_rows, hasLength(6));
    final clearingIds = {
      for (final r in _rows)
        if ([r.debitAccountId, r.creditAccountId].contains('journal_clearing'))
          'journal_clearing'
        else
          'another: ${r.debitAccountId} / ${r.creditAccountId}',
    };
    expect(clearingIds, {'journal_clearing'});
  });

  testWidgets(
      'a colliding number is refused and never enters the chain; the card '
      'speaks from the rows the ledger holds under each number', (t) async {
    final numbers = ['JV-1', 'JV-1', 'JV-2'].iterator;
    await _openWindow(t, number: (_) => (numbers..moveNext()).current);
    await _fill(t, '7000');
    await _post(t);
    expect(find.text('Journal JV-1 posted'), findsOneWidget);
    expect(find.text('Dr Sample Agent — PKR 7,000'), findsOneWidget);
    expect(find.text('Cr Sample Bank — PKR 7,000'), findsOneWidget);
    expect(find.textContaining('this sitting'), findsNothing,
        reason: 'one voucher is no chain yet');
    await t.tap(find.byKey(const ValueKey('journal-add-another')));
    await _settle(t);
    // The very same lines under a number another form took: refused, and
    // not remembered as posted.
    await _fill(t, '7000');
    await _post(t);
    expect(find.textContaining('JV-1 is already in the ledger'),
        findsOneWidget);
    expect(_posted, findsNothing);
    expect(_rows, hasLength(2));
    await _snackGone(t);
    // Other amounts now; the next press draws its own number.
    await t.enterText(_amount(0), '9000');
    await t.enterText(_amount(1), '9000');
    await _settle(t);
    await _post(t);
    expect(find.text('Journal JV-2 posted'), findsOneWidget);
    expect(find.textContaining('voucher 2 of 2 this sitting'), findsOneWidget,
        reason: 'the refused try is not in the chain');
    expect(find.text('Dr Sample Agent — PKR 9,000'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('journal-chain-back')));
    await _settle(t);
    expect(find.text('Journal JV-1 posted'), findsOneWidget);
    expect(find.text('Dr Sample Agent — PKR 7,000'), findsOneWidget);
    expect([for (final r in _rows) r.refNo], ['JV-1', 'JV-1', 'JV-2', 'JV-2']);
    expect([for (final r in _rows) r.amountPkr], [7000, 7000, 9000, 9000]);
  });

  // Release 3 (R-6, R-3): the statement window's Edit opens the narration
  // of the pressed leg under the "Edit the whole voucher" box instead of
  // refusing, and its Void takes both legs in ONE write through the entry
  // writer, saying so in the whole entry's words.
  testWidgets(
      'the Statements screen: Edit entry on the agent leg opens its narration '
      'under the whole-voucher box; Void entry voids both legs in one write '
      'and closes the entry', (t) async {
    _seedJournal('JV-77', 45000);
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(const PartyStatementsScreen()));
    await _settle(t);
    await t.tap(find.text('B2B Agents'));
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('statement-party-p1')));
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('statement-open-JV-77')));
    await _settle(t);
    expect(find.byKey(const ValueKey('statement-entry-dialog')),
        findsOneWidget);
    // Both legs are listed in the window, the agent's as "This line".
    expect(find.byKey(const ValueKey('entry-lines-section')), findsOneWidget);
    expect(find.text('This line'), findsOneWidget);
    expect(find.text('Line'), findsOneWidget);
    // The door stays (house rule): the narration of this leg may change,
    // the amount and date of one leg may not, and the box says why.
    expect(find.text('Edit entry'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('statement-entry-edit')));
    await _settle(t);
    expect(_refused, findsNothing);
    expect(find.byKey(const ValueKey('voucher-edit-whole')), findsOneWidget);
    expect(find.text('Edit the whole voucher'), findsOneWidget);
    expect(find.textContaining('JV-77 is one entry of 2 lines'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-edit-narration')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-edit-amount')), findsNothing);
    expect(find.byKey(const ValueKey('voucher-edit-date')), findsNothing);
    expect(find.byKey(const ValueKey('statement-entry-amount')), findsNothing);
    await t.tap(find.text('Cancel').last);
    await _settle(t);
    expect(find.byKey(const ValueKey('voucher-edit-whole')), findsNothing);
    expect(_rows.map((r) => r.amountPkr), everyElement(45000));
    expect(_rows.map((r) => r.voided), everyElement(isFalse));

    final before = led.commits;
    await t.tap(find.byKey(const ValueKey('statement-entry-void')));
    await _settle(t);
    expect(find.text('Void JV-77?'), findsOneWidget);
    expect(find.textContaining('This voids the whole entry: all 2 lines.'),
        findsOneWidget);
    expect(find.textContaining('Cr Sample Bank Rs 45,000'), findsOneWidget);
    expect(find.textContaining('45,000 will be excluded'), findsNothing);
    await t.tap(find.text('Void all 2 lines').last);
    await _settle(t);
    expect(_rows, hasLength(2));
    expect(_rows.map((r) => r.voided), everyElement(isTrue));
    expect(led.commits - before, 1, reason: 'both legs in one write');
    // The activity line says where it was done from (G5).
    expect(
        led
            .col('activity')
            .map((e) => e.value['summary'])
            .where((s) => '$s'.endsWith(' from the statement of Sample Agent')),
        hasLength(1));
    expect(find.byKey(const ValueKey('statement-entry-dialog')), findsNothing,
        reason: 'the entry closes once the void landed, as it always did');
  });

  testWidgets(
      'the Statements screen: a no keeps the entry open; a refused write '
      'says so in a small window on top and keeps it open; the void closes '
      'it', (t) async {
    _seedJournal('JV-78', 45000);
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(const PartyStatementsScreen()));
    await _settle(t);
    await t.tap(find.text('B2B Agents'));
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('statement-party-p1')));
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('statement-open-JV-78')));
    await _settle(t);
    final entry = find.byKey(const ValueKey('statement-entry-dialog'));
    expect(entry, findsOneWidget);

    // Void entry, the whole entry's confirm, then [answer].
    Future<void> voidFromTheWindow(String answer) async {
      await t.tap(find.byKey(const ValueKey('statement-entry-void')));
      await _settle(t);
      expect(find.textContaining('This voids the whole entry: all 2 lines.'),
          findsOneWidget);
      await t.tap(find.text(answer).last);
      await _settle(t);
    }

    await voidFromTheWindow('Cancel');
    expect(entry, findsOneWidget);
    expect(_rows.map((r) => r.voided), everyElement(isFalse));
    led.refuse = HeldLedger.denied;
    await voidFromTheWindow('Void all 2 lines');
    // The refusal comes in a small window on top of the entry, with OK:
    // a bar at the bottom of the page lay behind the open window.
    expect(find.byKey(const ValueKey('refusal')), findsOneWidget);
    expect(find.textContaining('The database refused this change'),
        findsOneWidget);
    await t.tap(find.text('OK'));
    await _settle(t);
    expect(find.byKey(const ValueKey('refusal')), findsNothing);
    expect(entry, findsOneWidget);
    expect(_rows.map((r) => r.voided), everyElement(isFalse));
    led.refuse = null;

    await voidFromTheWindow('Void all 2 lines');
    expect(_rows, hasLength(2));
    expect(_rows.map((r) => r.voided), everyElement(isTrue));
    expect(led.commits, 1, reason: 'both legs in one write');
    // It showed the entry as it was opened: "Approved", with live Edit and
    // Void buttons, on a journal that is voided.
    expect(entry, findsNothing);
    expect(find.byType(PartyStatementsScreen), findsOneWidget);
  });

  testWidgets(
      'the Vouchers register row: Void voids both legs of a journal in one '
      'write', (t) async {
    _seedJournal('JV-79', 45000);
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(const VouchersScreen()));
    await _settle(t);
    final voidL1 = find.byKey(const ValueKey('voucher-void-JV-79-L1-seed'));
    expect(voidL1, findsOneWidget);
    final before = led.commits;
    await t.tap(voidL1);
    await _settle(t);
    expect(find.textContaining('This voids the whole entry: all 2 lines.'),
        findsOneWidget);
    expect(find.textContaining('Cr Sample Bank Rs 45,000'), findsOneWidget);
    expect(find.textContaining('90,000'), findsNothing);
    await t.tap(find.text('Void all 2 lines').last);
    await _settle(t);
    expect(_rows, hasLength(2));
    expect(_rows.map((r) => r.voided), everyElement(isTrue));
    expect(led.commits - before, 1, reason: 'both legs in one write');
  });

  testWidgets(
      'the Vouchers register row: Approve approves both legs of a pending '
      'journal in one write', (t) async {
    _seedJournal('JV-81', 45000, approved: false);
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(const VouchersScreen()));
    await _settle(t);
    final approveL1 =
        find.byKey(const ValueKey('voucher-approve-JV-81-L1-seed'));
    expect(approveL1, findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-approve-JV-81-L2-seed')),
        findsOneWidget);
    final before = led.commits;
    await t.tap(approveL1);
    await _settle(t);
    expect(
        find.textContaining('All 2 lines of this journal (Rs 45,000) will '
            'count in balances and reports.'),
        findsOneWidget,
        reason: 'one side of the entry, not both legs added up');
    await t.tap(find.text('Approve all 2 lines').last);
    await _settle(t);
    expect(_rows, hasLength(2));
    expect(_rows.map((r) => r.approved), everyElement(isTrue));
    expect(led.commits - before, 1, reason: 'both legs in one write');
    expect(find.byKey(const ValueKey('voucher-approve-JV-81-L1-seed')),
        findsNothing);
    expect(find.byKey(const ValueKey('voucher-approve-JV-81-L2-seed')),
        findsNothing);
  });

  testWidgets(
      'a journal with one leg already voided: the entry window\'s Edit '
      'entry opens the narration only (the live leg is not changed in place) '
      'and Void takes out the remaining line, so the entry is whole again',
      (t) async {
    _seedJournal('JV-80', 45000);
    led.docs['finTxns/JV-80-L2-seed']!['voided'] = true;
    led.changes.add(null);
    await _openEntry(t, _rows.first);
    expect(_window, findsOneWidget);
    await t.tap(find.byKey(const ValueKey('voucher-detail-edit')));
    await _settle(t);
    expect(_refused, findsNothing);
    expect(find.byKey(const ValueKey('voucher-edit-whole')), findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-edit-amount')), findsNothing);
    await t.tap(find.text('Cancel').last);
    await _settle(t);
    expect(_rows.map((r) => r.amountPkr), everyElement(45000));
    // Void: the one live line goes, and the journal is whole again
    // (whole-voided); the question says so.
    await t.tap(find.byKey(const ValueKey('voucher-detail-void')));
    await _settle(t);
    expect(find.textContaining('1 of 2 lines of JV-80 are already void'),
        findsOneWidget);
    expect(find.textContaining('This voids the whole entry'), findsNothing,
        reason: 'one live line: no "all 2 lines" promise');
    await t.tap(find.text('Void the remaining 1 line').last);
    await _settle(t);
    expect(_rows.map((r) => r.voided), everyElement(isTrue));
    expect(_rows.map((r) => r.amountPkr), everyElement(45000));
  });

  testWidgets(
      'a vendor payment of two shares under one number is ONE entry (LINK-03 '
      'e): Edit entry opens the narration of the pressed share under the '
      'whole-voucher box, Void entry voids both shares in one write',
      (t) async {
    _seedPayment('PAY-ZZ9', [30000, 20000]);
    await _openEntry(t, _rows.first);
    expect(_window, findsOneWidget);
    expect(find.text('ALL LINES OF THIS ENTRY'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('voucher-detail-edit')));
    await _settle(t);
    expect(_refused, findsNothing);
    expect(find.byKey(const ValueKey('voucher-edit-whole')), findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-edit-amount')), findsNothing);
    await t.tap(find.text('Cancel').last);
    await _settle(t);
    expect(find.byKey(const ValueKey('voucher-edit-whole')), findsNothing);

    final before = led.commits;
    await t.tap(find.byKey(const ValueKey('voucher-detail-void')));
    await _settle(t);
    expect(find.textContaining('This voids the whole entry: all 2 lines.'),
        findsOneWidget);
    expect(find.textContaining('Rs 30,000 (ZZ Test Vendor)'), findsOneWidget);
    expect(find.textContaining('Rs 20,000 (ZZ Test Vendor)'), findsOneWidget);
    await t.tap(find.text('Void all 2 lines').last);
    await _settle(t);
    expect([for (final r in _rows) r.voided], [true, true]);
    expect(led.commits - before, 1, reason: 'both shares in one write');
  });

  testWidgets(
      'when the other lines of a journal cannot be read, the one-row editor '
      'still does not open on one of them, and the refusal says so in plain '
      'words', (t) async {
    _seedJournal('JV-82', 45000);
    final leg = _rows.first;
    // Nothing on this screen watches the ledger, and the look-up fails.
    led.failLookUp = StateError('no connection');
    t.view.physicalSize = const Size(1440, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(Consumer(
      builder: (context, ref, _) => TextButton(
        onPressed: () => editVoucherEntry(context, ref, leg),
        child: const Text('edit'),
      ),
    )));
    await _settle(t);
    await t.tap(find.text('edit'));
    await _settle(t);
    expect(_refused, findsOneWidget);
    expect(find.text('JV-82 cannot be changed here'), findsOneWidget);
    expect(
        find.textContaining('Could not read the other lines of JV-82, so '
            'nothing can be changed here. Try again in a moment.'),
        findsOneWidget);
    // The way on is to read again, not a void of what could not be read
    // (screens review SCR-5); the button keeps its key.
    expect(find.text('Void all its lines'), findsNothing);
    final again = find.byKey(const ValueKey('voucher-edit-refused-void'));
    expect(again, findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.textContaining('several'), findsNothing);
    expect(find.textContaining('Release 3'), findsNothing);
    expect(find.byKey(const ValueKey('voucher-edit-amount')), findsNothing);
    expect(find.byKey(const ValueKey('voucher-edit-whole')), findsNothing);
    expect(_rows.map((r) => r.amountPkr), everyElement(45000));
    // The connection is back: Try again reads the other line and opens the
    // whole-voucher editor, as the first press would have.
    led.failLookUp = null;
    await t.tap(again);
    await _settle(t);
    expect(_refused, findsNothing);
    expect(find.byKey(const ValueKey('voucher-edit-whole')), findsOneWidget);
    expect(find.textContaining('JV-82 is one entry of 2 lines'),
        findsOneWidget);
    await t.tap(find.text('Cancel').last);
    await _settle(t);
    expect(_rows.map((r) => r.amountPkr), everyElement(45000));
  });

  // Release 3 (P13; screens review SCR-1): the Register row's download of a
  // journal prints every line of the entry, as the window's does, not the
  // half the row holds.
  testWidgets(
      'the Register row\'s download of a two-line journal prints both '
      'sides, without the clearing account', (t) async {
    _seedJournal('JV-84', 45000);
    final papers = _Papers();
    fileHandOver = papers;
    addTearDown(() => fileHandOver = const FileHandOver());
    t.view.physicalSize = const Size(1440, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(const VouchersScreen()));
    await _settle(t);
    final download = find.byTooltip('Download voucher PDF');
    expect(download, findsNWidgets(2), reason: 'one per row of the journal');
    await t.runAsync(() async {
      await t.tap(download.first);
      await Future<void>.delayed(const Duration(seconds: 2));
    });
    await _settle(t);
    final text = _pdfText(papers.files['pdf'], 'register-row-voucher');
    if (text == null) return markTestSkipped('pdftotext is not installed');
    expect(text, contains('Sample Bank'));
    expect(text, contains(kAgentsSubHeadId));
    expect(text, isNot(contains('Journal Clearing')));
  });

  // Release 3 (L-1, decision 2; screens review SCR-8): a receipt pressed
  // where nothing watches the ledger (the Recent 10 card in a fresh
  // session) is planned over the invoice's other money too: its refund,
  // read by the invoice's id along with the receipt, refuses the void.
  testWidgets(
      'Void on a receipt of a cancelled invoice whose refund stands is '
      'refused from a bare button too: the refund is read with the receipt',
      (t) async {
    const inv = InvoiceDoc(
      id: 'inv-r8',
      number: 'MF-INV-261220-0008',
      customerName: 'Sample Agent',
      phone: '',
      dept: 'visas',
      status: 'cancelled',
      paidPkr: 40000,
      items: [],
    );
    final receipt = FinTxn(
      id: 'rcp-r8',
      voucher: VoucherType.receipt,
      date: DateTime.now(),
      debitAccountId: 'bank_one',
      creditAccountId: kAccountsReceivableId,
      amountPkr: 40000,
      partyId: 'p1',
      description: 'Receipt against ${inv.number}',
      refNo: 'MF-RCP-261220-0008-P40000',
      invoiceId: inv.id,
      createdBy: 'ceo@example.test',
    );
    final refund = FinTxn(
      id: 'ref-r8',
      voucher: VoucherType.payment,
      date: DateTime.now(),
      debitAccountId: kAccountsReceivableId,
      creditAccountId: 'bank_one',
      amountPkr: 40000,
      partyId: 'p1',
      description: 'AUTO · Refund — ${inv.number}',
      refNo: '${inv.number}-REFUND',
      invoiceId: inv.id,
      createdBy: 'ceo@example.test',
    );
    led.docs['finTxns/${receipt.id}'] = receipt.toMap();
    led.docs['finTxns/${refund.id}'] = refund.toMap();
    led.changes.add(null);
    final before = led.commits;
    t.view.physicalSize = const Size(1440, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(
      Consumer(
        builder: (context, ref, _) {
          // The console's shell holds the login before any card is drawn;
          // the ledger itself stays unwatched, as on the menu page.
          ref.watch(staffSelfProvider);
          return TextButton(
            onPressed: () => voidVoucherEntry(context, ref, receipt),
            child: const Text('void'),
          );
        },
      ),
      extra: [
        entryInvoiceReaderProvider
            .overrideWithValue(FakeEntryReader(() => const [inv])),
        entryActionReadsProvider.overrideWithValue(
            FakeEntryReads(ledger: () => _rows, docs: () => const [inv])),
      ],
    ));
    await _settle(t);
    await t.tap(find.text('void'));
    await _settle(t);
    // On a page (no window open) the refusal is the red bar, in words.
    expect(find.textContaining('Not voided'), findsOneWidget);
    expect(find.textContaining('paid back'), findsOneWidget);
    expect(find.text('Void receipt'), findsNothing);
    expect(led.commits, before);
    expect(_rows.where((r) => r.id == receipt.id).single.voided, isFalse);
  });
}
