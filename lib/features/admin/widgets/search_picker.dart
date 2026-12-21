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

class PickOption {
  const PickOption(this.id, this.title,
      {this.code = '', this.subtitle = '', this.tag = '', this.search = ''});
  final String id, title, subtitle, tag;

  /// The account's own code (AG-0001, CU-0001, VN-0001); '' when it has
  /// none. It stands before the name in the closed box, so that two
  /// accounts of one name can be told apart, and typed in full it finds
  /// this account before any other.
  final String code;

  /// Extra words the search matches but the row does not show
  /// (a phone number, a city, another spelling).
  final String search;

  /// The second line of its row: the code, then the rest.
  String get about =>
      [code, subtitle].where((x) => x.isNotEmpty).join(' · ');

  String get haystack => '$title $about $tag $search'.toLowerCase();

  /// The digits of each part by itself: a number is not looked for
  /// across the end of a code and the beginning of a telephone.
  String get digits => [title, code, ...subtitle.split('·'), search]
      .map((x) => x.replaceAll(RegExp(r'[^0-9]'), ''))
      .join(' ');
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
      this.errorText,
      this.icon = Icons.person_outline});
  final List<PickOption> options;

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
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    PickOption? chosen;
    for (final o in options) {
      if (o.id == value) chosen = o;
    }
    // Room for two lines in a box as high as its neighbours: on a phone
    // the code would leave too little of the name on one.
    final around = Theme.of(context)
            .inputDecorationTheme
            .contentPadding
            ?.resolve(Directionality.of(context)) ??
        const EdgeInsets.all(AppSpace.smd);
    Future<void> open() async {
      final picked = await showSearchPicker(context,
          options: options,
          selected: value ?? '',
          title: label,
          noneLabel: noneLabel,
          addLabel: addLabel,
          searchHint: searchHint,
          icon: icon);
      if (picked != null) onChanged?.call(picked);
    }

    return PickerBox(
      onTap: onChanged == null ? null : open,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        contentPadding: around.copyWith(top: 7, bottom: 7),
        enabled: onChanged != null,
        errorText: errorText,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        suffixIcon: const Icon(Icons.search, size: 18),
      ),
      child: Text.rich(
          TextSpan(children: [
            if (chosen != null && chosen.code.isNotEmpty)
              TextSpan(
                  text: '${chosen.code} · ',
                  style: TextStyle(color: cc.textSecondary)),
            TextSpan(text: chosen?.title ?? hint),
          ]),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppType.body(
                  color: chosen == null ? cc.textTertiary : cc.textPrimary)
              .copyWith(
                  fontSize: 13.5, height: 1.25, fontWeight: FontWeight.w600)),
    );
  }
}

/// The closed box of a chooser. A tap, Enter or Space opens it, and it
/// is drawn like any other box in use when the Tab key has reached it.
class PickerBox extends StatefulWidget {
  const PickerBox(
      {super.key,
      required this.decoration,
      required this.onTap,
      required this.child});
  final InputDecoration decoration;
  final VoidCallback? onTap;
  final Widget child;

  @override
  State<PickerBox> createState() => _PickerBoxState();
}

class _PickerBoxState extends State<PickerBox> {
  bool _reached = false;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: widget.onTap,
        onFocusChange: (on) => setState(() => _reached = on),
        borderRadius: BorderRadius.circular(AppRadius.xs),
        child: InputDecorator(
            isFocused: _reached,
            decoration: widget.decoration,
            child: widget.child),
      );
}

/// Opens the big account popup card. Returns the chosen id, '' for the
/// none choice, [kPickerAddNew] for add-new, or null when closed
/// without choosing.
///
/// [initialQuery] is searched for at once, [onTyped] hears every change
/// of the search, and [missing] is said when nothing matches.
Future<String?> showSearchPicker(BuildContext context,
        {required List<PickOption> options,
        String selected = '',
        String title = 'Choose an account',
        String searchHint = 'Type a name, code or phone',
        String? noneLabel,
        String? addLabel,
        String initialQuery = '',
        ValueChanged<String>? onTyped,
        String missing = '',
        IconData icon = Icons.person_outline}) =>
    showDialog<String>(
        context: context,
        builder: (_) => _Search(
            options: options,
            selected: selected,
            title: title,
            noneLabel: noneLabel,
            addLabel: addLabel,
            searchHint: searchHint,
            initialQuery: initialQuery,
            onTyped: onTyped,
            missing: missing,
            icon: icon));

class _Search extends StatefulWidget {
  const _Search(
      {required this.options,
      required this.selected,
      required this.title,
      required this.searchHint,
      required this.icon,
      this.initialQuery = '',
      this.onTyped,
      this.missing = '',
      this.noneLabel,
      this.addLabel});
  final List<PickOption> options;
  final String selected, title, searchHint, initialQuery, missing;
  final ValueChanged<String>? onTyped;
  final String? noneLabel, addLabel;
  final IconData icon;

  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  late final _query = TextEditingController(text: widget.initialQuery);
  final _focus = FocusNode();
  final _scroll = ScrollController();
  late int _at = _first();

  /// Every row is this high, so the marked one can be brought in sight
  /// in a list of thousands.
  double _rowHeight = 60;

  /// How much of the screen the phone's keyboard took at the last look.
  double _keyboard = 0;

  bool get _nothingTyped => _typed.isEmpty;

  /// The row marked when the card opens and after every letter: the
  /// first match, or with nothing typed the account already chosen. No
  /// account chosen, no row: Enter never takes one nobody asked for.
  int _first() {
    if (!_nothingTyped) return 0;
    if (widget.selected.isEmpty) return -1;
    final n = widget.options.indexWhere((o) => o.id == widget.selected);
    if (n < 0) return -1;
    return n +
        (widget.addLabel != null ? 1 : 0) +
        (widget.noneLabel != null ? 1 : 0);
  }

  @override
  void initState() {
    super.initState();
    _showSoon();
  }

  /// The search changed: another row is marked, and it is in sight.
  void _searched() {
    widget.onTyped?.call(_query.text);
    setState(() => _at = _first());
    _showSoon();
  }

  void _showSoon() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _show());

  /// Brings the marked row to the middle of the list.
  void _show({bool glide = false}) {
    if (!mounted || !_scroll.hasClients) return;
    final room = _scroll.position.viewportDimension - _rowHeight;
    final to = (_at * _rowHeight - room / 2)
        .clamp(0.0, _scroll.position.maxScrollExtent);
    if (glide) {
      _scroll.animateTo(to,
          duration: const Duration(milliseconds: 90), curve: Curves.easeOut);
    } else {
      _scroll.jumpTo(to);
    }
  }

  /// Enter, or Done on a phone, takes the marked row.
  void _done(List<PickOption> shown) {
    if (_at < 0 || _at >= shown.length) {
      // No row, no choice. On a computer the cursor stays in the search;
      // on a phone Done has put the keyboard away.
      if (MediaQuery.viewInsetsOf(context).bottom == 0) _focus.requestFocus();
      return;
    }
    final id = shown[_at].id;
    // Nothing typed, nothing moved: nothing was chosen anew, and a form
    // that fills itself from its account must not do so again.
    Navigator.pop(
        context, _nothingTyped && id == widget.selected ? null : id);
  }

  /// Search text of every option, worked out once: a list of
  /// thousands stays quick on every keystroke.
  late final _hay = [for (final o in widget.options) o.haystack];
  late final _digits = [for (final o in widget.options) o.digits];
  late final _codes = [for (final o in widget.options) _bare(o.code)];
  late final _names = [
    for (final o in widget.options) o.title.trim().toLowerCase(),
  ];
  static final _number = RegExp(r'^[0-9+().\s-]+$');

  static String _bare(String code) =>
      code.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// What is typed, as an English keyboard would have written it: the
  /// digits and dashes of others too, and without the unseen marks that
  /// come along with a number copied out of a chat.
  String get _typed => _query.text
      .toLowerCase()
      .replaceAll(
          RegExp('[\u200b-\u200f\u202a-\u202e\u2060-\u2069]'), '')
      .replaceAll(RegExp('[\u2010-\u2015\u2212]'), '-')
      .replaceAllMapped(RegExp('[\u0660-\u0669\u06f0-\u06f9]'),
          (m) => '${m[0]!.codeUnitAt(0) & 15}')
      .trim();

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<PickOption> get _shown {
    final typed = _typed;
    final words =
        typed.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    // Only a number is looked for among the telephones: a code (CU-0001)
    // names one account, not every account with 0001 in it.
    String number(String t) =>
        _number.hasMatch(t) ? t.replaceAll(RegExp(r'[^0-9]'), '') : '';
    // A whole telephone is found with 0300 or with +92 300.
    var phone = number(typed);
    if (phone.length > 10) phone = phone.substring(phone.length - 10);
    bool hit(int i) =>
        phone.length >= 7 && _digits[i].contains(phone) ||
        words.every((w) {
          if (_hay[i].contains(w)) return true;
          final d = number(w);
          return d.length >= 4 && _digits[i].contains(d);
        });
    // The account whose code or name was typed in full stands first,
    // however the code was written (cu-0001, CU 0001), then those whose
    // code has the number.
    final code = _bare(typed);
    final hits = <PickOption>[], named = <PickOption>[], same = <PickOption>[];
    for (var i = 0; i < widget.options.length; i++) {
      final c = _codes[i];
      if (c.isNotEmpty && c == code || _names[i] == typed) {
        named.add(widget.options[i]);
      } else if (hit(i)) {
        (c.isNotEmpty && c.replaceFirst(RegExp('^[a-z]+'), '') == code
                ? same
                : hits)
            .add(widget.options[i]);
      }
    }
    hits
      ..insertAll(0, same)
      ..insertAll(0, named);
    return [
      // Also when nothing matches: that is when a new one is needed.
      if (widget.addLabel != null && (words.isEmpty || hits.isEmpty))
        PickOption(kPickerAddNew, widget.addLabel!),
      if (widget.noneLabel != null && words.isEmpty)
        PickOption('', widget.noneLabel!),
      ...hits,
    ];
  }

  void _move(int by, int count) {
    if (count == 0) return;
    setState(() => _at = (_at + by).clamp(0, count - 1));
    _show(glide: true);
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
    _rowHeight = 16 + MediaQuery.textScalerOf(context).scale(44);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    // The keyboard came up and the list is lower now.
    if (keyboard > _keyboard) _showSoon();
    _keyboard = keyboard;
    final found = shown.where((o) => o.id.isNotEmpty && o.id != kPickerAddNew).length;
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
                            '${widget.options.length} accounts · search by '
                            'name, code or phone',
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
                focusNode: _focus,
                autofocus: true,
                textInputAction: TextInputAction.done,
                onChanged: (_) => _searched(),
                onSubmitted: (_) => _done(shown),
                decoration: InputDecoration(
                    hintText: widget.searchHint,
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: _query.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear',
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () {
                              _query.clear();
                              _searched();
                            })),
              ),
            ),
            Divider(height: 1, color: cc.line),
            Flexible(
              child: shown.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(AppSpace.md),
                      child: Text(
                          _nothingTyped
                              ? 'The list is empty.'
                              : 'Nothing matches "${_query.text.trim()}".'
                                  '${widget.missing.isEmpty ? '' : ' ${widget.missing}'}',
                          key: const ValueKey('picker-none'),
                          style: AppType.bodySmall(color: cc.textSecondary)),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      shrinkWrap: true,
                      itemExtent: _rowHeight,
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
                            onTap: () => Navigator.pop(context, o.id),
                            child: Container(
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
                                  child: adding
                                      ? Icon(Icons.add,
                                          size: 18, color: cc.gold700)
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
                                        if (o.about.isNotEmpty)
                                          Text(o.about,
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
