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

/// Raised by Refresh: the two waiting numbers are asked again.
final accountsQueueAsk = ValueNotifier<int>(0);

/// "… from the newest 250 papers", under figures that are counted from
/// the invoices read so far. Nothing when every paper has been read.
class NewestPapersNote extends ConsumerWidget {
  const NewestPapersNote(this.counted, {super.key});

  /// What is counted, as the start of the sentence.
  final String counted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final window = ref.watch(invoicesWindowProvider);
    final read = ref.watch(invoicesProvider).value?.length ?? 0;
    if (read < window) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
          '$counted from the newest $window papers (invoices and receipts).',
          key: const ValueKey('newest-papers-note'),
          style: AppType.bodySmall(color: cc.textSecondary)),
    );
  }
}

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
    accountsQueueAsk.addListener(_load);
  }

  @override
  void dispose() {
    accountsQueueAsk.removeListener(_load);
    super.dispose();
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
                builder: (_) => const AccountsQueueDialog(
                    title: 'Unposted entries',
                    fullscreen: true,
                    child: ServicePostingScreen()));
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
                  builder: (_) => const AccountsQueueDialog(
                      title: 'Invoices not in the ledger',
                      child: SingleChildScrollView(
                          padding: EdgeInsets.all(16),
                          child: InvoicePostingQueue())))),
          // Booked in Booking CRM and still without an invoice.
          _tile(
              'bookings',
              Icons.event_note_outlined,
              'Bookings without an invoice',
              bookingsWaitingToPost(ref.watch(myBookingsProvider)).length,
              () => showDialog<void>(
                  context: context,
                  // In a scroll view: the panel is a plain list, and past
                  // the window's edge its bookings could not be reached.
                  builder: (_) => const AccountsQueueDialog(
                      title: 'Bookings without an invoice',
                      child: SingleChildScrollView(
                          padding: EdgeInsets.all(16),
                          child: WaitingBookingsPanel())))),
          _tile('uncosted', Icons.rule_outlined, 'Invoices not fully costed',
              uncosted, () => showUncostedReport(context)),
          _tile('spend', Icons.payments_outlined, 'Vendor spend', null,
              () => showVendorSpend(context)),
        ]),
        const NewestPapersNote('Invoices not in the ledger and invoices not '
            'fully costed are counted'),
      ],
    );
  }
}

/// The frame of a queue opened from one of the tiles above: its name,
/// a Close, and the queue itself under them. Before, two of the queues
/// opened in a bare 980 px Dialog — the whole screen on a phone — that
/// only the system back could close, and the Posting Center opened
/// full screen with no way out of its own. The queues are unchanged.
class AccountsQueueDialog extends StatelessWidget {
  const AccountsQueueDialog({
    super.key,
    required this.title,
    required this.child,
    this.fullscreen = false,
  });

  final String title;

  /// The queue. One that can grow past the window scrolls by itself.
  final Widget child;

  /// The whole screen, for the Posting Center.
  final bool fullscreen;

  @override
  Widget build(BuildContext context) {
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.lg, AppSpace.sm, AppSpace.sm, AppSpace.sm),
      child: Row(children: [
        Expanded(child: Text(title, style: AppType.h2Page())),
        IconButton(
          key: const ValueKey('accounts-queue-close'),
          tooltip: 'Close',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ]),
    );
    if (fullscreen) {
      // A Scaffold of its own: the Posting Center says what a press did
      // ("3 deleted.", a refusal) at the foot of the nearest one, and
      // without this that was the dashboard's, behind this window.
      return Dialog.fullscreen(
        child: Scaffold(
          body: Column(children: [
            header,
            const Divider(height: 1),
            Expanded(child: child),
          ]),
        ),
      );
    }
    return Stack(children: [
      Dialog(
        insetPadding: const EdgeInsets.all(AppSpace.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            header,
            const Divider(height: 1),
            Flexible(child: child),
          ]),
        ),
      ),
      // The same here, in front of the window: "Invoice … was NOT
      // posted" stood on the dashboard, dimmed and under the window. An
      // empty, see-through Scaffold that every touch goes through, to
      // the window and to the page beside it (a tap there closes).
      const Positioned.fill(
        child: IgnorePointer(
            child: Scaffold(backgroundColor: Colors.transparent)),
      ),
    ]);
  }
}
