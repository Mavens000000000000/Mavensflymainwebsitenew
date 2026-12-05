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
///   * Share on WhatsApp — `wa.me` link with a short message + the
///     PDF link (to the customer's number when known, else the
///     WhatsApp share picker). Needs a stored link.
///   * Copy link — clipboard, with a confirmation snackbar.
///     Needs a stored link.
///   * Email — `mailto:` with subject/body pre-filled. Needs a
///     stored link.
///
/// Honesty rules:
///   * The link is the REAL stored PDF: [pdfUrl] when present, else
///     the Drive view link built from [driveFileId] (read path for
///     quotations saved before the 2026-12-05 Drive removal — the
///     stored file is the byte-identical issued document). When
///     neither exists, Preview/Print/Download render on demand
///     when the caller supplies the renderer; otherwise they stay
///     DISABLED with a tooltip saying why — never a dead button
///     that pretends a PDF exists. Share actions always need the
///     link (bytes cannot ride a `wa.me`/`mailto:` URL).
///   * Share text carries only the document number + customer name.
///     No amounts — vouchers are price-free by design, and a
///     quotation's price belongs in the PDF, not in a chat preview.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:url_launcher/url_launcher.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/typography.dart';
import '../../../core/utils/app_messenger.dart';
import '../../../core/utils/export/pdf_deliver.dart';

/// The shareable link for a stored PDF: the stored URL when present,
/// else the Drive view link for the file id, else null (not stored).
String? quotationPdfShareLink({String? pdfUrl, String? driveFileId}) {
  final url = (pdfUrl ?? '').trim();
  if (url.isNotEmpty) return url;
  final id = (driveFileId ?? '').trim();
  if (id.isNotEmpty) return 'https://drive.google.com/file/d/$id/view';
  return null;
}

/// Short share message: document number + customer name + link.
/// Deliberately amount-free (see the file header).
String quotationShareText({
  required String kindLabel,
  required String number,
  required String customer,
  required String link,
}) {
  final who = customer.trim().isEmpty ? '' : ' $customer';
  return 'Assalam-o-Alaikum$who, your $kindLabel $number from '
      'MavensFLY Travel & Tours is ready: $link';
}

/// `wa.me` URL for [text]. With a [phone] (any local format — digits
/// are extracted, a leading 0 becomes Pakistan's 92, the same rule
/// the hotel desk uses) it opens that chat; without one it opens
/// WhatsApp's share picker.
String quotationWhatsAppUrl({String? phone, required String text}) {
  final digits = (phone ?? '').replaceAll(RegExp(r'[^0-9]'), '');
  final intl =
      digits.startsWith('0') ? '92${digits.substring(1)}' : digits;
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
  /// PDF runner; share actions still need the stored link. When
  /// null, the link-only behaviour is unchanged.
  final Future<Uint8List> Function()? onDemandPdfBytes;

  /// File title for on-demand bytes (defaults to
  /// `<number>-<customer>`).
  final String? onDemandTitle;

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
      ? 'PDF not available yet'
      : 'PDF not available yet — open the quotation to download it';

  static const _noLinkToShareTip =
      'No stored PDF link to share — download the PDF instead';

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
        final bytes = await render();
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
    final shareEnabled = link != null && !_busy;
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
    final shareTip = shareEnabled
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
              onPressed: shareEnabled ? () => _whatsApp(link!) : null,
              tip: shareTip,
            ),
            btn(
              icon: Icons.link_outlined,
              label: 'Copy link',
              onPressed: shareEnabled ? () => _copy(context, link!) : null,
              tip: shareTip,
            ),
            btn(
              icon: Icons.mail_outline,
              label: 'Email',
              onPressed: shareEnabled ? () => _email(link!) : null,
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
    final shareEnabled = link != null && !_busy;
    final enabled = fileEnabled || shareEnabled;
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
              if (link != null) _whatsApp(link);
            case 'copy':
              if (link != null) _copy(context, link);
            case 'email':
              if (link != null) _email(link);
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
            enabled: shareEnabled,
            child: const ListTile(
              dense: true,
              leading: Icon(Icons.chat_outlined, size: 18),
              title: Text('Share on WhatsApp'),
            ),
          ),
          PopupMenuItem(
            value: 'copy',
            enabled: shareEnabled,
            child: const ListTile(
              dense: true,
              leading: Icon(Icons.link_outlined, size: 18),
              title: Text('Copy link'),
            ),
          ),
          PopupMenuItem(
            value: 'email',
            enabled: shareEnabled,
            child: const ListTile(
              dense: true,
              leading: Icon(Icons.mail_outline, size: 18),
              title: Text('Email'),
            ),
          ),
        ],
      ),
    );
  }
}
