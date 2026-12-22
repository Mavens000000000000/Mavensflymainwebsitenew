/// Choosing an account by typing its name: a field that opens a search
/// box over the chart of accounts, grouped by ledger, driven by the
/// keyboard as well as the mouse.
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/typography.dart';
import '../../../data/models/finance_models.dart';
import 'picker_card.dart';
import 'posting_ui.dart';

Color accountTypeColor(AccountType t) => switch (t) {
      AccountType.asset => cc.info,
      AccountType.liability => cc.warning,
      AccountType.equity => cc.ink800,
      AccountType.income => cc.success,
      AccountType.expense => cc.error,
    };

const _plural = {
  AccountType.asset: 'Assets',
  AccountType.liability: 'Liabilities',
  AccountType.equity: 'Equity',
  AccountType.income: 'Income',
  AccountType.expense: 'Expenses',
};

/// The field: shows the chosen account, opens the search on a click,
/// Enter or Space.
class AccountPickerField extends StatelessWidget {
  const AccountPickerField(
      {super.key,
      required this.accounts,
      required this.value,
      required this.onChanged,
      this.label = 'Account',
      this.allLabel,
      this.hint = 'Search and choose an account'});
  final List<FinAccount> accounts;

  /// The chosen account id; empty or null for none.
  final String? value;
  final ValueChanged<String> onChanged;
  final String label, hint;

  /// When set, the list offers this as a first "every account" choice
  /// (its value is the empty string).
  final String? allLabel;

  @override
  Widget build(BuildContext context) {
    FinAccount? chosen;
    for (final a in accounts) {
      if (a.id == value) chosen = a;
    }
    Future<void> open() async {
      final picked = await showAccountPicker(context,
          accounts: accounts, selected: value ?? '', allLabel: allLabel);
      if (picked != null) onChanged(picked);
    }

    return PickerBox(
      onTap: open,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        suffixIcon: const Icon(Icons.search, size: 18),
      ),
      child: Row(children: [
        Expanded(
          child: Text(
              chosen?.name ??
                  ((value ?? '').isEmpty && allLabel != null
                      ? allLabel!
                      : hint),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.body(
                      color: chosen == null && allLabel == null
                          ? cc.textTertiary
                          : cc.textPrimary)
                  .copyWith(fontSize: 13.5, fontWeight: FontWeight.w600)),
        ),
        if (chosen != null) ...[
          const SizedBox(width: 8),
          TypeTag(chosen.type.label, accountTypeColor(chosen.type)),
        ],
      ]),
    );
  }
}

/// Opens the search. Returns the chosen id ('' for "all"), or null when
/// closed without choosing.
Future<String?> showAccountPicker(BuildContext context,
        {required List<FinAccount> accounts,
        String selected = '',
        String? allLabel}) =>
    showDialog<String>(
        context: context,
        builder: (_) => _AccountSearch(
            accounts: accounts, selected: selected, allLabel: allLabel));

class _AccountSearch extends StatefulWidget {
  const _AccountSearch(
      {required this.accounts, required this.selected, this.allLabel});
  final List<FinAccount> accounts;
  final String selected;
  final String? allLabel;

  @override
  State<_AccountSearch> createState() => _AccountSearchState();
}

class _AccountSearchState extends State<_AccountSearch> with PickerCard {
  @override
  final query = TextEditingController();
  AccountType? _type;

  late final _tree = accountTree(widget.accounts);
  late final _node = {for (final n in _tree) n.account.id: n};

  /// How often each name is in the chart.
  late final _names = <String, int>{
    for (final a in widget.accounts)
      a.name: widget.accounts.where((x) => x.name == a.name).length,
  };

  List<String> get _words =>
      [for (final w in typed.split(RegExp(r'\s+'))) if (w.isNotEmpty) w];

  /// What matches, in ledger order; a null entry is the "all" choice.
  List<FinAccount?> get _shown {
    final words = _words;
    final hits = [
      for (final n in _tree)
        if ((_type == null || _type == n.account.type) &&
            words.every((w) =>
                '${n.account.name} ${n.account.group} '
                        '${n.account.type.label} ${n.account.id}'
                    .toLowerCase()
                    .contains(w)))
          n.account,
    ];
    return [
      if (widget.allLabel != null && words.isEmpty && _type == null) null,
      ...hits,
    ];
  }

  @override
  double fullRow(TextScaler scale) => 12 + scale.scale(36);

  /// The account whose name or code was typed in full; two of one name
  /// are for a person to tell apart. Else the first with these words in
  /// its name: "bank" is the Bank Account, not the first account under
  /// Cash & Bank. Else the first match, or with nothing typed the account
  /// already chosen. No account chosen, no row: Enter never takes one
  /// nobody asked for.
  @override
  PickerMark first() {
    final shown = _shown;
    if (typed.isEmpty) {
      return (
        row: shown.indexWhere((a) => (a?.id ?? '') == widget.selected),
        sure: false
      );
    }
    for (final said in <String Function(FinAccount)>[(a) => a.name, (a) => a.id]) {
      final same = [
        for (final (n, a) in shown.indexed)
          if (a != null && said(a).trim().toLowerCase() == typed) n,
      ];
      if (same.length > 1) return (row: -1, sure: false);
      if (same.length == 1) return (row: same.single, sure: true);
    }
    final named = shown.indexWhere((a) =>
        a != null && _words.every(a.name.toLowerCase().contains));
    return (
      row: named < 0 && shown.isNotEmpty ? 0 : named,
      sure: shown.length == 1
    );
  }

  @override
  int get rows => _shown.length;

  @override
  void take(int n) {
    final id = _shown[n]?.id ?? '';
    // Nothing typed, nothing moved: nothing was chosen anew.
    Navigator.pop(context, typed.isEmpty && id == widget.selected ? null : id);
  }

  void _only(AccountType? t) {
    _type = t;
    searched();
  }

  /// The part of the ledger is said over its first account, where the
  /// screen has the room for it.
  bool _opens(List<FinAccount?> shown, int n) =>
      room != PickerRoom.flat &&
      shown[n] != null &&
      (n == 0 || shown[n - 1]?.type != shown[n]!.type);

  double _heading = 32;

  @override
  double Function(int n) get headingOf {
    final shown = _shown;
    return (n) => _opens(shown, n) ? _heading : 0;
  }

  /// The kinds of account, where there is room for a chip for each. On a
  /// phone each is as high as a finger needs.
  Widget get _chips {
    final phone = MediaQuery.sizeOf(context).width < 600;
    Widget chip(String label, AccountType? t) {
      final on = _type == t;
      return ChoiceChip(
        label: Text(label),
        selected: on,
        showCheckmark: false,
        visualDensity:
            phone ? VisualDensity.standard : VisualDensity.compact,
        labelStyle: AppType.bodySmall(
                color: on ? cc.onAccent : cc.textSecondary)
            .copyWith(fontSize: 12, fontWeight: FontWeight.w600),
        selectedColor: cc.ink800,
        backgroundColor: cc.surface,
        side: BorderSide(color: on ? cc.ink800 : cc.line),
        onSelected: (_) => _only(t),
      );
    }

    return Wrap(spacing: 6, runSpacing: phone ? 0 : 6, children: [
      chip('All', null),
      for (final t in AccountType.values) chip(_plural[t]!, t),
    ]);
  }

  /// The same behind one button, on a low screen.
  Widget _menu(Color ink) => PopupMenuButton<int>(
        key: const ValueKey('account-kinds'),
        tooltip: 'Kind of account',
        initialValue: _type == null ? 0 : _type!.index + 1,
        onSelected: (i) => _only(i == 0 ? null : AccountType.values[i - 1]),
        itemBuilder: (_) => [
          const PopupMenuItem(value: 0, child: Text('All')),
          for (final t in AccountType.values)
            PopupMenuItem(value: t.index + 1, child: Text(_plural[t]!)),
        ],
        child: Container(
          height: 44,
          constraints: const BoxConstraints(minWidth: 44),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.filter_list, size: 20, color: ink),
                if (_type != null) ...[
                  const SizedBox(width: 6),
                  Text(_plural[_type]!,
                      style: AppType.bodySmall(color: ink).copyWith(
                          fontSize: 12, fontWeight: FontWeight.w700)),
                ],
              ]),
        ),
      );

  /// One account of the chart, its part of the ledger over the first.
  Widget _account(List<FinAccount?> shown, int n) {
    final a = shown[n];
    final node = a == null ? null : _node[a.id]!;
    final current = (a?.id ?? '') == widget.selected;
    final low = room == PickerRoom.flat;
    final line = switch (node) {
      null => '',
      // Two accounts with one name are told apart by their code. A bank
      // account's id is the database's own: its number says more.
      _ when _names[a!.name]! > 1 =>
        a.isCash && a.notes.isNotEmpty ? a.notes : 'Code ${a.id}',
      _ when node.kids > 0 => 'Head · ${node.kids} sub-heads',
      _ when a.group.isEmpty => '',
      _ => node.depth > 0 ? 'Sub-head of ${a.group}' : a.group,
    };
    final tile = row(
      n,
      key: ValueKey('account-option-${a?.id ?? 'all'}'),
      onTap: () => Navigator.pop(context, a?.id ?? ''),
      child: Container(
        height: rowHeight,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          if (node != null && node.depth > 0) const SizedBox(width: 22),
          Icon(
              node == null
                  ? Icons.all_inclusive
                  : node.depth > 0
                      ? Icons.subdirectory_arrow_right
                      : a!.isCash
                          ? Icons.account_balance_outlined
                          : node.kids > 0
                              ? Icons.account_tree_outlined
                              : Icons.menu_book_outlined,
              size: 16,
              color: cc.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                      node == null
                          ? widget.allLabel!
                          : accountHeadName(a!, node.kids),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body().copyWith(
                          fontSize: 13.5,
                          height: low ? 1.2 : null,
                          fontWeight:
                              current ? FontWeight.w700 : FontWeight.w500)),
                  if (line.isNotEmpty)
                    Text(line,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall(color: cc.textTertiary)
                            .copyWith(
                                fontSize: 11, height: low ? 1.2 : null)),
                ]),
          ),
          if (a != null) TypeTag(a.type.label, accountTypeColor(a.type)),
          if (current) ...[
            const SizedBox(width: 8),
            Icon(Icons.check, size: 16, color: cc.success),
          ],
        ]),
      ),
    );
    if (!_opens(shown, n)) return tile;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        height: _heading,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        alignment: Alignment.bottomLeft,
        child: Text(_plural[a!.type]!.toUpperCase(),
            style: AppType.eyebrow(color: cc.textTertiary)
                .copyWith(fontSize: 10.5)),
      ),
      tile,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    _heading = 16 + MediaQuery.textScalerOf(context).scale(16);
    return card(
      title: 'Choose an account',
      icon: Icons.account_tree_outlined,
      searchKey: const ValueKey('account-search'),
      searchHint: 'Type an account name or code',
      accounts: widget.accounts.length,
      found: shown.where((a) => a != null).length,
      builder: (_, n) => _account(shown, n),
      kinds: _chips,
      kindsButton: _menu,
      none: Text(
          typed.isEmpty
              ? 'There is no account of this kind.'
              : 'No account matches "${query.text.trim()}"'
                  '${_type == null ? '' : ' under ${_plural[_type]}'}.',
          key: const ValueKey('account-none'),
          style: AppType.bodySmall(color: cc.textSecondary)),
    );
  }
}
