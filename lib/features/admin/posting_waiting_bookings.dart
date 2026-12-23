/// Confirmed bookings that are not on the books yet.
///
/// A sale is typed once, by whoever sold it: as a booking. It arrives
/// here for Accounts to post. Posting opens the invoice already filled
/// from the booking — customer, services and prices — so nothing is
/// typed a second time, and links the invoice back to the booking so
/// it cannot be posted twice.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/booking_spec.dart';
import 'traveller_invoice.dart';
import 'booking_providers.dart';
import 'admin_providers.dart' show staffSelfProvider;
import 'booking_repo.dart' show bookingTimelineEvent;
import 'widgets/admin_ui.dart' show ToolbarSearch;
import 'widgets/posting_ui.dart';

/// The bookings waiting to be posted, oldest first.
List<ConfirmedBooking> bookingsWaitingToPost(List<ConfirmedBooking> all) =>
    [
      for (final b in all)
        if (b.invoiceNumber.isEmpty &&
            b.stage != BookingStage.cancelled &&
            b.components.isNotEmpty)
          b,
    ]..sort((a, b) => (a.updatedAt ?? DateTime(2000))
        .compareTo(b.updatedAt ?? DateTime(2000)));

/// Writes the invoice number onto the booking, and nothing else: that
/// is all Accounts may change about a sale (firestore.rules). The
/// booking leaves the waiting list as soon as this lands. Answers what went
/// wrong, in words; null when it is on the booking.
Future<String?> recordBookingInvoice(FirebaseFirestore db, String bookingNumber,
    String invoiceNumber, String by) async {
  final ref = db.collection('confirmedBookings').doc(bookingNumber);
  try {
    final batch = db.batch()
      ..update(ref, {
        'invoiceNumber': invoiceNumber,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      })
      ..set(ref.collection('timeline').doc(),
          bookingTimelineEvent('Invoice raised', by,
              detail: 'Invoice $invoiceNumber'));
    await batch.commit();
    return null;
  } catch (_) {
    return 'Invoice $invoiceNumber is saved, but booking $bookingNumber still '
        'shows as waiting. Press Post again later; do not make a second '
        'invoice.';
  }
}

/// Opens the invoice of a booking that waits, filled in from it. Its card
/// offers the next booking that waits.
void _postBooking(BuildContext context, ConfirmedBooking b) {
  final books = ProviderScope.containerOf(context);
  raiseBookingInvoice(
    context,
    books,
    b,
    onSaved: (saved) => recordBookingInvoice(
        FirebaseFirestore.instance,
        b.number,
        saved.number,
        books.read(staffSelfProvider).value?.email ?? ''),
    next: () {
      final waits = bookingsWaitingToPost(books.read(myBookingsProvider))
          .where((other) => other.number != b.number)
          .firstOrNull;
      return waits == null
          ? null
          : (
              label: 'Post the next booking',
              open: (context) => _postBooking(context, waits),
            );
    },
  );
}

class WaitingBookingsPanel extends ConsumerStatefulWidget {
  const WaitingBookingsPanel({super.key});

  @override
  ConsumerState<WaitingBookingsPanel> createState() => _WaitingState();
}

class _WaitingState extends ConsumerState<WaitingBookingsPanel> {
  String _q = '';
  final _nodes = <String, FocusNode>{};

  /// The list takes the keyboard when the screen opens, and again when
  /// the row that held it is posted and leaves.
  bool _claimFocus = true;

  @override
  void dispose() {
    for (final n in _nodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  /// Arrow keys walk the waiting rows; Enter on a row posts it.
  void _step(List<ConfirmedBooking> rows, int by) {
    if (rows.isEmpty) return;
    final at = rows.indexWhere((b) => _nodes[b.number]?.hasFocus ?? false);
    final next = at < 0 ? 0 : (at + by).clamp(0, rows.length - 1);
    final node = _nodes[rows[next].number];
    if (node == null) return;
    node.requestFocus();
    final ctx = node.context;
    if (ctx != null) Scrollable.ensureVisible(ctx, alignment: .5);
  }

  static const _cols = [
    LedgerCol('Customer', flex: 5),
    LedgerCol('Booking', width: 168),
    LedgerCol('Service', flex: 4),
    LedgerCol('Sold by', flex: 4),
    LedgerCol('Waiting', width: 78),
    LedgerCol('Amount (PKR)', width: 118, right: true),
    LedgerCol('', width: 84, right: true),
  ];

  String _services(ConfirmedBooking b) =>
      b.components.map((c) => bookingSpecFor(c.kind).label).join(', ');

  void _post(ConfirmedBooking b) => _postBooking(context, b);

  Widget _postButton(ConfirmedBooking b) => FilledButton(
        key: ValueKey('waiting-post-${b.number}'),
        onPressed: () => _post(b),
        style: FilledButton.styleFrom(
            backgroundColor: cc.ink800,
            foregroundColor: cc.onAccent,
            minimumSize: const Size(72, 34),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.xs))),
        child: const Text('Post'),
      );

  @override
  Widget build(BuildContext context) {
    final waiting = bookingsWaitingToPost(ref.watch(myBookingsProvider));
    final total = waiting.fold<num>(0, (a, b) => a + b.sellPkr);
    final q = _q.trim().toLowerCase();
    final shown = [
      for (final b in waiting)
        if (q.isEmpty ||
            '${b.customerName} ${b.number} ${b.createdBy} ${_services(b)}'
                .toLowerCase()
                .contains(q))
          b,
    ];
    final rows = shown.take(50).toList();
    _nodes.removeWhere((number, node) {
      final gone = !rows.any((b) => b.number == number);
      if (gone) {
        if (node.hasFocus) _claimFocus = true;
        node.dispose();
      }
      return gone;
    });
    if (_claimFocus && rows.isNotEmpty) {
      _claimFocus = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (!(ModalRoute.of(context)?.isCurrent ?? true)) {
          // The invoice or its card still stands over the list: it takes the
          // keyboard once they are closed.
          _claimFocus = true;
          return;
        }
        _nodes[rows.first.number]?.requestFocus();
      });
    }
    return LayoutBuilder(builder: (context, box) {
      final table = box.maxWidth >= 780;
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
              _step(rows, 1),
          const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
              _step(rows, -1),
        },
        child: Container(
        key: const ValueKey('waiting-bookings'),
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: cc.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: cc.line),
          boxShadow: AppShadows.e1,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpace.md,
                runSpacing: AppSpace.sm,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Wrap(
                              spacing: 10,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text('Bookings waiting to post',
                                    style: AppType.h3()
                                        .copyWith(fontSize: 16.5)),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 9, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: (waiting.isEmpty
                                            ? cc.success
                                            : cc.warning)
                                        .withValues(alpha: .1),
                                    borderRadius: BorderRadius.circular(
                                        AppRadius.pill),
                                  ),
                                  child: Text('${waiting.length} waiting',
                                      key: const ValueKey('waiting-count'),
                                      style: AppType.bodySmall(
                                              color: waiting.isEmpty
                                                  ? cc.success
                                                  : cc.warning)
                                          .copyWith(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700)),
                                ),
                              ]),
                          const SizedBox(height: 4),
                          Text(
                              'Sales raises the invoice on its own booking '
                              'and it posts at once. A booking listed here '
                              'has no invoice yet: press Post to raise it.',
                              style:
                                  AppType.bodySmall(color: cc.textSecondary)
                                      .copyWith(fontSize: 12)),
                        ]),
                  ),
                  Wrap(
                      spacing: AppSpace.md,
                      runSpacing: AppSpace.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('TO INVOICE',
                                  style: AppType.eyebrow(
                                          color: cc.textTertiary)
                                      .copyWith(fontSize: 9.5)),
                              Text('PKR ${money(total)}',
                                  style: moneyStyle(
                                      size: 16, weight: FontWeight.w700)),
                            ]),
                        if (waiting.length > 4)
                          ToolbarSearch(
                              hint: 'Search customer, booking, seller',
                              width: 250,
                              onChanged: (v) => setState(() => _q = v)),
                      ]),
                ]),
          ),
          if (waiting.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.md, vertical: 28),
              decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: cc.line))),
              child: Column(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                      color: cc.success.withValues(alpha: .1),
                      shape: BoxShape.circle),
                  child: Icon(Icons.done_all, size: 22, color: cc.success),
                ),
                const SizedBox(height: 10),
                Text('All caught up',
                    style: AppType.h3().copyWith(fontSize: 15)),
                const SizedBox(height: 4),
                Text(
                    'Every confirmed booking has its invoice. New sales are '
                    'added in Booking CRM or by confirming a quotation.',
                    key: const ValueKey('waiting-empty'),
                    textAlign: TextAlign.center,
                    style: AppType.bodySmall(color: cc.textSecondary)),
              ]),
            )
          else ...[
            if (table) const LedgerHeader(_cols) else Divider(height: 1, color: cc.line),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppSpace.md),
                child: Text('Nothing matches "$_q".',
                    style: AppType.bodySmall(color: cc.textSecondary)),
              ),
            for (final b in rows)
              if (table)
                LedgerRow(
                  key: ValueKey('waiting-${b.number}'),
                  focusNode:
                      _nodes.putIfAbsent(b.number, () => FocusNode()),
                  cols: _cols,
                  minHeight: 54,
                  onTap: () => _post(b),
                  cells: [
                    Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(b.customerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.body(color: cc.textPrimary)
                                  .copyWith(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600)),
                          if (b.phone.isNotEmpty)
                            Text(b.phone,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.bodySmall(
                                        color: cc.textTertiary)
                                    .copyWith(fontSize: 11.5)),
                        ]),
                    Text(b.number,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: moneyStyle(
                            color: cc.textSecondary,
                            size: 12,
                            weight: FontWeight.w500)),
                    Text(_services(b),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall(color: cc.textPrimary)
                            .copyWith(fontSize: 12.5)),
                    Text(b.createdBy.isEmpty ? '—' : b.createdBy,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall(color: cc.textSecondary)
                            .copyWith(fontSize: 12)),
                    AgeChip(b.updatedAt),
                    Text(money(b.sellPkr),
                        style: moneyStyle(weight: FontWeight.w700)),
                    _postButton(b),
                  ],
                )
              else
                Container(
                  key: ValueKey('waiting-${b.number}'),
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.md, vertical: 12),
                  decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: cc.line))),
                  child: Row(children: [
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(b.customerName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.body(color: cc.textPrimary)
                                    .copyWith(fontWeight: FontWeight.w600)),
                            Text('${b.number} · ${_services(b)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.bodySmall(
                                    color: cc.textTertiary)),
                            const SizedBox(height: 4),
                            Text('PKR ${money(b.sellPkr)}',
                                style: moneyStyle(weight: FontWeight.w700)),
                          ]),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    _postButton(b),
                  ]),
                ),
            if (shown.length > 50)
              Padding(
                padding: const EdgeInsets.all(AppSpace.md),
                child: Text('Showing the 50 oldest of ${shown.length}.',
                    style: AppType.bodySmall(color: cc.textTertiary)),
              ),
            if (table)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Text(
                    'Keyboard: Up and Down arrows choose a booking · Enter opens its '
                    'invoice · Ctrl+Enter saves it · Enter confirms.',
                    key: const ValueKey('waiting-keys-hint'),
                    style: AppType.bodySmall(color: cc.textTertiary)
                        .copyWith(fontSize: 11.5)),
              ),
          ],
        ]),
      ),
      );
    });
  }
}
