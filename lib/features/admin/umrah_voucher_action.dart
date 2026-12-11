/// The Umrah voucher of a booking: a few optional boxes the booking
/// does not hold, then Preview or Download.
library;

import 'package:flutter/material.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/pdf_deliver.dart';
import '../../core/utils/export/umrah_voucher_pdf.dart';
import '../../data/models/booking_crm.dart';
import 'widgets/admin_ui.dart' show dialogWidth;

/// [only] makes it the voucher of that one service instead of the trip.
Future<void> showUmrahVoucher(BuildContext context, ConfirmedBooking b,
        {BookingComponent? only}) =>
    showDialog<void>(
        context: context, builder: (_) => _Dialog(booking: b, only: only));

class _Dialog extends StatefulWidget {
  const _Dialog({required this.booking, this.only});
  final ConfirmedBooking booking;
  final BookingComponent? only;

  @override
  State<_Dialog> createState() => _State();
}

class _State extends State<_Dialog> {
  final _c = {
    for (final k in const ['saudi', 'hcn', 'branch', 'group', 'remarks'])
      k: TextEditingController(),
  };

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  UmrahVoucherData get _data => umrahVoucherFrom(widget.booking,
      onlyComponentId: widget.only?.id ?? '',
      extras: UmrahVoucherExtras(
          saudiCompany: _c['saudi']!.text.trim(),
          hcnNo: _c['hcn']!.text.trim(),
          branch: _c['branch']!.text.trim(),
          group: _c['group']!.text.trim(),
          remarks: _c['remarks']!.text.trim()));

  Widget _box(String key, String label, {String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.sm),
        child: TextField(
          key: ValueKey('umrah-voucher-$key'),
          controller: _c[key],
          decoration: InputDecoration(labelText: label, hintText: hint),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final v = umrahVoucherFrom(widget.booking,
        onlyComponentId: widget.only?.id ?? '');
    return AlertDialog(
      title: Text(widget.only == null
          ? 'Umrah voucher'
          : 'Umrah voucher · this service only'),
      content: SizedBox(
        width: dialogWidth(context, 460),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'Booking ${widget.booking.number} · '
                  '${v.pilgrims.length} pilgrim${v.pilgrims.length == 1 ? '' : 's'}, '
                  '${v.stays.length} hotel stay${v.stays.length == 1 ? '' : 's'}, '
                  '${v.outbound.length + v.inbound.length} flight${v.outbound.length + v.inbound.length == 1 ? '' : 's'}, '
                  '${v.transport.length} transport. No price is printed.',
                  key: const ValueKey('umrah-voucher-summary'),
                  style: AppType.bodySmall(color: cc.textSecondary)),
              const SizedBox(height: AppSpace.md),
              Text('OPTIONAL · PRINTED IF FILLED',
                  style: AppType.eyebrow(color: cc.textTertiary)),
              const SizedBox(height: AppSpace.sm),
              _box('saudi', 'Saudi company'),
              _box('hcn', 'HCN / voucher number'),
              _box('branch', 'Branch', hint: 'e.g. LHE'),
              _box('group', 'Group'),
              _box('remarks', 'Remarks'),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
        OutlinedButton.icon(
          key: const ValueKey('umrah-voucher-preview'),
          icon: const Icon(Icons.visibility_outlined, size: 16),
          label: const Text('Preview'),
          onPressed: () => runPdfGuarded(() => previewUmrahVoucherPdf(_data),
              label: 'Umrah voucher'),
        ),
        FilledButton.icon(
          key: const ValueKey('umrah-voucher-download'),
          icon: const Icon(Icons.download, size: 16),
          label: const Text('Download PDF'),
          onPressed: () => runPdfGuarded(() => downloadUmrahVoucherPdf(_data),
              label: 'Umrah voucher'),
        ),
      ],
    );
  }
}
