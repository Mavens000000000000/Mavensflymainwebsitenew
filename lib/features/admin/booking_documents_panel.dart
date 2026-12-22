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
import '../../core/utils/export/pdf_deliver.dart';
import '../../data/booking_costs.dart' show passBookingDocuments, passBookingStatuses;
import '../../data/models/booking_crm.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/permissions.dart';
import '../../data/notifications.dart';
import '../ramadan_offer/ramadan_image_compress.dart';
import 'admin_providers.dart';
import 'booking_documents.dart';
import 'widgets/admin_ui.dart';
import 'widgets/file_viewer.dart' show noPicture;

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
    final loose = looseDocuments(docs, booking);
    final missing = [for (final s in slots) if (s.missing) s];
    final passedCount = slots.where((s) => s.passed).length;
    // Passing a missing document is the CEO's and the Admin Manager's
    // decision; the server refuses anyone else.
    final me = ref.watch(staffSelfProvider).value;
    final canPass = me != null &&
        (me.department == Department.superAdmin ||
            me.role == StaffRole.systemAdmin.id);

    return AdminPanel(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          // A Row with a Spacer cannot give way: inside the booking
          // dialog on a phone (about 290 px) the title, "Pass all N" and
          // the pill ran 85 px past the panel. A Wrap takes a second line.
          Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
            Text('DOCUMENTS',
                style: AppType.eyebrow(color: cc.textTertiary)),
            const InfoHint(
                'The required list comes from the services on this '
                'booking. Uploading over a file keeps the old one — a '
                'document trail is evidence, and nothing here deletes.'),
            if (canPass && missing.length > 1)
              TextButton.icon(
                key: const ValueKey('docs-pass-all'),
                icon: const Icon(Icons.done_all, size: 15),
                label: Text('Pass all ${missing.length}'),
                onPressed: () => passDocuments(context, booking,
                    [for (final s in missing) s.passKey],
                    what: '${missing.length} missing documents'),
              ),
            if (missing.isNotEmpty)
              StatusPill('${missing.length} MISSING', cc.error)
            else if (slots.isNotEmpty)
              StatusPill(
                  passedCount > 0 ? 'COMPLETE · $passedCount PASSED' : 'COMPLETE',
                  cc.success),
          ]),
          const SizedBox(height: AppSpace.sm),
          if (async.hasError)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: AppSpace.sm),
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.sm, vertical: 8),
              decoration: BoxDecoration(
                color: cc.error.withValues(alpha: .08),
                border:
                    Border.all(color: cc.error.withValues(alpha: .45)),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Row(children: [
                Icon(Icons.error_outline, size: 16, color: cc.error),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Could not load the documents: ${async.error}',
                      style: AppType.bodySmall(color: cc.error)
                          .copyWith(fontWeight: FontWeight.w700)),
                ),
              ]),
            ),
          // While the stream is still loading, `docs` is empty and
          // every required slot reads as missing — say so instead
          // of flashing a false "No paperwork yet".
          if (async.isLoading && !async.hasValue)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
              child: Text('Loading documents…',
                  style: AppType.bodySmall(color: cc.textTertiary)),
            )
          else if (slots.isEmpty && loose.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpace.sm),
              child: EmptyState.noneExist(
                icon: Icons.folder_open_outlined,
                title: 'No paperwork yet',
                message: 'Add a service and the paperwork it needs '
                    'appears here — each service brings its own list.',
              ),
            ),
          for (final s in slots)
            _SlotRow(
              booking: booking,
              state: s,
              canManage: canManage,
              canPass: canPass,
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
    this.canPass = false,
  });
  final ConfirmedBooking booking;
  final DocSlotState state;
  final bool canManage;
  final bool canPass;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = state;
    final ok = s.filled || s.passed;
    final colour =
        ok ? cc.success : (s.slot.required ? cc.error : cc.textTertiary);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(
            ok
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
                  if (s.passed)
                    'Passed by ${s.passedBy}'
                        '${s.passReason.isEmpty ? '' : ': ${s.passReason}'}'
                  else if (!s.filled && s.slot.hint.isNotEmpty)
                    s.slot.hint,
                ].join(' · '),
                style: AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(fontSize: 11)),
          ]),
        ),
        if (s.filled)
          TextButton(
            onPressed: () =>
                viewBookingDocument(context, ref, booking.number, s.current!),
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
            child: const Text('Open', style: TextStyle(fontSize: 11.5)),
          ),
        if (canPass && s.missing)
          TextButton(
            key: ValueKey('doc-pass-${s.passKey}'),
            onPressed: () => passDocuments(context, booking, [s.passKey],
                what: s.slot.label),
            style: TextButton.styleFrom(
                minimumSize: const Size(44, 44),
                foregroundColor: cc.success),
            child: const Text('Pass', style: TextStyle(fontSize: 11.5)),
          ),
        if (canPass && s.passed)
          TextButton(
            key: ValueKey('doc-unpass-${s.passKey}'),
            onPressed: () => passDocuments(context, booking, [s.passKey],
                what: s.slot.label, pass: false),
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
            child: const Text('Undo pass', style: TextStyle(fontSize: 11.5)),
          ),
        if (canManage)
          TextButton(
            onPressed: () => uploadBookingDocument(context, ref,
                booking: booking,
                slot: s.slot.key,
                label: s.slot.label,
                componentId: s.componentId,
                supersedes: s.supersedes),
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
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
            child: Text(
                [doc.fileName, documentServiceNote(booking, doc)]
                    .where((s) => s.isNotEmpty)
                    .join(' · '),
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall().copyWith(fontSize: 12)),
          ),
          TextButton(
            onPressed: () =>
                viewBookingDocument(context, ref, booking.number, doc),
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
            child: const Text('Open', style: TextStyle(fontSize: 11.5)),
          ),
        ]),
      );
}

/// Passes [keys] without a file (or takes the pass back), after asking
/// for an optional reason. Recorded with who and when.
Future<void> passDocuments(
    BuildContext context, ConfirmedBooking booking, List<String> keys,
    {required String what, bool pass = true}) async {
  final messenger = ScaffoldMessenger.of(context);
  final reason = TextEditingController();
  if (pass) {
    final yes = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
              title: Text('Pass $what?'),
              content: SingleChildScrollView(child: SizedBox(
                width: 420,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(
                      'It turns green and stops counting as missing. Your '
                      'name and the time are recorded, and it can be '
                      'undone.',
                      style: AppType.bodySmall(color: cc.textSecondary)),
                  const SizedBox(height: AppSpace.sm),
                  TextField(
                    key: const ValueKey('doc-pass-reason'),
                    controller: reason,
                    autofocus: true,
                    decoration: const InputDecoration(
                        labelText: 'Reason (optional)'),
                  ),
                ]),
              )),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(d, false),
                    child: const Text('Cancel')),
                FilledButton(
                    key: const ValueKey('doc-pass-confirm'),
                    onPressed: () => Navigator.pop(d, true),
                    child: const Text('Pass')),
              ],
            ));
    if (yes != true) return;
  }
  try {
    await passBookingDocuments(booking.number, keys,
        pass: pass, reason: reason.text.trim());
    messenger.showSnackBar(SnackBar(
        content: Text(pass ? 'Passed: $what.' : 'Pass removed: $what.')));
  } catch (e) {
    messenger.showSnackBar(
        SnackBar(backgroundColor: cc.error, content: Text('$e')));
  }
}

/// Passes red service statuses and overdue tasks (or takes the pass
/// back), after asking for an optional reason. CEO and Admin Manager.
Future<void> passStatuses(BuildContext context, ConfirmedBooking booking,
    {List<String> components = const [],
    List<String> tasks = const [],
    required String what,
    bool pass = true}) async {
  final messenger = ScaffoldMessenger.of(context);
  final reason = TextEditingController();
  if (pass) {
    final yes = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
              title: Text('Pass $what?'),
              content: SingleChildScrollView(child: SizedBox(
                width: 420,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(
                      'It turns green and stops counting as a problem. '
                      'The service keeps its real status, your name and '
                      'the time are recorded, and it can be undone.',
                      style: AppType.bodySmall(color: cc.textSecondary)),
                  const SizedBox(height: AppSpace.sm),
                  TextField(
                    key: const ValueKey('status-pass-reason'),
                    controller: reason,
                    autofocus: true,
                    decoration: const InputDecoration(
                        labelText: 'Reason (optional)'),
                  ),
                ]),
              )),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(d, false),
                    child: const Text('Cancel')),
                FilledButton(
                    key: const ValueKey('status-pass-confirm'),
                    onPressed: () => Navigator.pop(d, true),
                    child: const Text('Pass')),
              ],
            ));
    if (yes != true) return;
  }
  try {
    await passBookingStatuses(booking.number,
        components: components,
        tasks: tasks,
        pass: pass,
        reason: reason.text.trim());
    messenger.showSnackBar(SnackBar(
        content: Text(pass ? 'Passed: $what.' : 'Pass removed: $what.')));
  } catch (e) {
    messenger.showSnackBar(
        SnackBar(backgroundColor: cc.error, content: Text('$e')));
  }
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
  Uint8List bytes;
  try {
    bytes = await file.readAsBytes();
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: cc.error,
          content: Text('${file.name} could not be read: $e')));
    }
    return;
  }
  if (!context.mounted) return;
  final name = file.name.toLowerCase();
  // A photo of a passport from a phone is 2 to 4 MB: made smaller here,
  // so the desk is not asked to do it. A PDF stays as it is.
  final kept = compressForUpload(
      bytes: bytes,
      mime: name.endsWith('.pdf')
          ? 'application/pdf'
          : name.endsWith('.png')
              ? 'image/png'
              : name.endsWith('.webp')
                  ? 'image/webp'
                  : 'image/jpeg',
      name: file.name,
      limit: kBookingDocMaxBytes);
  if (kept.bytes.length > kBookingDocMaxBytes) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: cc.error,
        content: Text(
            '${file.name} is ${(kept.bytes.length / 1024).round()} KB. The '
            'limit is ${kBookingDocMaxBytes ~/ 1024} KB. '
            '${name.endsWith('.pdf') ? 'Photograph the page instead, or '
                'keep this PDF on the Documents screen.' : 'Photograph the '
                'page once more, closer and straight.'}')));
    return;
  }
  final repo = _repo(ref);
  final ok = await runGuarded(
    context,
    () => repo.upload(
      booking.number,
      slot: slot,
      label: label.isEmpty ? file.name : label,
      fileName: kept.name,
      mime: kept.mime,
      dataUri: 'data:${kept.mime};base64,${base64Encode(kept.bytes)}',
      sizeBytes: kept.bytes.length,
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
/// favourite thing to eat.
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
  // A missing blob decodes to zero bytes and used to open an empty
  // viewer as if the file were fine. Say what is actually wrong.
  if (data.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: cc.error,
        content: Text('${doc.fileName} has no stored copy — the '
            'upload did not finish. Upload it again.')));
    return;
  }
  final isImage = data.startsWith('data:image');
  // Decoded once, guarded: the old unguarded base64Decode inside
  // build threw on a corrupt blob and took the dialog down with it
  // (audit M-10).
  Uint8List bytes;
  try {
    bytes = base64Decode(data.substring(data.indexOf(',') + 1));
  } catch (_) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: cc.error,
        content: Text('${doc.fileName} could not be read — the '
            'stored copy looks damaged.')));
    return;
  }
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
                child: Image.memory(bytes,
                    errorBuilder:
                        noPicture(name: doc.fileName, bytes: bytes)),
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.all(AppSpace.md),
              child: Icon(Icons.picture_as_pdf_outlined, size: 44),
            ),
          const SizedBox(height: AppSpace.sm),
          // A PDF used to be a dead end here — an icon and Close,
          // no way to open or download the actual document
          // (audit M-10). Open previews in a new tab; Download
          // saves the file. Both go through the guarded deliver
          // path, so a blocked popup or failed save says so.
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (!isImage) ...[
              FilledButton.icon(
                onPressed: () => previewPdf(bytes, doc.fileName),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('Open'),
              ),
              const SizedBox(width: AppSpace.sm),
              OutlinedButton.icon(
                onPressed: () => runPdfGuarded(
                    () => deliverPdf(bytes, doc.fileName),
                    label: 'document'),
                icon: const Icon(Icons.download_outlined, size: 16),
                label: const Text('Download'),
              ),
              const SizedBox(width: AppSpace.sm),
            ],
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close')),
          ]),
        ]),
      ),
    ),
  );
}
