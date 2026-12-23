/// Excess Amount: money already received against THIS invoice's
/// agent/customer account that was never allocated to an invoice.
/// Only that account's unallocated receipts/vouchers show — never
/// another agent's (owner, 20 Dec) — and fully allocated ones do not
/// appear at all. Allocating links the money to this invoice; the
/// ledger already holds it, so nothing posts twice.
///
/// The same window lists what is applied to the invoice already, and
/// takes it off again. While it is applied, its voucher cannot be voided
/// or changed in amount (owner, 21 Dec): [refuseIfApplied].
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/invoice_allocation.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import '../../data/safeguards_api.dart';
import 'admin_providers.dart';
import 'widgets/admin_ui.dart' show confirmDialog, failureText, rs;

/// The month-end lock, asked for when money is taken off. Swapped in
/// tests.
final booksFetchProvider =
    Provider<Future<Books> Function()>((ref) => fetchBooks);

/// As wide as a few sentences read well. Without it they make a dialog as
/// wide as the screen.
const double _questionWidth = 460;

bool _onPhone(BuildContext context) => MediaQuery.sizeOf(context).width < 600;

/// What stands between words and a number: [usual], but a new line on a
/// phone, where the number would break after its first letters.
String _before(BuildContext context, {String usual = ' · '}) =>
    _onPhone(context) ? '\n' : usual;

/// [t] as the ledger has it now.
FinTxn _now(WidgetRef ref, FinTxn t) =>
    (ref.read(finTxnsProvider).value ?? const <FinTxn>[])
        .where((x) => x.id == t.id)
        .firstOrNull ??
    t;

/// Voiding a ledger entry waits until its money is off every invoice that
/// shows it as paid, and so does changing its [amount]. [lines] are the
/// lines of that one entry. True when it was refused; the dialog then says
/// which invoice it is and opens the window that takes the money off.
///
/// The voucher and the invoices are looked at as they are now, not as they
/// were when a window was opened. The invoices are the ones the console has
/// loaded, unless the caller read them itself (`AdminRepo.invoicesNamedBy`)
/// and gives them in [invoices]. One that is older than those loaded is read
/// here; if it cannot be, the same check in `AdminRepo.saveDoc` answers.
Future<bool> refuseIfApplied(
    BuildContext context, WidgetRef ref, Iterable<FinTxn> lines,
    {Iterable<InvoiceDoc>? invoices, bool amount = false}) async {
  final now = [for (final t in lines) _now(ref, t)];
  var known =
      invoices ?? ref.read(invoicesProvider).value ?? const <InvoiceDoc>[];
  if (invoices == null) {
    final loaded = {for (final d in known) d.number};
    final named = {
      for (final t in now)
        if (!t.voided)
          for (final a in t.invoiceAllocations) a.invoiceNumber,
    };
    if (!loaded.containsAll(named)) {
      final read = await ref.read(adminRepoProvider).invoicesNamedBy(now);
      if (!context.mounted) return true;
      if (read != null) known = read;
    }
  }
  final open = openAllocationsOf(now, known);
  if (open.isEmpty) return false;
  final held = now.firstWhere((t) => openAllocations(t, known).isNotEmpty,
      orElse: () => now.first);
  await showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      key: const ValueKey('applied-refusal'),
      title: const Text('Applied to an invoice'),
      // The words, then one button per invoice under them, all of it in
      // the scrolling content: a voucher spread over twelve invoices put
      // twelve buttons in the actions, which pushed the words and Close
      // off a phone's screen. Only Close stays in the actions, so the
      // way out is always on the screen.
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _questionWidth),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(amount
                  ? amountLockText(held, open, beside: true)
                  : voidLockText(held, open, beside: true)),
              for (final o in open)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: FilledButton(
                    key: ValueKey('applied-open-${o.invoiceNumber}'),
                    onPressed: () {
                      Navigator.pop(dialog);
                      final invoice = known.firstWhere((d) =>
                          d.kind == 'invoice' &&
                          d.status != 'cancelled' &&
                          d.number == o.invoiceNumber);
                      if (context.mounted) {
                        showExcessAllocation(context, invoice);
                      }
                    },
                    child: Text(
                        'Open Excess Amount${_before(dialog)}${o.invoiceNumber}',
                        textAlign: TextAlign.center),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Close')),
      ],
    ),
  );
  return true;
}

Future<void> showExcessAllocation(BuildContext context, InvoiceDoc invoice) =>
    showDialog<void>(
      context: context,
      builder: (_) => ExcessAllocationDialog(invoice: invoice),
    );

class ExcessAllocationDialog extends ConsumerStatefulWidget {
  const ExcessAllocationDialog({super.key, required this.invoice});
  final InvoiceDoc invoice;

  @override
  ConsumerState<ExcessAllocationDialog> createState() => _State();
}

class _State extends ConsumerState<ExcessAllocationDialog> {
  final _amount = <String, TextEditingController>{};
  final _scroll = ScrollController();

  /// The invoice as it was opened, carrying what was changed here since.
  /// Shown only for one older than the invoices the console has loaded:
  /// the loaded ones follow by themselves.
  late InvoiceDoc _opened = widget.invoice;

  void _carry(InvoiceDoc invoice, num paidPkr, String status) =>
      _opened = InvoiceDoc.fromMap(invoice.id,
          {...invoice.toMap(), 'paidPkr': paidPkr, 'status': status});

  String _error = '';
  String _done = '';
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _amount.values) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  /// Ends an action with what it came to. The line is at the top of the
  /// window, which on a phone may be scrolled out of sight.
  void _say({String done = '', String error = ''}) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _done = done;
      _error = error;
    });
    if (_scroll.hasClients) {
      _scroll.animateTo(0,
          duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    }
  }

  TextEditingController _ctl(String id, num suggested) =>
      _amount.putIfAbsent(
          id, () => TextEditingController(text: money(suggested)));

  Future<void> _allocate(ExcessSource source, InvoiceDoc invoice) async {
    // Two taps before the screen redraws both reached here and applied the
    // money twice (Paid 290,000 for 270,000 wanted). One press counts once.
    if (_busy) return;
    // A press on a screen that is being redrawn after the last Allocate:
    // its boxes are gone until the next frame, so there is nothing to read
    // and nothing to say; the new screen's figures speak.
    final box = _amount[source.txn.id];
    if (box == null) return;
    final amount = parseAmount(box.text) ?? 0;
    final error =
        allocationError(source: source, invoice: invoice, amountPkr: amount);
    if (error != null) return _say(error: error);
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await ref.read(adminRepoProvider).allocateExcessAmount(
          txn: source.txn, invoice: invoice, amountPkr: amount);
      if (!mounted) return;
      _carry(invoice, money2(invoice.paidPkr + amount),
          statusAfterAllocation(invoice, amount));
      // The invoice owes less now: every suggested amount is worked out
      // afresh, as after Take off. The other boxes kept suggesting what
      // was owed before, and pressed as suggested they were refused.
      for (final c in _amount.values) {
        c.dispose();
      }
      _amount.clear();
      _say(
          done: source.credited
              ? '${rs(amount)} credited to ${invoice.number} from '
                  '${_named(source.txn)}.'
              : '${rs(amount)} allocated to ${invoice.number}.');
    } catch (e) {
      _say(error: failureText(e));
    }
  }

  /// `Credit note MF-CN-261220-101530`.
  String _named(FinTxn t) =>
      '${excessLabel(t)}${t.refNo.isEmpty ? '' : ' ${t.refNo}'}';

  /// Takes one voucher's money off this invoice: asked first, then
  /// refused in words when the voucher's month is closed.
  /// [stillAppliedPkr] is what other vouchers keep applied to it.
  Future<void> _takeOff(AppliedMoney a, InvoiceDoc invoice, String account,
      num stillAppliedPkr) async {
    final amount = rs(a.amountPkr);
    final left = paidAfterTakeOff(invoice, a.amountPkr,
        stillAppliedPkr: stillAppliedPkr,
        own: ownMoneyOf(invoice.number,
            ref.read(finTxnsProvider).value ?? const <FinTxn>[]));
    final stays = left.paidPkr == money2(invoice.paidPkr);
    // Refused before the question: there is nothing to confirm.
    if (invoice.status == 'cancelled' && !stays) {
      return _say(error: takeOffCancelledText(invoice.number));
    }
    final name = voucherName(a.txn);
    final sure = await confirmDialog(
      context,
      title: 'Take $amount off${_before(context, usual: ' ')}'
          '${invoice.number}?',
      message: '${a.txn.voided ? 'The voucher $name is void, so its $amount '
              'is not money on $account.' : '$amount from $name goes back to '
              '$account as money not yet applied.'} ${invoice.number} '
          '${stays ? 'does not count it in Paid, so it stays at' : 'will show'} '
          '${rs(left.paidPkr)} paid and '
          '${rs(money2(invoice.totalPkr - left.paidPkr))} to pay. Nothing is '
          'posted to the ledger and the statement does not change.',
      confirmLabel: 'Take off',
      destructive: false,
      maxWidth: _questionWidth,
    );
    if (!sure || !mounted) return;
    setState(() {
      _busy = true;
      _error = '';
      _done = '';
    });
    final Books books;
    try {
      books = await ref.read(booksFetchProvider)();
    } catch (e) {
      return _say(
          error: 'Not taken off: the month-end lock could not be checked. $e');
    }
    if (!mounted) return;
    try {
      await ref.read(adminRepoProvider).takeOffExcessAllocation(
          txn: a.txn, invoice: invoice, books: books);
      if (!mounted) return;
      _carry(invoice, left.paidPkr, left.status);
      // The invoice owes more again: every suggested amount is worked out
      // afresh.
      for (final c in _amount.values) {
        c.dispose();
      }
      _amount.clear();
      _say(
          done: '$amount taken off ${invoice.number}.'
              '${a.txn.voided ? '' : ' It is back on $account.'}');
    } catch (e) {
      _say(error: failureText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final parties = ref.watch(partiesProvider).value ?? const [];
    final txns = ref.watch(finTxnsProvider).value ?? const [];
    final invoices = ref.watch(invoicesProvider).value ?? const [];
    // The live invoice, so paid/remaining move as allocations land.
    final invoice =
        invoices.where((d) => d.id == _opened.id).firstOrNull ?? _opened;
    // The account the invoice's own sale stands on: two customers of one
    // name are two accounts, and the other one's money is never offered.
    final party = partyForInvoice(invoice, parties, txns: txns);
    // ONLY this invoice's account — another agent's excess never shows.
    final sources = party == null ? const <ExcessSource>[] : excessSources(party, txns);
    final excess = sources.fold<num>(0, (s, e) => s + e.remainingPkr);
    // Money of the account that waits for approval is not offered; the
    // window says so instead of claiming that everything is applied.
    final waiting =
        party == null ? const <FinTxn>[] : waitingApprovalOf(party, txns);
    // Whatever account it came from: this is what Paid counts.
    final applied = appliedToInvoice(invoice.number, txns);
    final appliedPkr = appliedTotalPkr(applied);
    // The account a voucher's money goes back to: its own.
    String accountOf(FinTxn t) {
      final p = parties.where((p) => p.id == t.partyId).firstOrNull;
      return p == null ? 'the account' : "${p.name}'s account";
    }

    final sep = _before(context);
    return AlertDialog(
      insetPadding:
          _onPhone(context) ? const EdgeInsets.all(AppSpace.sm) : null,
      title: Text('Excess Amount$sep${invoice.number}'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          controller: _scroll,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                party == null
                    ? 'No agent/customer account is linked to this invoice, '
                        'so no excess payment can be shown for it.'
                    : 'Money on ${party.name} '
                        '(${party.code.isEmpty ? party.type : party.code}) '
                        'that is not yet applied to an invoice: payments '
                        'received, and credits such as credit notes. Apply '
                        'it to this invoice; it is already in the ledger, so '
                        'the statement does not change — the invoice catches '
                        'up.',
                style: AppType.bodySmall(color: cc.textSecondary),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 16, runSpacing: 6, children: [
                _figure('Invoice total', invoice.totalPkr),
                _figure('Allocated / paid', invoice.paidPkr),
                _figure('Remaining', invoice.balancePkr),
                _figure('Excess available', excess),
              ]),
              const SizedBox(height: 12),
              if (_done.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_done,
                      key: const ValueKey('excess-done'),
                      style: AppType.bodySmall(color: cc.success)
                          .copyWith(fontWeight: FontWeight.w700)),
                ),
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_error,
                      key: const ValueKey('excess-error'),
                      style: AppType.bodySmall(color: cc.error)),
                ),
              if (applied.isNotEmpty) ...[
                _heading('Applied to this invoice'),
                for (final a in applied)
                  _box(
                    key: ValueKey('excess-applied-${a.txn.id}'),
                    title: _title(a.txn, sep),
                    amount: a.amountPkr,
                    note: '${_day(a.txn.date)} · '
                        '${a.credited ? 'credited' : 'applied'} with Excess '
                        'Amount${a.txn.voided ? ' · this voucher is void' : ''}',
                    underAmount: TextButton(
                      key: ValueKey('excess-takeoff-${a.txn.id}'),
                      onPressed: _busy
                          ? null
                          : () => _takeOff(a, invoice, accountOf(a.txn),
                              money2(appliedPkr - a.amountPkr)),
                      child: const Text('Take off'),
                    ),
                  ),
                if (sources.isNotEmpty) const SizedBox(height: 8),
              ],
              if (sources.isNotEmpty) _heading('Not yet applied'),
              if (party != null && sources.isEmpty && waiting.isEmpty)
                Text(
                  'Nothing on this account is waiting to be applied: every '
                  'payment and credit is already applied to an invoice.',
                  key: const ValueKey('excess-none'),
                  style: AppType.bodySmall(color: cc.textSecondary),
                ),
              if (party != null && waiting.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    waitingApprovalText(party, waiting),
                    key: const ValueKey('excess-waiting'),
                    style: AppType.bodySmall(color: cc.textSecondary),
                  ),
                ),
              for (final s in sources)
                _box(
                  key: ValueKey('excess-source-${s.txn.id}'),
                  title: _title(s.txn, sep),
                  amount: s.remainingPkr,
                  note: '${_day(s.txn.date)} · ${s.verb} ${rs(s.amountPkr)}'
                      '${s.allocatedPkr > 0 ? ' · allocated ${rs(s.allocatedPkr)}' : ''}'
                      // Without the mark of what the console posted itself.
                      '${s.txn.description.isEmpty ? '' : ' · ${s.txn.description.replaceFirst('AUTO · ', '')}'}',
                  action: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(children: [
                      Expanded(
                        child: TextField(
                          key: ValueKey('excess-amount-${s.txn.id}'),
                          controller: _ctl(
                              s.txn.id,
                              s.remainingPkr < invoice.balancePkr
                                  ? s.remainingPkr
                                  : invoice.balancePkr),
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9,.]')),
                          ],
                          decoration: const InputDecoration(
                            isDense: true,
                            labelText: 'Allocate to this invoice (PKR)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton(
                        key: ValueKey('excess-allocate-${s.txn.id}'),
                        onPressed: _busy || invoice.balancePkr <= 0
                            ? null
                            : () => _allocate(s, invoice),
                        child: const Text('Allocate'),
                      ),
                    ]),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }

  String _day(DateTime d) => '${d.day}/${d.month}/${d.year}';

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text.toUpperCase(),
            style: AppType.eyebrow(color: cc.textTertiary)
                .copyWith(fontSize: 10)),
      );

  String _title(FinTxn t, String sep) =>
      '${excessLabel(t)}${t.refNo.isEmpty ? '' : '$sep${t.refNo}'}';

  /// One voucher: what it is and its number, its amount, one line about it,
  /// and what can be done with it: a button under the amount, or a row of
  /// its own ([action]).
  Widget _box({
    required Key key,
    required String title,
    required num amount,
    required String note,
    Widget? underAmount,
    Widget? action,
  }) {
    final bold = AppType.bodySmall().copyWith(fontWeight: FontWeight.w700);
    final about =
        Text(note, style: AppType.bodySmall(color: cc.textSecondary));
    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: cc.line),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: bold),
                    if (underAmount != null) about,
                  ]),
            ),
            const SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(rs(amount), softWrap: false, style: bold),
              ?underAmount,
            ]),
          ]),
          if (underAmount == null) about,
          ?action,
        ],
      ),
    );
  }

  Widget _figure(String label, num value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label.toUpperCase(),
              style: AppType.eyebrow(color: cc.textTertiary)
                  .copyWith(fontSize: 10)),
          Text(rs(value),
              style: AppType.bodySmall().copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      );
}
