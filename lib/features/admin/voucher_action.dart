/// Issue a voucher, open it, and explain a refusal.
///
/// ── WHY THIS IS ONE FUNCTION ───────────────────────────────────────────
///
/// There are two places a voucher is issued from — the Procurement desk,
/// against a request, and the Booking CRM, against one component of a
/// confirmed booking. The server treats them identically: idempotent
/// allocation, and a 409 carrying the list of what is missing.
///
/// The part worth protecting is the 409. It is NOT an error: the booking
/// is fine, it is simply not far enough along, and the desk needs the
/// list of what to fix rather than the word "failed". Two copies of that
/// decision is how one of the two buttons ends up showing a red snackbar
/// where the other shows the fix.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/admin_api.dart';
import 'package:http/http.dart' as http;
import '../../data/document_email.dart';
import 'widgets/send_email_dialog.dart';

/// Subjects with an issue call already in flight. The helper had no
/// busy guard of its own — one caller set a flag, the other did not —
/// so a double-tap fired two issue calls (audit P-14). The server
/// allocates idempotently, so the cost was duplicate tabs and
/// messages rather than duplicate vouchers, but that safety should
/// not have to carry a double-tap. Keyed by subject: issuing for
/// two different bookings at once stays allowed.
final Set<String> _issuing = {};

/// Runs [issue], opens the returned link, and reports honestly.
///
/// [subject] is what the operator is looking at — a request number, or a
/// booking number and the service. It appears in both the confirmation
/// and the not-ready dialog, because a desk with six tabs open needs to
/// know WHICH thing is not ready.
Future<void> issueAndOpenVoucher(
  BuildContext context, {
  required String subject,
  required Future<VoucherLink> Function() issue,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  if (!_issuing.add(subject)) {
    messenger.showSnackBar(SnackBar(
        content: Text('A voucher for $subject is already being issued. '
            'Please wait for it to finish.')));
    return;
  }
  try {
    final link = await issue();
    // launchUrl directly, not openExternal: the shared helper is
    // `Future<void>` and hides the launch result, so a blocked popup
    // was indistinguishable from success (audit H-7). The voucher
    // EXISTS either way — what failed is only opening it — and the
    // message says exactly that.
    var opened = false;
    try {
      opened = await launchUrl(Uri.parse(link.url),
          mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (!context.mounted) return;
    messenger.showSnackBar(SnackBar(
        content: Text(opened
            ? 'Voucher ${link.number} for $subject'
            : 'Voucher ${link.number} for $subject was issued, but '
                'your browser blocked opening it. Allow popups for '
                'this site, then open it from the booking.')));
  } on VoucherNotReady catch (e) {
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dctx) => AlertDialog(
        // Premium treatment (premium pass): icon + subject title,
        // blockers as directed checklist rows instead of bare
        // "- text" lines. Wording identical — the refusal must
        // read as clear directions, not an error.
        title: Row(children: [
          Icon(Icons.hourglass_top_outlined,
              size: 22, color: cc.gold600),
          const SizedBox(width: AppSpace.sm),
          Expanded(child: Text('$subject is not ready for a voucher')),
        ]),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                'A voucher states what a traveller has been promised, so '
                'it is only issued once the booking behind it exists:',
                style: AppType.bodySmall()),
            const SizedBox(height: AppSpace.sm),
            for (final b in e.blockers)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                          Icons.radio_button_unchecked,
                          size: 15,
                          color: cc.gold600),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                        child: Text(b, style: AppType.bodySmall())),
                  ],
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dctx),
              child: const Text('Close')),
        ],
      ),
    );
  } catch (_) {
    // Plain words only — the raw exception told the desk nothing it
    // could act on (audit slice 10: bare `$e` to the operator).
    if (!context.mounted) return;
    messenger.showSnackBar(SnackBar(
        content: Text('Could not issue the voucher for $subject. '
            'Please try again.')));
  } finally {
    _issuing.remove(subject);
  }
}

/// Emails an ISSUED booking voucher: fetches the same PDF its link
/// opens and hands it to the Send by email dialog. It never issues a
/// voucher; [link] returns the one the booking already has.
Future<void> emailIssuedVoucher(
  BuildContext context, {
  required String subject,
  required Future<VoucherLink> Function() link,
  String to = '',
  String customerName = '',
  Future<Uint8List> Function(String url)? fetch,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final VoucherLink voucher;
  try {
    voucher = await link();
  } catch (_) {
    if (!context.mounted) return;
    messenger.showSnackBar(SnackBar(
        content: Text('Could not open the voucher for $subject. '
            'Please try again.')));
    return;
  }
  if (!context.mounted) return;
  await showSendDocumentEmail(
    context,
    kind: DocEmailKind.bookingVoucher,
    number: voucher.number,
    to: to,
    customerName: customerName,
    fileTitle: voucher.number,
    buildPdf: () => (fetch ?? _fetchPdf)(voucher.url),
  );
}

Future<Uint8List> _fetchPdf(String url) async {
  final r =
      await http.get(Uri.parse(url)).timeout(const Duration(seconds: 30));
  if (r.statusCode != 200) {
    throw StateError('voucher PDF answered ${r.statusCode}');
  }
  return r.bodyBytes;
}
