/// Choosing a customer, agent, vendor or account anywhere in the
/// console (owner, 22 Dec): one big premium popup card — a search bar
/// on top, every account in clean rows under it, code or name or
/// phone typed in the search brings that account straight up, and a
/// click chooses it. No scrolling through a dropdown menu anywhere.
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import 'picker_card.dart';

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

final _codeIn = RegExp(r'(^|\W)[A-Z]{2}-\d');
final _phoneIn = RegExp(r'\d([ ()+.-]*\d){6}');

/// What to type to find one of [options]. A code or a phone is promised
/// only in a list that has them: typed anywhere else it finds nothing,
/// and the next thing on offer is to open the account a second time.
String pickerSearchHint(List<PickOption> options) {
  final code = options.any((o) =>
      o.code.isNotEmpty || _codeIn.hasMatch('${o.subtitle} ${o.tag}'));
  final phone =
      options.any((o) => _phoneIn.hasMatch('${o.subtitle} · ${o.search}'));
  return 'Type a name${code ? phone ? ', code or phone' : ' or code' : phone ? ' or phone' : ''}';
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
      this.searchHint = '',
      this.noneLabel,
      this.addLabel,
      this.errorText,
      this.icon = Icons.person_outline});
  final List<PickOption> options;

  /// The chosen id; empty or null for none.
  final String? value;

  /// Null disables the field.
  final ValueChanged<String>? onChanged;

  /// [searchHint] is what the search asks for; '' for what the list can
  /// be searched by.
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

/// Opens the big account popup card. Returns the chosen id, '' for the
/// none choice, [kPickerAddNew] for add-new, or null when closed
/// without choosing.
///
/// [initialQuery] is searched for at once — nobody typed it here, so it
/// marks an account only by its whole name or code — [onTyped] hears
/// every change of the search, and [missing] is said when nothing
/// matches.
Future<String?> showSearchPicker(BuildContext context,
        {required List<PickOption> options,
        String selected = '',
        String title = 'Choose an account',
        String searchHint = '',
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
            searchHint:
                searchHint.isEmpty ? pickerSearchHint(options) : searchHint,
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

class _SearchState extends State<_Search> with PickerCard {
  @override
  late final query = TextEditingController(text: widget.initialQuery);

  @override
  double fullRow(TextScaler scale) => 16 + scale.scale(44);

  /// Something was typed here: what the search came with is a name out of
  /// the form, and asks for no account by itself.
  bool _searched = false;

  /// The account whose name, code or telephone was typed in full; two
  /// that share it are for a person to tell apart. Else the first match,
  /// or with nothing typed the account already chosen. No account chosen,
  /// no row: Enter never takes one nobody asked for.
  @override
  PickerMark first() {
    final n = rows - _found.accounts;
    if (typed.isEmpty) {
      return (row: _found.chosen ? n : -1, sure: false);
    }
    if (_found.exact > 0) {
      final one = _found.exact == 1;
      return (row: one ? n : -1, sure: one);
    }
    // "Add new…" is all there is: nobody asked for that either.
    if (!_searched || _found.accounts == 0) return (row: -1, sure: false);
    return (row: n, sure: _found.accounts == 1);
  }

  @override
  int get rows => _found.rows.length;

  @override
  void searched() {
    _searched = true;
    _found = _find();
    widget.onTyped?.call(query.text);
    super.searched();
  }

  @override
  void take(int n) {
    final id = _found.rows[n].id;
    // Nothing typed, nothing moved: nothing was chosen anew, and a form
    // that fills itself from its account must not do so again.
    Navigator.pop(context, typed.isEmpty && id == widget.selected ? null : id);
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

  /// What the list shows: first what is no account ("Add new…", the
  /// "none" choice), then the accounts, [exact] of them by the very name,
  /// code or telephone typed, or the [chosen] one before the others.
  late var _found = _find();

  ({List<PickOption> rows, int accounts, int exact, bool chosen}) _find() {
    final t = typed;
    // A code and a name copied together have a dot between them.
    final words =
        t.split(RegExp(r'[\s·]+')).where((w) => w.isNotEmpty).toList();
    // Only a number is looked for among the telephones: a code (CU-0001)
    // names one account, not every account with 0001 in it.
    String number(String t) =>
        _number.hasMatch(t) ? t.replaceAll(RegExp(r'[^0-9]'), '') : '';
    // A whole telephone is found with 0300 or with +92 300.
    var phone = number(t);
    if (phone.length > 10) phone = phone.substring(phone.length - 10);
    bool hit(int i) =>
        phone.length >= 7 && _digits[i].contains(phone) ||
        words.every((w) {
          if (_hay[i].contains(w)) return true;
          final d = number(w);
          return d.length >= 4 && _digits[i].contains(d);
        });
    // The account whose code or name was typed in full stands first,
    // however the code was written (cu-0001, CU 0001), then those with
    // that number in their code or as their telephone. With nothing typed
    // it is the chosen one.
    final code = _bare(t);
    bool numbered(int i) =>
        code.isNotEmpty &&
            _codes[i].replaceFirst(RegExp('^[a-z]+'), '') == code ||
        phone.length == 10 &&
            _digits[i].split(' ').any((d) => d.endsWith(phone));
    final hits = <PickOption>[], named = <PickOption>[], same = <PickOption>[];
    for (var i = 0; i < widget.options.length; i++) {
      final o = widget.options[i];
      if (t.isEmpty) {
        (o.id == widget.selected ? named : hits).add(o);
      } else if (code.isNotEmpty && _codes[i] == code || _names[i] == t) {
        named.add(o);
      } else if (hit(i)) {
        (numbered(i) ? same : hits).add(o);
      }
    }
    final accounts = [...named, ...same, ...hits];
    return (
      rows: [
        // Also when nothing matches: that is when a new one is needed.
        if (widget.addLabel != null && (t.isEmpty || accounts.isEmpty))
          PickOption(kPickerAddNew, widget.addLabel!),
        if (widget.noneLabel != null && t.isEmpty)
          PickOption('', widget.noneLabel!),
        ...accounts,
      ],
      accounts: accounts.length,
      exact: t.isEmpty ? 0 : named.length + same.length,
      chosen: t.isEmpty && named.isNotEmpty,
    );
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

  /// One account: its initials, its name, its code and phone, its kind.
  Widget _account(int n, PickOption o) {
    final current = o.id == widget.selected;
    final adding = o.id == kPickerAddNew;
    final low = room == PickerRoom.flat;
    return row(
      n,
      key: ValueKey('picker-option-${o.id}'),
      onTap: () => Navigator.pop(context, o.id),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
            border:
                Border(bottom: BorderSide(color: cc.line, width: .6))),
        child: Row(children: [
          CircleAvatar(
            radius: low ? 14 : 19,
            backgroundColor: adding ? cc.gold100 : cc.ink100,
            child: adding
                ? Icon(Icons.add, size: 18, color: cc.gold700)
                : o.id.isEmpty
                    ? Icon(Icons.block, size: 16, color: cc.textSecondary)
                    : Text(_initials(o.title),
                        style: AppType.bodySmall(color: cc.ink800).copyWith(
                            fontSize: low ? 10.5 : 12.5,
                            fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(o.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body().copyWith(
                          fontSize: low ? 13.5 : 14.5,
                          height: low ? 1.2 : null,
                          fontWeight:
                              current ? FontWeight.w800 : FontWeight.w600)),
                  if (o.about.isNotEmpty)
                    Text(o.about,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall(color: cc.textSecondary)
                            .copyWith(
                                fontSize: low ? 11.5 : 12,
                                height: low ? 1.2 : null)),
                ]),
          ),
          if (o.tag.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                  color: cc.mist,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: cc.line)),
              child: Text(o.tag.toUpperCase(),
                  style: AppType.eyebrow(color: cc.textSecondary)
                      .copyWith(fontSize: 9.5)),
            ),
          if (current) ...[
            const SizedBox(width: 8),
            Icon(Icons.check_circle, size: 18, color: cc.success),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = _found.rows;
    return card(
      title: widget.title,
      icon: widget.icon,
      searchKey: const ValueKey('picker-search'),
      searchHint: widget.searchHint,
      accounts: widget.options.length,
      found: _found.accounts,
      builder: (_, n) => _account(n, shown[n]),
      none: Text(
          typed.isEmpty
              ? 'No accounts here yet. If they are still loading, close '
                  'this and open it again.'
              : 'Nothing matches "${query.text.trim()}".'
                  '${widget.missing.isEmpty ? '' : ' ${widget.missing}'}',
          key: const ValueKey('picker-none'),
          style: AppType.bodySmall(color: cc.textSecondary)),
    );
  }
}
