/// Choosing a customer, vendor or agent by typing: a field that opens
/// a search box over the list, driven by the keyboard or the mouse.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';

class PickOption {
  const PickOption(this.id, this.title, {this.subtitle = '', this.tag = ''});
  final String id, title, subtitle, tag;
}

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
      this.icon = Icons.person_outline});
  final List<PickOption> options;

  /// The chosen id; empty or null for none.
  final String? value;

  /// Null disables the field.
  final ValueChanged<String>? onChanged;
  final String label, hint, searchHint;

  /// When set, the list offers this first; choosing it gives ''.
  final String? noneLabel;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    PickOption? chosen;
    for (final o in options) {
      if (o.id == value) chosen = o;
    }
    Future<void> open() async {
      final picked = await showDialog<String>(
          context: context,
          builder: (_) => _Search(
              options: options,
              selected: value ?? '',
              noneLabel: noneLabel,
              searchHint: searchHint,
              icon: icon));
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

class _Search extends StatefulWidget {
  const _Search(
      {required this.options,
      required this.selected,
      required this.searchHint,
      required this.icon,
      this.noneLabel});
  final List<PickOption> options;
  final String selected, searchHint;
  final String? noneLabel;
  final IconData icon;

  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  int _at = 0;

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
        .where((w) => w.isNotEmpty);
    return [
      if (widget.noneLabel != null && words.isEmpty)
        PickOption('', widget.noneLabel!),
      for (final o in widget.options)
        if (words.every((w) =>
            '${o.title} ${o.subtitle} ${o.tag}'.toLowerCase().contains(w)))
          o,
    ];
  }

  void _move(int by, int count) {
    if (count == 0) return;
    setState(() => _at = (_at + by).clamp(0, count - 1));
    if (_scroll.hasClients) {
      _scroll.animateTo(
          (_at * 48.0 - 160).clamp(0.0, _scroll.position.maxScrollExtent),
          duration: const Duration(milliseconds: 90),
          curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    if (_at >= shown.length) _at = shown.isEmpty ? 0 : shown.length - 1;
    return Dialog(
      alignment: Alignment.topCenter,
      insetPadding: const EdgeInsets.fromLTRB(16, 72, 16, 24),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 560),
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                _move(1, shown.length),
            const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                _move(-1, shown.length),
          },
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: TextField(
                key: const ValueKey('picker-search'),
                controller: _query,
                autofocus: true,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() => _at = 0),
                onSubmitted: (_) {
                  if (shown.isNotEmpty) Navigator.pop(context, shown[_at].id);
                },
                decoration: InputDecoration(
                    hintText: widget.searchHint,
                    prefixIcon: const Icon(Icons.search, size: 20)),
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
                        return Material(
                          color: i == _at ? cc.gold100 : Colors.transparent,
                          child: InkWell(
                            key: ValueKey('picker-option-${o.id}'),
                            onTap: () => Navigator.pop(context, o.id),
                            onHover: (h) {
                              if (h && _at != i) setState(() => _at = i);
                            },
                            child: Container(
                              constraints:
                                  const BoxConstraints(minHeight: 48),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 6),
                              child: Row(children: [
                                Icon(o.id.isEmpty ? Icons.block : widget.icon,
                                    size: 17, color: cc.textSecondary),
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
                                                fontSize: 13.5,
                                                fontWeight: current
                                                    ? FontWeight.w700
                                                    : FontWeight.w500)),
                                        if (o.subtitle.isNotEmpty)
                                          Text(o.subtitle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppType.bodySmall(
                                                      color: cc.textTertiary)
                                                  .copyWith(fontSize: 11.5)),
                                      ]),
                                ),
                                if (o.tag.isNotEmpty)
                                  Text(o.tag.toUpperCase(),
                                      style: AppType.eyebrow(
                                              color: cc.textTertiary)
                                          .copyWith(fontSize: 10)),
                                if (current) ...[
                                  const SizedBox(width: 8),
                                  Icon(Icons.check,
                                      size: 16, color: cc.success),
                                ],
                              ]),
                            ),
                          ),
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
                Text('${shown.where((o) => o.id.isNotEmpty).length} found',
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
