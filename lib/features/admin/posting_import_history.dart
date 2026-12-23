/// The last imports of a service: which file, who brought it in and when,
/// and what became of its rows. The server sends the last fifty.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/service_posting.dart';
import 'widgets/admin_ui.dart' show dayOf, momentOf;

/// "22 Dec 2026, 12:05" on this computer's clock.
String _when(String at) {
  final d = DateTime.tryParse(at);
  return d == null ? at : '${dayOf(d)}, ${momentOf(d).split(', ').last}';
}

Future<void> showImportHistory(BuildContext context,
        {required String serviceLabel, required List<PostingBatch> batches}) =>
    showDialog<void>(
        context: context,
        builder: (context) {
          final size = MediaQuery.sizeOf(context);
          final phone = size.width < 700;
          final side = phone ? 16.0 : 24.0;
          Widget line(PostingBatch b) => Container(
                key: ValueKey('posting-import-${b.id.isEmpty ? b.at : b.id}'),
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: cc.line))),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(b.source.isEmpty ? 'File without a name' : b.source,
                          style: AppType.body(color: cc.textPrimary)
                              .copyWith(fontWeight: FontWeight.w600)),
                      Text(
                          '${_when(b.at)} by ${b.by}'
                          '${b.id.isEmpty ? '' : ' · import ${b.id}'}',
                          style: AppType.bodySmall(color: cc.textSecondary)),
                      const SizedBox(height: 2),
                      Text.rich(
                          TextSpan(children: [
                            TextSpan(
                                text: '${b.total} row'
                                    '${b.total == 1 ? '' : 's'}: '),
                            TextSpan(text: '${b.valid} valid'),
                            const TextSpan(text: ', '),
                            TextSpan(
                                text: '${b.invalid} failed',
                                style: b.invalid == 0
                                    ? null
                                    : TextStyle(
                                        color: cc.error,
                                        fontWeight: FontWeight.w600)),
                            TextSpan(
                                text: ', ${b.duplicates - b.asked} already '
                                    'imported'),
                            // Nobody said whether they are new ones.
                            if (b.asked > 0)
                              TextSpan(
                                  text: ', ${b.asked} not imported, no answer',
                                  style: TextStyle(
                                      color: cc.warning,
                                      fontWeight: FontWeight.w600)),
                          ]),
                          style: AppType.bodySmall(color: cc.textPrimary)),
                    ]),
              );
          return Dialog(
            key: const ValueKey('posting-history-dialog'),
            insetPadding: phone ? EdgeInsets.zero : const EdgeInsets.all(24),
            shape: phone ? const RoundedRectangleBorder() : null,
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: phone
                  ? BoxConstraints.tight(size)
                  : BoxConstraints(
                      maxWidth: 640, maxHeight: math.min(size.height, 640)),
              child: SafeArea(
                child: Column(
                    mainAxisSize: phone ? MainAxisSize.max : MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(side, 12, 8, 8),
                        child: Row(children: [
                          Expanded(
                            child: Text('Imports of $serviceLabel sheets',
                                key: const ValueKey('posting-history-title'),
                                style: AppType.h3(color: cc.textPrimary)),
                          ),
                          IconButton(
                              tooltip: 'Close',
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.close)),
                        ]),
                      ),
                      Divider(height: 1, color: cc.line),
                      Flexible(
                        fit: phone ? FlexFit.tight : FlexFit.loose,
                        child: ListView(
                            key: const ValueKey('posting-history-list'),
                            shrinkWrap: !phone,
                            padding: EdgeInsets.symmetric(horizontal: side),
                            children: [for (final b in batches) line(b)]),
                      ),
                      Divider(height: 1, color: cc.lineStrong),
                      Padding(
                        padding: EdgeInsets.fromLTRB(side, 10, side, 12),
                        child: Row(children: [
                          Expanded(
                            child: Text(
                                batches.length < 50
                                    ? '${batches.length} import'
                                        '${batches.length == 1 ? '' : 's'} '
                                        'in all.'
                                    : 'The last 50 imports.',
                                style: AppType.bodySmall(
                                    color: cc.textSecondary)),
                          ),
                          const SizedBox(width: AppSpace.sm),
                          FilledButton(
                              style: FilledButton.styleFrom(
                                  minimumSize: const Size(88, 44)),
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Close')),
                        ]),
                      ),
                    ]),
              ),
            ),
          );
        });
