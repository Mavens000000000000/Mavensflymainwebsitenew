// The invoice calculations the audit of 19 Dec found wrong, worked
// through the real screens (made-up customers and agents). Every test
// here uses only what the console already had, so each can be run
// against the code before the fix to see it fail.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/export/invoice_pdf.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/pilgrims.dart';
import 'package:mavensfly/data/models/travel_package.dart';
import 'package:mavensfly/data/repositories.dart'
    show packagesProvider, paymentSettingsProvider;
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/combined_receipt_dialog.dart';
import 'package:mavensfly/features/admin/fx_payment_dialog.dart';
import 'package:mavensfly/features/admin/traveller_invoice.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart';
import 'package:mavensfly/features/admin/widgets/fx_convert.dart'
    show EntryDateButton;

String _ymd(DateTime d) => d.toUtc().add(const Duration(hours: 5))
    .toIso8601String()
    .substring(0, 10);

/// The API as the server answers it. The Daily ROE is [today] for today
/// and [before] for any earlier day, unless [daily] says otherwise.
class _Fx extends FxApi {
  _Fx({
    this.canOverride = true,
    this.today = '78',
    this.before = '77',
    this.fail = false,
    this.hold,
    this.currencies,
    this.alwaysAskWhy = false,
    this.dayOf = _ymd,
  });
  /// How "today" is written in a request: the Pakistan day (the invoice
  /// editor), or the calendar day picked (the payment screen).
  final String Function(DateTime) dayOf;
  final bool canOverride;
  final String today;
  final String before;
  bool fail;
  Completer<void>? hold;
  final List<FxCurrency>? currencies;

  /// A server whose Daily ROE moved since the screen read it: any rate
  /// typed needs a reason.
  final bool alwaysAskWhy;
  final rateCalls = <String>[];
  final applyCalls = <Map<String, String>>[];

  String _dayOf(String date) =>
      date.isEmpty ? dayOf(DateTime.now()) : date;
  String _dailyOf(String day) => day == dayOf(DateTime.now()) ? today : before;

  @override
  Future<FxOverview> overview() async => FxOverview(
      currencies: currencies ??
          const [
            FxCurrency('PKR', 'Pakistani Rupee', 'Rs', 0),
            FxCurrency('SAR', 'Saudi Riyal', 'SAR', 2),
            FxCurrency('USD', 'US Dollar', r'$', 2),
          ]);

  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async {
    rateCalls.add('$currency@$date');
    if (hold != null) await hold!.future;
    if (fail) throw const FxFailure('Could not reach the server. Try again.');
    if (currency == 'PKR') return const FxStamp();
    final r = _dailyOf(_dayOf(date));
    return FxStamp(
        currency: currency,
        rate: r,
        source: r.isEmpty ? '' : 'daily',
        missing: r.isEmpty,
        canOverride: canOverride);
  }

  @override
  Future<FxStamp> apply(String currency,
      {String date = '',
      String rate = '',
      String reason = '',
      String document = ''}) async {
    applyCalls.add({'date': date, 'rate': rate, 'reason': reason});
    final day = _dayOf(date);
    final daily = _dailyOf(day);
    if (rate.isNotEmpty &&
        (alwaysAskWhy || rate != daily) &&
        reason.trim().length < 3) {
      throw const FxFailure('Say why the rate was changed.');
    }
    // The rest of the save (month lock, ledger) is not under test here.
    throw FxFailure('STAMPED ${rate.isEmpty ? daily : rate} for $day');
  }
}

const _accounts = StaffMember(
  email: 'accounts.desk@example.test',
  name: 'Nida Akram',
  department: Department.accounts,
  enabled: true,
  perms: {
    'invoices.view': true,
    'invoices.create': true,
    'invoices.edit': true,
    'accounts.view': true,
  },
  permsConfigured: true,
);

const _package = TravelPackage(
  id: 'pk1',
  category: PackageCategory.umrah,
  title: 'Economy Umrah 14 nights',
  subtitle: '',
  pricePkr: 77000,
  nights: 14,
  inclusions: [],
);

Future<void> _openEditor(WidgetTester t, _Fx fx,
    {List<TravelPackage> packages = const []}) async {
  t.view.physicalSize = const Size(1280, 2600);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  final container = ProviderContainer(overrides: [
    staffSelfProvider.overrideWith((ref) => Stream.value(_accounts)),
    partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
    docSettingsProvider.overrideWith((ref) => Stream.value(null)),
    paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
    packagesProvider.overrideWith((ref) => Stream.value(packages)),
    fxApiProvider.overrideWithValue(fx),
  ]);
  addTearDown(container.dispose);
  container.listen(staffSelfProvider, (_, _) {});
  // The console keeps the package list open while it runs.
  container.listen(packagesProvider, (_, _) {});
  await t.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showInvoiceEditor(context, container),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await t.pump();
  await t.tap(find.text('open'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.enterText(
      find.widgetWithText(TextField, 'Customer name *'), 'Bilal Ahmed');
}

Future<void> _choose(WidgetTester t, String cur) async {
  await t.ensureVisible(find.byKey(const ValueKey('invoice-currency')));
  await t.tap(find.byKey(const ValueKey('invoice-currency')));
  await t.pumpAndSettle();
  await t.tap(find.text(cur).last);
  await t.pumpAndSettle();
}

String _note(WidgetTester t) =>
    t.widget<Text>(find.byKey(const ValueKey('invoice-fx-note'))).data ?? '';

String? _footer(WidgetTester t) {
  final f = find.byKey(const ValueKey('invoice-fx-pkr'));
  return f.evaluate().isEmpty ? null : t.widget<Text>(f).data;
}

Finder _priceBox(int i, String cur) => find.descendant(
    of: find.widgetWithText(MoneyField, 'Price $cur').at(i),
    matching: find.byType(TextField));

Future<void> _line(WidgetTester t, int i, String title, String price,
    {String cur = 'SAR', String? qty}) async {
  final desc = find.widgetWithText(TextField, 'Item ${i + 1} description');
  await t.ensureVisible(desc);
  await t.enterText(desc, title);
  if (qty != null) {
    await t.enterText(find.widgetWithText(TextField, 'Qty').at(i), qty);
  }
  await t.enterText(_priceBox(i, cur), price);
  await t.pumpAndSettle();
}

Future<void> _rate(WidgetTester t, String text) async {
  await t.ensureVisible(find.byKey(const ValueKey('invoice-fx-rate')));
  await t.enterText(find.byKey(const ValueKey('invoice-fx-rate')), text);
  await t.pumpAndSettle();
}

Future<void> _save(WidgetTester t) async {
  await t.tap(find.byKey(const ValueKey('invoice-save')));
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
  await t.pumpAndSettle();
}

String _priceText(WidgetTester t, int i, String cur) =>
    t.widget<TextField>(_priceBox(i, cur)).controller!.text;

/// The words of a PDF, or null where pdftotext is not installed.
String? _words(List<int> bytes) {
  final f = File('${Directory.systemTemp.path}/calc_inv_${bytes.length}.pdf')
    ..writeAsBytesSync(bytes);
  try {
    final r = Process.runSync('pdftotext', ['-layout', f.path, '-']);
    return r.exitCode == 0 ? '${r.stdout}' : null;
  } catch (_) {
    return null;
  } finally {
    f.deleteSync();
  }
}

void main() {
  group('the rate of a back-dated SAR invoice (MONEY-1, MONEY-2, SCR-2, D6)',
      () {
    testWidgets(
        'the date changed after SAR is chosen: that day\'s rate is asked, '
        'named for its day, and the invoice is stamped for that day',
        (t) async {
      final fx = _Fx();
      await _openEditor(t, fx);
      await _choose(t, 'SAR');
      expect(_note(t), contains("1 SAR = PKR 78 (today's Daily ROE)"));
      final back = DateTime.now().subtract(const Duration(days: 3));
      final day = DateTime(back.year, back.month, back.day);
      t
          .widget<EntryDateButton>(find.byKey(const ValueKey('invoice-date')))
          .onPicked(day);
      await t.pumpAndSettle();
      expect(fx.rateCalls.last, 'SAR@${_ymd(day)}',
          reason: 'the rate of the invoice\'s own day is asked again');
      final words = DateFormat(
              day.year == DateTime.now().year ? 'd MMM' : 'd MMM y')
          .format(day);
      expect(_note(t), contains('1 SAR = PKR 77 (the Daily ROE for $words)'));
      expect(_note(t), isNot(contains("today's")));
      expect(find.text('77 (Daily ROE)'), findsOneWidget);
      // Typing the rate shown is not "another rate": no reason is asked.
      await _rate(t, '77');
      expect(find.byKey(const ValueKey('invoice-fx-reason')), findsNothing);
      await _rate(t, '');
      await _line(t, 0, 'Umrah visa', '450');
      expect(_footer(t), startsWith('PKR 34,650 at 1 SAR = PKR 77'));
      await _save(t);
      expect(fx.applyCalls.single['date'], _ymd(day),
          reason: 'stamped for the day it was shown for, not today');
      expect(find.textContaining('STAMPED 77 for ${_ymd(day)}'), findsOneWidget);
    });

    testWidgets('the server asks why a rate is typed: the box to say why is '
        'shown', (t) async {
      // The same Daily ROE every day: only the server's answer matters.
      final fx = _Fx(alwaysAskWhy: true, before: '78');
      await _openEditor(t, fx);
      await _choose(t, 'SAR');
      await _rate(t, '78');
      expect(find.byKey(const ValueKey('invoice-fx-reason')), findsNothing);
      await _line(t, 0, 'Umrah visa', '450');
      await _save(t);
      expect(find.byKey(const ValueKey('invoice-fx-reason')), findsOneWidget);
      expect(find.textContaining('Say why this rate is used'), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('invoice-fx-reason')),
          'Agreed with the agent');
      await _save(t);
      expect(fx.applyCalls.last['reason'], 'Agreed with the agent');
      expect(find.textContaining('STAMPED 78'), findsOneWidget);
    });

    testWidgets('after "Say why", the rate is cleared to use the Daily ROE: '
        'no reason is asked (RV-INV-3)', (t) async {
      final fx = _Fx(alwaysAskWhy: true, before: '78');
      await _openEditor(t, fx);
      await _choose(t, 'SAR');
      await _rate(t, '78');
      await _line(t, 0, 'Umrah visa', '450');
      await _save(t);
      expect(find.byKey(const ValueKey('invoice-fx-reason')), findsOneWidget);
      await _rate(t, '');
      expect(find.byKey(const ValueKey('invoice-fx-reason')), findsNothing,
          reason: 'no rate is typed, so there is nothing to give a reason for');
      await _save(t);
      expect(find.textContaining('Say why this rate is used'), findsNothing);
      expect(fx.applyCalls.last['rate'], '', reason: 'the Daily ROE is asked');
      expect(find.textContaining('STAMPED 78'), findsOneWidget);
      // Typing a rate again brings the server's question back.
      await _rate(t, '78');
      expect(find.byKey(const ValueKey('invoice-fx-reason')), findsOneWidget);
    });
  });

  group('lines turned from rupees follow the invoice\'s one rate (MONEY-4, '
      'SCR-1, D3) and the package list says the SAR price (SCR-8a)', () {
    Future<void> openPackages(WidgetTester t) async {
      await _openEditor(t, _Fx(today: '77'), packages: const [_package]);
      await _choose(t, 'SAR');
      await t.ensureVisible(
          find.byKey(const ValueKey('invoice-add-umrahPackage')));
      await t.tap(find.byKey(const ValueKey('invoice-add-umrahPackage')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('svc-package')));
      await t.pumpAndSettle();
    }

    testWidgets('the package list says what a rupee package comes to in SAR',
        (t) async {
      await openPackages(t);
      expect(
          find.textContaining(
              'PKR 77,000 (about SAR 1,000 at 1 SAR = PKR 77)'),
          findsWidgets);
    });

    testWidgets('a rupee package added at 77, then 80 typed: the line is '
        'turned again from its rupees', (t) async {
      await openPackages(t);
      await t.tap(find.textContaining('Economy Umrah 14 nights').last);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('svc-add')));
      await t.pumpAndSettle();
      expect(_priceText(t, 0, 'SAR'), '1000');
      expect(_footer(t), startsWith('PKR 77,000 at 1 SAR = PKR 77'));
      await _rate(t, '80');
      expect(_priceText(t, 0, 'SAR'), '962.5',
          reason: 'PKR 77,000 at 80, not SAR 1,000 kept from 77');
      expect(_footer(t), startsWith('PKR 77,000 at 1 SAR = PKR 80'));
      // A price typed over by hand is the desk's own and stays.
      await t.enterText(_priceBox(0, 'SAR'), '990');
      await t.pumpAndSettle();
      await _rate(t, '75');
      expect(_priceText(t, 0, 'SAR'), '990');
    });
  });

  group('the rupees shown are the rupees posted (MONEY-6, MONEY-8)', () {
    testWidgets('each line is qty × SAR × rate, rounded once', (t) async {
      final fx = _Fx();
      await _openEditor(t, fx);
      await _choose(t, 'SAR');
      await _rate(t, '75.555');
      await t.tap(find.text('Add line'));
      await t.pumpAndSettle();
      await _line(t, 0, 'Visa', '450.55', qty: '3');
      await _line(t, 1, 'Ziyarat', '333.33');
      // 102,123.92 + 25,184.75 (the old footer said 127,308.66 while the
      // ledger was posted 127,308.68).
      expect(_footer(t), startsWith('PKR 127,308.67 at 1 SAR = PKR 75.555'));
    });
  });

  group('a rate the server would refuse is refused on the screen (MONEY-7, '
      'D16, SCR-8b)', () {
    testWidgets('seven decimals, a decimal comma and letters', (t) async {
      final fx = _Fx();
      await _openEditor(t, fx);
      await _choose(t, 'SAR');
      await _line(t, 0, 'Umrah visa', '450');
      await _rate(t, '75.1234567');
      expect(find.textContaining('at most six decimal places'), findsWidgets);
      expect(_footer(t), isNull, reason: 'no rupees at a rate not used');
      await _save(t);
      expect(
          find.textContaining('Rate of exchange: Write the rate with at most '
              'six decimal places'),
          findsOneWidget);
      expect(fx.applyCalls, isEmpty, reason: 'refused before the server');
      await _rate(t, '77,5');
      expect(find.textContaining('full stop'), findsWidgets);
      expect(_footer(t), isNull, reason: '77,5 is not 775');
      // A space is not a decimal point either (RV-INV-2).
      for (final spaced in ['77 5', '7 7']) {
        await _rate(t, spaced);
        expect(find.textContaining('without spaces'), findsWidgets,
            reason: spaced);
        expect(_footer(t), isNull, reason: '$spaced is not 775 or 77');
      }
      await _save(t);
      expect(find.textContaining('Rate of exchange: Write the rate without '
          'spaces'), findsOneWidget);
      expect(fx.applyCalls, isEmpty, reason: 'refused before the server');
      await _rate(t, 'abc');
      expect(find.textContaining('Write the rate as a number'), findsWidgets);
      expect(_footer(t), isNull);
      expect(_note(t), isNot(contains('Daily ROE),')));
    });
  });

  group('the rate note says what is true (SCR-3, SCR-4)', () {
    testWidgets('a login that may not type a rate is told whom to ask',
        (t) async {
      final fx = _Fx(canOverride: false, today: '', before: '');
      await _openEditor(t, fx);
      await _choose(t, 'SAR');
      expect(_note(t), contains('Ask the accounts manager or the CEO'));
      await _line(t, 0, 'Umrah visa', '450');
      await _save(t);
      expect(find.textContaining('Ask the accounts manager or the CEO to add '
          'it in Daily ROE Management, then save.'), findsOneWidget);
      expect(find.textContaining('Type the rate of exchange'), findsNothing);
    });

    testWidgets('a rate that could not be read is not "no Daily ROE", and '
        'can be asked again', (t) async {
      final fx = _Fx(fail: true);
      await _openEditor(t, fx);
      await _choose(t, 'SAR');
      expect(_note(t), contains('could not be read'));
      expect(_note(t), isNot(contains('There is no')));
      fx.fail = false;
      await t.tap(find.byKey(const ValueKey('invoice-fx-retry')));
      await t.pumpAndSettle();
      expect(_note(t), contains("1 SAR = PKR 78 (today's Daily ROE)"));
    });

    testWidgets('Save while the rate is still being read says to wait',
        (t) async {
      final fx = _Fx(hold: Completer<void>());
      await _openEditor(t, fx);
      await _choose(t, 'SAR');
      await _line(t, 0, 'Umrah visa', '450');
      await _save(t);
      expect(find.textContaining('still being read'), findsOneWidget);
      fx.hold!.complete();
      await t.pumpAndSettle();
    });
  });

  group('the boxes of a SAR invoice speak SAR (SCR-5, SCR-6)', () {
    testWidgets('the discount refusal names the SAR box; tax previews SAR',
        (t) async {
      final fx = _Fx();
      await _openEditor(t, fx);
      await _choose(t, 'SAR');
      expect(t.widget<MoneyField>(find.widgetWithText(MoneyField, 'Tax / fees'))
          .currency, 'SAR');
      await _line(t, 0, 'Umrah visa', '450');
      await t.enterText(
          find.descendant(
              of: find.widgetWithText(MoneyField, 'Discount SAR'),
              matching: find.byType(TextField)),
          '12x');
      await _save(t);
      expect(find.textContaining('Discount SAR:'), findsOneWidget);
      expect(find.textContaining('Discount PKR'), findsNothing);
    });
  });

  group('the currencies offered are the ones switched on (D15)', () {
    testWidgets('AED only when switched on; USD not when switched off',
        (t) async {
      await _openEditor(t, _Fx());
      await t.tap(find.byKey(const ValueKey('invoice-currency')));
      await t.pumpAndSettle();
      expect(find.text('AED'), findsNothing);
      expect(find.text('USD'), findsWidgets);
    });
    testWidgets('a currency switched on in Daily ROE is offered', (t) async {
      await _openEditor(
          t,
          _Fx(currencies: const [
            FxCurrency('PKR', 'Pakistani Rupee', 'Rs', 0),
            FxCurrency('SAR', 'Saudi Riyal', 'SAR', 2),
            FxCurrency('USD', 'US Dollar', r'$', 2, active: false),
            FxCurrency('AED', 'UAE Dirham', 'AED', 2),
          ]));
      await t.tap(find.byKey(const ValueKey('invoice-currency')));
      await t.pumpAndSettle();
      expect(find.text('AED'), findsWidgets);
      expect(find.text('USD'), findsNothing);
    });
  });

  group('a quantity is a whole number of at least 1 (INV-7)', () {
    testWidgets('0.4 is refused, not saved as 0', (t) async {
      await _openEditor(t, _Fx());
      await _line(t, 0, 'Umrah visa', '45000', cur: 'PKR', qty: '0.4');
      await _save(t);
      expect(find.textContaining('Line 1 quantity: The quantity is a whole '
          'number of at least 1'), findsOneWidget);
    });
    testWidgets('2.5 counts nothing in the total, as the save refuses it',
        (t) async {
      await _openEditor(t, _Fx());
      await _line(t, 0, 'Hotel', '10000', cur: 'PKR', qty: '2.5');
      expect(find.text('Whole number'), findsOneWidget);
      await _save(t);
      expect(find.textContaining('Line 1 quantity:'), findsOneWidget);
    });
  });

  group('the combined receipt leaves SAR invoices out (INV-2)', () {
    testWidgets('only the rupee invoice is offered, and the SAR one is '
        'said', (t) async {
      t.view.physicalSize = const Size(1280, 1600);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      const pkr = InvoiceDoc(
          id: 'p1',
          number: 'MF-INV-20261210-0101',
          partyType: 'b2b',
          agentId: 'ag1',
          customerName: 'Karwan Travels Lahore',
          phone: '',
          dept: 'umrah',
          items: [InvoiceItem(title: 'Umrah package', unitPkr: 100000)]);
      const sar = InvoiceDoc(
          id: 's1',
          number: 'MF-INV-20261212-0102',
          partyType: 'b2b',
          agentId: 'ag1',
          customerName: 'Karwan Travels Lahore',
          phone: '',
          dept: 'hotels',
          currency: 'SAR',
          fxRate: '75',
          totalFx: 1000,
          rateSource: 'daily',
          items: [InvoiceItem(title: 'Hotel', unitPkr: 75000, unitFx: 1000)]);
      await t.pumpWidget(ProviderScope(
        overrides: [
          invoicesProvider.overrideWith((ref) => Stream.value(const [pkr, sar])),
          partiesProvider.overrideWith((ref) => Stream.value(const [
                Party(id: 'ag1', name: 'Karwan Travels Lahore', type: 'agent'),
              ])),
          finAccountsProvider.overrideWith((ref) => Stream.value(const [
                FinAccount(
                    id: 'bank',
                    name: 'Bank Account',
                    type: AccountType.asset,
                    isCash: true),
              ])),
        ],
        child: MaterialApp(
          theme: consoleTheme(cc, AppTheme.console),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showCombinedReceipt(context, startWith: pkr),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await t.pump();
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('combined-row-p1')), findsOneWidget);
      expect(find.byKey(const ValueKey('combined-row-s1')), findsNothing);
      expect(
          find.textContaining('SAR invoices are paid with Receive payment '
              '(SAR) on the invoice'),
          findsOneWidget);
    });
  });

  group('a SAR payment is previewed at the rate of the day received (INV-6)',
      () {
    testWidgets('an earlier day is chosen: its rate is asked and used',
        (t) async {
      t.view.physicalSize = const Size(1000, 1400);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      final fx = _Fx(
          today: '78',
          before: '76',
          dayOf: (d) => d.toIso8601String().substring(0, 10));
      const doc = InvoiceDoc(
          id: 'i9',
          number: 'MF-INV-20261210-0109',
          customerName: 'Karwan Travels Lahore',
          phone: '',
          dept: 'hotels',
          currency: 'SAR',
          fxRate: '75',
          totalFx: 1000,
          rateSource: 'daily',
          items: [InvoiceItem(title: 'Hotel', unitPkr: 75000, unitFx: 1000)]);
      await t.pumpWidget(ProviderScope(
        overrides: [
          fxApiProvider.overrideWithValue(fx),
          finAccountsProvider.overrideWith((ref) => Stream.value(const [
                FinAccount(
                    id: 'bank',
                    name: 'Bank Account',
                    type: AccountType.asset,
                    isCash: true),
              ])),
        ],
        child: MaterialApp(
          theme: consoleTheme(cc, AppTheme.console),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showForeignPayment(context, doc),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await t.pump();
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      String preview() =>
          t.widget<Text>(find.byKey(const ValueKey('fx-payment-preview'))).data ??
          '';
      expect(preview(), contains('Worth Rs 78,000 today'));
      final back = DateTime.now().subtract(const Duration(days: 4));
      final day = DateTime(back.year, back.month, back.day);
      t
          .widget<EntryDateButton>(find.byKey(const ValueKey('fx-payment-date')))
          .onPicked(day);
      await t.pumpAndSettle();
      expect(fx.rateCalls.last, 'SAR@${day.toIso8601String().substring(0, 10)}');
      expect(preview(), contains('Worth Rs 76,000 on'));
      expect(preview(), contains('Exchange gain of Rs 1,000 will be posted.'));
    });
  });

  group('billing travellers onto a SAR invoice asks the SAR price', () {
    testWidgets('the price box says SAR, not PKR', (t) async {
      t.view.physicalSize = const Size(1144, 1400);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      const booking = ConfirmedBooking(
          number: 'MF-BKG-9',
          customerName: 'Karwan Travels Lahore',
          invoiceNumber: 'MF-INV-20261212-0102',
          pilgrims: [Pilgrim(name: 'Ali Raza', passportNumber: 'AB1234567')]);
      const sar = InvoiceDoc(
          id: 's1',
          number: 'MF-INV-20261212-0102',
          customerName: 'Karwan Travels Lahore',
          phone: '',
          dept: 'hotels',
          currency: 'SAR',
          fxRate: '75',
          totalFx: 1000,
          items: [InvoiceItem(title: 'Hotel', unitPkr: 75000, unitFx: 1000)]);
      await t.pumpWidget(ProviderScope(
        child: MaterialApp(
          theme: consoleTheme(cc, AppTheme.console),
          home: const Scaffold(
              body: BillTravellersDialog(booking: booking, invoice: sar)),
        ),
      ));
      await t.pumpAndSettle();
      expect(find.text('Price for each traveller (SAR)'), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('bill-price')), '450');
      await t.pumpAndSettle();
      expect(find.text('1 line of SAR 450 = SAR 450 added to the invoice.'),
          findsOneWidget);
    });
  });

  group('the PDF of a SAR invoice is in SAR (D12, D19, MONEY-4)', () {
    test('SAR prices and totals, one rate, and the rupee total', () async {
      final doc = InvoiceDoc(
        number: 'MF-INV-20261215-0007',
        customerName: 'Bilal Ahmed',
        phone: '',
        dept: 'hotels',
        currency: 'SAR',
        fxRate: '75',
        totalFx: 1450,
        discountFx: 50,
        discountPkr: 3750,
        rateSource: 'daily',
        createdAt: DateTime(2026, 12, 15),
        items: const [
          InvoiceItem(
              title: 'Hotel · Swissotel Al Maqam',
              qty: 2,
              unitPkr: 37500,
              unitFx: 500,
              details: [
                ItemDetail('Hotel', 'Swissotel Al Maqam'),
                // A booking's own rate, and a rate a rupee line was
                // turned at: neither is the invoice's.
                ItemDetail('Rate of exchange',
                    'SAR 1 = PKR 80 (SAR 1,000 = PKR 80,000)'),
              ]),
          InvoiceItem(
              title: 'Visa · Umrah',
              unitPkr: 37500,
              unitFx: 500,
              details: [
                ItemDetail('Visa type', 'Umrah'),
                ItemDetail('ROE', '1 SAR = PKR 77'),
              ]),
        ],
      );
      final words = _words(await buildInvoicePdfBytes(doc, docSettings: const {}));
      if (words == null) return markTestSkipped('pdftotext is not installed');
      final flat = words.replaceAll(RegExp(r'\s+'), ' ');
      expect(flat, contains('Price (SAR)'));
      expect(flat, contains('Total (SAR)'));
      expect(flat, contains('SAR 1,500'));
      expect(flat, contains('SAR -50'));
      expect(flat, contains('SAR 1,450'));
      expect(flat, contains('Rate of exchange: 1 SAR = PKR 75'));
      expect(flat, contains('Total in PKR PKR 108,750'));
      expect(flat, isNot(contains('PKR 80')));
      expect(flat, isNot(contains('1 SAR = PKR 77')));
    });

    test('a SAR line at 0 (complimentary) keeps the PDF in SAR (RV-INV-4)',
        () async {
      // As the editor saves it: the line at 0 has no SAR price stored.
      final doc = InvoiceDoc.fromMap('s9', const InvoiceDoc(
        number: 'MF-INV-20261215-0009',
        customerName: 'Bilal Ahmed',
        phone: '',
        dept: 'hotels',
        currency: 'SAR',
        fxRate: '77',
        totalFx: 900,
        rateSource: 'daily',
        items: [
          InvoiceItem(title: 'Umrah visa', qty: 2, unitPkr: 34650, unitFx: 450),
          InvoiceItem(title: 'Ziyarat (complimentary)', unitPkr: 0),
        ],
      ).toMap());
      expect(doc.items.last.unitFx, 0);
      final words = _words(await buildInvoicePdfBytes(doc, docSettings: const {}));
      if (words == null) return markTestSkipped('pdftotext is not installed');
      final flat = words.replaceAll(RegExp(r'\s+'), ' ');
      expect(flat, contains('Price (SAR)'));
      expect(flat, contains('Ziyarat (complimentary) 1 0 0'));
      expect(flat, contains('Total SAR 900'));
      expect(flat, contains('Total in PKR PKR 69,300'));
      expect(flat, isNot(contains('Price (PKR)')));
    });

    test('a SAR invoice made from a quotation (no SAR prices) prints in '
        'rupees as before', () async {
      const doc = InvoiceDoc(
        number: 'MF-INV-20261215-0010',
        customerName: 'Bilal Ahmed',
        phone: '',
        dept: 'umrah',
        currency: 'SAR',
        fxRate: '75',
        totalFx: 1000,
        items: [InvoiceItem(title: 'Umrah package', unitPkr: 75000)],
      );
      final words = _words(await buildInvoicePdfBytes(doc, docSettings: const {}));
      if (words == null) return markTestSkipped('pdftotext is not installed');
      final flat = words.replaceAll(RegExp(r'\s+'), ' ');
      expect(flat, contains('Price (PKR)'));
      expect(flat, contains('SAR 1,000 at 1 SAR = PKR 75'));
    });

    test('a rupee invoice prints as before', () async {
      const doc = InvoiceDoc(
        number: 'MF-INV-20261215-0008',
        customerName: 'Bilal Ahmed',
        phone: '',
        dept: 'hotels',
        items: [InvoiceItem(title: 'Hotel', qty: 2, unitPkr: 37500)],
      );
      final words = _words(await buildInvoicePdfBytes(doc, docSettings: const {}));
      if (words == null) return markTestSkipped('pdftotext is not installed');
      final flat = words.replaceAll(RegExp(r'\s+'), ' ');
      expect(flat, contains('Price (PKR)'));
      expect(flat, contains('PKR 75,000'));
      expect(flat, isNot(contains('Rate of exchange')));
    });

    // Release 24, papers review minor 20: the day the money came in is on
    // the paper (a correction can move it), and the dollars of the total
    // are the dollars of the line, not a second figure rounded to two.
    test('a receipt prints the day the money came in, and its dollars once',
        () async {
      final doc = InvoiceDoc(
        number: 'MF-RCP-261219-0001-P50000',
        kind: 'receipt',
        customerName: 'Bilal Ahmed',
        phone: '',
        dept: 'umrah',
        currency: 'USD',
        fxRate: '281.35',
        totalFx: 177.7146,
        items: const [
          InvoiceItem(
              title: 'Payment against MF-INV-261219-0001: USD 177.7146',
              unitPkr: 50000),
        ],
        paidPkr: 50000,
        status: 'paid',
        paymentMethod: 'Bank Transfer',
        relatedNumber: 'MF-INV-261219-0001',
        paidAt: DateTime(2026, 12, 21),
        createdAt: DateTime(2026, 12, 22),
      );
      final words = _words(await buildInvoicePdfBytes(doc, docSettings: const {}));
      if (words == null) return markTestSkipped('pdftotext is not installed');
      final flat = words.replaceAll(RegExp(r'\s+'), ' ');
      expect(flat, contains('Date: 22 December 2026'));
      expect(flat, contains('Received on: 21 December 2026'));
      expect(flat, contains('USD 177.7146 at 1 USD = PKR 281.35'));
      expect(flat, isNot(contains('USD 177.71 ')));
      // Whole dollars keep two decimals; two decimals stay two.
      expect(fxTotalText(200), '200.00');
      expect(fxTotalText(276.44), '276.44');
      expect(fxTotalText(276.4439), '276.4439');
      expect(fxTotalText(177.7), '177.70');
      // An invoice (not a receipt) prints its date alone, as before.
      final invoice = InvoiceDoc.fromMap('i', {
        ...doc.toMap(),
        'kind': 'invoice',
        'number': 'MF-INV-261219-0001',
      });
      final again = _words(
          await buildInvoicePdfBytes(invoice, docSettings: const {}));
      expect(again!.replaceAll(RegExp(r'\s+'), ' '),
          isNot(contains('Received on')));
    });
  });
}
