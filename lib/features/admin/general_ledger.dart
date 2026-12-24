/// General Ledger: every posted accounting entry of the company, one
/// line per debit and per credit, read straight from the ledger
/// (`finTxns`). Pick one account for its own ledger with opening,
/// running and closing balance; or look across all accounts, where
/// total debits always equal total credits. A statement is a party's
/// view; this is the books' view.
library;

import '../../core/debug/mobile_before.dart';
import 'widgets/profit_gate.dart';
import 'widgets/admin_responsive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/export/ledger_pdf.dart';
import '../../core/utils/export/pdf_deliver.dart';
import '../../core/utils/format.dart';
// `LedgerRow` is the table's row in posting_ui.dart too.
import '../../data/payment_rows.dart' as pay;
import '../../data/finance_providers.dart';
import '../../data/models/finance_models.dart';
import '../../data/invoice_costs.dart' show staffCostDetails;
import '../../data/models/cms_models.dart' show InvoiceDoc;
import 'admin_providers.dart' show staffSelfProvider, invoicesProvider;
import 'payment_entry.dart'
    show openPaidNumber, showPaymentEntry, tagsOfPayment;
import 'widgets/account_picker.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';
import 'widgets/payment_tags.dart';
import 'widgets/posting_ui.dart';
import 'widgets/search_picker.dart';
import 'finance_statement.dart'
    show showLedgerEntry, showPartyStatementDialog, statementEntryDetails;
import '../../data/ledger_entry.dart' show EntryWords;
import 'admin_finance.dart' show showVoucherDetail;
import 'ledger_entry_actions.dart' show compareEntryDisplay;

/// One side of one entry, or of a whole payment that was posted in parts, one
/// for each invoice it went on: the bank has one deposit of it (owner, 23 Dec
/// 2026).
class LedgerLine {
  const LedgerLine(
    this.row,
    this.accountId,
    this.debit,
    this.credit,
    this.balance,
  );

  /// The entry, or every part of the payment.
  final pay.LedgerRow row;
  FinTxn get txn => row.first;
  final String accountId;
  final num debit, credit;

  /// Running balance in the account's normal direction; null when
  /// several accounts are shown together.
  final num? balance;

  /// [balance] where the ledger is that of a customer, an agent or a vendor:
  /// what its window calls "Balance after". The balance of a bank is another
  /// thing.
  num? get partyBalance => accountId.startsWith('party:') ? balance : null;
}

/// One row per voucher, in the order the lines arrive: the debit and
/// the credit of an entry are the same money, so they are shown once. A
/// payment is one row with all of its money.
List<pay.LedgerRow> ledgerEntries(List<LedgerLine> lines) {
  final seen = <String>{};
  return [
    for (final l in lines)
      if (seen.add(l.txn.id)) l.row,
  ];
}

/// [sorted] as the ledger lists them: the parts of one payment together
/// ([pay.ledgerRows]). In the ledger of a cash or bank account ([till], its id)
/// that is the deposit, whoever's invoices it went on; any other view names the
/// accounts on both sides of a row.
List<pay.LedgerRow> _payments(
  List<FinTxn> sorted, {
  String till = '',
  required Map<String, String> onPaper,
}) => pay.ledgerRows(
  sorted,
  byParty: till.isEmpty,
  side: (t) => till.isEmpty
      ? '${t.debitAccountId}|${t.creditAccountId}'
      : '${t.debitAccountId == till}|${t.creditAccountId == till}',
  onPaper: onPaper,
);

/// One entry on a line of its own that still knows its payment.
pay.LedgerRow _part(FinTxn t, Map<String, String> onPaper) =>
    pay.LedgerRow([t], payment: pay.paymentNumberOf(t, onPaper: onPaper));

/// Whether an entry is what was searched for: a payment is, when one of its
/// parts is (an invoice's number, its share) or its whole amount is, also where
/// this line is only a part of it ([whole], [pay.wholePayments]).
bool _found(
  pay.LedgerRow r,
  String q,
  bool Function(FinTxn) part,
  Map<String, pay.LedgerRow> whole,
) =>
    q.isEmpty ||
    r.txns.any(part) ||
    [r, ?pay.wholeOf(r, whole)].any(
      (x) => '${x.amountPkr}'.contains(q) || amountMatches(x.amountPkr, q),
    );

/// The invoice an entry belongs to, read from its reference: the sale
/// carries the invoice number, a receipt the same number with RCP, a
/// vendor cost the number with a suffix. Null for anything else, and for
/// money on account, also where it was once received on an invoice.
String? ledgerInvoiceOf(FinTxn t) => t.moneyOnAccount
    ? null
    : RegExp(r'^MF-INV(?:-B2B)?-\d+-\d+')
        .firstMatch(t.refNo.replaceFirst('MF-RCP', 'MF-INV'))
        ?.group(0);

/// Entries folded under their invoice, in the order each invoice first
/// appears. An entry of no invoice stands alone with an empty [invoice].
List<({String invoice, List<FinTxn> entries})> ledgerGroups(
    List<FinTxn> entries) {
  final out = <({String invoice, List<FinTxn> entries})>[];
  final at = <String, int>{};
  for (final t in entries) {
    final inv = ledgerInvoiceOf(t);
    if (inv == null) {
      out.add((invoice: '', entries: [t]));
    } else if (at.containsKey(inv)) {
      out[at[inv]!].entries.add(t);
    } else {
      at[inv] = out.length;
      out.add((invoice: inv, entries: [t]));
    }
  }
  return out;
}

bool _debitNormal(AccountType t) =>
    t == AccountType.asset || t == AccountType.expense;

String _statusOf(FinTxn t) => t.voided
    ? 'Voided'
    : t.approved
    ? 'Posted'
    : 'Awaiting approval';

/// The ledger lines for a filter. Pure, so the figures are testable.
///
/// A payment is one line with all of its money. With [parts] each part of it
/// stands by itself: under its invoice, whose own books need it. [papers] are
/// the receipts the screen holds ([pay.paymentNumbersOnPaper]).
({List<LedgerLine> lines, num opening, num debit, num credit, num? closing})
buildLedger({
  required List<FinTxn> txns,
  required Map<String, FinAccount> accounts,
  String accountId = '',
  AccountType? type,
  DateTime? from,
  DateTime? to,
  String query = '',
  VoucherType? voucher,
  String status = 'Posted',
  Map<String, String> partyNames = const {},
  bool parts = false,
  Iterable<InvoiceDoc> papers = const [],
}) {
  final single = accountId.isNotEmpty ? accounts[accountId] : null;
  final sign = single != null && !_debitNormal(single.type) ? -1 : 1;
  bool wanted(String id) => accountId.isNotEmpty
      ? id == accountId
      : type == null || accounts[id]?.type == type;
  final q = query.trim().toLowerCase();
  bool matches(FinTxn t) =>
      [
        t.refNo,
        t.description,
        t.id,
        t.invoiceId ?? '',
        partyNames[t.partyId] ?? '',
        accounts[t.debitAccountId]?.name ?? '',
        accounts[t.creditAccountId]?.name ?? '',
        '${t.amountPkr}',
      ].any((v) => v.toLowerCase().contains(q)) ||
      amountMatches(t.amountPkr, q);
  // Release 3 (P12): date, then the moment of posting, a sale before
  // its receipt, then id, so two entries of one day keep one order
  // everywhere (the screen, the window's balance, the PDF).
  final sorted = [...txns]..sort(compareEntryDisplay);
  var opening = single?.openingPkr ?? 0;
  var bal = opening;
  num dr = 0, cr = 0;
  final lines = <LedgerLine>[];
  final end = to?.add(const Duration(days: 1));
  final onPaper = pay.paymentNumbersOnPaper(papers);
  final whole = q.isEmpty
      ? const <String, pay.LedgerRow>{}
      : pay.wholePayments(txns, onPaper: onPaper);
  final rows = parts
      ? [for (final t in sorted) _part(t, onPaper)]
      : _payments(
          sorted,
          till: single?.isCash ?? false ? accountId : '',
          onPaper: onPaper,
        );
  for (final row in rows) {
    final t = row.first;
    final amount = row.amountPkr;
    // The balance of an account is what is posted: voided and
    // unapproved entries never move it, whatever is being listed.
    final counts = !t.voided && t.approved;
    final before = from != null && t.date.isBefore(from);
    final after = end != null && !t.date.isBefore(end);
    for (final (id, isDebit) in [
      (t.debitAccountId, true),
      (t.creditAccountId, false),
    ]) {
      if (!wanted(id)) continue;
      final move = (isDebit ? amount : -amount) * sign;
      // To the paisa: 15,250.3 + 10,880.4 - 26,130.7 is a hair below 0 to a
      // computer, and a settled account closed at "(0)" in red.
      if (before) {
        if (counts && single != null) {
          opening = money2(opening + move);
          bal = opening;
        }
        continue;
      }
      if (after) continue;
      if (counts && single != null) bal = money2(bal + move);
      if (_statusOf(t) != status && status != 'All') continue;
      if (voucher != null && t.voucher != voucher) continue;
      if (!_found(row, q, matches, whole)) continue;
      if (counts) {
        if (isDebit) {
          dr = money2(dr + amount);
        } else {
          cr = money2(cr + amount);
        }
      }
      lines.add(
        LedgerLine(
          row,
          id,
          isDebit ? amount : 0,
          isDebit ? 0 : amount,
          single == null ? null : bal,
        ),
      );
    }
  }
  return (
    lines: lines,
    opening: opening,
    debit: dr,
    credit: cr,
    closing: single == null ? null : bal,
  );
}

/// One party's ledger in General Ledger shape (owner, 22 Dec): every
/// posted entry of the client/vendor/agent, debit and credit named
/// from the party's side, opening and running balance. A vendor bill
/// is a credit (we owe more), a payment a debit; a customer sale is a
/// debit, a receipt a credit — the same signed amount the statement
/// uses, so both books always agree.
({List<LedgerLine> lines, num opening, num debit, num credit, num? closing})
buildPartyLedger({
  required List<FinTxn> txns,
  required Party party,
  DateTime? from,
  DateTime? to,
  String query = '',
  VoucherType? voucher,
  String status = 'Posted',
  Iterable<InvoiceDoc> papers = const [],
}) {
  final q = query.trim().toLowerCase();
  // Release 3 (P12): date, then the moment of posting, a sale before
  // its receipt, then id, so two entries of one day keep one order
  // everywhere (the screen, the window's balance, the PDF).
  final sorted = [...txns]..sort(compareEntryDisplay);
  var opening = party.openingPkr;
  var bal = opening;
  num dr = 0, cr = 0;
  final lines = <LedgerLine>[];
  final end = to?.add(const Duration(days: 1));
  bool matches(FinTxn t) =>
      [t.refNo, t.description, party.name, '${t.amountPkr}']
          .any((v) => v.toLowerCase().contains(q)) ||
      amountMatches(t.amountPkr, q);
  final onPaper = pay.paymentNumbersOnPaper(papers);
  final whole = q.isEmpty
      ? const <String, pay.LedgerRow>{}
      : pay.wholePayments(txns, onPaper: onPaper);
  for (final row in pay.ledgerRows([
    for (final t in sorted)
      if (t.partyId == party.id) t,
  ], onPaper: onPaper)) {
    final t = row.first;
    final signed = money2(
        row.txns.fold<num>(0, (s, t) => s + partySignedAmount(party, t)));
    if (signed == 0) continue;
    final counts = !t.voided && t.approved;
    if (from != null && t.date.isBefore(from)) {
      if (counts) {
        opening = money2(opening + signed);
        bal = opening;
      }
      continue;
    }
    if (end != null && !t.date.isBefore(end)) continue;
    if (counts) bal = money2(bal + signed);
    if (_statusOf(t) != status && status != 'All') continue;
    if (voucher != null && t.voucher != voucher) continue;
    if (!_found(row, q, matches, whole)) continue;
    final isDebit = party.isReceivable ? signed > 0 : signed < 0;
    if (counts) {
      if (isDebit) {
        dr = money2(dr + signed.abs());
      } else {
        cr = money2(cr + signed.abs());
      }
    }
    lines.add(LedgerLine(
      row,
      'party:${party.id}',
      isDebit ? signed.abs() : 0,
      isDebit ? 0 : signed.abs(),
      bal,
    ));
  }
  return (
    lines: lines,
    opening: opening,
    debit: dr,
    credit: cr,
    closing: bal,
  );
}

class GeneralLedgerScreen extends ConsumerStatefulWidget {
  const GeneralLedgerScreen({super.key});

  @override
  ConsumerState<GeneralLedgerScreen> createState() => _State();
}

class _State extends ConsumerState<GeneralLedgerScreen> {
  String _account = '';

  /// A party ledger inside the General Ledger (owner, 22 Dec): the
  /// account picker only offered chart sub-heads, so no client,
  /// vendor or agent ledger could be taken out from here.
  String _partyId = '';
  AccountType? _type;
  VoucherType? _voucher;
  String _status = 'Posted';
  String _query = '';
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  DateTimeRange? _range;
  String _period = 'all';

  /// Show the debit and the credit of every entry on separate lines.
  bool _lines = false;

  /// Fold the entries of an invoice under one heading; the open ones.
  bool _grouped = false;
  final _openGroups = <String>{};

  String _d(DateTime d) => d.toIso8601String().substring(0, 10);

  void _setPeriod(String id) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    setState(() {
      _period = id;
      _range = switch (id) {
        'month' => DateTimeRange(
          start: DateTime(now.year, now.month),
          end: today,
        ),
        'last' => DateTimeRange(
          start: DateTime(now.year, now.month - 1),
          end: DateTime(now.year, now.month, 0),
        ),
        'year' => DateTimeRange(start: DateTime(now.year), end: today),
        _ => null,
      };
    });
  }

  static const _cols = [
    LedgerCol('Date', width: 86),
    LedgerCol('Type', width: 128),
    LedgerCol('Reference', width: 176),
    LedgerCol('Account', flex: 5),
    LedgerCol('Party / description', flex: 7),
    LedgerCol('Debit', width: 108, right: true),
    LedgerCol('Credit', width: 108, right: true),
    LedgerCol('Balance', width: 116, right: true),
    LedgerCol('Status', width: 92),
  ];

  static const _colsEntry = [
    LedgerCol('Date', width: 86),
    LedgerCol('Type', width: 128),
    LedgerCol('Reference', width: 190),
    LedgerCol('Debit account', flex: 6),
    LedgerCol('Credit account', flex: 6),
    LedgerCol('Party / description', flex: 6),
    LedgerCol('Amount', width: 116, right: true),
    LedgerCol('Status', width: 92),
  ];
  static const _colsEntryCompact = [
    LedgerCol('Date', width: 84),
    LedgerCol('Reference', width: 170),
    LedgerCol('Debit and credit account', flex: 6),
    LedgerCol('Amount', width: 108, right: true),
  ];

  /// A narrower desk: the type and status ride under other cells.
  static const _colsCompact = [
    LedgerCol('Date', width: 84),
    LedgerCol('Reference', width: 160),
    LedgerCol('Account / description', flex: 6),
    LedgerCol('Debit', width: 100, right: true),
    LedgerCol('Credit', width: 100, right: true),
    LedgerCol('Balance', width: 108, right: true),
  ];

  @override
  Widget build(BuildContext context) {
    final txns = ref.watch(finTxnsProvider).value;
    final accountList = ref.watch(finAccountsProvider).value;
    if (txns == null || accountList == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final accounts = {for (final a in accountList) a.id: a};
    final docs = ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[];
    // A vendor's bill in its clean words, everything else as written. On
    // the screen our staff reads whom an older bill is for; the PDF and
    // the Excel may go to the vendor and never say it.
    final costs = ref.watch(costLinesProvider);
    String said(FinTxn t) {
      final cost = staffCostDetails(t, docs, costs);
      return cost.isEmpty ? t.description : cost.join(' · ');
    }

    String onPaper(FinTxn t) =>
        statementEntryDetails(t, docs, costs: costs, fallback: '')
            .join(' · ');
    final partyList =
        ref.watch(partiesProvider).value ?? const <Party>[];
    final parties = {for (final p in partyList) p.id: p.name};
    // A payment that was shared says how it came, as one; the invoices it
    // went on are the tags beside the words (owner, 23 Dec 2026).
    final byNumber = {
      for (final d in docs)
        if (d.kind == 'invoice') d.number: d,
    };
    List<pay.PaymentTag> tagsOf(pay.LedgerRow r) => tagsOfPayment(r, byNumber);
    // The bank and the agent have one payment on their papers. A line that is
    // not all of it says of how much it is a part.
    final numbers = pay.paymentNumbersOnPaper(docs);
    final whole = pay.wholePayments(txns, onPaper: numbers);
    final waiting = pay.paymentsWaiting(txns, onPaper: numbers);
    // Under its invoice each part stands by itself, also one that is voided
    // or waits itself.
    final gathered = {
      if (_grouped && !_lines)
        for (final r in pay.ledgerRows(txns, onPaper: numbers))
          if (r.isShared)
            for (final t in r.txns) t.id: r,
    };
    String partOf(pay.LedgerRow r) {
      final said = pay.partOfWhole(r, whole, waiting: waiting, say: rs);
      final all = r.isShared ? null : gathered[r.first.id];
      return said.isNotEmpty || all == null
          ? said
          : 'Part of a payment of ${rs(all.amountPkr)}';
    }

    String wordsOf(pay.LedgerRow r) => [
      partOf(r),
      r.isShared ? pay.paymentWords(r) : said(r.first),
    ].where((v) => v.isNotEmpty).join(' · ');
    Set<String> namesOf(pay.LedgerRow r) => {
      for (final t in r.txns)
        if ((parties[t.partyId] ?? '').isNotEmpty) parties[t.partyId]!,
    };
    // The words of a payment say who it is from.
    String partyOf(pay.LedgerRow r) {
      final names = namesOf(r);
      return r.isShared && names.length < 2 ? '' : names.join(', ');
    }

    // On paper the invoices are named where the words do not name them.
    List<String> paperTags(pay.LedgerRow r) {
      final tags = tagsOf(r);
      return r.isShared || tags.length > 1
          ? [for (final t in tags) paymentTagText(t)]
          : const [];
    }

    String paperWords(pay.LedgerRow r) => [
      partOf(r),
      r.isShared ? pay.paymentWords(r) : onPaper(r.first),
    ].where((v) => v.isNotEmpty).join(' · ');
    // One that was switched off can be chosen as long as it has a ledger.
    final used = {
      for (final t in txns)
        if (!t.voided) t.partyId,
    };
    final stillOpen = partyList.where((p) =>
        !p.enabled && (p.openingPkr != 0 || used.contains(p.id)));
    final party = partyList.where((p) => p.id == _partyId).firstOrNull;
    final canJoin = party == null && _account.isEmpty && _type == null;
    final joined = canJoin && !_lines;
    // Under its invoice a payment shows the part that went on that invoice.
    final grouped = joined && _grouped;
    final r = party != null
        ? buildPartyLedger(
            txns: txns,
            party: party,
            from: _range?.start,
            to: _range?.end,
            query: _query,
            voucher: _voucher,
            status: _status,
            papers: docs,
          )
        : buildLedger(
      txns: txns,
      accounts: accounts,
      accountId: _account,
      type: _type,
      from: _range?.start,
      to: _range?.end,
      query: _query,
      voucher: _voucher,
      status: _status,
            partyNames: parties,
            parts: grouped,
            papers: docs,
          );
    final single = party == null ? accounts[_account] : null;
    final hasSingle = single != null || party != null;
    final singleName = single?.name ?? party?.name ?? '';
    final singleKind = single?.type.label ??
        switch (party?.type) {
          'vendor' => 'Vendor',
          'agent' => 'B2B Travel Agent',
          _ => 'Customer',
        };
    String acctName(String id) =>
        id.startsWith('party:') ? singleName : accounts[id]?.name ?? id;
    final entries = joined ? ledgerEntries(r.lines) : const <pay.LedgerRow>[];
    // Profit on a sale: the CEO, and whoever the CEO gave profit.
    final ceo = ref.watch(profitReportsVisibleProvider);
    // What the table lists: an entry, or the heading of an invoice.
    final display =
        <({pay.LedgerRow? row, String invoice, List<FinTxn> of})>[];
    if (grouped) {
      for (final g in ledgerGroups([for (final e in entries) e.first])) {
        if (g.invoice.isEmpty) {
          display.add((
            row: _part(g.entries.single, numbers),
            invoice: '',
            of: const [],
          ));
          continue;
        }
        display.add((row: null, invoice: g.invoice, of: g.entries));
        if (_openGroups.contains(g.invoice)) {
          for (final t in g.entries) {
            display.add((
              row: _part(t, numbers),
              invoice: g.invoice,
              of: const [],
            ));
          }
        }
      }
    } else {
      for (final e in entries) {
        display.add((row: e, invoice: '', of: const []));
      }
    }
    final count = joined ? display.length : r.lines.length;
    final heads = [
      'Date', 'Entry type', 'Reference', 'Account', 'Party', //
      'Description', 'Debit', 'Credit', 'Balance', 'Status',
    ];

    Widget pill(String label, bool on, VoidCallback onTap, {String? id}) =>
        ChoiceChip(
          key: id == null ? null : ValueKey(id),
          label: Text(label),
          selected: on,
          showCheckmark: false,
          visualDensity: VisualDensity.compact,
          labelStyle: AppType.bodySmall(
            color: on ? cc.onAccent : cc.textSecondary,
          ).copyWith(fontSize: 12, fontWeight: FontWeight.w600),
          selectedColor: cc.ink800,
          backgroundColor: cc.surface,
          side: BorderSide(color: on ? cc.ink800 : cc.line),
          onSelected: (_) => onTap(),
        );

    Widget group(String label, List<Widget> chips) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label.toUpperCase(),
          style: AppType.eyebrow(color: cc.textTertiary).copyWith(fontSize: 10),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: chips),
      ],
    );

    final filters = Container(
      key: const ValueKey('gl-filters'),
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpace.md,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              SizedBox(
                width: 380,
                child: AccountPickerField(
                  key: const ValueKey('gl-account'),
                  accounts: accountList,
                  value: _account,
                  allLabel: 'All accounts',
                  onChanged: (v) => setState(() {
                    _account = v;
                    if (v.isNotEmpty) _partyId = '';
                  }),
                ),
              ),
              SizedBox(
                width: 380,
                child: SearchPickerField(
                  key: const ValueKey('gl-party'),
                  label: 'Client / Vendor / Agent ledger',
                  hint: 'Search any client, vendor or agent',
                  value: _partyId.isEmpty ? null : _partyId,
                  noneLabel: 'All accounts (no party)',
                  options: [
                    for (final p in [
                      ...partyList.where((p) => p.enabled),
                      ...stillOpen,
                    ])
                      PickOption(p.id,
                          p.enabled ? p.name : '${p.name} (disabled)',
                          subtitle:
                              '${switch (p.type) {
                            'vendor' => 'Vendor',
                            'agent' => 'B2B Travel Agent',
                            _ => 'Customer',
                          }}${p.phone.isEmpty ? '' : ' · ${p.phone}'}',
                          tag: p.code),
                  ],
                  onChanged: (v) => setState(() {
                    _partyId = v;
                    if (_partyId.isNotEmpty) _account = '';
                  }),
                ),
              ),
              SizedBox(
                width: 360,
                child: TextField(
                  key: const ValueKey('gl-search'),
                  controller: _search,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Find an entry',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    prefixIcon: Icon(Icons.search, size: 18),
                    hintText: 'Reference, party, description, amount',
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              SizedBox(
                width: 210,
                child: DropdownButtonFormField<VoucherType?>(
                  key: const ValueKey('gl-voucher'),
                  initialValue: _voucher,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Entry type',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('All entries'),
                    ),
                    for (final t in VoucherType.values)
                      DropdownMenuItem(value: t, child: Text(t.label)),
                  ],
                  onChanged: (v) => setState(() => _voucher = v),
                ),
              ),
              if (_account.isNotEmpty || _partyId.isNotEmpty)
                TextButton.icon(
                  key: const ValueKey('gl-clear-account'),
                  onPressed: () => setState(() {
                    _account = '';
                    _partyId = '';
                  }),
                  icon: const Icon(Icons.close, size: 16),
                  label: const Text('Show all accounts'),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Wrap(
            spacing: AppSpace.lg,
            runSpacing: AppSpace.sm,
            children: [
              group('Period', [
                for (final (id, label) in const [
                  ('all', 'All dates'),
                  ('month', 'This month'),
                  ('last', 'Last month'),
                  ('year', 'This year'),
                ])
                  pill(
                    label,
                    _period == id,
                    () => _setPeriod(id),
                    id: 'gl-period-$id',
                  ),
                pill(
                  _period == 'custom' && _range != null
                      ? '${_d(_range!.start)} to ${_d(_range!.end)}'
                      : 'Custom…',
                  _period == 'custom',
                  () async {
                    final now = DateTime.now();
                    final picked = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(now.year + 1, 12, 31),
                      initialDateRange: _range,
                    );
                    if (picked != null) {
                      setState(() {
                        _range = picked;
                        _period = 'custom';
                      });
                    }
                  },
                  id: 'gl-dates',
                ),
              ]),
              group('Status', [
                for (final s in const [
                  'Posted',
                  'Awaiting approval',
                  'Voided',
                  'All',
                ])
                  pill(
                    s,
                    _status == s,
                    () => setState(() => _status = s),
                    id: 'gl-status-$s',
                  ),
              ]),
              if (canJoin)
                group('View', [
                  pill(
                    'One row per entry',
                    !_lines && !_grouped,
                    () => setState(() {
                      _lines = false;
                      _grouped = false;
                    }),
                    id: 'gl-view-entries',
                  ),
                  pill(
                    'Grouped by invoice',
                    !_lines && _grouped,
                    () => setState(() {
                      _lines = false;
                      _grouped = true;
                    }),
                    id: 'gl-view-grouped',
                  ),
                  pill(
                    'Debit and credit lines',
                    _lines,
                    () => setState(() => _lines = true),
                    id: 'gl-view-lines',
                  ),
                ]),
              if (_account.isEmpty && party == null)
                group('Ledger', [
                  pill(
                    'All',
                    _type == null,
                    () => setState(() => _type = null),
                    id: 'gl-type-all',
                  ),
                  for (final t in AccountType.values)
                    pill(
                      t.label,
                      _type == t,
                      () => setState(() => _type = t),
                      id: 'gl-type-${t.name}',
                    ),
                ]),
            ],
          ),
        ],
      ),
    );

    final balanced = r.debit == r.credit;
    String many(int n, String what) => '$n $what${n == 1 ? '' : 's'}';
    final tiles = hasSingle
        ? [
            KpiTile(
              'Opening balance',
              moneyPkr(r.opening),
              _range == null
                  ? 'Before the first entry'
                  : 'On ${_d(_range!.start)}',
              Icons.flag_outlined,
              id: 'gl-kpi-opening',
            ),
            KpiTile(
              'Total debits',
              moneyPkr(r.debit),
              many(r.lines.where((l) => l.debit > 0).length, 'debit line'),
              Icons.south_west,
              color: cc.info,
              id: 'gl-kpi-debit',
            ),
            KpiTile(
              'Total credits',
              moneyPkr(r.credit),
              many(r.lines.where((l) => l.credit > 0).length, 'credit line'),
              Icons.north_east,
              color: cc.warning,
              id: 'gl-kpi-credit',
            ),
            KpiTile(
              'Closing balance',
              moneyPkr(r.closing),
              '$singleName · $singleKind',
              Icons.account_balance_wallet_outlined,
              color: (r.closing ?? 0) < 0 ? cc.error : cc.success,
              id: 'gl-kpi-closing',
            ),
          ]
        : joined
        ? [
            KpiTile(
              'Entries',
              '${entries.length}',
              grouped ? 'Folded under their invoice' : 'One row per entry',
              Icons.receipt_long_outlined,
              id: 'gl-kpi-entries',
            ),
            KpiTile(
              'Amount posted',
              moneyPkr(r.debit),
              'Posted entries only',
              Icons.payments_outlined,
              color: cc.info,
              id: 'gl-kpi-posted',
            ),
            KpiTile(
              'Books',
              balanced ? 'Balanced' : moneyPkr(r.debit - r.credit),
              balanced
                  ? 'Debits equal credits'
                  : 'Debits and credits differ',
              balanced ? Icons.verified_outlined : Icons.error_outline,
              color: balanced ? cc.success : cc.error,
              id: 'gl-kpi-difference',
            ),
          ]
        : [
            KpiTile(
              'Entries',
              '${r.lines.length}',
              'Lines on screen',
              Icons.receipt_long_outlined,
              id: 'gl-kpi-entries',
            ),
            KpiTile(
              'Total debits',
              moneyPkr(r.debit),
              'Posted entries only',
              Icons.south_west,
              color: cc.info,
              id: 'gl-kpi-debit',
            ),
            KpiTile(
              'Total credits',
              moneyPkr(r.credit),
              'Posted entries only',
              Icons.north_east,
              color: cc.warning,
              id: 'gl-kpi-credit',
            ),
            KpiTile(
              'Difference',
              moneyPkr(r.debit - r.credit),
              balanced ? 'The books balance' : 'Filtered view: one side only',
              balanced ? Icons.verified_outlined : Icons.info_outline,
              color: balanced ? cc.success : cc.textSecondary,
              id: 'gl-kpi-difference',
            ),
          ];

    Text small(String v, {Color? c, int lines = 1}) => Text(
      v,
      maxLines: lines,
      overflow: TextOverflow.ellipsis,
      style: AppType.bodySmall(
        color: c ?? cc.textSecondary,
      ).copyWith(fontSize: 12.5),
    );

    // On a phone, under the name of the account. The number has a line of its
    // own: it is read against the bank's paper, whole.
    String underName(FinTxn t, String number, String words) => [
      '${_d(t.date)} · ${t.voucher.label}',
      number,
      words,
    ].where((v) => v.isNotEmpty).join('\n');

    // The invoices a payment went on, under its line; a press opens one.
    Widget? tagsUnder(pay.LedgerRow row) {
      final tags = tagsOf(row);
      return tags.isEmpty
          ? null
          : PaymentTags(
              tags,
              most: 3,
              onOpen: (number) => openPaidNumber(context, ref, number),
            );
    }

    Widget row(int i, {bool compact = false}) {
      final l = r.lines[i];
      final t = l.txn;
      final party = partyOf(l.row);
      final words = wordsOf(l.row);
      if (compact) {
        return LedgerRow(
          key: ValueKey('gl-row-$i'),
          cols: _colsCompact,
          faded: t.voided,
          onTap: () => _open(l.row, accounts, parties, balance: l.partyBalance),
          below: tagsUnder(l.row),
          cells: [
            small(_d(t.date), c: cc.textPrimary),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l.row.number,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: moneyStyle(
                    color: cc.textPrimary,
                    size: 12,
                    weight: FontWeight.w500,
                  ),
                ),
                small(
                  '${t.voucher.label}'
                  '${t.voided
                      ? ' · void'
                      : t.approved
                      ? ''
                      : ' · pending'}',
                  c: cc.textTertiary,
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  acctName(l.accountId),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body().copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                small(
                  [party, words].where((v) => v.isNotEmpty).join(' · '),
                  c: cc.textTertiary,
                  lines: l.row.isShared ? 2 : 1,
                ),
              ],
            ),
            Text(
              l.debit == 0 ? '' : formatPkrPlain(l.debit),
              style: moneyStyle(),
            ),
            Text(
              l.credit == 0 ? '' : formatPkrPlain(l.credit),
              style: moneyStyle(),
            ),
            Text(
              l.balance == null ? '' : formatPkrPlain(l.balance!),
              style: moneyStyle(
                weight: FontWeight.w700,
                color: (l.balance ?? 0) < 0 ? cc.error : null,
              ),
            ),
          ],
        );
      }
      return LedgerRow(
        key: ValueKey('gl-row-$i'),
        cols: _cols,
        faded: t.voided,
        onTap: () => _open(l.row, accounts, parties, balance: l.partyBalance),
        below: tagsUnder(l.row),
        cells: [
          small(_d(t.date), c: cc.textPrimary),
          TypeTag(t.voucher.label, cc.textSecondary),
          Text(
            l.row.number,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: moneyStyle(
              color: cc.textSecondary,
              size: 12,
              weight: FontWeight.w500,
            ),
          ),
          Text(
            acctName(l.accountId),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.body().copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (party.isNotEmpty) small(party, c: cc.textPrimary),
              if (words.isNotEmpty)
                small(
                  words,
                  c: party.isEmpty ? cc.textPrimary : cc.textTertiary,
                  lines: l.row.isShared ? 3 : 1,
                ),
            ],
          ),
          Text(
            l.debit == 0 ? '' : formatPkrPlain(l.debit),
            style: moneyStyle(),
          ),
          Text(
            l.credit == 0 ? '' : formatPkrPlain(l.credit),
            style: moneyStyle(),
          ),
          Text(
            l.balance == null ? '' : formatPkrPlain(l.balance!),
            style: moneyStyle(
              weight: FontWeight.w700,
              color: (l.balance ?? 0) < 0 ? cc.error : null,
            ),
          ),
          t.voided
              ? const StatusChip.cancelled('VOID')
              : t.approved
              ? const StatusChip.confirmed('POSTED')
              : const StatusChip.followUp('PENDING'),
        ],
      );
    }

    Widget accountCell(String id, {bool credit = false}) => Row(
      children: [
        Container(
          width: 22,
          height: 18,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: (credit ? cc.warning : cc.info).withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            credit ? 'Cr' : 'Dr',
            style: AppType.bodySmall(
              color: credit ? cc.warning : cc.info,
            ).copyWith(fontSize: 10, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            accounts[id]?.name ?? id,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.body().copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );

    Widget groupRow(int i, String invoice, List<FinTxn> of) {
      final open = _openGroups.contains(invoice);
      num sum(VoucherType v) => of
          .where((t) => t.voucher == v && t.approved && !t.voided)
          .fold<num>(0, (s, t) => s + t.amountPkr);
      final sale = sum(VoucherType.sale);
      final got = sum(VoucherType.receipt);
      final cost = sum(VoucherType.bill);
      // The tax on the sale is owed by the customer too.
      final tax = of
          .where((t) =>
              t.creditAccountId == 'taxes_payable' && t.approved && !t.voided)
          .fold<num>(0, (s, t) => s + t.amountPkr);
      final profit = sale - cost;
      // The customer of the sale or receipt, not a vendor of its cost.
      final lead = of.firstWhere(
        (t) => t.voucher == VoucherType.sale || t.voucher == VoucherType.receipt,
        orElse: () => of.first,
      );
      final party = lead.voucher == VoucherType.bill
          ? ''
          : parties[lead.partyId] ?? '';
      Widget fig(String label, num v, {Color? c}) => Padding(
        padding: const EdgeInsets.only(left: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: AppType.eyebrow(
                color: cc.textTertiary,
              ).copyWith(fontSize: 9.5),
            ),
            Text(
              formatPkrPlain(v),
              style: moneyStyle(size: 13, weight: FontWeight.w700, color: c),
            ),
          ],
        ),
      );
      final figures = [
        if (sale > 0) fig('SALE', sale),
        if (got > 0) fig('RECEIVED', got, c: cc.success),
        if (sale > 0)
          fig(
            'BALANCE',
            sale + tax - got,
            c: sale + tax - got > 0 ? cc.warning : null,
          ),
        if (cost > 0) fig('VENDOR COST', cost),
        if (ceo && sale > 0 && cost > 0)
          KeyedSubtree(
            key: ValueKey('gl-group-profit-$invoice'),
            child: fig(
              'PROFIT',
              profit,
              c: profit < 0
                  ? cc.error
                  : profit * 20 < sale
                  ? cc.warning
                  : cc.success,
            ),
          ),
      ];
      return Material(
        color: cc.mist.withValues(alpha: 0.5),
        child: InkWell(
          key: ValueKey('gl-group-$invoice'),
          onTap: () => setState(
            () => open ? _openGroups.remove(invoice) : _openGroups.add(invoice),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: cc.line)),
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                // Up to five sums stand beside the number and the customer.
                // On a phone they ran off the screen and left those two no
                // room: there they stand under them.
                final under =
                    box.maxWidth <
                    MediaQuery.textScalerOf(context).scale(660);
                final head = Row(
                  children: [
                    Icon(
                      open ? Icons.expand_more : Icons.chevron_right,
                      size: 20,
                      color: cc.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            invoice,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: moneyStyle(
                              size: 13,
                              weight: FontWeight.w700,
                            ),
                          ),
                          small(
                            [
                              if (party.isNotEmpty) party,
                              '${of.length} ${of.length == 1 ? 'entry' : 'entries'}',
                              _d(of.first.date),
                            ].join(' · '),
                            c: cc.textTertiary,
                          ),
                        ],
                      ),
                    ),
                    if (!under) ...figures,
                  ],
                );
                if (!under || figures.isEmpty) return head;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    head,
                    Padding(
                      // Under the words: a sum brings 20 px of its own.
                      padding: const EdgeInsets.only(left: 8, top: 6),
                      child: Wrap(runSpacing: 6, children: figures),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
    }

    Widget entryRow(int i, {bool compact = false}) {
      final item = display[i];
      final e = item.row;
      if (e == null) return groupRow(i, item.invoice, item.of);
      final t = e.first;
      final party = partyOf(e);
      final words = wordsOf(e);
      final amount = Text(
        formatPkrPlain(e.amountPkr),
        style: moneyStyle(weight: FontWeight.w700),
      );
      final ref = Tooltip(
        message: e.number,
        child: Text(
          e.number,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: moneyStyle(
            color: compact ? cc.textPrimary : cc.textSecondary,
            size: 12,
            weight: FontWeight.w500,
          ),
        ),
      );
      if (compact) {
        return LedgerRow(
          key: ValueKey('gl-row-$i'),
          cols: _colsEntryCompact,
          faded: t.voided,
          onTap: () => _open(e, accounts, parties),
          below: tagsUnder(e),
          cells: [
            small(_d(t.date), c: cc.textPrimary),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                ref,
                small(
                  '${t.voucher.label}'
                  '${t.voided
                      ? ' · void'
                      : t.approved
                      ? ''
                      : ' · pending'}',
                  c: cc.textTertiary,
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                accountCell(t.debitAccountId),
                const SizedBox(height: 3),
                accountCell(t.creditAccountId, credit: true),
                if (party.isNotEmpty || words.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: small(
                      [party, words].where((v) => v.isNotEmpty).join(' · '),
                      c: cc.textTertiary,
                      lines: e.isShared ? 2 : 1,
                    ),
                  ),
              ],
            ),
            amount,
          ],
        );
      }
      return LedgerRow(
        key: ValueKey('gl-row-$i'),
        cols: _colsEntry,
        faded: t.voided,
        onTap: () => _open(e, accounts, parties),
        below: tagsUnder(e),
        cells: [
          small(_d(t.date), c: cc.textPrimary),
          TypeTag(t.voucher.label, cc.textSecondary),
          ref,
          accountCell(t.debitAccountId),
          accountCell(t.creditAccountId, credit: true),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (party.isNotEmpty) small(party, c: cc.textPrimary),
              if (words.isNotEmpty)
                small(
                  words,
                  c: party.isEmpty ? cc.textPrimary : cc.textTertiary,
                  lines: e.isShared ? 3 : 1,
                ),
            ],
          ),
          amount,
          t.voided
              ? const StatusChip.cancelled('VOID')
              : t.approved
              ? const StatusChip.confirmed('POSTED')
              : const StatusChip.followUp('PENDING'),
        ],
      );
    }

    final totals = TotalsBar(
      key: const ValueKey('gl-totals'),
      lead: joined
          ? '${entries.length} ${entries.length == 1 ? 'entry' : 'entries'}'
          : '${r.lines.length} ${r.lines.length == 1 ? 'line' : 'lines'}',
      items: joined
          ? [
              ('AMOUNT POSTED', moneyPkr(r.debit), null),
              (
                'BOOKS',
                balanced ? 'Balanced' : moneyPkr(r.debit - r.credit),
                balanced ? cc.success : cc.error,
              ),
            ]
          : [
        if (hasSingle) ('OPENING', moneyPkr(r.opening), null),
        ('TOTAL DEBITS', moneyPkr(r.debit), null),
        ('TOTAL CREDITS', moneyPkr(r.credit), null),
        if (hasSingle)
          (
            'CLOSING BALANCE',
            moneyPkr(r.closing),
            (r.closing ?? 0) < 0 ? cc.error : cc.success,
          )
        else if (_type == null && _voucher == null && _query.isEmpty)
          (
            'DIFFERENCE',
            moneyPkr(r.debit - r.credit),
            balanced ? cc.success : cc.error,
          ),
      ],
    );

    final empty = Center(
      key: const ValueKey('gl-empty'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: cc.mist, shape: BoxShape.circle),
            child: Icon(
              Icons.menu_book_outlined,
              size: 22,
              color: cc.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'No entries for this filter.',
            style: AppType.h3().copyWith(fontSize: 15),
          ),
          const SizedBox(height: 4),
          Text(
            _status == 'Posted'
                ? 'Try another period, or set Status to All to include '
                      'entries awaiting approval.'
                : 'Try another period, account or search.',
            textAlign: TextAlign.center,
            style: AppType.bodySmall(color: cc.textSecondary),
          ),
          if (_query.isNotEmpty ||
              _account.isNotEmpty ||
              _partyId.isNotEmpty ||
              _type != null ||
              _voucher != null ||
              _range != null ||
              _status != 'Posted') ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const ValueKey('gl-reset'),
              onPressed: () => setState(() {
                _query = '';
                _search.clear();
                _account = '';
                _partyId = '';
                _type = null;
                _voucher = null;
                _range = null;
                _period = 'all';
                _status = 'Posted';
              }),
              icon: const Icon(Icons.restart_alt, size: 16),
              label: const Text('Reset filters'),
            ),
          ],
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: TablePageColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionToolbar(
            title: hasSingle
                ? 'General Ledger · $singleName'
                : 'General Ledger',
            subtitle:
                'Every posted entry on one row. Choose any account — '
                'bank, expense, income — or any client, vendor or '
                'agent for its own ledger with opening and running '
                'balance, print and download.',
            actions: [
              if (party != null)
                OutlinedButton.icon(
                  key: const ValueKey('gl-party-statement'),
                  onPressed: () =>
                      showPartyStatementDialog(context, party),
                  icon: const Icon(Icons.description_outlined, size: 16),
                  label: const Text('Statement'),
                ),
              PopupMenuButton<String>(
                key: const ValueKey('gl-pdf'),
                tooltip: 'Ledger as a PDF',
                // Always on: an account with no entries still prints its
                // opening and closing balance.
                onSelected: (how) => runPdfGuarded(() async {
                  final bytes = await buildLedgerPdfBytes(
                    accountName: hasSingle ? singleName : null,
                    accountType: hasSingle ? singleKind : '',
                    accountCode: single?.id ?? party?.code ?? '',
                    scope: party != null
                        ? '$singleKind ledger'
                        : _type == null
                        ? 'All accounts'
                        : '${_type!.label} ledger',
                    from: _range?.start,
                    to: _range?.end,
                    status: _status,
                    entryType: _voucher?.label ?? 'All entries',
                    search: _query,
                    opening: r.opening,
                    totalDebit: r.debit,
                    totalCredit: r.credit,
                    closing: r.closing,
                    printedBy: ref.read(staffSelfProvider).value?.name ?? '',
                    lines: [
                      for (final l in r.lines)
                        LedgerPdfLine(
                          date: l.txn.date,
                          type: l.txn.voucher.label,
                          ref: l.row.number,
                          account: acctName(l.accountId),
                          party: partyOf(l.row),
                          description: paperWords(l.row),
                          tags: paperTags(l.row),
                          debit: l.debit,
                          credit: l.credit,
                          balance: l.balance,
                          status: _statusOf(l.txn),
                        ),
                    ],
                  );
                  final title =
                      'General Ledger${hasSingle ? ' $singleName' : ''}';
                  if (how == 'open') {
                    await previewPdf(bytes, title);
                  } else if (how == 'print') {
                    await printPdf(bytes, title);
                  } else {
                    await deliverPdf(bytes, title);
                  }
                }, label: 'ledger PDF'),
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'save',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.download_outlined, size: 18),
                      title: Text('Download PDF'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'open',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.open_in_new, size: 18),
                      title: Text('Open in a new tab'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'print',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.print_outlined, size: 18),
                      title: Text('Print'),
                    ),
                  ),
                ],
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: cc.ink800,
                    borderRadius: BorderRadius.circular(AppRadius.xs),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.picture_as_pdf_outlined,
                        size: 18,
                        color: cc.onAccent,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'PDF',
                        style: AppType.body(
                          color: cc.onAccent,
                        ).copyWith(fontSize: 13.5, fontWeight: FontWeight.w600),
                      ),
                      Icon(Icons.arrow_drop_down, size: 18, color: cc.onAccent),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const ValueKey('gl-export'),
                icon: const Icon(Icons.table_view_outlined, size: 18),
                label: const Text('Excel'),
                onPressed: r.lines.isEmpty
                    ? () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('Nothing to export: no rows match.')))
                    : () => exportSheet(
                        'general-ledger${hasSingle ? '-$singleName' : ''}',
                        heads,
                        [
                          for (final l in r.lines)
                            [
                              _d(l.txn.date),
                              l.txn.voucher.label,
                              l.row.number,
                              acctName(l.accountId),
                              namesOf(l.row).join(', '),
                              [paperWords(l.row), ...paperTags(l.row)]
                                  .join('\n'),
                              '${l.debit}',
                              '${l.credit}',
                              '${l.balance ?? ''}',
                              _statusOf(l.txn),
                            ],
                        ],
                        title:
                            'General Ledger'
                            '${hasSingle ? ': $singleName' : ''}',
                      ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final table = box.maxWidth >= 720;
                final compact = box.maxWidth < 1160;
                // A phone is never tall enough: the filters alone are a
                // screenful there, and pinned above the table they left
                // it a strip nobody could scroll (412 x 915).
                final tall = box.maxHeight >= 620 &&
                    (kMobileBefore || box.maxWidth >= 720);
                final panel = Container(
                  key: const ValueKey('gl-table'),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: cc.surface,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: cc.line),
                    boxShadow: AppShadows.e1,
                  ),
                  child: Column(
                    children: [
                      if (table)
                        LedgerHeader(
                          joined
                              ? (compact ? _colsEntryCompact : _colsEntry)
                              : (compact ? _colsCompact : _cols),
                        ),
                      if (hasSingle)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: cc.gold100,
                            border: Border(bottom: BorderSide(color: cc.line)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Opening balance',
                                  style: AppType.bodySmall(
                                    color: cc.textPrimary,
                                  ).copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                              Text(
                                formatPkrPlain(r.opening),
                                style: moneyStyle(weight: FontWeight.w700),
                              ),
                              if (table && !compact) const SizedBox(width: 104),
                            ],
                          ),
                        ),
                      Expanded(
                        child: r.lines.isEmpty
                            ? empty
                            : ListView.builder(
                                itemCount: count,
                                itemBuilder: (context, i) {
                                  if (table && joined) {
                                    return entryRow(i, compact: compact);
                                  }
                                  if (table) return row(i, compact: compact);
                                  if (joined && display[i].row == null) {
                                    return groupRow(
                                      i,
                                      display[i].invoice,
                                      display[i].of,
                                    );
                                  }
                                  if (joined) {
                                    final e = display[i].row!;
                                    final t = e.first;
                                    void open() =>
                                        _open(e, accounts, parties);
                                    return LineWithBelow(
                                      key: ValueKey('gl-row-$i'),
                                      onTap: open,
                                      below: tagsUnder(e),
                                      line: ListTile(
                                      dense: true,
                                      onTap: open,
                                      title: Text(
                                        'Dr ${accounts[t.debitAccountId]?.name ?? t.debitAccountId}'
                                        '  ·  Cr ${accounts[t.creditAccountId]?.name ?? t.creditAccountId}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        underName(t, e.number, partOf(e)),
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      trailing: Text(
                                        formatPkrPlain(e.amountPkr),
                                        style: moneyStyle(size: 13),
                                      ),
                                    ));
                                  }
                                  final l = r.lines[i];
                                  final t = l.txn;
                                  final words = wordsOf(l.row);
                                  void open() =>
                                      _open(l.row, accounts, parties, balance: l.partyBalance);
                                  return LineWithBelow(
                                    key: ValueKey('gl-row-$i'),
                                    onTap: open,
                                    below: tagsUnder(l.row),
                                    line: ListTile(
                                    dense: true,
                                    onTap: open,
                                    title: Text(
                                      acctName(l.accountId),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      underName(t, l.row.number, words),
                                      maxLines: l.row.isShared ? 5 : 3,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: Text(
                                      l.debit > 0
                                          ? 'Dr ${formatPkrPlain(l.debit)}'
                                          : 'Cr ${formatPkrPlain(l.credit)}',
                                      style: moneyStyle(size: 13),
                                    ),
                                  ));
                                },
                              ),
                      ),
                      totals,
                    ],
                  ),
                );
                // A short window keeps the table usable: the filters and
                // figures scroll away with it instead of squeezing it.
                if (!tall) {
                  return ListView(
                    children: [
                      filters,
                      const SizedBox(height: AppSpace.sm),
                      KpiStrip(tiles: tiles),
                      const SizedBox(height: AppSpace.sm),
                      SizedBox(height: 460, child: panel),
                    ],
                  );
                }
                return Column(
                  children: [
                    filters,
                    const SizedBox(height: AppSpace.sm),
                    KpiStrip(tiles: tiles),
                    const SizedBox(height: AppSpace.sm),
                    Expanded(child: panel),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// A payment opens as one, with its invoices and its receipt; any other
  /// entry as it always did.
  /// [balance] is the party's beside the line, in the ledger of a party.
  void _open(
    pay.LedgerRow row,
    Map<String, FinAccount> accounts,
    Map<String, String> parties, {
    num? balance,
  }) => row.isShared
      ? showPaymentEntry(
          context,
          ref,
          row,
          from: EntryWords.fromGeneralLedger,
          balance: balance,
        )
      : _detail(row.first, accounts, parties, balance: balance);

  void _detail(
    FinTxn t,
    Map<String, FinAccount> accounts,
    Map<String, String> parties, {
    num? balance,
  }) {
    // Owner, 22 Dec: an entry clicked in the General Ledger opens
    // the whole invoice/voucher/receipt/journal, as from a
    // statement. Release 3 (P12): a voided or waiting entry, and an
    // entry with no party, open the voucher window with every line
    // of the entry instead of the old plain box; what the box showed
    // (transaction id, date, status, both sides, currency, party,
    // department, invoice, narration, who entered it and when) the
    // window shows too.
    if (!t.voided &&
        t.approved &&
        showLedgerEntry(context, ref, t, balance: balance)) {
      return;
    }
    showVoucherDetail(context, t, from: EntryWords.fromGeneralLedger);
  }
}

/// `1,234` (no currency word), brackets for a negative.
String formatPkrPlain(num v) {
  final s = moneyPkr(v.abs()).replaceFirst('PKR ', '');
  return v < 0 ? '($s)' : s;
}
