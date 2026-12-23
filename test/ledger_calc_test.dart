// Ledger calculations the calculation audit confirmed by running code:
// vendor bills after the sub-head sync, payments awaiting approval,
// voiding a foreign vendor payment, balance checks at the paisa, Bank &
// Cash month figures, journal lines on a receivable or payable account,
// Gross Profit, report periods, and a head account's General Ledger.
// Made-up vendors, agents and amounts only.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/vendor_payables.dart';
import 'package:mavensfly/data/voucher_party.dart' show planJournalVoucher;
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_journal.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/general_ledger.dart';
import 'package:mavensfly/features/admin/vendor_payment_dialog.dart';
import 'package:mavensfly/features/admin/widgets/profit_gate.dart';

/// The default chart, as a fresh console seeds it.
final chart = [
  for (final e in kDefaultAccounts.entries)
    FinAccount.fromMap(e.key, e.value.toMap()),
];
final byId = {for (final a in chart) a.id: a};

FinTxn tx(String id, VoucherType v, String dr, String cr, num pkr,
        {DateTime? at,
        String? party,
        bool approved = true,
        bool voided = false,
        String billId = '',
        String payGroup = '',
        String currency = 'PKR',
        double fxRate = 1,
        num amountFx = 0,
        String ref = '',
        String description = ''}) =>
    FinTxn(
        id: id,
        voucher: v,
        date: at ?? DateTime(2026, 12, 2, 10),
        debitAccountId: dr,
        creditAccountId: cr,
        amountPkr: pkr,
        partyId: party,
        refNo: ref.isEmpty ? id : ref,
        description: description,
        approved: approved,
        voided: voided,
        billId: billId,
        payGroup: payGroup,
        currency: currency,
        fxRate: fxRate,
        amountFx: amountFx);

const hijaz = Party(id: 'V1', name: 'Hijaz Hotels', type: 'vendor', code: 'VN-0101');
const zamzam = Party(id: 'AG1', name: 'Zamzam Travels', type: 'agent', code: 'AG-0201');
const bilal = Party(id: 'CU1', name: 'Bilal Hussain', type: 'customer', code: 'CU-0301');

class _FakeVoider implements VoucherVoidWriter {
  final voided = <String>[];
  @override
  Future<void> voidTogether(List<FinTxn> vouchers,
      {required String logAs}) async {
    voided.addAll([for (final v in vouchers) v.id]);
  }
}

class _NoPayments implements VendorPaymentWriter {
  @override
  Future<void> post(String vendorId, List<FinTxn> vouchers,
      {required String logAs}) async {}
}

const _boss = StaffMember(
    email: 'ceo.desk@example.test',
    name: 'Made-up CEO',
    department: Department.superAdmin,
    enabled: true);

Future<void> _pump(WidgetTester t, Widget home,
    {List<FinTxn> txns = const [],
    List<Party> parties = const [hijaz, zamzam, bilal],
    List<FinAccount>? accounts,
    List<Object> extra = const [],
    Size size = const Size(1400, 1100)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_boss)),
      finPermsProvider.overrideWithValue(
          const FinanceUser(email: 'ceo.desk@example.test', admin: true)),
      finAccountsProvider
          .overrideWith((ref) => Stream.value(accounts ?? chart)),
      finTxnsProvider.overrideWith((ref) => Stream.value(txns)),
      partiesProvider.overrideWith((ref) => Stream.value(parties)),
      profitReportsVisibleProvider.overrideWithValue(true),
      profitVisibleProvider.overrideWithValue(false),
      vendorPaymentWriterProvider.overrideWithValue(_NoPayments()),
      ...extra.cast(),
    ],
    child: MaterialApp(
        theme: consoleTheme(cc, AppTheme.console),
        home: Scaffold(body: home)),
  ));
  await t.pumpAndSettle();
}

/// Opens the account search of [field], types [query], chooses [id].
Future<void> _pickAccount(
    WidgetTester t, String field, String query, String id) async {
  await t.tap(find.byKey(ValueKey(field)));
  await t.pumpAndSettle();
  await t.enterText(
      find.descendant(
          of: find.byType(Dialog).last, matching: find.byType(TextField)).first,
      query);
  await t.pumpAndSettle();
  await t.tap(find.byKey(ValueKey('account-option-$id')));
  await t.pumpAndSettle();
}

void main() {
  group('L1 a vendor bill after the sub-head sync', () {
    // SAR 2,400 at 280.5; USD... kept in SAR here: SAR 1,000 at 75.
    final billB1 = tx('B1', VoucherType.bill, 'cos_hotels', 'ap', 75000,
        party: 'V1',
        currency: 'SAR',
        fxRate: 75,
        amountFx: 1000,
        ref: 'MF-INV-1-COST-1');
    // Paid in full through Pay a vendor; the sync then moved the debit
    // from 'ap' to the vendors' sub-head.
    final paid = tx('PV-1-1', VoucherType.payment, 'ap_vendors', 'bank', 75000,
        party: 'V1',
        currency: 'SAR',
        fxRate: 75,
        amountFx: 1000,
        billId: 'B1',
        payGroup: 'PV-1');

    test('the paid bill stays paid and cannot be paid again', () {
      final b = vendorPayables([billB1, paid], 'V1').single;
      expect((b.paid, b.outstanding, b.settled), (1000, 0, true));
      expect(allocationProblem([(bill: b, amount: 1000)]),
          contains('already settled'));
      // The screen now agrees with the vendor's ledger balance.
      expect(partyBalance(hijaz, [billB1, paid]), 0);
    });

    test('a payment naming no bill, re-filed, still counts against the '
        'oldest bill', () {
      final loose = tx('PMT-3', VoucherType.payment, 'ap_vendors', 'cash',
          30000,
          party: 'V1');
      final b = vendorPayables([billB1, loose], 'V1').single;
      expect((b.earlier, b.outstanding), (400, 600));
    });

    testWidgets('Pay a vendor does not list the paid bill', (t) async {
      await _pump(t, const VendorPaymentDialog(), txns: [billB1, paid]);
      await t.enterText(find.byKey(const ValueKey('vpay-search')), 'hijaz');
      await t.pump();
      expect(find.text('Nothing outstanding'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('vpay-vendor-V1')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('vpay-none')), findsOneWidget);
      expect(find.byKey(const ValueKey('vpay-bill-B1')), findsNothing);
    });
  });

  group('L12 a payment awaiting approval', () {
    final bill = tx('B7', VoucherType.bill, 'cos_hotels', 'ap', 64000,
        party: 'V1', ref: 'MF-INV-7-COST-1');
    final waiting = tx('PV-7-1', VoucherType.payment, 'ap', 'bank', 40000,
        party: 'V1', billId: 'B7', payGroup: 'PV-7', approved: false);

    test('is not counted as paid, and is not paid a second time', () {
      final b = vendorPayables([bill, waiting], 'V1').single;
      // Outstanding is what the vendor's balance says.
      expect(b.outstanding, partyBalance(hijaz, [bill, waiting]));
      expect((b.paid, b.outstanding, b.pending, b.payable),
          (0, 64000, 40000, 24000));
      expect(allocationProblem([(bill: b, amount: 30000)]),
          contains('awaiting approval'));
      expect(allocationProblem([(bill: b, amount: 24000)]), isNull);
    });

    testWidgets('the bill says what is awaiting approval', (t) async {
      await _pump(t, const VendorPaymentDialog(vendorId: 'V1'),
          txns: [bill, waiting]);
      expect(find.byKey(const ValueKey('vpay-pending-B7')), findsOneWidget);
      expect(find.textContaining('PKR 40000 awaiting approval'),
          findsOneWidget);
      await t.tap(find.byKey(const ValueKey('vpay-tick-B7')));
      await t.pump();
      expect(t.widget<Text>(find.byKey(const ValueKey('vpay-sel-due'))).data,
          'PKR 24000');
    });
  });

  group('L10 voiding a foreign vendor payment', () {
    // Elaf Hotels: SAR 1,800 booked at 74.6, paid in full at 75.4.
    final bill = tx('B31', VoucherType.bill, 'cos_hotels', 'ap', 134280,
        party: 'V1',
        currency: 'SAR',
        fxRate: 74.6,
        amountFx: 1800,
        ref: 'MF-INV-31-COST-1');
    final posted = buildVendorPayment(
        group: 'PV-31',
        vendorId: 'V1',
        vendorName: 'Hijaz Hotels',
        shares: [(bill: vendorPayables([bill], 'V1').single, amount: 1800)],
        cashAccountId: 'bank',
        date: DateTime(2026, 12, 9),
        method: 'Bank Transfer',
        by: 'acc@example.test',
        approved: true,
        payRate: 75.4);

    test('takes its exchange-difference journal with it', () {
      expect([for (final p in posted) '${p.id} ${p.amountPkr}'],
          ['PV-31-1 135720', 'PV-31-1-FX 1440']);
      expect([for (final t in voidsWith(posted[0], [bill, ...posted])) t.id],
          ['PV-31-1-FX']);
      // The journal alone, or a rupee payment, takes nothing with it.
      expect(voidsWith(posted[1], [bill, ...posted]), isEmpty);
      // Both voided: the vendor is owed the bill, and no exchange loss.
      final after = [
        bill,
        for (final p in posted) FinTxn.fromMap(p.id, {...p.toMap(), 'voided': true}),
      ];
      expect(partyBalance(hijaz, after), 134280);
      expect(accountDisplayBalance(byId[kFxLossId]!, after), 0);
      expect(vendorPayables(after, 'V1').single.outstanding, 1800);
    });

    testWidgets('the voucher list voids both together', (t) async {
      final voider = _FakeVoider();
      await _pump(t, const VouchersScreen(only: VoucherType.payment),
          txns: [bill, ...posted],
          extra: [voucherVoidWriterProvider.overrideWithValue(voider)]);
      await t.tap(find.byTooltip('Void voucher (kept for audit)').first);
      await t.pumpAndSettle();
      expect(
          t.widget<Text>(find.byKey(const ValueKey('void-voucher-message'))).data,
          contains('Its exchange difference FXD-PV-31-1 of Rs 1,440 is voided '
              'with it.'));
      await t.tap(find.byKey(const ValueKey('void-voucher-confirm')));
      await t.pumpAndSettle();
      expect(voider.voided, ['PV-31-1', 'PV-31-1-FX']);
    });
  });

  group('L4 balances compared at the paisa', () {
    // Three foreign sales of SAR x ROE (333 x 74.95, 1280 x 75.11,
    // 77 x 74.85), all Dr Receivable - Travel Agents. Added in the order
    // of the chart, the credits come to 126,862.59999999999 as doubles.
    final sales = [
      tx('S1', VoucherType.sale, 'ar_agents', 'sales_umrah', 24958.35, party: 'AG1'),
      tx('S2', VoucherType.sale, 'ar_agents', 'sales_tours', 96140.8, party: 'AG1'),
      tx('S3', VoucherType.sale, 'ar_agents', 'sales_visas', 5763.45, party: 'AG1'),
    ];

    test('the balance sheet is balanced', () {
      final bs = balanceSheet(chart, sales);
      expect(bs.totalAssets, 126862.6);
      expect(bs.balanced, isTrue);
    });

    testWidgets('the Trial Balance says IN BALANCE, and the Balance Sheet '
        'balances', (t) async {
      await _pump(t, const FinanceReportsScreen(), txns: sales);
      await t.tap(find.text('Trial Balance'));
      await t.pumpAndSettle();
      expect(
          find.text('IN BALANCE: debits Rs 126,862.60 equal credits '
              'Rs 126,862.60'),
          findsOneWidget);
      expect(find.textContaining('OUT OF BALANCE'), findsNothing);
      await t.tap(find.text('Close'));
      await t.pumpAndSettle();
      await t.tap(find.text('Balance Sheet'));
      await t.pumpAndSettle();
      expect(find.textContaining('Balanced'), findsOneWidget);
      expect(find.textContaining('vs L+E'), findsNothing);
    });
  });

  group('L6 Bank & Cash this month', () {
    testWidgets('counts approved entries only', (t) async {
      // This month in Pakistan, the clock voucher dates are read on.
      final now = pakistanNow();
      final day = DateTime(now.year, now.month, 1, 11);
      await _pump(t, const BankCashScreen(), txns: [
        tx('R1', VoucherType.receipt, 'cash', 'ar', 64000,
            at: day, party: 'CU1', description: 'Receipt from Bilal'),
        tx('R2', VoucherType.receipt, 'cash', 'ar', 21500,
            at: day, party: 'CU1', approved: false,
            description: 'Receipt awaiting approval'),
        tx('E1', VoucherType.expense, 'rent', 'cash', 9000,
            at: day, approved: false, description: 'Rent awaiting approval'),
      ]);
      expect(find.text('Total Rs 64,000'), findsOneWidget);
      // In this month 64,000 (not 85,500); out this month 0 (not 9,000).
      expect(find.text('Rs 85,500'), findsNothing);
      expect(find.text('Rs 9,000'), findsNothing);
      expect(find.text('Rs 64,000'), findsWidgets);
      // The recent movements list posted entries only.
      expect(find.text('Receipt awaiting approval'), findsNothing);
      expect(find.text('Rent awaiting approval'), findsNothing);
    });
  });

  group('L8 a journal line on a receivable or payable account', () {
    test('must name its party, of that side, filed under that account', () {
      String? problem(String account, String? party) => journalPartyProblem(
              [(accountId: account, partyId: party),
                (accountId: 'sales_visas', partyId: null)],
              accounts: byId,
              parties: {for (final p in [hijaz, zamzam, bilal]) p.id: p});
      expect(problem('ar_agents', null),
          'Line 1 is on Receivable - Travel Agents: choose the customer or '
          'agent it is for.');
      expect(problem('ar_agents', 'V1'), contains('is not a customer or agent'));
      expect(problem('ar_customers', 'AG1'),
          'Line 1: Zamzam Travels is filed under Receivable - Travel Agents. '
          'Choose that account for this line.');
      expect(problem('ar_agents', 'AG1'), isNull);
      expect(problem('ar', 'AG1'), isNull, reason: 'filed by the server');
      expect(problem('ap_vendors', 'V1'), isNull);
      expect(problem('sales_umrah', null), isNull);
    });

    test('a disabled party, or one whose sub-head is switched off or gone, '
        'is refused as the Journal voucher refuses it, in its words', () {
      const off = Party(
          id: 'AG9', name: 'Faisal Tours', type: 'agent', enabled: false);
      const khiAgent = Party(
          id: 'AG8',
          name: 'Karachi Umrah Desk',
          type: 'agent',
          accountId: 'ar_khi');
      const khi = FinAccount(
          id: 'ar_khi',
          name: 'Receivable - Karachi Agents',
          type: AccountType.asset,
          group: 'Receivables',
          parentId: 'ar');
      final khiOff = [
        ...chart,
        FinAccount.fromMap('ar_khi', {...khi.toMap(), 'enabled': false}),
      ];
      String? journal(String account, String party, List<FinAccount> c) =>
          journalPartyProblem([(accountId: account, partyId: party)],
              accounts: {for (final a in c) a.id: a},
              parties: {for (final p in [off, khiAgent]) p.id: p});
      String? voucher(String account, String party, List<FinAccount> c) =>
          planJournalVoucher(
                  debitId: account,
                  creditId: 'cash',
                  partyId: party,
                  parties: const [off, khiAgent],
                  accounts: c)
              .refusal;
      expect(journal('ar', 'AG9', chart),
          'Line 1: Faisal Tours is disabled. Choose another, or enable them '
          'again from the Disabled list in Travel Agents.');
      expect(journal('ar', 'AG9', chart),
          'Line 1: ${voucher('ar', 'AG9', chart)}');
      expect(journal('ar', 'AG8', khiOff),
          'Line 1: Karachi Umrah Desk is filed under Receivable - Karachi '
          'Agents, which is switched off in Chart of Accounts. Switch it on, '
          'or file Karachi Umrah Desk under another sub-head, then post '
          'again.');
      for (final account in ['ar', 'ar_khi']) {
        expect(journal(account, 'AG8', khiOff),
            'Line 1: ${voucher(account, 'AG8', khiOff)}',
            reason: account);
      }
      // The sub-head deleted from the chart.
      expect(journal('ar', 'AG8', chart),
          contains('no longer in Chart of Accounts'));
      expect(journal('ar', 'AG8', chart),
          'Line 1: ${voucher('ar', 'AG8', chart)}');
      // Switched on: posted, by both.
      expect(journal('ar', 'AG8', [...chart, khi]), isNull);
      expect(voucher('ar', 'AG8', [...chart, khi]), isNull);
    });

    testWidgets('a party whose sub-head is switched off: Post stays off and '
        'the reason is said', (t) async {
      final off = [
        for (final a in chart)
          a.id == 'ar_agents'
              ? FinAccount.fromMap(a.id, {...a.toMap(), 'enabled': false})
              : a,
      ];
      await _pump(t, const JournalEntryScreen(),
          accounts: off, size: const Size(1500, 1300));
      await t.enterText(
          find.widgetWithText(TextField, 'Narration / description'),
          'Visa refund adjusted');
      await _pickAccount(t, 'journal-account-0', 'sales visas', 'sales_visas');
      await _pickAccount(
          t, 'journal-account-1', 'accounts receivable', 'ar');
      await t.enterText(find.widgetWithText(TextField, 'e.g. 45,000').at(0), '15000');
      await t.enterText(find.widgetWithText(TextField, 'e.g. 45,000').at(1), '15000');
      await t.pumpAndSettle();
      await t.enterText(
          find.descendant(
              of: find.byKey(const ValueKey('journal-party-1')),
              matching: find.byType(TextField)),
          'zamzam');
      await t.pumpAndSettle();
      await t.tap(find.text('Zamzam Travels').last);
      await t.pumpAndSettle();
      FilledButton post() => t.widget<FilledButton>(find.ancestor(
          of: find.text('Post journal'),
          matching: find.byWidgetPredicate((w) => w is FilledButton)));
      expect(post().onPressed, isNull);
      expect(
          t.widget<Text>(find.byKey(const ValueKey('journal-party-problem')))
              .data,
          'Line 2: Zamzam Travels is filed under Receivable - Travel Agents, '
          'which is switched off in Chart of Accounts. Switch it on, or file '
          'Zamzam Travels under another sub-head, then post again.');
    });

    testWidgets('the journal asks for the party and will not post without it',
        (t) async {
      await _pump(t, const JournalEntryScreen(), size: const Size(1500, 1300));
      await t.enterText(
          find.widgetWithText(TextField, 'Narration / description'),
          'Visa refund adjusted');
      await _pickAccount(t, 'journal-account-0', 'sales visas', 'sales_visas');
      await _pickAccount(t, 'journal-account-1', 'travel agents', 'ar_agents');
      await t.enterText(find.widgetWithText(TextField, 'e.g. 45,000').at(0), '15000');
      await t.enterText(find.widgetWithText(TextField, 'e.g. 45,000').at(1), '15000');
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('journal-party-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('journal-party-0')), findsNothing);
      expect(find.text('A party on every receivable or payable line'),
          findsOneWidget);
      FilledButton post() => t.widget<FilledButton>(
          find.ancestor(of: find.text('Post journal'), matching: find.byWidgetPredicate((w) => w is FilledButton)));
      expect(post().onPressed, isNull);
      expect(find.text('NAME THE PARTY ON EVERY RECEIVABLE OR PAYABLE LINE'),
          findsOneWidget);
      await t.enterText(
          find.descendant(
              of: find.byKey(const ValueKey('journal-party-1')),
              matching: find.byType(TextField)),
          'zamzam');
      await t.pumpAndSettle();
      await t.tap(find.text('Zamzam Travels').last);
      await t.pumpAndSettle();
      expect(post().onPressed, isNotNull);
      expect(find.text('BALANCED'), findsOneWidget);
    });

    testWidgets('the one-line journal voucher asks whose receivable it is',
        (t) async {
      await _pump(
          t,
          Builder(
              builder: (context) => TextButton(
                  onPressed: () =>
                      showVoucherDialog(context, VoucherType.journal),
                  child: const Text('open'))),
          size: const Size(1400, 1300));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await _pickAccount(t, 'voucher-debit-account', 'sales visas', 'sales_visas');
      await _pickAccount(t, 'voucher-credit-account', 'travel agents', 'ar_agents');
      await t.enterText(find.widgetWithText(TextField, 'Amount (PKR) *'), '10000');
      await t.pump();
      await t.tap(find.text('Save entry'));
      await t.pumpAndSettle();
      // The journal voucher names the party (owner, 19 Dec): with none
      // chosen it is refused in plain words, never posted without one.
      expect(
          find.textContaining(
              'Choose the travel agent or customer this entry is for.'),
          findsWidgets);
    });
  });

  group('L13 Gross Profit', () {
    test('is operating income less cost of sales; other income is below it',
        () {
      final txns = [
        tx('S', VoucherType.sale, 'ar', 'sales_umrah', 300000),
        tx('C', VoucherType.bill, 'cos_umrah', 'ap', 240000),
        tx('G', VoucherType.journal, 'ap', kFxGainId, 7500),
      ];
      final p = PnlLayout(profitAndLoss(
          chart, txns, DateTime(2026, 12, 1), endOfDay(DateTime(2026, 12, 31))));
      expect((p.operatingIncome, p.costOfSalesTotal, p.grossProfit),
          (300000, 240000, 60000));
      expect([for (final e in p.other) e.key.id], [kFxGainId]);
      expect((p.otherIncome, p.netProfit), (7500, 67500));
    });

    // RV-LED-2: with Other Income below Gross Profit, the line above
    // Cost of Sales is the sales income only. It is named so, because
    // "Income" alone (the Overview tile) still means all income.
    // The books on the start of [now]'s day.
    List<FinTxn> booksOn(DateTime now) {
      final day = DateTime(now.year, now.month, now.day);
      return [
        tx('S', VoucherType.sale, 'ar', 'sales_umrah', 300000, at: day),
        tx('C', VoucherType.bill, 'cos_umrah', 'ap', 240000, at: day),
        tx('G', VoucherType.journal, 'ap', kFxGainId, 7500, at: day),
      ];
    }

    testWidgets('the P&L names its sales-only line "Total sales income"',
        (t) async {
      // Today on the date picker's clock: the P&L's period is picked.
      await _pump(t, const FinanceReportsScreen(),
          txns: booksOn(DateTime.now()));
      await t.tap(find.text('Profit & Loss'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(find.text('Total Income'), findsNothing);
      final line = find.text('Total sales income');
      expect(line, findsOneWidget);
      // Its figure is on the same row: the sales of 300,000, not the
      // 307,500 of all income.
      final y = t.getCenter(line).dy;
      final figures = find.text('300,000');
      expect([
        for (var i = 0; i < figures.evaluate().length; i++)
          if ((t.getCenter(figures.at(i)).dy - y).abs() < 1) i,
      ], hasLength(1));
      expect(find.text('307,500'), findsNothing);
    });

    testWidgets('the Overview "Income" tile is all income, Other Income '
        'included', (t) async {
      // Today in Pakistan: the Overview counts this month up to now,
      // on the clock voucher dates are read on.
      await _pump(t, const FinanceDashboardScreen(),
          txns: booksOn(pakistanNow()),
          extra: [bookingFilesProvider.overrideWith((ref) => Stream.value(const []))]);
      expect(find.text('Rs 307,500'), findsOneWidget);
    });
  });

  group('L14 a period ends at the end of its last day', () {
    test('a sale at 23:59:30 on 31 Dec is in December', () {
      final late = tx('L', VoucherType.sale, 'ar', 'sales_umrah', 88000,
          at: DateTime(2026, 12, 31, 23, 59, 30));
      final dec = profitAndLoss(
          chart, [late], DateTime(2026, 12, 1), endOfDay(DateTime(2026, 12, 31)));
      final jan = profitAndLoss(
          chart, [late], DateTime(2027, 1, 1), endOfDay(DateTime(2027, 1, 31)));
      expect((dec.totalIncome, jan.totalIncome), (88000, 0));
      final cash = tx('R', VoucherType.receipt, 'cash', 'ar', 5000,
          at: DateTime(2026, 12, 31, 23, 59, 45));
      expect(cashBook(chart, [cash], DateTime(2026, 12, 1),
              endOfDay(DateTime(2026, 12, 31))).single.signed,
          5000);
      expect(salesByPeriod([late], DateTime(2026, 12, 1),
              endOfDay(DateTime(2026, 12, 31))).single.amount,
          88000);
    });

    testWidgets('the P&L: Gross Profit above Other Income, and the last '
        'minute of the period counted', (t) async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      await _pump(t, const FinanceReportsScreen(), txns: [
        tx('S1', VoucherType.sale, 'ar', 'sales_umrah', 200000,
            at: today.add(const Duration(hours: 10))),
        tx('S2', VoucherType.sale, 'ar', 'sales_umrah', 100000,
            at: today.add(const Duration(hours: 23, minutes: 59, seconds: 30))),
        tx('C', VoucherType.bill, 'cos_umrah', 'ap', 240000,
            at: today.add(const Duration(hours: 10))),
        tx('G', VoucherType.journal, 'ap', kFxGainId, 7500,
            at: today.add(const Duration(hours: 10))),
      ]);
      await t.tap(find.text('Profit & Loss'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(find.text('300,000'), findsWidgets);
      expect(find.text('60,000'), findsOneWidget);
      expect(find.text('Net profit: Rs 67,500'), findsOneWidget);
      expect(t.getTopLeft(find.text('Gross Profit')).dy,
          lessThan(t.getTopLeft(find.text('OTHER INCOME')).dy));
      expect(t.getTopLeft(find.text('OTHER INCOME')).dy,
          lessThan(t.getTopLeft(find.text('NET PROFIT')).dy));
    });
  });

  group('L17 a head account in the General Ledger', () {
    test('includes its sub-heads, as the Chart of Accounts does', () {
      final txns = [
        tx('1', VoucherType.sale, 'ar_agents', 'sales_umrah', 41000, party: 'AG1'),
        tx('2', VoucherType.sale, 'ar_customers', 'sales_visas', 12500, party: 'CU1'),
        tx('3', VoucherType.journal, 'ar', 'other_income', 700),
      ];
      final r = buildLedger(txns: txns, accounts: byId, accountId: 'ar');
      final head = byId['ar']!;
      final chartHead = accountDisplayBalance(head, txns) +
          subHeadsOf('ar', byId)
              .fold<num>(0, (s, k) => s + accountDisplayBalance(k, txns));
      expect((r.closing, chartHead), (54200, 54200));
      expect({for (final l in r.lines) l.accountId},
          {'ar', 'ar_agents', 'ar_customers'});
      // A sub-head on its own is still only itself.
      expect(buildLedger(txns: txns, accounts: byId, accountId: 'ar_agents')
          .closing, 41000);
    });
  });

  group('RV-LED-3 a voucher date is the Pakistan day in any browser', () {
    // A sale picked as 1 Dec in a Lahore browser is stored as the
    // previous day 19:00 UTC. The server (desk statement, management
    // reports) puts it in December; so must the console, whatever
    // zone this machine is in (the suite runs in UTC).
    Map<String, dynamic> stored(String date) => {
          'voucher': 'sale',
          'date': date,
          'debitAccountId': 'ar',
          'creditAccountId': 'sales_umrah',
          'amountPkr': 50000,
        };

    test('a sale picked as 1 Dec in Lahore is in December', () {
      final sale = FinTxn.fromMap('S', stored('2026-11-30T19:00:00.000Z'));
      expect((sale.date.year, sale.date.month, sale.date.day), (2026, 12, 1));
      final dec = profitAndLoss(chart, [sale], DateTime(2026, 12, 1),
          endOfDay(DateTime(2026, 12, 31)));
      final nov = profitAndLoss(chart, [sale], DateTime(2026, 11, 1),
          endOfDay(DateTime(2026, 11, 30)));
      expect((nov.totalIncome, dec.totalIncome), (0, 50000));
      // The late evening of 30 Nov in Lahore is still 30 Nov.
      final late = FinTxn.fromMap('L', stored('2026-11-30T18:59:59.000Z'));
      expect((late.date.month, late.date.day), (11, 30));
    });

    test('the General Ledger and the agent statement use the same day', () {
      final sale = FinTxn.fromMap('S', {
        ...stored('2026-11-30T22:10:00.000Z'),
        'debitAccountId': 'ar_agents',
        'partyId': 'AG1',
      });
      final dec = buildLedger(
          txns: [sale],
          accounts: byId,
          accountId: 'ar_agents',
          from: DateTime(2026, 12, 1),
          to: DateTime(2026, 12, 31));
      expect((dec.opening, dec.closing, dec.lines.length), (0, 50000, 1));
      expect(partyAging(zamzam, [sale], DateTime(2026, 12, 31))[0], 50000);
    });

    test('a date with no zone, or a day alone, is read as it says', () {
      expect(FinTxn.fromMap('D', stored('2026-12-01')).date,
          DateTime(2026, 12, 1));
      expect(FinTxn.fromMap('N', stored('2026-12-01T23:30:00')).date,
          DateTime(2026, 12, 1, 23, 30));
    });

    test('a voucher read and written back keeps its stored date', () {
      for (final d in [
        '2026-11-30T19:00:00.000Z',
        '2026-11-30T22:10:00.000Z',
        '2026-12-15T06:45:12.345Z',
      ]) {
        expect(FinTxn.fromMap('X', stored(d)).toMap()['date'], d);
      }
      // A new voucher is saved as it always was: its own instant.
      final picked = DateTime(2026, 12, 1);
      expect(tx('P', VoucherType.sale, 'ar', 'sales_umrah', 1, at: picked)
              .toMap()['date'],
          picked.toUtc().toIso8601String());
    });

    test('the Pakistan wall clock, and Lahore browsers read as before', () {
      final i = DateTime.utc(2026, 11, 30, 19);
      expect(pakistanWallClock(i), DateTime(2026, 12, 1));
      if (DateTime.now().timeZoneOffset == const Duration(hours: 5)) {
        // In a Lahore browser nothing changes: the wall clock is the
        // browser's own, so every stored shape reads as it did.
        expect(pakistanWallClock(i), i.toLocal());
        expect(pakistanNow().difference(DateTime.now()).inSeconds.abs(),
            lessThan(2));
        for (final v in <Object>[
          '2026-11-30T19:00:00.000Z',
          '2026-12-01T00:30:00+05:00',
          '2026-12-01',
          '2026-12-01T23:30:00',
          DateTime.utc(2026, 11, 30, 22, 10),
        ]) {
          final old = v is DateTime ? v.toLocal() : DateTime.parse('$v').toLocal();
          final read = FinTxn.fromMap('X', stored('') ..['date'] = v);
          expect(read.date, old, reason: '$v');
          expect(read.toMap()['date'], old.toUtc().toIso8601String());
        }
      }
    });
  });
}
