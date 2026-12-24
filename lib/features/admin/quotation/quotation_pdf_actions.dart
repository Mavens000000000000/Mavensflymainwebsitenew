/// PDF download + share actions for quotations and vouchers
/// (owner order 2026-11-28: "system ma pdf download aur share krny k
/// options ka khayal rkho").
///
/// One widget, used on the builder's success panel, the quotation
/// list rows, and the vouchers tab, so the actions read the same
/// everywhere:
///   * Preview PDF — opens the stored PDF link in a new tab, or
///     renders the saved quotation on demand when the caller
///     supplies [QuotationPdfActions.onDemandPdfBytes].
///   * Print PDF — same two routes (stored link in a new tab, or
///     on-demand bytes to the print dialog).
///   * Download PDF — opens the stored PDF link, or downloads the
///     on-demand bytes.
///   * Share on WhatsApp — with a stored link, a `wa.me` URL with a
///     short message + the PDF link (to the customer's number when
///     known, else the WhatsApp share picker). Without a stored link
///     but with an on-demand renderer, the rendered PDF itself is
///     handed to the system share sheet as a file (Web Share API);
///     where the browser cannot share files, the PDF downloads and
///     WhatsApp opens for a manual attach.
///   * Copy link — clipboard, with a confirmation snackbar.
///     With a stored link it copies that; without one, when the
///     caller supplies [QuotationPdfActions.onCopyShareLink], it
///     copies the server's tokenised quotation-summary link (M6,
///     2026-12-07). Without either there is no URL to copy.
///   * Email — with a stored link, a `mailto:` with subject/body
///     pre-filled. Without one, the same share-sheet route as
///     WhatsApp, falling back to download + `mailto:`.
///
/// Honesty rules:
///   * The link is the REAL stored PDF: [pdfUrl] when present, else
///     the Drive view link built from [driveFileId] (read path for
///     quotations saved before the 2026-12-05 Drive removal — the
///     stored file is the byte-identical issued document). When
///     neither exists, Preview/Print/Download render on demand
///     when the caller supplies the renderer; otherwise they stay
///     DISABLED with a tooltip saying why — never a dead button
///     that pretends a PDF exists. Bytes still cannot ride a
///     `wa.me`/`mailto:` URL — the share sheet is what carries them.
///   * Share text carries only the document number + customer name.
///     No amounts — vouchers are price-free by design, and a
///     quotation's price belongs in the PDF, not in a chat preview.
library;

import '../../../core/utils/speed_log.dart';
import '../../../data/document_email.dart';
import '../../../data/safeguards_api.dart' show whatsappNumber;
import '../widgets/send_email_dialog.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:url_launcher/url_launcher.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/typography.dart';
import '../../../core/utils/app_messenger.dart';
import '../../../core/utils/export/pdf_deliver.dart';

/// The link kept with the record, when it has one. The console makes
/// every PDF itself, on Download or Print: a Google Drive or Sheet
/// link left on an old record is never offered.
String? quotationPdfShareLink({String? pdfUrl, String? driveFileId}) {
  final url = (pdfUrl ?? '').trim();
  if (url.isEmpty || url.contains('google.com')) return null;
  return url;
}

/// Short share message: document number + customer name + link.
/// Deliberately amount-free (see the file header). Without a [link]
/// (the PDF travels as an attached file instead — the share-sheet
/// route for documents with no stored link) the message says so.
String quotationShareText({
  required String kindLabel,
  required String number,
  required String customer,
  String? link,
}) {
  final who = customer.trim().isEmpty ? '' : ' $customer';
  final base = 'Assalam-o-Alaikum$who, your $kindLabel $number from '
      'MavensFLY Travel & Tours is ready';
  final url = (link ?? '').trim();
  return url.isEmpty ? '$base — attached as a PDF.' : '$base: $url';
}

/// `wa.me` URL for [text]. With a [phone] (any local format — digits
/// are extracted, a leading 0 becomes Pakistan's 92, the same rule
/// the hotel desk uses) it opens that chat; without one it opens
/// WhatsApp's share picker.
String quotationWhatsAppUrl({String? phone, required String text}) {
  final intl = whatsappNumber(phone ?? '');
  final base = intl.isEmpty ? 'https://wa.me/' : 'https://wa.me/$intl';
  return '$base?text=${Uri.encodeComponent(text)}';
}

/// `mailto:` URL with subject/body pre-filled. [email] may be empty
/// (the mail app then asks for the recipient).
String quotationMailtoUrl({
  String? email,
  required String subject,
  required String body,
}) {
  final to = (email ?? '').trim();
  return 'mailto:$to?subject=${Uri.encodeComponent(subject)}'
      '&body=${Uri.encodeComponent(body)}';
}

/// Preview / Print / Download / WhatsApp / Copy link / Email for one
/// stored PDF — or, when no PDF is stored and the caller supplies
/// [onDemandPdfBytes], for a PDF rendered on demand from the saved
/// quotation (list rows without a stored pointer, 2026-12-05).
///
/// Panel variant (default): a wrap of outlined buttons, for the
/// builder's success panel and the vouchers tab. Compact variant
/// ([compact] = true): a single popup-menu button sized for a table
/// row's action slot.
class QuotationPdfActions extends StatefulWidget {
  const QuotationPdfActions({
    required this.number,
    required this.customer,
    this.kindLabel = 'Quotation',
    this.pdfUrl,
    this.driveFileId,
    this.whatsappPhone,
    this.email,
    this.compact = false,
    this.onDemandPdfBytes,
    this.onDemandTitle,
    this.onCopyShareLink,
    this.summaryWords,
    super.key,
  });

  /// The real document number (`MFLY-UMR-…` / `MFLY-VCH-…`).
  final String number;
  final String customer;

  /// 'Quotation' or 'Voucher' — used in the share text + subject.
  final String kindLabel;
  final String? pdfUrl;
  final String? driveFileId;

  /// Customer WhatsApp number when known (builder header).
  final String? whatsappPhone;

  /// Customer email when known (builder header).
  final String? email;

  final bool compact;

  /// Renders this document's PDF bytes on demand (saved-quotation
  /// render — see `renderSavedQuotationPdf` in
  /// `quotation_adapter.dart`). When set and no stored link
  /// exists, Preview/Print/Download use it through the guarded
  /// PDF runner, and WhatsApp/Email share the rendered file
  /// through the system share sheet (download + attach where the
  /// browser cannot). Copy link still needs a stored link. When
  /// null, the link-only behaviour is unchanged.
  final Future<Uint8List> Function()? onDemandPdfBytes;

  /// File title for on-demand bytes (defaults to
  /// `<number>-<customer>`).
  final String? onDemandTitle;

  /// M6 Copy-link route for documents with NO stored link: returns
  /// the server's tokenised quotation-summary URL (see
  /// `quotationShareLink` in admin_api.dart), or null when no link
  /// could be obtained. When set, Copy link stays enabled without a
  /// stored link and copies that URL; a null result is said out loud,
  /// never a silent dead button. Stored-link callers never come here.
  final Future<String?> Function()? onCopyShareLink;

  /// What the document comes to, in words, for the e-mail it is sent
  /// with ([QuotationSummary.words]). Null or unread: the e-mail goes
  /// without figures, the PDF has them.
  final Future<String> Function()? summaryWords;

  @override
  State<QuotationPdfActions> createState() => _QuotationPdfActionsState();
}

class _QuotationPdfActionsState extends State<QuotationPdfActions> {
  /// An on-demand render is in flight for THIS widget: its actions
  /// stay off until the guarded runner finishes (the runner also
  /// guards console-wide, but the row must show its own busy state
  /// instead of looking tappable).
  bool _busy = false;

  String get _notStoredTip => widget.kindLabel == 'Voucher'
      ? 'Open the quotation to download this voucher'
      : 'Open the quotation to download it';

  static const _noLinkToShareTip =
      'Use Copy link, or download the PDF and send it';

  String? get _link => quotationPdfShareLink(
      pdfUrl: widget.pdfUrl, driveFileId: widget.driveFileId);

  bool get _canRender =>
      _link == null && widget.onDemandPdfBytes != null;

  String _text(String link) => quotationShareText(
        kindLabel: widget.kindLabel,
        number: widget.number,
        customer: widget.customer,
        link: link,
      );

  /// The covering message when the PDF travels as a file, not a link.
  String get _textNoLink => quotationShareText(
        kindLabel: widget.kindLabel,
        number: widget.number,
        customer: widget.customer,
      );

  /// Sends the PDF by e-mail from the console, with its figures in words.
  Future<void> _sendEmail() async {
    final render = widget.onDemandPdfBytes;
    if (render == null) return;
    var words = '';
    try {
      words = await widget.summaryWords?.call() ?? '';
    } catch (_) {}
    if (!mounted) return;
    await showSendDocumentEmail(
      context,
      kind: DocEmailKind.quotation,
      number: widget.number,
      to: widget.email ?? '',
      customerName: widget.customer,
      amountText: words,
      fileTitle: widget.onDemandTitle,
      buildPdf: render,
    );
  }

  /// H-7: open [url] and SAY SO when the browser refuses. The old
  /// fire-and-forget `openExternal` discarded the launch result, so
  /// a blocked popup read as a dead button. `launchUrl` is called
  /// immediately (still inside the tap's gesture) and only its own
  /// result is awaited; failure lands on the root messenger, which
  /// survives this widget. Destinations are unchanged — only the
  /// silence is gone.
  Future<void> _open(String url) async {
    bool opened;
    try {
      opened = await launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (!opened) {
      showRootSnack(
        'Could not open the PDF — your browser may have blocked the '
        'new tab. Allow popups for this site, or use Copy link.',
        error: true,
      );
    }
  }

  /// On-demand route: render through the one guarded runner (the
  /// same "Preparing…" + plain-words failure the builder uses),
  /// then deliver the bytes. Stored-link callers never come here.
  Future<void> _renderAnd(String mode) async {
    final render = widget.onDemandPdfBytes;
    if (render == null || _busy) return;
    setState(() => _busy = true);
    try {
      await runPdfGuarded(() async {
        final bytes = await timed('Quotation PDF', render);
        final title = widget.onDemandTitle ??
            '${widget.number}-${widget.customer}';
        switch (mode) {
          case 'preview':
            await previewPdf(bytes, title);
          case 'print':
            await printPdf(bytes, title);
          default:
            await deliverPdf(bytes, title);
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _download(String? link) {
    if (link != null) {
      _open(link);
    } else {
      _renderAnd('download');
    }
  }

  /// Preview and Print open the stored link in a new tab (Console UX
  /// Phase 1, item 1): the viewer shows the document, and its own
  /// toolbar prints/downloads from there. Without a stored link
  /// they render on demand when the caller supplied a renderer.
  void _preview(String? link) {
    if (link != null) {
      _open(link);
    } else {
      _renderAnd('preview');
    }
  }

  void _print(String? link) {
    if (link != null) {
      _open(link);
    } else {
      _renderAnd('print');
    }
  }

  void _whatsApp(String link) => _open(
        quotationWhatsAppUrl(phone: widget.whatsappPhone, text: _text(link)),
      );

  /// Share route for a document with NO stored link (the norm since
  /// the 2026-12-05 Drive removal — audit M6): render the PDF on
  /// demand and hand the bytes to the system share sheet as a file,
  /// so WhatsApp/Mail receive the document itself. Where the browser
  /// cannot share files, the PDF downloads and the channel opens
  /// with the covering message for a manual attach — said out loud,
  /// never a silent dead button. A cancelled share sheet ends here.
  Future<void> _shareViaBytes(String channel) async {
    final render = widget.onDemandPdfBytes;
    if (render == null || _busy) return;
    setState(() => _busy = true);
    try {
      await runPdfGuarded(() async {
        final bytes = await timed('Quotation PDF', render);
        final title = widget.onDemandTitle ??
            '${widget.number}-${widget.customer}';
        final result = await sharePdf(bytes, title, text: _textNoLink);
        if (result != PdfShareResult.unsupported) return;
        await deliverPdf(bytes, title);
        showRootSnack(
          'PDF download started — attach it from your downloads in '
          '${channel == 'whatsapp' ? 'WhatsApp' : 'your email'}.',
        );
        if (channel == 'whatsapp') {
          _open(quotationWhatsAppUrl(
              phone: widget.whatsappPhone, text: _textNoLink));
        } else {
          _open(quotationMailtoUrl(
            email: widget.email,
            subject:
                '${widget.kindLabel} ${widget.number} — MavensFLY Travel & Tours',
            body: _textNoLink,
          ));
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy(BuildContext context, String link) async {
    try {
      await Clipboard.setData(ClipboardData(text: link));
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Could not copy the link — copy it from the PDF panel '
              'instead.'),
        ),
      );
      return;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('PDF link copied')),
    );
  }

  /// M6: copy the server's tokenised summary link (no stored PDF
  /// link exists). The link is fetched first — nothing is copied on
  /// failure, and the failure is said in plain words.
  Future<void> _copyShareLink(BuildContext context) async {
    final fetch = widget.onCopyShareLink;
    if (fetch == null || _busy) return;
    setState(() => _busy = true);
    String? url;
    try {
      url = await fetch();
    } catch (_) {
      url = null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!context.mounted) return;
    if (url == null || url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Could not get a share link — check your connection '
              'and try again.'),
        ),
      );
      return;
    }
    try {
      await Clipboard.setData(ClipboardData(text: url));
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not copy the link — try again.'),
        ),
      );
      return;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Quotation link copied')),
    );
  }

  void _email(String link) => _open(
        quotationMailtoUrl(
          email: widget.email,
          subject:
              '${widget.kindLabel} ${widget.number} — MavensFLY Travel & Tours',
          body: _text(link),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final link = _link;
    if (widget.compact) return _compact(context, link);
    return _panel(context, link);
  }

  Widget _panel(BuildContext context, String? link) {
    final fileEnabled = (link != null || _canRender) && !_busy;
    // WhatsApp/Email work without a stored link now (share-sheet
    // route); Copy link needs a stored URL or the M6 share-link
    // fetcher.
    final channelEnabled = (link != null || _canRender) && !_busy;
    final copyEnabled =
        (link != null || widget.onCopyShareLink != null) && !_busy;
    Widget btn({
      required IconData icon,
      required String label,
      required VoidCallback? onPressed,
      required String? tip,
    }) {
      final button = OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(label),
      );
      return tip == null ? button : Tooltip(message: tip, child: button);
    }

    final fileTip = fileEnabled
        ? null
        : (_busy ? 'Preparing the PDF…' : _notStoredTip);
    final shareTip = channelEnabled
        ? null
        : (_busy ? 'Preparing the PDF…' : _notStoredTip);
    final copyTip = copyEnabled
        ? null
        : (_busy
            ? 'Preparing the PDF…'
            : (_canRender ? _noLinkToShareTip : _notStoredTip));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            btn(
              icon: Icons.visibility_outlined,
              label: 'Preview PDF',
              onPressed: fileEnabled ? () => _preview(link) : null,
              tip: fileTip,
            ),
            btn(
              icon: Icons.print_outlined,
              label: 'Print PDF',
              onPressed: fileEnabled ? () => _print(link) : null,
              tip: fileTip,
            ),
            btn(
              icon: Icons.download_outlined,
              label: 'Download PDF',
              onPressed: fileEnabled ? () => _download(link) : null,
              tip: fileTip,
            ),
            btn(
              icon: Icons.chat_outlined,
              label: 'WhatsApp',
              onPressed: channelEnabled
                  ? () => link != null
                      ? _whatsApp(link)
                      : _shareViaBytes('whatsapp')
                  : null,
              tip: shareTip,
            ),
            btn(
              icon: Icons.link_outlined,
              label: 'Copy link',
              onPressed: copyEnabled
                  ? () => link != null
                      ? _copy(context, link)
                      : _copyShareLink(context)
                  : null,
              tip: copyTip,
            ),
            btn(
              icon: Icons.mail_outline,
              label: 'Email',
              onPressed: channelEnabled
                  ? () =>
                      link != null ? _email(link) : _shareViaBytes('email')
                  : null,
              tip: shareTip,
            ),
          ],
        ),
        if (link == null && !_canRender)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _notStoredTip,
              style: AppType.bodySmall(color: cc.textTertiary),
            ),
          ),
      ],
    );
  }

  Widget _compact(BuildContext context, String? link) {
    final fileEnabled = (link != null || _canRender) && !_busy;
    final channelEnabled = (link != null || _canRender) && !_busy;
    final copyEnabled =
        (link != null || widget.onCopyShareLink != null) && !_busy;
    final enabled = fileEnabled || channelEnabled;
    // 32px slot, matching the table's compact Open button — the
    // default 48px tap target overflows the row's action slot.
    return SizedBox(
      width: 32,
      height: 32,
      child: PopupMenuButton<String>(
        tooltip:
            _busy ? 'Preparing the PDF…' : (enabled ? 'PDF actions' : _notStoredTip),
        enabled: enabled,
        padding: EdgeInsets.zero,
        icon: _busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                Icons.ios_share_outlined,
                size: 16,
                color: enabled ? cc.ink700 : cc.textTertiary,
              ),
        onSelected: (action) {
          switch (action) {
            case 'preview':
              _preview(link);
            case 'print':
              _print(link);
            case 'download':
              _download(link);
            case 'whatsapp':
              if (link != null) {
                _whatsApp(link);
              } else {
                _shareViaBytes('whatsapp');
              }
            case 'copy':
              if (link != null) {
                _copy(context, link);
              } else {
                _copyShareLink(context);
              }
            case 'email':
              if (link != null) {
                _email(link);
              } else {
                _shareViaBytes('email');
              }
            case 'send':
              _sendEmail();
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'preview',
            enabled: fileEnabled,
            child: const ListTile(
              dense: true,
              leading: Icon(Icons.visibility_outlined, size: 18),
              title: Text('Preview PDF'),
            ),
          ),
          PopupMenuItem(
            value: 'print',
            enabled: fileEnabled,
            child: const ListTile(
              dense: true,
              leading: Icon(Icons.print_outlined, size: 18),
              title: Text('Print PDF'),
            ),
          ),
          PopupMenuItem(
            value: 'download',
            enabled: fileEnabled,
            child: const ListTile(
              dense: true,
              leading: Icon(Icons.download_outlined, size: 18),
              title: Text('Download PDF'),
            ),
          ),
          PopupMenuItem(
            value: 'whatsapp',
            enabled: channelEnabled,
            child: const ListTile(
              dense: true,
              leading: Icon(Icons.chat_outlined, size: 18),
              title: Text('Share on WhatsApp'),
            ),
          ),
          PopupMenuItem(
            value: 'copy',
            enabled: copyEnabled,
            child: const ListTile(
              dense: true,
              leading: Icon(Icons.link_outlined, size: 18),
              title: Text('Copy link'),
            ),
          ),
          PopupMenuItem(
            value: 'email',
            enabled: channelEnabled,
            child: const ListTile(
              dense: true,
              leading: Icon(Icons.mail_outline, size: 18),
              title: Text('Email'),
            ),
          ),
          // The server sends it, PDF attached, from a company mailbox.
          if (widget.onDemandPdfBytes != null)
            const PopupMenuItem(
              value: 'send',
              child: ListTile(
                dense: true,
                leading: Icon(Icons.outgoing_mail, size: 18),
                title: Text('Send from company mailbox'),
              ),
            ),
        ],
      ),
    );
  }
}
