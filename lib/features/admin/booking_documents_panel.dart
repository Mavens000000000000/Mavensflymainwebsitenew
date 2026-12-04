/// The paperwork panel: required slots first, then whatever else is on
/// file.
///
/// The slots come from the service specs, so a booking with a visa asks
/// for a photograph and one without does not — and a service added next
/// year brings its own paperwork list with no code here.
///
/// Nothing on this panel deletes. Uploading into a filled slot
/// supersedes the previous file and keeps it: which passport copy was on
/// file when the visa was applied for is a question asked after
/// something has gone wrong, and by then the answer must still exist.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/pdf_deliver.dart'
    show downloadPdfBytes, openPdfInNewTab, pdfFileName;
import '../../data/models/booking_crm.dart';
import '../../data/notifications.dart';
import 'admin_providers.dart';
import 'booking_documents.dart';
import 'widgets/admin_ui.dart';

BookingDocRepo _repo(WidgetRef ref) => BookingDocRepo(
    FirebaseFirestore.instance,
    ref.read(staffSelfProvider).value?.email ?? '');

class BookingDocumentsPanel extends ConsumerWidget {
  const BookingDocumentsPanel(
      {super.key, required this.booking, required this.canManage});
  final ConfirmedBooking booking;
  final bool canManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(bookingDocumentsProvider(booking.number));
    final docs = async.value ?? const <BookingDocument>[];
    final slots = docSlots(booking, docs);
    final loose = looseDocuments(docs);
    final missing = [for (final s in slots) if (s.missing) s];

    return AdminPanel(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Row(children: [
            Text('DOCUMENTS',
                style: AppType.eyebrow(color: cc.gold600)),
            const SizedBox(width: 6),
            const InfoHint(
                'The required list comes from the services on this '
                'booking. Uploading over a file keeps the old one — a '
                'document trail is evidence, and nothing here deletes.'),
            const Spacer(),
            if (missing.isNotEmpty)
              StatusPill('${missing.length} MISSING', cc.error)
            else if (slots.isNotEmpty)
              StatusPill('COMPLETE', cc.success),
          ]),
          const SizedBox(height: AppSpace.sm),
          if (async.hasError)
            Text('Could not load the documents: ${async.error}',
                style: AppType.bodySmall(color: cc.error)),
          if (slots.isEmpty && loose.isEmpty)
            Text(
                'Add a service and the paperwork it needs appears here.',
                style: AppType.bodySmall(color: cc.textSecondary)),
          for (final s in slots)
            _SlotRow(
              booking: booking,
              state: s,
              canManage: canManage,
            ),
          if (loose.isNotEmpty) ...[
            const SizedBox(height: AppSpace.sm),
            Text('ALSO ON FILE',
                style: AppType.eyebrow(color: cc.textTertiary)),
            for (final d in loose)
              _FileLine(booking: booking, doc: d),
          ],
          if (canManage) ...[
            const SizedBox(height: AppSpace.sm),
            TextButton.icon(
              icon: const Icon(Icons.upload_file, size: 15),
              label: const Text('Upload another document'),
              onPressed: () => uploadBookingDocument(context, ref,
                  booking: booking, slot: '', label: '', componentId: ''),
            ),
          ],
        ]),
      ),
    );
  }
}

class _SlotRow extends ConsumerWidget {
  const _SlotRow({
    required this.booking,
    required this.state,
    required this.canManage,
  });
  final ConfirmedBooking booking;
  final DocSlotState state;
  final bool canManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = state;
    final colour = s.filled
        ? cc.success
        : (s.slot.required ? cc.error : cc.textTertiary);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(
            s.filled
                ? Icons.check_circle
                : (s.slot.required
                    ? Icons.error_outline
                    : Icons.radio_button_unchecked),
            size: 16,
            color: colour),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Text(
                '${s.slot.label}'
                '${s.slot.required ? '' : ' (optional)'}',
                style: AppType.body().copyWith(fontSize: 13)),
            Text(
                [
                  s.componentLabel,
                  if (s.filled) s.current!.fileName,
                  if (s.filled && s.current!.uploadedBy.isNotEmpty)
                    s.current!.uploadedBy,
                  if (s.history.isNotEmpty)
                    '${s.history.length} earlier version'
                        '${s.history.length == 1 ? '' : 's'}',
                  if (!s.filled && s.slot.hint.isNotEmpty) s.slot.hint,
                ].join(' · '),
                style: AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(fontSize: 11)),
          ]),
        ),
        if (s.filled)
          TextButton(
            onPressed: () =>
                viewBookingDocument(context, ref, booking.number, s.current!),
            child: const Text('Open', style: TextStyle(fontSize: 11.5)),
          ),
        if (canManage)
          TextButton(
            onPressed: () => uploadBookingDocument(context, ref,
                booking: booking,
                slot: s.slot.key,
                label: s.slot.label,
                componentId: s.componentId,
                supersedes: s.supersedes),
            child: Text(s.filled ? 'Replace' : 'Upload',
                style: const TextStyle(fontSize: 11.5)),
          ),
      ]),
    );
  }
}

class _FileLine extends ConsumerWidget {
  const _FileLine({required this.booking, required this.doc});
  final ConfirmedBooking booking;
  final BookingDocument doc;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Icon(Icons.insert_drive_file_outlined,
              size: 15, color: cc.textTertiary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(doc.fileName,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall().copyWith(fontSize: 12)),
          ),
          TextButton(
            onPressed: () =>
                viewBookingDocument(context, ref, booking.number, doc),
            child: const Text('Open', style: TextStyle(fontSize: 11.5)),
          ),
        ]),
      );
}

/// Picks a file and stores it.
///
/// The size ceiling is enforced HERE rather than by the write failing:
/// Firestore's 1 MB limit rejects the document with a generic error, and
/// an operator who has just waited for a 4 MB passport scan to encode
/// deserves to be told the number.
Future<void> uploadBookingDocument(
  BuildContext context,
  WidgetRef ref, {
  required ConfirmedBooking booking,
  required String slot,
  required String label,
  required String componentId,
  String supersedes = '',
}) async {
  const typeGroup = XTypeGroup(
      label: 'Images & PDF',
      extensions: ['png', 'jpg', 'jpeg', 'webp', 'pdf']);
  final file = await openFile(acceptedTypeGroups: [typeGroup]);
  if (file == null) return;
  final bytes = await file.readAsBytes();
  if (!context.mounted) return;
  if (bytes.length > kBookingDocMaxBytes) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: cc.error,
        content: Text(
            '${file.name} is ${(bytes.length / 1024).round()} KB. The '
            'limit is ${kBookingDocMaxBytes ~/ 1024} KB — photograph the '
            'page rather than scanning it, or reduce the quality.')));
    return;
  }
  final name = file.name.toLowerCase();
  final mime = name.endsWith('.pdf')
      ? 'application/pdf'
      : name.endsWith('.png')
          ? 'image/png'
          : name.endsWith('.webp')
              ? 'image/webp'
              : 'image/jpeg';
  final repo = _repo(ref);
  final ok = await runGuarded(
    context,
    () => repo.upload(
      booking.number,
      slot: slot,
      label: label.isEmpty ? file.name : label,
      fileName: file.name,
      mime: mime,
      dataUri: 'data:$mime;base64,${base64Encode(bytes)}',
      sizeBytes: bytes.length,
      componentId: componentId,
      supersedes: supersedes,
    ),
    denied: 'Uploading a booking document needs "bookings.update".',
    success: supersedes.isEmpty
        ? '${file.name} saved.'
        : '${file.name} saved. The previous version is kept.',
  );
  if (!ok) return;
  // Quiet by design: the catalogue gives booking.docs the bell and
  // nothing else. Whoever is working the booking wants to know the
  // passport arrived; nobody wants a WhatsApp about it.
  await pushNotification(
    title: '${label.isEmpty ? file.name : label} — ${booking.number}',
    body: [
      booking.customerName,
      file.name,
      if (supersedes.isNotEmpty) 'replaces an earlier version',
    ].where((s) => s.isNotEmpty).join(' · '),
    type: 'document',
    event: 'booking.docs',
    dept: booking.dept,
    toEmail: booking.assignedTo,
    byEmail: ref.read(staffSelfProvider).value?.email ?? '',
  );
}

/// Fetches the bytes and shows them. Images render; a PDF is offered as
/// a card, because a web view of a data-URI PDF is a popup blocker's
/// favourite thing to eat. The card opens the PDF in a new tab or
/// downloads it from the bytes already fetched (G09-P1): it used to
/// offer an icon and Close, and nothing else.
Future<void> viewBookingDocument(BuildContext context, WidgetRef ref,
    String bookingNumber, BookingDocument doc) async {
  final repo = _repo(ref);
  var data = '';
  try {
    data = await repo.blob(bookingNumber, doc.id);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not open it: $e')));
    }
    return;
  }
  if (!context.mounted) return;
  await showBookingDocumentData(context, doc, data);
}

/// How the viewer hands a PDF's bytes to the browser (a new tab, or a
/// download), passed in so the dialog can be tested without one.
typedef PdfBytesAction = Future<void> Function(Uint8List bytes, String name);

/// The viewer itself, drawn from data already fetched (the test seam of
/// batch S2).
@visibleForTesting
Future<void> showBookingDocumentData(
  BuildContext context,
  BookingDocument doc,
  String data, {
  PdfBytesAction? open,
  PdfBytesAction? download,
}) async {
  final isImage = data.startsWith('data:image');
  await showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(doc.fileName, style: AppType.h3()),
          Text(
              [
                doc.label,
                if (doc.sizeBytes > 0) '${(doc.sizeBytes / 1024).round()} KB',
                if (doc.uploadedBy.isNotEmpty) doc.uploadedBy,
              ].join(' · '),
              style: AppType.bodySmall(color: cc.textTertiary)),
          const SizedBox(height: AppSpace.sm),
          if (isImage)
            Flexible(
              child: InteractiveViewer(
                child: Image.memory(
                    base64Decode(data.substring(data.indexOf(',') + 1))),
              ),
            )
          else if (data.isEmpty)
            // Nothing stored under the record: say so rather than open a
            // blank tab.
            Padding(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Text('This file could not be found in storage.',
                  style: AppType.bodySmall(color: cc.error)),
            )
          else ...[
            const Padding(
              padding: EdgeInsets.all(AppSpace.md),
              child: Icon(Icons.picture_as_pdf_outlined, size: 44),
            ),
            _PdfActions(
              data: data,
              name: pdfFileName(doc.fileName),
              open: open ?? openPdfInNewTab,
              download: download ?? downloadPdfBytes,
            ),
          ],
          const SizedBox(height: AppSpace.sm),
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
        ]),
      ),
    ),
  );
}

/// "Open in new tab" and "Download" for a stored PDF. The bytes are
/// decoded and handed to the browser inside the press itself, so no
/// popup blocker stands between the click and the tab; the file name is
/// made safe for a download first (an uploaded name can hold "/" or ":").
class _PdfActions extends StatefulWidget {
  const _PdfActions(
      {required this.data,
      required this.name,
      required this.open,
      required this.download});
  final String data;
  final String name;
  final PdfBytesAction open;
  final PdfBytesAction download;

  @override
  State<_PdfActions> createState() => _PdfActionsState();
}

class _PdfActionsState extends State<_PdfActions> {
  String _problem = '';

  Future<void> _run(PdfBytesAction action) async {
    final Uint8List bytes;
    try {
      bytes = base64Decode(
          widget.data.substring(widget.data.indexOf(',') + 1));
    } on FormatException {
      setState(() => _problem = 'This file could not be read.');
      return;
    }
    setState(() => _problem = '');
    try {
      await action(bytes, widget.name);
    } catch (_) {
      if (mounted) {
        setState(() => _problem =
            'The browser did not open the file. Try the other button.');
      }
    }
  }

  @override
  Widget build(BuildContext context) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          alignment: WrapAlignment.center,
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('Open in new tab'),
              onPressed: () => _run(widget.open),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.download_outlined, size: 16),
              label: const Text('Download'),
              onPressed: () => _run(widget.download),
            ),
          ],
        ),
        if (_problem.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.sm),
            child: Text(_problem,
                textAlign: TextAlign.center,
                style: AppType.bodySmall(color: cc.error)),
          ),
      ]);
}
