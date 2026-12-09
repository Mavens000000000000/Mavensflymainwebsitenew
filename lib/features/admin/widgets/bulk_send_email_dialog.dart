/// Sending several documents in one press, each to its own customer
/// with its own PDF and the standard words for its kind.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/utils/export/pdf_deliver.dart' show pdfFileName;
import '../../../data/document_email.dart';
import 'admin_ui.dart' show dialogWidth;

/// The most documents one press sends (the server allows 40 an hour).
const kBulkEmailLimit = 25;

/// One document offered to a bulk send.
class BulkEmailItem {
  const BulkEmailItem({
    required this.kind,
    required this.number,
    required this.to,
    required this.customerName,
    required this.buildPdf,
    this.amountText = '',
    this.dueText = '',
    this.fileTitle,
    this.cancelled = false,
    this.blockedReason,
  });

  final DocEmailKind kind;
  final String number;
  final String to;
  final String customerName;
  final String amountText;
  final String dueText;
  final String? fileTitle;
  final bool cancelled;

  /// A reason of the caller's own to leave it out ("Nothing due").
  final String? blockedReason;
  final Future<Uint8List> Function() buildPdf;

  /// Why this document cannot be sent at all, or null when it can.
  String? get blocked => cancelled
      ? 'Cancelled'
      : blockedReason ??
          (!isDocEmailAddress(to)
              ? 'No email address'
              : null);
}

/// Opens the dialog. Returns how many emails were sent.
Future<int> showBulkSendEmail(BuildContext context, List<BulkEmailItem> items,
    {String title = 'Send by email'}) async {
  final sent = await showDialog<int>(
    context: context,
    barrierDismissible: false,
    builder: (_) => BulkSendEmailDialog(items: items, title: title),
  );
  return sent ?? 0;
}

class BulkSendEmailDialog extends ConsumerStatefulWidget {
  const BulkSendEmailDialog(
      {super.key, required this.items, this.title = 'Send by email'});
  final List<BulkEmailItem> items;
  final String title;

  @override
  ConsumerState<BulkSendEmailDialog> createState() =>
      _BulkSendEmailDialogState();
}

class _BulkSendEmailDialogState extends ConsumerState<BulkSendEmailDialog> {
  DocMailbox _mailbox = DocMailbox.company;
  MailboxStatus? _status;
  bool _skipEmailed = true;
  bool _sending = false;
  bool _done = false;
  int _progress = 0;
  int _sent = 0;

  /// number -> why it was not sent, in the order they failed.
  final _failed = <BulkEmailItem, String>{};

  @override
  void initState() {
    super.initState();
    ref.read(documentEmailApiProvider).mailboxes().then((status) {
      if (!mounted || status == null) return;
      setState(() {
        _status = status;
        if (!status.company && status.gmail) _mailbox = DocMailbox.gmail;
      });
    });
  }

  bool _ready(DocMailbox m) => switch ((_status, m)) {
        (null, _) => true,
        (final s?, DocMailbox.company) => s.company,
        (final s?, DocMailbox.gmail) => s.gmail,
      };

  bool _emailed(BulkEmailItem i) =>
      ref
          .watch(docEmailSentNumbersProvider(i.kind))
          .value
          ?.contains(i.number) ??
      false;

  Future<void> _send(List<BulkEmailItem> queue) async {
    setState(() {
      _sending = true;
      _progress = 0;
    });
    final api = ref.read(documentEmailApiProvider);
    for (final item in queue) {
      if (!mounted) return;
      setState(() => _progress++);
      try {
        final Uint8List pdf;
        try {
          pdf = await item.buildPdf();
        } catch (_) {
          throw const DocumentEmailFailure('Could not prepare the PDF.');
        }
        await api.send(DocumentEmailRequest(
          kind: item.kind,
          number: item.number,
          to: item.to.trim(),
          mailbox: _mailbox,
          subject: defaultDocEmailSubject(item.kind, item.number),
          message: defaultDocEmailMessage(item.kind,
              customerName: item.customerName,
              amountText: item.amountText,
              dueText: item.dueText),
          customerName: item.customerName,
          filename: pdfFileName(
              item.fileTitle ?? '${item.number}-${item.customerName}'),
          pdf: pdf,
        ));
        _sent++;
        ref.invalidate(
            docEmailHistoryProvider((kind: item.kind, number: item.number)));
      } on DocumentEmailFailure catch (e) {
        _failed[item] = e.message;
      } catch (_) {
        _failed[item] = 'The email was not sent.';
      }
    }
    for (final kind in {for (final i in queue) i.kind}) {
      ref.invalidate(docEmailSentNumbersProvider(kind));
    }
    if (!mounted) return;
    setState(() {
      _sending = false;
      _done = true;
    });
  }

  Widget _line(String number, String name, String note, Color color) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Text('$number · $name',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall(color: cc.textPrimary)),
          ),
          const SizedBox(width: AppSpace.sm),
          Flexible(
            child: Text(note,
                textAlign: TextAlign.end,
                style: AppType.bodySmall(color: color)),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final blocked = [
      for (final i in widget.items)
        if (i.blocked != null) i,
    ];
    final already = [
      for (final i in widget.items)
        if (i.blocked == null && _emailed(i)) i,
    ];
    final sendable = [
      for (final i in widget.items)
        if (i.blocked == null && !(_skipEmailed && _emailed(i))) i,
    ];
    final queue = sendable.take(kBulkEmailLimit).toList();
    final over = sendable.length - queue.length;
    final canSend = !_sending && queue.isNotEmpty && _ready(_mailbox);

    final List<Widget> body;
    if (_done) {
      body = [
        Text(
            _failed.isEmpty
                ? '$_sent email${_sent == 1 ? '' : 's'} sent from '
                    '${_mailbox.label}.'
                : '$_sent sent, ${_failed.length} not sent.',
            key: const ValueKey('bulk-email-result'),
            style: AppType.bodySmall(
                color: _failed.isEmpty ? cc.success : cc.warning)),
        if (_failed.isNotEmpty) ...[
          const SizedBox(height: AppSpace.smd),
          Text('NOT SENT', style: AppType.eyebrow(color: cc.textTertiary)),
          const SizedBox(height: AppSpace.xs),
          for (final e in _failed.entries)
            _line(e.key.number, e.key.customerName, e.value, cc.error),
        ],
      ];
    } else {
      body = [
        Text(
            'Each customer receives their own document as a PDF, with '
            'the standard message for it, signed with your name.',
            style: AppType.bodySmall(color: cc.textSecondary)),
        const SizedBox(height: AppSpace.md),
        Text('SEND FROM', style: AppType.eyebrow(color: cc.textTertiary)),
        const SizedBox(height: AppSpace.xs),
        Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.xs, children: [
          for (final m in DocMailbox.values)
            ChoiceChip(
              key: ValueKey('bulk-email-mailbox-${m.id}'),
              label: Text(_ready(m) ? m.label : '${m.label} · not set up'),
              selected: _mailbox == m,
              onSelected: _sending || !_ready(m)
                  ? null
                  : (_) => setState(() => _mailbox = m),
            ),
        ]),
        if (already.isNotEmpty) ...[
          const SizedBox(height: AppSpace.sm),
          CheckboxListTile(
            key: const ValueKey('bulk-email-skip-emailed'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _skipEmailed,
            onChanged: _sending
                ? null
                : (v) => setState(() => _skipEmailed = v ?? true),
            title: Text(
                widget.items.any(
                        (i) => i.kind == DocEmailKind.paymentReminder)
                    ? 'Leave out ${already.length} already reminded'
                    : 'Leave out ${already.length} already emailed',
                style: AppType.bodySmall(color: cc.textPrimary)),
          ),
        ],
        const SizedBox(height: AppSpace.md),
        Text('WILL BE SENT (${queue.length})',
            style: AppType.eyebrow(color: cc.textTertiary)),
        const SizedBox(height: AppSpace.xs),
        if (queue.isEmpty)
          Text('Nothing to send.',
              style: AppType.bodySmall(color: cc.textSecondary)),
        for (final i in queue)
          _line(i.number, i.customerName, i.to.trim(), cc.textSecondary),
        if (over > 0)
          Text(
              '$over more are left for the next press: one press sends '
              'at most $kBulkEmailLimit.',
              key: const ValueKey('bulk-email-over'),
              style: AppType.bodySmall(color: cc.warning)),
        if (blocked.isNotEmpty) ...[
          const SizedBox(height: AppSpace.md),
          Text('LEFT OUT (${blocked.length})',
              style: AppType.eyebrow(color: cc.textTertiary)),
          const SizedBox(height: AppSpace.xs),
          for (final i in blocked)
            _line(i.number, i.customerName, i.blocked!, cc.warning),
        ],
        if (!_ready(_mailbox)) ...[
          const SizedBox(height: AppSpace.smd),
          Text(
              '${_mailbox.label} is not set up yet. Ask the CEO office to '
              'add it in Email & AI Setup.',
              style: AppType.bodySmall(color: cc.error)),
        ],
      ];
    }

    return AlertDialog(
      title: Text(widget.title, style: AppType.h2Page()),
      content: SizedBox(
        width: dialogWidth(context, 560),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: body,
          ),
        ),
      ),
      actions: _done
          ? [
              FilledButton(
                key: const ValueKey('bulk-email-close'),
                onPressed: () => Navigator.pop(context, _sent),
                child: const Text('Close'),
              ),
            ]
          : [
              TextButton(
                onPressed: _sending ? null : () => Navigator.pop(context, 0),
                child: const Text('Go back'),
              ),
              FilledButton.icon(
                key: const ValueKey('bulk-email-submit'),
                onPressed: canSend ? () => _send(queue) : null,
                icon: const Icon(Icons.send_outlined, size: 18),
                label: Text(_sending
                    ? 'Sending $_progress of ${queue.length}…'
                    : 'Send ${queue.length} '
                        'email${queue.length == 1 ? '' : 's'}'),
              ),
            ],
    );
  }
}
