/// Vendor and cost for one service of a booking: choose the vendor from
/// the vendor master, see the bills that vendor already has in the
/// ledger and allocate one, or enter a new cost when there is none.
/// A bill that looks the same as the cost being typed is shown first:
/// nothing is entered twice without a yes.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/booking_costs.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/booking_spec.dart';
import 'booking_cost_providers.dart';
import 'widgets/fx_convert.dart';
import 'widgets/vendor_field.dart';

Future<void> showBookingCostLink(
        BuildContext context, ConfirmedBooking b, BookingComponent c) =>
    showDialog<void>(
        context: context, builder: (_) => BookingCostLinkDialog(b: b, c: c));

/// The bills a new cost of [pkr] could be a second copy of: not
/// cancelled, and the same amount or already on this booking.
List<VendorBill> possibleDuplicates(
        List<VendorBill> bills, num pkr, String booking) =>
    [
      for (final v in bills)
        if (v.status != 'Cancelled' &&
            ((v.amountPkr - pkr).abs() < 1 ||
                (v.remainingPkr - pkr).abs() < 1 ||
                v.allocatedTo.split(', ').contains(booking)))
          v,
    ];

class BookingCostLinkDialog extends ConsumerStatefulWidget {
  const BookingCostLinkDialog({super.key, required this.b, required this.c});
  final ConfirmedBooking b;
  final BookingComponent c;

  @override
  ConsumerState<BookingCostLinkDialog> createState() => _State();
}

class _State extends ConsumerState<BookingCostLinkDialog> {
  late final _vendor = TextEditingController(text: widget.c.supplierName);
  late String _vendorId = widget.c.supplierId;
  final _cost = TextEditingController();
  final _alloc = TextEditingController();
  FxPrice? _fx;
  String _fxProblem = '';
  List<VendorBill>? _bills;
  VendorBill? _picked;
  String _error = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (_vendorId.isNotEmpty) _load();
  }

  @override
  void dispose() {
    _vendor.dispose();
    _cost.dispose();
    _alloc.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final id = _vendorId;
    setState(() {
      _bills = null;
      _picked = null;
      _error = '';
    });
    if (id.isEmpty) return;
    try {
      final bills = await ref.read(bookingCostsApiProvider).vendorBills(id);
      if (mounted && id == _vendorId) setState(() => _bills = bills);
    } on BookingCostsFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _run(Future<void> Function() work) async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await work();
      ref.invalidate(bookingCostsProvider);
      if (mounted) Navigator.pop(context);
    } on BookingCostsFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _link(VendorBill v) {
    final typed = num.tryParse(_alloc.text.replaceAll(',', '').trim()) ?? 0;
    return _run(() => ref.read(bookingCostsApiProvider).linkBill(
        widget.b.number, widget.c.id, v.id, typed > 0 ? typed : v.remainingPkr));
  }

  Future<void> _saveNew() async {
    final pkr = num.tryParse(_cost.text.replaceAll(',', '').trim()) ?? 0;
    if (_vendorId.isEmpty) {
      setState(() => _error = 'Choose the vendor from the list first.');
      return;
    }
    if (_fxProblem.isNotEmpty) {
      setState(() => _error = _fxProblem);
      return;
    }
    if (pkr <= 0) {
      setState(() => _error = 'Write the cost.');
      return;
    }
    final same =
        possibleDuplicates(_bills ?? const [], pkr, widget.b.number);
    if (same.isNotEmpty) {
      final choice = await showDialog<Object>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: const Text('This may already be entered'),
                content: SizedBox(
                    width: 520,
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${_vendor.text} already has '
                              '${same.length == 1 ? 'a bill' : 'bills'} '
                              'that look like this cost. Use the existing '
                              'one instead of entering it again?'),
                          const SizedBox(height: AppSpace.sm),
                          for (final v in same)
                            ListTile(
                              key: ValueKey('dup-link-${v.id}'),
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              enabled: v.canAllocate,
                              title: Text(_billTitle(v)),
                              subtitle: Text(_billState(v)),
                              trailing: v.canAllocate
                                  ? const Text('Link this')
                                  : null,
                              onTap: () => Navigator.pop(ctx, v),
                            ),
                        ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  TextButton(
                      key: const ValueKey('dup-separate'),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('It is a different cost: save it')),
                ],
              ));
      if (choice is VendorBill) return _link(choice);
      if (choice != true) return;
    }
    await _run(() => ref.read(bookingCostsApiProvider).setComponentCost(
        widget.b.number, widget.c.id, pkr,
        fx: _fx, vendorId: _vendorId, vendorName: _vendor.text.trim()));
  }

  String _billTitle(VendorBill v) => [
        v.refNo.isEmpty ? 'Bill' : v.refNo,
        if (v.date.isNotEmpty) v.date,
        if (v.currency != 'PKR' && v.amountFx > 0)
          '${v.currency} ${MoneyFormat().format(v.amountFx)}',
        'PKR ${MoneyFormat().format(v.amountPkr)}',
      ].join(' · ');

  String _billState(VendorBill v) => [
        '${v.status}${v.posted ? ' · posted' : ''}',
        if (v.allocatedPkr > 0)
          'PKR ${MoneyFormat().format(v.allocatedPkr)} on ${v.allocatedTo}',
        if (v.status != 'Cancelled')
          'PKR ${MoneyFormat().format(v.remainingPkr)} left to allocate',
        if (v.description.isNotEmpty) v.description,
      ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final spec = bookingSpecFor(widget.c.kind);
    final bills = _bills;
    return AlertDialog(
      title: Text('Vendor and cost · ${spec.label}', style: AppType.h3()),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'Booking ${widget.b.number}. Choose the vendor, then '
                  'pick one of its existing bills. Enter a new cost only '
                  'when the bill is not in the system yet.',
                  style: AppType.bodySmall(color: cc.textSecondary)),
              const SizedBox(height: AppSpace.sm),
              VendorField(
                  controller: _vendor,
                  service: widget.c.kind,
                  label: 'Vendor (name or code)',
                  onPicked: (id) {
                    if (id == _vendorId) return;
                    _vendorId = id;
                    _load();
                  }),
              const SizedBox(height: AppSpace.md),
              Text('EXISTING BILLS OF THIS VENDOR',
                  style: AppType.eyebrow(color: cc.textTertiary)),
              if (_vendorId.isEmpty)
                Text('Choose a vendor to see its bills.',
                    style: AppType.bodySmall(color: cc.textSecondary))
              else if (bills == null && _error.isEmpty)
                const Padding(
                    padding: EdgeInsets.all(AppSpace.sm),
                    child: LinearProgressIndicator())
              else if (bills != null && bills.isEmpty)
                Text('This vendor has no bill in the ledger yet.',
                    key: const ValueKey('cost-link-none'),
                    style: AppType.bodySmall(color: cc.textSecondary))
              else
                for (final v in bills ?? const <VendorBill>[])
                  RadioListTile<String>(
                    key: ValueKey('cost-link-bill-${v.id}'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: v.id,
                    // ignore: deprecated_member_use
                    groupValue: _picked?.id,
                    // ignore: deprecated_member_use
                    onChanged: !v.canAllocate
                        ? null
                        : (_) => setState(() {
                              _picked = v;
                              _alloc.text = '${v.remainingPkr}';
                            }),
                    title: Text(_billTitle(v)),
                    subtitle: Text(_billState(v),
                        style: AppType.bodySmall(
                            color: v.canAllocate
                                ? cc.textSecondary
                                : cc.textTertiary)),
                  ),
              if (_picked != null) ...[
                const SizedBox(height: AppSpace.sm),
                Row(children: [
                  SizedBox(
                    width: 220,
                    child: TextField(
                        key: const ValueKey('cost-link-amount'),
                        controller: _alloc,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                            isDense: true,
                            labelText: 'Allocate to this booking (PKR)',
                            helperText: 'Up to PKR '
                                '${MoneyFormat().format(_picked!.remainingPkr)}')),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  FilledButton(
                      key: const ValueKey('cost-link-save'),
                      onPressed: _busy ? null : () => _link(_picked!),
                      child: const Text('Link this bill')),
                ]),
              ],
              const Divider(height: AppSpace.xl),
              Text('OR A NEW COST, NOT BILLED YET',
                  style: AppType.eyebrow(color: cc.textTertiary)),
              const SizedBox(height: AppSpace.md),
              FxConvert(
                  what: 'Cost',
                  kind: widget.c.kind,
                  pkr: _cost,
                  onProblem: (p) => _fxProblem = p,
                  onChanged: (p) => _fx = p),
              const SizedBox(height: AppSpace.md),
              TextField(
                  key: const ValueKey('cost-link-new-pkr'),
                  controller: _cost,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      isDense: true, labelText: 'Cost (PKR)')),
              if (_error.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(top: AppSpace.sm),
                    child: Text(_error,
                        key: const ValueKey('cost-link-error'),
                        style: AppType.bodySmall(color: cc.error))),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Close')),
        OutlinedButton(
            key: const ValueKey('cost-link-new-save'),
            onPressed: _busy ? null : _saveNew,
            child: const Text('Save new cost')),
      ],
    );
  }
}
