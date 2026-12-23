/// Choosing a customer, agent, vendor or account anywhere in the
/// console (owner, 22 Dec): one big premium popup card — a search bar
/// on top, every account in clean rows under it, code or name or
/// phone typed in the search brings that account straight up, and a
/// click chooses it. No scrolling through a dropdown menu anywhere.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';

/// The id the popup hands back when "add new" is tapped.
const kPickerAddNew = '__add__';

/// The row that shows the accounts held back; it is never handed back.
const _kMore = '__more__';

class PickOption {
  const PickOption(this.id, this.title,
      {this.subtitle = '',
      this.tag = '',
      this.search = '',
      this.opensMore = false});
  final String id, title, subtitle, tag;

  /// True for a row that is no account: it opens a longer list.
  final bool opensMore;

  /// Extra words the search matches but the row does not show
  /// (a phone number, a city, another spelling).
  final String search;

  String get haystack => '$title $subtitle $tag $search'.toLowerCase();
}

/// The field: shows the chosen account, opens the big popup on a tap.
class SearchPickerField extends StatelessWidget {
  const SearchPickerField(
      {super.key,
      required this.options,
      required this.value,
      required this.onChanged,
      required this.label,
      this.hint = 'Search and choose',
      this.searchHint = 'Type a name, code or phone',
      this.noneLabel,
      this.addLabel,
      this.more = const [],
      this.moreLabel = 'Show all',
      this.errorText,
      this.title,
      this.icon = Icons.person_outline});
  final List<PickOption> options;

  /// Accounts that are not offered at once: behind [moreLabel] at the end
  /// of the list, and found by the search under the [options].
  final List<PickOption> more;
  final String moreLabel;

  /// The chosen id; empty or null for none.
  final String? value;

  /// Null disables the field.
  final ValueChanged<String>? onChanged;
  final String label, hint, searchHint;

  /// When set, the list offers this first; choosing it gives ''.
  final String? noneLabel;

  /// When set, an "add new" row sits on top of the popup and choosing
  /// it hands back [kPickerAddNew].
  final String? addLabel;
  final String? errorText;

  /// What the popup is headed with; the [label] when it is not said.
  final String? title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    PickOption? chosen;
    for (final o in options) {
      if (o.id == value) chosen = o;
    }
    Future<void> open() async {
      final picked = await showSearchPicker(context,
          options: options,
          selected: value ?? '',
          title: title ?? label,
          noneLabel: noneLabel,
          addLabel: addLabel,
          more: more,
          moreLabel: moreLabel,
          searchHint: searchHint,
          icon: icon);
      if (picked != null) onChanged?.call(picked);
    }

    return InkWell(
      onTap: onChanged == null ? null : open,
      borderRadius: BorderRadius.circular(AppRadius.xs),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          enabled: onChanged != null,
          errorText: errorText,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          suffixIcon: const Icon(Icons.search, size: 18),
        ),
        child: Text(chosen?.title ?? hint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.body(
                    color: chosen == null ? cc.textTertiary : cc.textPrimary)
                .copyWith(fontSize: 13.5, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

/// Opens the big account popup card. Returns the chosen id, '' for the
/// none choice, [kPickerAddNew] for add-new, or null when closed
/// without choosing. [onQuery] is told what is typed in the search.
Future<String?> showSearchPicker(BuildContext context,
        {required List<PickOption> options,
        String selected = '',
        String title = 'Choose an account',
        String searchHint = 'Type a name, code or phone',
        String? noneLabel,
        String? addLabel,
        List<PickOption> more = const [],
        String moreLabel = 'Show all',
        String initialQuery = '',
        ValueChanged<String>? onQuery,
        IconData icon = Icons.person_outline}) =>
    showDialog<String>(
        context: context,
        builder: (_) => _Search(
            options: options,
            selected: selected,
            title: title,
            noneLabel: noneLabel,
            addLabel: addLabel,
            more: more,
            moreLabel: moreLabel,
            searchHint: searchHint,
            initialQuery: initialQuery,
            onQuery: onQuery,
            icon: icon));

class _Search extends StatefulWidget {
  const _Search(
      {required this.options,
      required this.selected,
      required this.title,
      required this.searchHint,
      required this.icon,
      this.initialQuery = '',
      this.onQuery,
      this.noneLabel,
      this.addLabel,
      required this.more,
      required this.moreLabel});
  final List<PickOption> options, more;
  final String selected, title, searchHint, initialQuery, moreLabel;
  final ValueChanged<String>? onQuery;
  final String? noneLabel, addLabel;
  final IconData icon;

  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  late final _query = TextEditingController(text: widget.initialQuery);
  final _scroll = ScrollController();
  late int _at = widget.initialQuery.trim().isEmpty ? _start() : 0;

  /// The accounts held back are asked for.
  bool _more = false;
  late final _every = [...widget.options, ...widget.more];

  /// The row marked when the card opens: the account already chosen, or
  /// none, so Enter with nothing typed never changes the account.
  int _start() {
    if (widget.selected.isEmpty) return -1;
    final n = widget.options.indexWhere((o) => o.id == widget.selected);
    return n < 0
        ? -1
        : n + (widget.addLabel != null ? 1 : 0) + (widget.noneLabel != null ? 1 : 0);
  }

  /// Search text of every option, worked out once: a list of
  /// thousands stays quick on every keystroke.
  static final _number = RegExp(r'^[0-9+().-]+$');
  late final _hay = [for (final o in _every) o.haystack];
  late final _digits = [
    for (final h in _hay) h.replaceAll(RegExp(r'[^0-9]'), '')
  ];

  @override
  void initState() {
    super.initState();
    _query.addListener(() => widget.onQuery?.call(_query.text));
  }

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<PickOption> get _shown {
    final words = _query.text
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    bool hit(int i) => words.every((w) {
          if (_hay[i].contains(w)) return true;
          // Only a number is looked for among the phone numbers: a code
          // (CU-0001) names one account, not every account ending 0001.
          if (!_number.hasMatch(w)) return false;
          final d = w.replaceAll(RegExp(r'[^0-9]'), '');
          return d.length >= 4 && _digits[i].contains(d);
        });
    final all = _more || words.isNotEmpty;
    final hits = [
      for (var i = 0; i < (all ? _every : widget.options).length; i++)
        if (hit(i)) _every[i],
    ];
    return [
      // Also when nothing matches: that is when a new one is needed.
      if (widget.addLabel != null && (words.isEmpty || hits.isEmpty))
        PickOption(kPickerAddNew, widget.addLabel!),
      if (widget.noneLabel != null && words.isEmpty)
        PickOption('', widget.noneLabel!),
      ...hits,
      // Nothing matches but the way to a longer list: the one wanted is
      // there, or it is new.
      if (widget.addLabel != null &&
          words.isNotEmpty &&
          hits.isNotEmpty &&
          hits.every((o) => o.opensMore))
        PickOption(kPickerAddNew, widget.addLabel!),
      if (!all && widget.more.isNotEmpty) PickOption(_kMore, widget.moreLabel),
    ];
  }

  void _choose(PickOption o) => o.id == _kMore
      ? setState(() => _more = true)
      : Navigator.pop(context, o.id);

  void _move(int by, int count) {
    if (count == 0) return;
    setState(() => _at = (_at + by).clamp(0, count - 1));
    if (_scroll.hasClients) {
      _scroll.animateTo(
          (_at * 62.0 - 220).clamp(0.0, _scroll.position.maxScrollExtent),
          duration: const Duration(milliseconds: 90),
          curve: Curves.easeOut);
    }
  }

  String _initials(String title) {
    final words = title
        .replaceAll(RegExp(r'[^A-Za-z ]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    return (words.first[0] + (words.length > 1 ? words[1][0] : ''))
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    if (_at >= shown.length) _at = shown.isEmpty ? 0 : shown.length - 1;
    final screen = MediaQuery.sizeOf(context);
    final found = shown
        .where((o) =>
            o.id.isNotEmpty && o.id != kPickerAddNew && o.id != _kMore)
        .length;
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
            // The navy head of the card: what is being chosen, and
            // how many accounts there are to choose from.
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
                  child: Icon(widget.icon, size: 20, color: cc.gold300),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.body(color: cc.onAccent).copyWith(
                                fontSize: 16.5, fontWeight: FontWeight.w800)),
                        Text(
                            '${widget.options.length} account'
                            '${widget.options.length == 1 ? '' : 's'} · '
                            'search by name, code or phone',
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
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: TextField(
                key: const ValueKey('picker-search'),
                controller: _query,
                autofocus: true,
                textInputAction: TextInputAction.done,
                onChanged: (t) =>
                    setState(() => _at = t.trim().isEmpty ? _start() : 0),
                onSubmitted: (_) {
                  if (_at >= 0 && _at < shown.length) _choose(shown[_at]);
                },
                decoration: InputDecoration(
                    hintText: widget.searchHint,
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: _query.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear',
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => setState(() {
                                  _query.clear();
                                  _at = 0;
                                }))),
              ),
            ),
            Divider(height: 1, color: cc.line),
            Flexible(
              child: shown.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(AppSpace.md),
                      child: Text('Nothing matches "${_query.text}".',
                          key: const ValueKey('picker-none'),
                          style: AppType.bodySmall(color: cc.textSecondary)),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      shrinkWrap: true,
                      itemCount: shown.length,
                      itemBuilder: (context, i) {
                        final o = shown[i];
                        final current = o.id == widget.selected;
                        final adding = o.id == kPickerAddNew;
                        return Material(
                          color: i == _at ? cc.gold100 : Colors.transparent,
                          child: MouseRegion(
                            onHover: (e) {
                              if (e.delta != Offset.zero && _at != i) {
                                setState(() => _at = i);
                              }
                            },
                            child: InkWell(
                            key: ValueKey('picker-option-${o.id}'),
                            onTap: () => _choose(o),
                            child: Container(
                              constraints:
                                  const BoxConstraints(minHeight: 60),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 8),
                              decoration: BoxDecoration(
                                  border: Border(
                                      bottom: BorderSide(
                                          color: cc.line, width: .6))),
                              child: Row(children: [
                                CircleAvatar(
                                  radius: 19,
                                  backgroundColor:
                                      adding ? cc.gold100 : cc.ink100,
                                  child: adding || o.id == _kMore
                                      ? Icon(
                                          adding
                                              ? Icons.add
                                              : Icons.expand_more,
                                          size: 18,
                                          color: cc.gold700)
                                      : o.id.isEmpty
                                          ? Icon(Icons.block,
                                              size: 16,
                                              color: cc.textSecondary)
                                          : Text(_initials(o.title),
                                              style: AppType.bodySmall(
                                                      color: cc.ink800)
                                                  .copyWith(
                                                      fontSize: 12.5,
                                                      fontWeight:
                                                          FontWeight.w800)),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(o.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppType.body().copyWith(
                                                fontSize: 14.5,
                                                fontWeight: current
                                                    ? FontWeight.w800
                                                    : FontWeight.w600)),
                                        if (o.subtitle.isNotEmpty)
                                          Text(o.subtitle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppType.bodySmall(
                                                      color: cc.textSecondary)
                                                  .copyWith(fontSize: 12)),
                                      ]),
                                ),
                                if (o.tag.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                        color: cc.mist,
                                        borderRadius:
                                            BorderRadius.circular(20),
                                        border: Border.all(color: cc.line)),
                                    child: Text(o.tag.toUpperCase(),
                                        style: AppType.eyebrow(
                                                color: cc.textSecondary)
                                            .copyWith(fontSize: 9.5)),
                                  ),
                                if (current) ...[
                                  const SizedBox(width: 8),
                                  Icon(Icons.check_circle,
                                      size: 18, color: cc.success),
                                ],
                              ]),
                            ),
                          )),
                        );
                      }),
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
                Text('$found found',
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
