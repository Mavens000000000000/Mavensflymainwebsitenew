/// Vendor bills and the bookings each is allocated to. One list, read
/// from the vendor ledger: opened from the Costing report, a vendor's
/// statement, Posting Center and the morning reminder.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/booking_costs.dart';
import 'booking_detail.dart';
import 'widgets/admin_ui.dart';

Future<void> showVendorBillTrail(
  BuildContext context, {
  String vendorId = '',
  String vendorName = '',
  bool onlyOpen = false,
}) => showDialog<void>(
  context: context,
  builder: (_) => VendorBillTrailDialog(
    vendorId: vendorId,
    vendorName: vendorName,
    onlyOpen: onlyOpen,
  ),
);

class VendorBillTrailDialog extends ConsumerStatefulWidget {
  const VendorBillTrailDialog({
    super.key,
    this.vendorId = '',
    this.vendorName = '',
    this.onlyOpen = false,
  });
  final String vendorId;
  final String vendorName;
  final bool onlyOpen;

  @override
  ConsumerState<VendorBillTrailDialog> createState() => _State();
}

class _State extends ConsumerState<VendorBillTrailDialog> {
  List<VendorBill>? _bills;
  String _error = '';
  late bool _onlyOpen = widget.onlyOpen;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bills = await ref
          .read(bookingCostsApiProvider)
          .billTrail(vendorId: widget.vendorId);
      if (mounted) setState(() => _bills = bills);
    } on BookingCostsFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  static bool _open(VendorBill v) =>
      v.status != 'Cancelled' && v.remainingPkr > 0;

  Widget _row(BuildContext context, VendorBill v) {
    final f = MoneyFormat();
    return Padding(
      key: ValueKey('bill-trail-${v.id}'),
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  [
                    v.refNo.isEmpty ? 'Bill' : v.refNo,
                    if (widget.vendorId.isEmpty && v.vendorName.isNotEmpty)
                      v.vendorName,
                    if (v.date.isNotEmpty) v.date,
                    if (v.currency != 'PKR' && v.amountFx > 0)
                      '${v.currency} ${f.format(v.amountFx)}',
                  ].join(' · '),
                  style: AppType.body(),
                ),
              ),
              Text('PKR ${f.format(v.amountPkr)}', style: AppType.body()),
            ],
          ),
          Text(
            [
              v.status,
              if (v.status != 'Cancelled')
                'PKR ${f.format(v.remainingPkr)} left to allocate',
              if (v.description.isNotEmpty) v.description,
            ].join(' · '),
            style: AppType.bodySmall(
              color: _open(v) ? cc.warning : cc.textSecondary,
            ),
          ),
          if (v.allocations.isEmpty && v.status != 'Cancelled')
            Text(
              'Not linked to any booking yet.',
              style: AppType.bodySmall(color: cc.textTertiary),
            )
          else
            Wrap(
              spacing: AppSpace.sm,
              children: [
                for (final a in v.allocations)
                  a.booking.startsWith('invoice ')
                      ? Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            'Cost of ${a.booking} · PKR ${f.format(a.amountPkr)}',
                          ),
                        )
                      : ActionChip(
                          key: ValueKey('bill-trail-${v.id}-${a.booking}'),
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(Icons.open_in_new, size: 14),
                          label: Text(
                            '${a.booking} · PKR ${f.format(a.amountPkr)}',
                          ),
                          onPressed: () =>
                              showBookingDetail(context, a.booking),
                        ),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _bills;
    final rows = [
      for (final v in all ?? const <VendorBill>[])
        if (!_onlyOpen || _open(v)) v,
    ];
    final open = [
      for (final v in all ?? const <VendorBill>[])
        if (_open(v)) v,
    ];
    final left = open.fold<num>(0, (s, v) => s + v.remainingPkr);
    final phone = MediaQuery.sizeOf(context).width < 600;
    return AlertDialog(
      insetPadding: phone ? const EdgeInsets.all(AppSpace.sm) : null,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.vendorId.isEmpty
                ? 'Vendor bills and their bookings'
                : 'Bills and bookings · ${widget.vendorName}',
            style: AppType.h2Page(),
          ),
          const SizedBox(height: AppSpace.xs),
          Text(
            all == null
                ? (_error.isEmpty ? 'Loading…' : _error)
                : open.isEmpty
                ? '${all.length} bill${all.length == 1 ? '' : 's'}. '
                      'Every bill is allocated.'
                : '${all.length} bill${all.length == 1 ? '' : 's'}; '
                      '${open.length} not fully allocated, '
                      'PKR ${MoneyFormat().format(left)} with no booking. '
                      'Link a bill from the booking: Costing, '
                      'Add vendor and cost.',
            key: const ValueKey('bill-trail-summary'),
            style: AppType.bodySmall(
              color: _error.isEmpty ? cc.textSecondary : cc.error,
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          SegmentedButton<bool>(
            key: const ValueKey('bill-trail-filter'),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('All bills')),
              ButtonSegment(value: true, label: Text('Not fully allocated')),
            ],
            selected: {_onlyOpen},
            onSelectionChanged: (v) => setState(() => _onlyOpen = v.first),
          ),
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 760),
        child: all == null
            ? SizedBox(
                height: 80,
                child: Center(
                  child: _error.isEmpty
                      ? const CircularProgressIndicator()
                      : const SizedBox(),
                ),
              )
            : rows.isEmpty
            ? Text(
                _onlyOpen ? 'Nothing is waiting.' : 'No vendor bills yet.',
                style: AppType.body(),
              )
            : ListView.separated(
                shrinkWrap: true,
                itemCount: rows.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, i) => _row(context, rows[i]),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
