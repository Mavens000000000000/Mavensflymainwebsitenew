/// A traveller whose name is on an invoice already, and whom no passport
/// number tells apart from the one that stands there: the invoice form asks
/// before he is taken, for the same one would be charged twice (22 December).
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../data/service_posting.dart' show PostingFailure;

/// His status in the lists; the invoice stands in the sentence under him.
const kSameNameStatus = 'Check: same name';

/// True when the clerk says that it is somebody else. [check] is the whole
/// sentence of the server about him.
Future<bool> askDifferentPerson(BuildContext context, String check) async =>
    await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              key: const ValueKey('different-person'),
              title: const Text('Is this a different person?'),
              content: SizedBox(
                  width: 460,
                  child: SingleChildScrollView(
                      child: Text(check, style: AppType.body()))),
              actions: [
                TextButton(
                    key: const ValueKey('different-no'),
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Leave out')),
                FilledButton(
                    key: const ValueKey('different-yes'),
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('A different person')),
              ],
            )) ??
    false;

/// The sentence about him in a list, under his name.
class SameNameNote extends StatelessWidget {
  const SameNameNote(this.check, {super.key});
  final String check;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child:
                Icon(Icons.warning_amber_rounded, size: 14, color: cc.warning),
          ),
          const SizedBox(width: AppSpace.xs),
          Expanded(
              child: Text(check, style: AppType.bodySmall(color: cc.warning))),
        ],
      );
}

/// Links travellers to an invoice with [link], which is given the ids of
/// those said to be a different person. The server may know of a name that was
/// put on an invoice after the list was read: it refuses, the question is
/// asked here, and the same request goes again. One who is left out stops it.
Future<void> linkAskingWho(BuildContext context, Set<String> different,
    Future<void> Function(Set<String> different) link) async {
  while (true) {
    try {
      return await link(different);
    } on PostingFailure catch (e) {
      final taken = [
        for (final t in (e.answer['taken'] as List? ?? const []))
          if (t is Map) t,
      ];
      final asked = [
        for (final t in taken)
          if (t['sameName'] == true && !different.contains('${t['id']}')) t,
      ];
      // One who is on another invoice stops the save, whatever is said here.
      if (asked.isEmpty || asked.length < taken.length || !context.mounted) {
        rethrow;
      }
      for (final t in asked) {
        if (!context.mounted) rethrow;
        if (!await askDifferentPerson(context, '${t['linkCheck'] ?? ''}')) {
          throw PostingFailure('${t['linkInvoice'] ?? 'Another invoice'} may '
              'bill ${t['name']} already. Take that line off, then save '
              'again.');
        }
        different.add('${t['id']}');
      }
    }
  }
}
