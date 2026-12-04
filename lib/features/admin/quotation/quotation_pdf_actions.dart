/// PDF download + share actions for quotations and vouchers
/// (owner order 2026-11-28: "system ma pdf download aur share krny k
/// options ka khayal rkho").
///
/// One widget, used on the builder's success panel, the quotation
/// list rows, and the vouchers tab, so the actions read the same
/// everywhere:
///   * Preview PDF — opens the stored PDF link in a new tab (the
///     Drive viewer's own toolbar offers print/download from there).
///   * Print PDF — opens the stored PDF link in a new tab for
///     printing from the viewer (a stored link has no direct print
///     route; byte-based print lives in the builder's action bar).
///   * Download PDF — opens the stored PDF link.
///   * Share on WhatsApp — `wa.me` link with a short message + the
///     PDF link (to the customer's number when known, else the
///     WhatsApp share picker).
///   * Copy link — clipboard, with a confirmation snackbar.
///   * Email — `mailto:` with subject/body pre-filled.
///
/// Honesty rules:
///   * The link is the REAL stored PDF: [pdfUrl] when present, else
///     the Drive view link built from [driveFileId]. When neither
///     exists the actions are DISABLED with a tooltip saying why —
///     never a dead button that pretends a PDF exists.
///   * Share text carries only the document number + customer name.
///     No amounts — vouchers are price-free by design, and a
///     quotation's price belongs in the PDF, not in a chat preview.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:url_launcher/url_launcher.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/typography.dart';
import '../../../core/utils/app_messenger.dart';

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
/// stored PDF.
///
/// Panel variant (default): a wrap of outlined buttons, for the
/// builder's success panel and the vouchers tab. Compact variant
/// ([compact] = true): a single popup-menu button sized for a table
/// row's action slot.
class QuotationPdfActions extends StatelessWidget {
  const QuotationPdfActions({
    required this.number,
    required this.customer,
    this.kindLabel = 'Quotation',
    this.pdfUrl,
    this.driveFileId,
    this.whatsappPhone,
    this.email,
    this.compact = false,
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

  static const _notStoredTip =
      'PDF not stored yet — save the PDF to Drive first';

  String? get _link =>
      quotationPdfShareLink(pdfUrl: pdfUrl, driveFileId: driveFileId);

  String _text(String link) => quotationShareText(
        kindLabel: kindLabel,
        number: number,
        customer: customer,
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

  void _download(String link) => _open(link);

  /// Preview and Print open the stored link in a new tab (Console UX
  /// Phase 1, item 1): the Drive viewer shows the document, and its
  /// own toolbar prints/downloads from there. Byte-based preview and
  /// print (rendering the current draft) live in the builder's
  /// action bar.
  void _preview(String link) => _open(link);

  void _print(String link) => _open(link);

  void _whatsApp(String link) => _open(
        quotationWhatsAppUrl(phone: whatsappPhone, text: _text(link)),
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
          email: email,
          subject: '$kindLabel $number — MavensFLY Travel & Tours',
          body: _text(link),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final link = _link;
    if (compact) return _compact(context, link);
    return _panel(context, link);
  }

  Widget _panel(BuildContext context, String? link) {
    final enabled = link != null;
    Widget btn({
      required IconData icon,
      required String label,
      required VoidCallback? onPressed,
    }) {
      final button = OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(label),
      );
      return enabled ? button : Tooltip(message: _notStoredTip, child: button);
    }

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
              onPressed: enabled ? () => _preview(link) : null,
            ),
            btn(
              icon: Icons.print_outlined,
              label: 'Print PDF',
              onPressed: enabled ? () => _print(link) : null,
            ),
            btn(
              icon: Icons.download_outlined,
              label: 'Download PDF',
              onPressed: enabled ? () => _download(link) : null,
            ),
            btn(
              icon: Icons.chat_outlined,
              label: 'WhatsApp',
              onPressed: enabled ? () => _whatsApp(link) : null,
            ),
            btn(
              icon: Icons.link_outlined,
              label: 'Copy link',
              onPressed: enabled ? () => _copy(context, link) : null,
            ),
            btn(
              icon: Icons.mail_outline,
              label: 'Email',
              onPressed: enabled ? () => _email(link) : null,
            ),
          ],
        ),
        if (!enabled)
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
    final enabled = link != null;
    // 32px slot, matching the table's compact Open button — the
    // default 48px tap target overflows the row's action slot.
    return SizedBox(
      width: 32,
      height: 32,
      child: PopupMenuButton<String>(
        tooltip: enabled ? 'PDF actions' : _notStoredTip,
        enabled: enabled,
        padding: EdgeInsets.zero,
        icon: Icon(
          Icons.ios_share_outlined,
          size: 16,
          color: enabled ? cc.ink700 : cc.textTertiary,
        ),
      onSelected: (action) {
        if (link == null) return;
        switch (action) {
          case 'preview':
            _preview(link);
          case 'print':
            _print(link);
          case 'download':
            _download(link);
          case 'whatsapp':
            _whatsApp(link);
          case 'copy':
            _copy(context, link);
          case 'email':
            _email(link);
        }
      },
      itemBuilder: (_) => const [
        PopupMenuItem(
          value: 'preview',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.visibility_outlined, size: 18),
            title: Text('Preview PDF'),
          ),
        ),
        PopupMenuItem(
          value: 'print',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.print_outlined, size: 18),
            title: Text('Print PDF'),
          ),
        ),
        PopupMenuItem(
          value: 'download',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.download_outlined, size: 18),
            title: Text('Download PDF'),
          ),
        ),
        PopupMenuItem(
          value: 'whatsapp',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.chat_outlined, size: 18),
            title: Text('Share on WhatsApp'),
          ),
        ),
        PopupMenuItem(
          value: 'copy',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.link_outlined, size: 18),
            title: Text('Copy link'),
          ),
        ),
        PopupMenuItem(
          value: 'email',
          child: ListTile(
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
