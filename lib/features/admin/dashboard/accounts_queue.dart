/// What is waiting for Accounts, on the dashboard: payments to verify,
/// vendor costs to post and services with no cost, each one press away.
library;

import '../invoice_posting_queue.dart';
import '../posting_waiting_bookings.dart';
import '../booking_providers.dart';
import '../../../data/service_posting.dart';
import '../service_posting_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../data/finance_providers.dart';
import '../../../data/payment_submissions.dart';
import '../../../data/quotation_link.dart';
import '../admin_providers.dart';
import '../quotation/quotation_detail.dart' show showQuotationWork;
import '../transaction_panel.dart' show showPaymentQueue;
import '../uncosted_report.dart';
import '../vendor_spend_report.dart';

class AccountsQueue extends ConsumerStatefulWidget {
  const AccountsQueue({super.key});

  @override
  ConsumerState<AccountsQueue> createState() => _State();
}

class _State extends ConsumerState<AccountsQueue> {
  int? _payments;
  int? _costs;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final results = await Future.wait<int?>([
      () async {
        try {
          final r = await ref.read(paymentApiProvider).list(open: true);
          return r.payments.length;
        } catch (_) {
          return null;
        }
      }(),
      () async {
        try {
          final rows = await ref.read(quotationLinkApiProvider).work();
          return rows
              .where((r) => r.badges.badges['vendor'] == 'Cost entered')
              .length;
        } catch (_) {
          return null;
        }
      }(),
    ]);
    if (!mounted) return;
    setState(() {
      _payments = results[0];
      _costs = results[1];
    });
  }

  Widget _tile(String key, IconData icon, String label, num? count,
          VoidCallback onTap) =>
      OutlinedButton(
        key: ValueKey('accounts-queue-$key'),
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.smd, vertical: AppSpace.sm),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 18, color: cc.textSecondary),
          const SizedBox(width: AppSpace.sm),
          Text(label, style: AppType.body(color: cc.textPrimary)),
          if (count != null) ...[
            const SizedBox(width: AppSpace.sm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: count == 0 ? cc.paper : cc.error,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Text('$count',
                  style: AppType.bodySmall(
                          color: count == 0 ? cc.textSecondary : Colors.white)
                      .copyWith(fontWeight: FontWeight.w700)),
            ),
          ],
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final invoices = ref.watch(invoicesProvider).value;
    final txns = ref.watch(finTxnsProvider).value;
    // The same invoices as Service Costing's "Missing costs" tab: a line
    // costed by a vendor bill linked on its booking is costed.
    final uncosted = invoices == null || txns == null
        ? null
        : uncostedInvoices(
                invoices, txns, ref.watch(linkedInvoiceLinesProvider))
            .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('WAITING FOR ACCOUNTS',
            style: AppType.eyebrow(color: cc.textTertiary)),
        const SizedBox(height: AppSpace.sm),
        Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
          _tile('payments', Icons.verified_outlined, 'Payments to verify',
              _payments, () async {
            await showPaymentQueue(context);
            _load();
          }),
          _tile('costs', Icons.local_shipping_outlined,
              'Vendor costs to post', _costs, () async {
            await showQuotationWork(context);
            _load();
          }),
          // Imported and not yet posted to an agent's account, every
          // service: red until the count is zero.
          _tile(
              'unposted',
              Icons.report_gmailerrorred_outlined,
              'Unposted entries',
              ref.watch(postingSummaryProvider).value?.all.unposted,
              () async {
            await showDialog<void>(
                context: context,
                builder: (_) => const Dialog.fullscreen(
                    child: Scaffold(body: ServicePostingScreen())));
            ref.invalidate(postingSummaryProvider);
          }),
          // Saved in Invoices or raised from a quotation, but not yet
          // in the ledger: counted here wherever it was made.
          _tile(
              'ledger',
              Icons.receipt_long_outlined,
              'Invoices not in the ledger',
              ref.watch(pendingLedgerInvoicesProvider).length,
              () => showDialog<void>(
                  context: context,
                  builder: (_) => const Dialog(
                      child: SizedBox(
                          width: 980,
                          child: SingleChildScrollView(
                              padding: EdgeInsets.all(16),
                              child: InvoicePostingQueue()))))),
          // Booked in Booking CRM and still without an invoice.
          _tile(
              'bookings',
              Icons.event_note_outlined,
              'Bookings without an invoice',
              bookingsWaitingToPost(ref.watch(myBookingsProvider)).length,
              () => showDialog<void>(
                  context: context,
                  builder: (_) => const Dialog(
                      child: SizedBox(
                          width: 980,
                          height: 620,
                          child: Padding(
                              padding: EdgeInsets.all(16),
                              child: WaitingBookingsPanel()))))),
          _tile('uncosted', Icons.rule_outlined, 'Invoices not fully costed',
              uncosted, () => showUncostedReport(context)),
          _tile('spend', Icons.payments_outlined, 'Vendor spend', null,
              () => showVendorSpend(context)),
        ]),
      ],
    );
  }
}
