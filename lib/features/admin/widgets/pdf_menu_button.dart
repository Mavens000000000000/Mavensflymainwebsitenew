/// One PDF button for every statement: download, open, or print.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/utils/export/pdf_deliver.dart';

class PdfMenuButton extends StatelessWidget {
  const PdfMenuButton(
      {super.key,
      required this.title,
      required this.bytes,
      this.enabled = true,
      this.solid = true});

  /// The file name and print-job name.
  final String title;
  final Future<Uint8List> Function() bytes;
  final bool enabled, solid;

  @override
  Widget build(BuildContext context) {
    final fg = !enabled
        ? cc.textTertiary
        : solid
            ? cc.onAccent
            : cc.textPrimary;
    return PopupMenuButton<String>(
      tooltip: '$title as a PDF',
      enabled: enabled,
      onSelected: (how) => runPdfGuarded(() async {
        final data = await bytes();
        if (how == 'open') {
          await previewPdf(data, title);
        } else if (how == 'print') {
          await printPdf(data, title);
        } else {
          await deliverPdf(data, title);
        }
      }, label: '$title PDF'),
      itemBuilder: (_) => const [
        PopupMenuItem(
            value: 'save',
            child: ListTile(
                dense: true,
                leading: Icon(Icons.download_outlined, size: 18),
                title: Text('Download PDF'))),
        PopupMenuItem(
            value: 'open',
            child: ListTile(
                dense: true,
                leading: Icon(Icons.open_in_new, size: 18),
                title: Text('Open in a new tab'))),
        PopupMenuItem(
            value: 'print',
            child: ListTile(
                dense: true,
                leading: Icon(Icons.print_outlined, size: 18),
                title: Text('Print'))),
      ],
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: !enabled
              ? cc.mist
              : solid
                  ? cc.ink800
                  : cc.surface,
          border: solid ? null : Border.all(color: cc.lineStrong),
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.picture_as_pdf_outlined, size: 18, color: fg),
          const SizedBox(width: 8),
          Text('PDF',
              style: AppType.body(color: fg)
                  .copyWith(fontSize: 13.5, fontWeight: FontWeight.w600)),
          Icon(Icons.arrow_drop_down, size: 18, color: fg),
        ]),
      ),
    );
  }
}
