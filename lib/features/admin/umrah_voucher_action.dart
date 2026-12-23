/// The Umrah voucher of a booking: a few optional boxes the booking
/// does not hold, then Preview or Download.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/app_messenger.dart';
import '../../core/utils/export/pdf_deliver.dart';
import '../../core/utils/export/umrah_voucher_pdf.dart';
import '../../data/document_email.dart' show DocEmailKind;
import '../../data/finance_providers.dart' show partiesProvider;
import '../../data/models/booking_crm.dart';
import 'widgets/send_email_dialog.dart';
import 'admin_providers.dart';
import 'booking_repo.dart' show bookingTimelineEvent;
import 'widgets/admin_ui.dart' show dialogWidth;

/// [only] makes it the voucher of that one service instead of the trip.
///
/// What is typed is kept on the booking when [canSave], so it is
/// typed once.
Future<void> showUmrahVoucher(BuildContext context, ConfirmedBooking b,
        {BookingComponent? only,
        bool canSave = false,
        void Function(String kind)? onAdd}) =>
    showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            _Dialog(booking: b, only: only, canSave: canSave, onAdd: onAdd));

const _keys = ['saudi', 'hcn', 'branch', 'group', 'remarks'];

/// Keeps the typed boxes on the booking, with a line in its history.
typedef UmrahVoucherSaver = Future<void> Function(
    String bookingNumber, Map<String, String> values);

final umrahVoucherSaverProvider = Provider<UmrahVoucherSaver>((ref) {
  final me = ref.watch(staffSelfProvider).value?.email ?? '';
  return (number, values) async {
    final doc =
        FirebaseFirestore.instance.collection('confirmedBookings').doc(number);
    final batch = FirebaseFirestore.instance.batch()
      ..update(doc, {
        'umrahVoucher': values,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      })
      ..set(doc.collection('timeline').doc(),
          bookingTimelineEvent('Umrah voucher details saved', me));
    await batch.commit();
  };
});

class _Dialog extends ConsumerStatefulWidget {
  const _Dialog(
      {required this.booking, this.only, this.canSave = false, this.onAdd});

  /// Opens the booking's Add service form on a hotel, transport or
  /// flight; null when the login may not add one.
  final void Function(String kind)? onAdd;
  final bool canSave;
  final ConfirmedBooking booking;
  final BookingComponent? only;

  @override
  ConsumerState<_Dialog> createState() => _State();
}

class _State extends ConsumerState<_Dialog> {
  late final _c = {
    for (final k in _keys)
      k: TextEditingController(text: widget.booking.umrahVoucher[k] ?? ''),
  };
  late Map<String, String> _saved = _typed();

  Map<String, String> _typed() => {
        for (final k in _keys)
          if (_c[k]!.text.trim().isNotEmpty) k: _c[k]!.text.trim(),
      };

  /// Saves what changed, then makes the PDF. A save that fails does
  /// not stop the voucher: it is said, and the PDF still comes.
  Future<void> _make(Future<void> Function(UmrahVoucherData) deliver) async {
    final now = _typed();
    if (widget.canSave && now.toString() != _saved.toString()) {
      try {
        await ref.read(umrahVoucherSaverProvider)(widget.booking.number, now);
        _saved = now;
      } catch (_) {
        showRootSnack(
            'The voucher details could not be kept on the booking. '
            'The voucher is still made.',
            error: true);
      }
    }
    await deliver(_data);
  }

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
              if (widget.only == null && widget.onAdd != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text('ADD TO THE VOUCHER',
                    style: AppType.eyebrow(color: cc.textTertiary)),
                const SizedBox(height: 4),
                Wrap(spacing: AppSpace.sm, runSpacing: 4, children: [
                  for (final (kind, label, icon) in const [
                    ('hotel', 'Hotel stay', Icons.hotel_outlined),
                    ('transport', 'Transport', Icons.directions_bus_outlined),
                    ('flight', 'Flight', Icons.flight_outlined),
                  ])
                    OutlinedButton.icon(
                      key: ValueKey('umrah-voucher-add-$kind'),
                      icon: Icon(icon, size: 15),
                      label: Text('Add $label'),
                      onPressed: () {
                        Navigator.pop(context);
                        widget.onAdd!(kind);
                      },
                    ),
                ]),
                Text(
                    'Each is saved as a service of this booking, then '
                    'printed on the voucher.',
                    style: AppType.bodySmall(color: cc.textTertiary)),
              ],
              const SizedBox(height: AppSpace.md),
              Text(
                  widget.canSave
                      ? 'OPTIONAL · KEPT ON THE BOOKING'
                      : 'OPTIONAL · PRINTED IF FILLED',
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
        // One tap to the agent or group leader: the address on the
        // booking, else the agent's own, already filled in.
        OutlinedButton.icon(
          key: const ValueKey('umrah-voucher-email'),
          icon: const Icon(Icons.email_outlined, size: 16),
          label: const Text('Email'),
          onPressed: () async {
            final b = widget.booking;
            var to = b.email.trim();
            if (to.isEmpty && b.agentId.isNotEmpty) {
              to = (ref.read(partiesProvider).value ?? const [])
                      .where((p) => p.id == b.agentId)
                      .firstOrNull
                      ?.email
                      .trim() ??
                  '';
            }
            UmrahVoucherData? data;
            await _make((v) async => data = v);
            if (!context.mounted || data == null) return;
            await showSendDocumentEmail(context,
                kind: DocEmailKind.umrahVoucher,
                number: b.number,
                to: to,
                customerName: b.customerName,
                fileTitle: umrahVoucherTitle(data!),
                buildPdf: () => buildUmrahVoucherPdfBytes(data!));
          },
        ),
        OutlinedButton.icon(
          key: const ValueKey('umrah-voucher-preview'),
          icon: const Icon(Icons.visibility_outlined, size: 16),
          label: const Text('Preview'),
          onPressed: () => runPdfGuarded(() => _make(previewUmrahVoucherPdf),
              label: 'Umrah voucher'),
        ),
        FilledButton.icon(
          key: const ValueKey('umrah-voucher-download'),
          icon: const Icon(Icons.download, size: 16),
          label: const Text('Download PDF'),
          onPressed: () => runPdfGuarded(() => _make(downloadUmrahVoucherPdf),
              label: 'Umrah voucher'),
        ),
      ],
    );
  }
}
