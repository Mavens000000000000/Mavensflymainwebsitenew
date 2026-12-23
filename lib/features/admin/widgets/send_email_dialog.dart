/// The "Send email" dialog of a document: who it goes to, which mailbox
/// it leaves from, the words around it, and the PDF it carries.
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

/// Opens the dialog. Returns true when the email was sent.
Future<bool> showSendDocumentEmail(
  BuildContext context, {
  required DocEmailKind kind,
  required String number,
  required Future<Uint8List> Function() buildPdf,
  String to = '',
  String customerName = '',
  String amountText = '',
  String dueText = '',
  String periodText = '',
  String? fileTitle,
}) async {
  final sent = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => SendDocumentEmailDialog(
      kind: kind,
      number: number,
      buildPdf: buildPdf,
      to: to,
      customerName: customerName,
      amountText: amountText,
      dueText: dueText,
      periodText: periodText,
      fileTitle: fileTitle,
    ),
  );
  return sent == true;
}

/// Who emailed a document, to whom and when. Shows nothing while it
/// loads or when the server cannot be asked.
class DocEmailHistory extends ConsumerWidget {
  const DocEmailHistory({
    super.key,
    required this.kind,
    required this.number,
    this.title = 'EMAIL HISTORY',
    this.hideWhenEmpty = false,
  });

  final DocEmailKind kind;
  final String number;
  final String title;

  /// For a secondary history (reminders): nothing at all until one exists.
  final bool hideWhenEmpty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sends = ref
        .watch(docEmailHistoryProvider((kind: kind, number: number)))
        .value;
    if (sends == null || (hideWhenEmpty && sends.isEmpty)) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: AppType.eyebrow(color: cc.textTertiary)),
        const SizedBox(height: AppSpace.xs),
        if (sends.isEmpty)
          Text('Not emailed yet.',
              style: AppType.bodySmall(color: cc.textSecondary))
        else
          for (final s in sends.take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(s.line,
                  style: AppType.bodySmall(color: cc.textSecondary)),
            ),
        if (sends.length > 5)
          Text('and ${sends.length - 5} earlier',
              style: AppType.bodySmall(color: cc.textTertiary)),
      ],
    );
  }
}

class SendDocumentEmailDialog extends ConsumerStatefulWidget {
  const SendDocumentEmailDialog({
    super.key,
    required this.kind,
    required this.number,
    required this.buildPdf,
    this.to = '',
    this.customerName = '',
    this.amountText = '',
    this.dueText = '',
    this.periodText = '',
    this.fileTitle,
  });

  final DocEmailKind kind;
  final String number;
  final Future<Uint8List> Function() buildPdf;
  final String to;
  final String customerName;
  final String amountText;
  final String dueText;
  final String periodText;
  final String? fileTitle;

  @override
  ConsumerState<SendDocumentEmailDialog> createState() =>
      _SendDocumentEmailDialogState();
}

class _SendDocumentEmailDialogState
    extends ConsumerState<SendDocumentEmailDialog> {
  late final _to = TextEditingController(text: widget.to.trim());
  final _cc = TextEditingController();
  late final _subject = TextEditingController(
      text: defaultDocEmailSubject(widget.kind, widget.number));
  late final _message = TextEditingController(
      text: defaultDocEmailMessage(widget.kind,
          customerName: widget.customerName,
          amountText: widget.amountText,
          dueText: widget.dueText,
          periodText: widget.periodText));
  DocMailbox _mailbox = DocMailbox.company;
  MailboxStatus? _status;
  bool _sending = false;
  String? _error;

  String get _filename =>
      pdfFileName(widget.fileTitle ?? '${widget.number}-${widget.customerName}');

  @override
  void initState() {
    super.initState();
    _to.addListener(_onToChanged);
    _loadMailboxes();
  }

  Future<void> _loadMailboxes() async {
    final status = await ref.read(documentEmailApiProvider).mailboxes();
    if (!mounted || status == null) return;
    setState(() {
      _status = status;
      // Start on a mailbox that can send, when only one can.
      if (!status.company && status.gmail) _mailbox = DocMailbox.gmail;
    });
  }

  void _onToChanged() => setState(() {});

  DocEmailKey get _key => (kind: widget.kind, number: widget.number);

  /// The newest earlier send to the address now in To, if any.
  DocEmailRecord? get _sentBefore {
    final to = _to.text.trim().toLowerCase();
    if (to.isEmpty) return null;
    final sends = ref.watch(docEmailHistoryProvider(_key)).value;
    for (final s in sends ?? const <DocEmailRecord>[]) {
      if (s.to.toLowerCase() == to) return s;
    }
    return null;
  }

  @override
  void dispose() {
    _to.dispose();
    _cc.dispose();
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  bool _ready(DocMailbox m) => switch ((_status, m)) {
        (null, _) => true,
        (final s?, DocMailbox.company) => s.company,
        (final s?, DocMailbox.gmail) => s.gmail,
      };

  Future<void> _send() async {
    final to = _to.text.trim();
    final cc = splitDocEmailCc(_cc.text);
    String? error;
    if (!isDocEmailAddress(to)) {
      error = 'Write one valid email address in To.';
    } else if (cc.length > 5) {
      error = 'No more than 5 copies (Cc).';
    } else if (cc.any((c) => !isDocEmailAddress(c))) {
      error = 'A copy (Cc) address is not valid.';
    } else if (_subject.text.trim().isEmpty) {
      error = 'Write a subject.';
    } else if (_message.text.trim().isEmpty) {
      error = 'Write a message.';
    } else if (!_ready(_mailbox)) {
      error = '${_mailbox.label} is not set up yet. Ask the CEO office to '
          'add it in Email & AI Setup.';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final Uint8List pdf;
      try {
        pdf = await widget.buildPdf();
      } catch (_) {
        throw const DocumentEmailFailure(
            'Could not prepare the PDF. Nothing was sent.');
      }
      await ref.read(documentEmailApiProvider).send(DocumentEmailRequest(
            kind: widget.kind,
            number: widget.number,
            to: to,
            cc: cc,
            mailbox: _mailbox,
            subject: _subject.text.trim(),
            message: _message.text.trim(),
            customerName: widget.customerName,
            filename: _filename,
            pdf: pdf,
          ));
      ref.invalidate(docEmailHistoryProvider(_key));
      ref.invalidate(docEmailSentNumbersProvider(widget.kind));
      messenger.showSnackBar(SnackBar(
          content: Text('${widget.kind.label} ${widget.number} sent to $to '
              'from ${_mailbox.label}')));
      navigator.pop(true);
    } on DocumentEmailFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = 'The email was not sent. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final before = _sentBefore;
    InputDecoration field(String label, {String? hint}) =>
        InputDecoration(labelText: label, hintText: hint, isDense: true);
    // The window stays while the email is on its way: its answer is
    // said here, and the caller must hear it.
    return PopScope(canPop: !_sending, child: AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
              widget.kind == DocEmailKind.paymentReminder
                  ? 'Send payment reminder'
                  : 'Send by email',
              style: AppType.h2Page()),
          const SizedBox(height: AppSpace.xs),
          Text('${widget.kind.label} · ${widget.number}',
              style: AppType.bodySmall(color: cc.textSecondary)),
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 560),
        child: SingleChildScrollView(
          // The first field's floating label sits above its border;
          // with no room above it the scroll view cut "To" in half.
          padding: const EdgeInsets.only(top: AppSpace.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const ValueKey('send-email-to'),
                controller: _to,
                enabled: !_sending,
                keyboardType: TextInputType.emailAddress,
                decoration: field('To *', hint: 'name@example.com'),
              ),
              const SizedBox(height: AppSpace.smd),
              TextField(
                key: const ValueKey('send-email-cc'),
                controller: _cc,
                enabled: !_sending,
                keyboardType: TextInputType.emailAddress,
                decoration: field('Cc (optional)',
                    hint: 'Up to 5 addresses, separated by commas'),
              ),
              const SizedBox(height: AppSpace.md),
              Text('SEND FROM', style: AppType.eyebrow(color: cc.textTertiary)),
              const SizedBox(height: AppSpace.xs),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.xs,
                children: [
                  for (final m in DocMailbox.values)
                    ChoiceChip(
                      key: ValueKey('send-email-mailbox-${m.id}'),
                      label: Text(
                          _ready(m) ? m.label : '${m.label} · not set up'),
                      selected: _mailbox == m,
                      onSelected: _sending || !_ready(m)
                          ? null
                          : (_) => setState(() => _mailbox = m),
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              TextField(
                key: const ValueKey('send-email-subject'),
                controller: _subject,
                enabled: !_sending,
                maxLength: 150,
                decoration: field('Subject *').copyWith(counterText: ''),
              ),
              const SizedBox(height: AppSpace.smd),
              TextField(
                key: const ValueKey('send-email-message'),
                controller: _message,
                enabled: !_sending,
                minLines: 6,
                maxLines: 12,
                maxLength: 4000,
                decoration: field('Message *').copyWith(
                    counterText: '', alignLabelWithHint: true),
              ),
              const SizedBox(height: AppSpace.smd),
              Row(children: [
                Icon(Icons.picture_as_pdf_outlined,
                    size: 18, color: cc.textSecondary),
                const SizedBox(width: AppSpace.xs),
                Expanded(
                  child: Text('Attached: $_filename',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(color: cc.textSecondary)),
                ),
              ]),
              const SizedBox(height: AppSpace.xs),
              Text(
                  'Your name signs the email, and replies come to your own '
                  'address.',
                  style: AppType.bodySmall(color: cc.textTertiary)),
              const SizedBox(height: AppSpace.md),
              DocEmailHistory(
                  kind: widget.kind,
                  number: widget.number,
                  title: widget.kind == DocEmailKind.paymentReminder
                      ? 'REMINDERS SENT'
                      : 'EMAIL HISTORY'),
              if (before != null) ...[
                const SizedBox(height: AppSpace.xs),
                Text(
                    'Already sent to this address on '
                    '${docEmailStamp(before.at)} by ${before.sender}.',
                    key: const ValueKey('send-email-already'),
                    style: AppType.bodySmall(color: cc.warning)),
              ],
              if (_error != null) ...[
                const SizedBox(height: AppSpace.smd),
                Text(_error!,
                    key: const ValueKey('send-email-error'),
                    style: AppType.bodySmall(color: cc.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.pop(context, false),
          child: const Text('Go back'),
        ),
        FilledButton.icon(
          key: const ValueKey('send-email-submit'),
          onPressed: _sending ? null : _send,
          icon: const Icon(Icons.send_outlined, size: 18),
          label: Text(_sending
              ? 'Sending…'
              : before != null
                  ? 'Send again'
                  : 'Send email'),
        ),
      ],
    ));
  }
}
