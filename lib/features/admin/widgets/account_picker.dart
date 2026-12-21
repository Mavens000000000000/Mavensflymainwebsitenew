/// Choosing an account by typing its name: a field that opens a search
/// box over the chart of accounts, grouped by ledger, driven by the
/// keyboard as well as the mouse.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../data/models/finance_models.dart';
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

    return InkWell(
      onTap: open,
      borderRadius: BorderRadius.circular(AppRadius.xs),
      child: InputDecorator(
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
      ),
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

class _AccountSearchState extends State<_AccountSearch> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  AccountType? _type;
  int _at = 0;

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  late final _tree = accountTree(widget.accounts);
  late final _node = {for (final n in _tree) n.account.id: n};

  /// What matches, in ledger order; a null entry is the "all" choice.
  List<FinAccount?> get _shown {
    final words =
        _query.text.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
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

  void _move(int by, int count) {
    if (count == 0) return;
    setState(() => _at = (_at + by).clamp(0, count - 1));
    // Rows are 44 tall; headers add a little, so aim for the middle.
    if (_scroll.hasClients) {
      final target = (_at * 46.0 - 160)
          .clamp(0.0, _scroll.position.maxScrollExtent);
      _scroll.animateTo(target,
          duration: const Duration(milliseconds: 90), curve: Curves.easeOut);
    }
  }

  void _pick(FinAccount? a) => Navigator.pop(context, a?.id ?? '');

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    if (_at >= shown.length) _at = shown.isEmpty ? 0 : shown.length - 1;
    final names = <String, int>{};
    for (final a in widget.accounts) {
      names[a.name] = (names[a.name] ?? 0) + 1;
    }
    Widget chip(String label, AccountType? t) {
      final on = _type == t;
      return ChoiceChip(
        label: Text(label),
        selected: on,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        labelStyle: AppType.bodySmall(
                color: on ? cc.onAccent : cc.textSecondary)
            .copyWith(fontSize: 12, fontWeight: FontWeight.w600),
        selectedColor: cc.ink800,
        backgroundColor: cc.surface,
        side: BorderSide(color: on ? cc.ink800 : cc.line),
        onSelected: (_) => setState(() {
          _type = t;
          _at = 0;
        }),
      );
    }

    final rows = <Widget>[];
    AccountType? last;
    for (final (i, a) in shown.indexed) {
      if (a != null && a.type != last) {
        last = a.type;
        rows.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(_plural[a.type]!.toUpperCase(),
              style: AppType.eyebrow(color: cc.textTertiary)
                  .copyWith(fontSize: 10.5)),
        ));
      }
      final active = i == _at;
      final current = (a?.id ?? '') == widget.selected;
      rows.add(Material(
        color: active ? cc.gold100 : Colors.transparent,
        child: InkWell(
          key: ValueKey('account-option-${a?.id ?? 'all'}'),
          onTap: () => _pick(a),
          onHover: (h) {
            if (h && _at != i) setState(() => _at = i);
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(children: [
              if (a != null && _node[a.id]!.depth > 0)
                const SizedBox(width: 22),
              Icon(
                  a == null
                      ? Icons.all_inclusive
                      : _node[a.id]!.depth > 0
                          ? Icons.subdirectory_arrow_right
                          : a.isCash
                          ? Icons.account_balance_outlined
                          : _node[a.id]!.kids > 0
                          ? Icons.account_tree_outlined
                          : Icons.menu_book_outlined,
                  size: 16,
                  color: cc.textSecondary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                          a == null
                              ? widget.allLabel!
                              : accountHeadName(a, _node[a.id]!.kids),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.body().copyWith(
                              fontSize: 13.5,
                              fontWeight: current
                                  ? FontWeight.w700
                                  : FontWeight.w500)),
                      // Two accounts with one name are told apart by
                      // their code.
                      if (a != null && (names[a.name] ?? 0) > 1)
                        Text('Code ${a.id}',
                            style: AppType.bodySmall(color: cc.textTertiary)
                                .copyWith(fontSize: 11))
                      else if (a != null &&
                          (a.group.isNotEmpty || _node[a.id]!.kids > 0))
                        Text(
                            _node[a.id]!.kids > 0
                                ? 'Head · ${_node[a.id]!.kids} sub-heads'
                                : _node[a.id]!.depth > 0
                                    ? 'Sub-head of ${a.group}'
                                    : a.group,
                            style: AppType.bodySmall(color: cc.textTertiary)
                                .copyWith(fontSize: 11)),
                    ]),
              ),
              if (a != null) TypeTag(a.type.label, accountTypeColor(a.type)),
              if (current) ...[
                const SizedBox(width: 8),
                Icon(Icons.check, size: 16, color: cc.success),
              ],
            ]),
          ),
        ),
      ));
    }

    final screen = MediaQuery.sizeOf(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxWidth: 640,
            maxHeight: screen.height * 0.88 > 760 ? 760 : screen.height * 0.88),
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                _move(1, shown.length),
            const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                _move(-1, shown.length),
          },
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              color: cc.ink800,
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
              child: Row(children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                      color: cc.gold500.withValues(alpha: .18),
                      borderRadius: BorderRadius.circular(10)),
                  child: Icon(Icons.account_tree_outlined,
                      size: 20, color: cc.gold300),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Choose an account',
                            style: AppType.body(color: cc.onAccent).copyWith(
                                fontSize: 16.5, fontWeight: FontWeight.w800)),
                        Text(
                            '${widget.accounts.length} accounts · search by '
                            'name or code',
                            style: AppType.bodySmall(color: cc.ink200)
                                .copyWith(fontSize: 12)),
                      ]),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: Icon(Icons.close, size: 20, color: cc.onAccent),
                  onPressed: () => Navigator.pop(context),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: TextField(
                key: const ValueKey('account-search'),
                controller: _query,
                autofocus: true,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() => _at = 0),
                onSubmitted: (_) {
                  if (shown.isNotEmpty) _pick(shown[_at]);
                },
                decoration: InputDecoration(
                  hintText: 'Type an account name or code',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _query.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setState(() {
                                _query.clear();
                                _at = 0;
                              })),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  chip('All', null),
                  for (final t in AccountType.values) chip(_plural[t]!, t),
                ]),
              ),
            ),
            Divider(height: 1, color: cc.line),
            Flexible(
              child: shown.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(AppSpace.md),
                      child: Text(
                          'No account matches "${_query.text}".',
                          key: const ValueKey('account-none'),
                          style: AppType.bodySmall(color: cc.textSecondary)),
                    )
                  : ListView(
                      controller: _scroll,
                      shrinkWrap: true,
                      padding: const EdgeInsets.only(bottom: 8),
                      children: rows),
            ),
            Divider(height: 1, color: cc.line),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              child: Row(children: [
                Expanded(
                  child: Text(
                      'Up and Down to move · Enter to choose · Esc to close',
                      style: AppType.bodySmall(color: cc.textTertiary)
                          .copyWith(fontSize: 11.5)),
                ),
                Text('${shown.where((a) => a != null).length} accounts',
                    style: AppType.bodySmall(color: cc.textTertiary)
                        .copyWith(fontSize: 11.5)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
