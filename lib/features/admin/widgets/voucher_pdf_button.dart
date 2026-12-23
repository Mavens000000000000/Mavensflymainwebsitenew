import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/utils/export/pdf_deliver.dart';
import '../../../core/utils/export/voucher_pdf.dart';
import '../../../data/models/finance_models.dart';

/// One-tap download of a single accounting voucher as a branded PDF.
///
/// The button is deliberately dumb — no permission check here. The
/// Vouchers register decides who sees it (the `export` permission, the
/// same gate as the whole-register PDF export); this widget only renders
/// the action and runs it. It is a separate widget so the row action is
/// testable without the whole finance screen.
///
/// The icon is a plain neutral download — NOT the red block icon beside
/// it, which is the VOID action. A voided voucher still downloads
/// (stamped VOID in the PDF); the button never disappears for voided
/// rows, because vouchers are never deleted, only voided.
class VoucherPdfDownloadButton extends StatelessWidget {
  const VoucherPdfDownloadButton({
    super.key,
    required this.txn,
    required this.debit,
    required this.credit,
    this.partyName,
    this.details = const [],
    this.linesOf,
  });

  final FinTxn txn;
  final String debit;
  final String credit;
  final String? partyName;

  /// What the voucher is for, line by line, printed under Particulars.
  final List<String> details;

  /// Release 3 (P13; screens review SCR-1): every line of an entry of
  /// several lines, debit and credit, worked out at the press (the
  /// register draws many rows; null for a one-line entry prints the
  /// voucher as it always did).
  final List<VoucherPdfLine>? Function()? linesOf;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      iconSize: 16,
      tooltip: 'Download voucher PDF',
      onPressed: () => runPdfGuarded(
          () => printVoucherPdf(
              txn: txn,
              debitAccount: debit,
              creditAccount: credit,
              partyName: partyName,
              details: details,
              lines: linesOf?.call()),
          label: 'voucher PDF'),
      icon: Icon(Icons.download, color: cc.ink500),
    );
  }
}
