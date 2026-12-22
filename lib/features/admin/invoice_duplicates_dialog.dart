/// Invoices that share a number, with their ledger entries. Read-only:
/// Accounts corrects them by hand; nothing here changes a record.
library;

import 'package:flutter/material.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/package_card.dart' show formatPkr;
import '../../data/admin_api.dart';
import 'widgets/admin_ui.dart' show dialogWidth;

typedef DuplicatesLoader = Future<List<Map<String, dynamic>>> Function();

Future<void> showInvoiceDuplicates(BuildContext context,
        {DuplicatesLoader load = fetchInvoiceNumberDuplicates}) =>
    showDialog<void>(
        context: context, builder: (_) => _DuplicatesDialog(load));

class _DuplicatesDialog extends StatefulWidget {
  const _DuplicatesDialog(this.load);
  final DuplicatesLoader load;

  @override
  State<_DuplicatesDialog> createState() => _DuplicatesDialogState();
}

class _DuplicatesDialogState extends State<_DuplicatesDialog> {
  late final Future<List<Map<String, dynamic>>> _groups = widget.load();

  String _day(Object? iso) {
    final s = '${iso ?? ''}';
    return s.length >= 10 ? s.substring(0, 10) : s;
  }

  /// A field the server left out reads as nothing, never as "null".
  String _s(Object? v) => v == null ? '' : '$v';

  /// A status key as a word: "unpaid" reads "Unpaid".
  String _status(Object? v) {
    final s = _s(v);
    return s.isEmpty ? '' : '${s[0].toUpperCase()}${s.substring(1)}';
  }

  Widget _line(String text, {bool strong = false, Color? color}) => Padding(
        padding: const EdgeInsets.only(top: 3),
        child: SelectableText(text,
            style: AppType.bodyDense(color: color).copyWith(
                fontWeight: strong ? FontWeight.w700 : FontWeight.w400)),
      );

  /// One ledger entry: "Sale JV-12 · PKR 45,000 · 2026-12-10 · …".
  String _entry(Map e) {
    final head = '${_status(e['voucher'])} ${_s(e['refNo'])}'.trim();
    final note = _s(e['description']);
    final record = _s(e['invoiceId']);
    final line = [
      if (head.isNotEmpty) head,
      formatPkr((e['amountPkr'] as num?) ?? 0),
      '${_day(e['date'])}${e['voided'] == true ? ' · VOIDED' : ''}',
      if (note.isNotEmpty) note,
    ].join(' · ');
    return '$line\n   entry ${_s(e['id'])} · belongs to record '
        '${record.isEmpty ? '(not recorded)' : record}';
  }

  Widget _group(Map<String, dynamic> g) {
    final invoices = [
      for (final i in (g['invoices'] as List? ?? const []))
        if (i is Map) i,
    ];
    final entries = [
      for (final e in (g['entries'] as List? ?? const []))
        if (e is Map) e,
    ];
    return Container(
      key: ValueKey('dup-${g['number']}'),
      margin: const EdgeInsets.only(bottom: AppSpace.md),
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
          border: Border.all(color: cc.line),
          borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SelectableText('${g['number']} · ${invoices.length} invoices',
            style: AppType.body().copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        _line('Invoices', strong: true),
        for (final i in invoices)
          _line(
              '${i['partyType'] == 'b2b' ? 'Agent' : 'Customer'}: '
              '${_s(i['customerName'])} · ${formatPkr((i['totalPkr'] as num?) ?? 0)}'
              ' · ${_status(i['status'])} · ${_day(i['createdAt'])}'
              '${_s(i['createdBy']).isEmpty ? '' : ' · by ${_s(i['createdBy'])}'}'
              '${_s(i['postingRef']).isEmpty ? '' : ' · ${_s(i['postingRef'])}'}'
              ' · ${i['hasSale'] == true ? 'sale entry in the ledger' : 'NO sale entry in the ledger'}'
              '\n   record ${i['id']}',
              color: i['hasSale'] == true ? null : cc.error),
        const SizedBox(height: 6),
        _line('Ledger entries on this number', strong: true),
        if (entries.isEmpty) _line('None.', color: cc.error),
        for (final e in entries) _line(_entry(e)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Invoices that share a number'),
        content: SizedBox(
          width: dialogWidth(context, 760),
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _groups,
            builder: (context, snap) {
              if (snap.hasError) {
                final e = snap.error;
                return Text(e is StateError ? e.message : '$e',
                    key: const ValueKey('dup-error'),
                    style: AppType.body(color: cc.error));
              }
              if (!snap.hasData) {
                return const SizedBox(
                    height: 120,
                    child: Center(child: CircularProgressIndicator()));
              }
              final groups = snap.data!;
              return SingleChildScrollView(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          groups.isEmpty
                              ? 'No two invoices share a number.'
                              : '${groups.length} number'
                                  '${groups.length == 1 ? ' is' : 's are'} '
                                  'used by more than one invoice. This '
                                  'list only reads: nothing is changed '
                                  'from here.',
                          key: const ValueKey('dup-summary'),
                          style: AppType.body(color: cc.textSecondary)),
                      const SizedBox(height: AppSpace.md),
                      for (final g in groups) _group(g),
                    ]),
              );
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
        ],
      );
}
