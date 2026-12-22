/// The small day-tag beside an invoice (owner, 22 Dec): how many
/// days the stay / visa on it was for, so costing is added knowing
/// the days. Navy premium, the console's own pill; nothing shows
/// when the invoice carries no dates or duration to read it from.
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../data/invoice_days.dart';
import '../../../data/models/cms_models.dart';
import 'admin_ui.dart';

class InvoiceDaysTags extends StatelessWidget {
  const InvoiceDaysTags(this.doc, {super.key});

  final InvoiceDoc doc;

  @override
  Widget build(BuildContext context) {
    final tags = invoiceDaysTags(doc);
    if (tags.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final tag in tags)
          Tooltip(
            message: tag.detail,
            child: StatusPill(
              tag.label,
              cc.ink900,
              key: ValueKey('invoice-days-${doc.number}-${tag.label}'),
            ),
          ),
      ],
    );
  }
}
