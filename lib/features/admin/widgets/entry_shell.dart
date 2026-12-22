/// The one frame every posting form sits in: a header that says what
/// the entry is, the fields, and a footer that keeps the message and
/// the buttons in the same place. Also the cash/bank account picker
/// every money form shares, with its "add a bank" door.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/typography.dart';
import '../../../data/finance_providers.dart';
import '../../../data/models/finance_models.dart';
import '../admin_providers.dart';
import 'search_picker.dart';

/// How money moves; the words printed on receipts and vouchers.
const kPaymentMethods = [
  'Cash',
  'Bank Transfer',
  'Cheque',
  'Online / IBFT',
  'Card',
];

class EntryBadge extends StatelessWidget {
  const EntryBadge(this.icon, {super.key, this.size = 40});
  final IconData icon;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            color: cc.ink900, borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, size: size * .5, color: cc.gold300),
      );
}

class EntryDialogShell extends StatelessWidget {
  const EntryDialogShell({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.actions,
    this.subtitle = '',
    this.info,
    this.error = '',
    this.maxWidth = 620,
    this.canClose = true,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  /// The fields. Scrolls itself when it needs to.
  final Widget body;

  /// What the footer shows when there is no [error]: a running total.
  final Widget? info;
  final String error;
  final List<Widget> actions;
  final double maxWidth;
  final bool canClose;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 560;
    final message = error.isNotEmpty
        ? Row(children: [
            Icon(Icons.error_outline, size: 17, color: cc.error),
            const SizedBox(width: 8),
            Expanded(
              child: Text(error,
                  key: const ValueKey('entry-shell-error'),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall(color: cc.error)),
            ),
          ])
        : (info ?? const SizedBox.shrink());
    final buttons = Wrap(
      alignment: WrapAlignment.end,
      spacing: 8,
      runSpacing: 6,
      children: actions,
    );
    return Dialog(
      insetPadding: EdgeInsets.symmetric(
          horizontal: wide ? 32 : 10, vertical: wide ? 28 : 12),
      clipBehavior: Clip.antiAlias,
      backgroundColor: cc.paper,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            color: cc.surface,
            padding: const EdgeInsets.fromLTRB(20, 16, 8, 16),
            child: Row(children: [
              EntryBadge(icon),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppType.h3().copyWith(fontSize: 18)),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.bodySmall(color: cc.textSecondary)),
                    ],
                  ],
                ),
              ),
              IconButton(
                  tooltip: 'Close',
                  onPressed: canClose ? () => Navigator.pop(context) : null,
                  icon: const Icon(Icons.close, size: 20)),
            ]),
          ),
          Divider(height: 1, color: cc.line),
          Flexible(
            child: Padding(
              padding:
                  EdgeInsets.fromLTRB(wide ? 20 : 12, 16, wide ? 20 : 12, 12),
              child: body,
            ),
          ),
          Divider(height: 1, color: cc.line),
          Container(
            color: cc.surface,
            padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
            child: wide
                ? Row(children: [
                    Expanded(child: message),
                    const SizedBox(width: 12),
                    buttons,
                  ])
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      message,
                      const SizedBox(height: 8),
                      buttons,
                    ],
                  ),
          ),
        ]),
      ),
    );
  }
}

class EntrySection extends StatelessWidget {
  const EntrySection(this.title, this.icon, this.child, {super.key});
  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(
          color: cc.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cc.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, size: 15, color: cc.accentStrong),
              const SizedBox(width: 8),
              Text(title,
                  style: AppType.eyebrow(color: cc.textSecondary)
                      .copyWith(fontSize: 10.5, letterSpacing: 1.4)),
            ]),
            const SizedBox(height: 14),
            child,
          ],
        ),
      );
}

/// Cash, Bank or Wallet: what the account was opened as (its notes begin
/// with that word), else what its name says.
String cashKind(FinAccount a) {
  final opened = a.notes.split('·').first.trim();
  if (const ['Cash', 'Bank', 'Wallet'].contains(opened)) return opened;
  final name = a.name.toLowerCase();
  if (RegExp('jazzcash|easypaisa|wallet').hasMatch(name)) return 'Wallet';
  return a.id == kCashId || name.contains('cash') ? 'Cash' : 'Bank';
}

const kCashSearchHint = 'Type a name or account number';

/// The popup row of a cash or bank account. It has no code: its id is
/// the database's own and says nothing to a person. The account number
/// kept in its notes finds it too, and the end of it stands under the
/// name: on a phone a long name is cut before the digits it ends in.
PickOption cashOption(FinAccount a) {
  final number = a.notes.replaceAll(RegExp(r'[^0-9]'), '');
  return PickOption(a.id, a.name,
      subtitle: [
        if (number.length >= 4) 'Ends in ${number.substring(number.length - 4)}',
        if (a.currency != 'PKR') a.currency,
      ].join(' · '),
      tag: cashKind(a),
      search: a.notes);
}

/// Which till or bank the money is in: every cash and bank account of
/// the chart, and a door to add another (Meezan, UBL, JS, a wallet).
class CashAccountField extends ConsumerWidget {
  const CashAccountField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = 'Cash or bank account *',
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = [
      for (final a in ref.watch(finAccountsProvider).value ??
          const <FinAccount>[])
        if (a.isCash && a.enabled) a,
    ];
    return SearchPickerField(
      key: ValueKey('cash-account-$value-${accounts.length}'),
      label: label,
      hint: 'Choose an account',
      searchHint: kCashSearchHint,
      icon: Icons.account_balance_outlined,
      value: value,
      addLabel: 'Add a bank or cash account…',
      options: [for (final a in accounts) cashOption(a)],
      onChanged: (v) async {
        if (v != kPickerAddNew) return onChanged(v);
        final made = await showAddCashAccount(context, ref);
        if (made != null) onChanged(made);
      },
    );
  }
}

/// Adds one cash/bank account to the chart; returns its id.
Future<String?> showAddCashAccount(BuildContext context, WidgetRef ref) {
  final name = TextEditingController();
  final number = TextEditingController();
  var kind = 'Bank';
  var error = '';
  var saving = false;
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        title: const Text('New bank or cash account'),
        content: SingleChildScrollView(child: SizedBox(
          width: 400,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'Bank', label: Text('Bank')),
                ButtonSegment(value: 'Cash', label: Text('Cash till')),
                ButtonSegment(value: 'Wallet', label: Text('Wallet')),
              ],
              selected: {kind},
              onSelectionChanged: (s) => setLocal(() => kind = s.first),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const ValueKey('cash-account-name'),
              controller: name,
              autofocus: true,
              decoration: InputDecoration(
                  labelText: 'Name *',
                  hintText: switch (kind) {
                    'Bank' => 'Meezan Bank, UBL, JS Bank',
                    'Cash' => 'Office cash, Petty cash',
                    _ => 'JazzCash, Easypaisa',
                  }),
            ),
            if (kind != 'Cash') ...[
              const SizedBox(height: 14),
              TextField(
                key: const ValueKey('cash-account-number'),
                controller: number,
                decoration: const InputDecoration(
                    labelText: 'Account number or IBAN (optional)'),
              ),
            ],
            SizedBox(
              height: 30,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(error,
                    style: AppType.bodySmall(color: cc.error)),
              ),
            ),
          ]),
        )),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            key: const ValueKey('cash-account-save'),
            onPressed: saving
                ? null
                : () async {
                    final n = name.text.trim();
                    final existing =
                        ref.read(finAccountsProvider).value ?? const [];
                    if (n.length < 2) {
                      return setLocal(() => error = 'Write the name.');
                    }
                    if (existing.any(
                        (a) => a.name.toLowerCase() == n.toLowerCase())) {
                      return setLocal(
                          () => error = '$n is already in the list.');
                    }
                    setLocal(() => saving = true);
                    final tail = number.text.trim();
                    final full = kind == 'Cash' || tail.isEmpty
                        ? n
                        : '$n · ${tail.length > 4 ? tail.substring(tail.length - 4) : tail}';
                    final id = 'cb_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
                    try {
                      await ref.read(adminRepoProvider).saveDoc(
                          'finAccounts',
                          id,
                          FinAccount(
                            name: full,
                            type: AccountType.asset,
                            group: 'Cash & Bank',
                            isCash: true,
                            order: 3,
                            notes: tail.isEmpty ? kind : '$kind · $tail',
                          ).toMap(),
                          logAs: '$kind account added: $full');
                      if (context.mounted) Navigator.pop(context, id);
                    } catch (_) {
                      setLocal(() {
                        saving = false;
                        error = 'Not saved. Check the connection.';
                      });
                    }
                  },
            child: Text(saving ? 'Adding…' : 'Add account'),
          ),
        ],
      ),
    ),
  );
}
