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

import 'package:flutter/material.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../data/admin_api.dart';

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
  try {
    final link = await issue();
    openExternal(link.url);
    messenger.showSnackBar(
        SnackBar(content: Text('Voucher ${link.number} for $subject')));
  } on VoucherNotReady catch (e) {
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text('$subject is not ready for a voucher'),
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
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('- $b', style: AppType.bodySmall()),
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
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('$e')));
  }
}
