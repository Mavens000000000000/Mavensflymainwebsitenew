/// The check of a sheet, before anything is saved: which account each
/// agent name on it means, which columns were not read, how its dates
/// were read, what looks wrong, and every row as it will be stored.
/// Nothing is written before "Import".
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/service_posting.dart';
import '../../data/visa_travel.dart' show ymdDate;
import 'widgets/admin_ui.dart' show dayOf;
import 'widgets/search_picker.dart';

/// Sends the sheet again: checked once more, or stored, with the accounts
/// chosen so far and what was answered about its lines ([SheetTwin]).
typedef SheetSender = Future<ImportResult> Function(
    Map<String, String> accounts,
    {required bool dryRun, Map<int, String> answers});

/// The choice for an agent name nobody should be charged for yet.
const kAllocateLater = 'No account — allocate later';

/// Shows the check of [file]. `done` is what was stored, null when the
/// window was closed without; `tried`: an import was sent, so the list
/// behind may have changed even then.
Future<({ImportResult? done, bool tried})> showPostingCheck(
  BuildContext context, {
  required String file,
  required ImportResult result,
  required PostingBoard board,
  required List<PostingField> columns,
  required SheetSender send,
}) async {
  var tried = false;
  final done = await showDialog<ImportResult>(
      context: context,
      builder: (_) => PostingCheckWindow(
          file: file,
          result: result,
          board: board,
          columns: columns,
          send: (accounts, {required dryRun, answers = const {}}) {
            tried = tried || !dryRun;
            return send(accounts, dryRun: dryRun, answers: answers);
          }));
  return (done: done, tried: tried);
}

/// Why the server took nothing of [file], in its own words: a sheet
/// without a column it needs, or the CEO's sheet in the basic door. It
/// stays until it is read. [template] downloads the right sheet.
Future<void> showSheetRefused(BuildContext context,
        {required String file, required String why, VoidCallback? template}) =>
    showDialog<void>(
        context: context,
        builder: (context) {
          // As wide as the window on a phone, one under the other.
          Widget button(Widget b) => MediaQuery.sizeOf(context).width < 700
              ? SizedBox(width: double.infinity, height: 44, child: b)
              : b;
          return AlertDialog(
              key: const ValueKey('posting-sheet-refused'),
              insetPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              title: Row(children: [
                Icon(Icons.block, size: 22, color: cc.error),
                const SizedBox(width: 10),
                const Expanded(child: Text('This file was not imported')),
              ]),
              content: SizedBox(
                width: 480,
                child: SingleChildScrollView(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(file,
                            style: AppType.bodySmall(color: cc.textSecondary)
                                .copyWith(fontWeight: FontWeight.w600)),
                        const SizedBox(height: AppSpace.smd),
                        Text(why,
                            key: const ValueKey('posting-sheet-refused-why'),
                            style: AppType.body(color: cc.textPrimary)),
                        const SizedBox(height: AppSpace.smd),
                        Text('Nothing was saved.',
                            style: AppType.bodySmall(color: cc.textSecondary)),
                      ]),
                ),
              ),
              actionsOverflowButtonSpacing: AppSpace.sm,
              actions: [
                if (template != null)
                  button(OutlinedButton.icon(
                      key: const ValueKey('posting-sheet-refused-template'),
                      onPressed: () {
                        Navigator.pop(context);
                        template();
                      },
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: const Text('Download the template'))),
                button(FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'))),
              ],
            );
        });

/// The rows of [done] that were to fill in a booking and did not, with why.
/// Nobody finds that by himself, so it stays until it is read.
Future<void> showNotFilled(BuildContext context, ImportResult done) {
  String name(int line) => '${done.rows.where((r) => r.line == line)
      .firstOrNull?.fields['name'] ?? ''}'.trim();
  return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
            key: const ValueKey('posting-not-filled'),
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            title: Row(children: [
              Icon(Icons.warning_amber_rounded, size: 22, color: cc.warning),
              const SizedBox(width: 10),
              const Expanded(child: Text('Not filled in')),
            ]),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final l in done.left)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                              'Row ${l.line}'
                              '${name(l.line).isEmpty ? '' : ', '}'
                              '${name(l.line)}: ${l.why}',
                              style: AppType.body(color: cc.textPrimary)),
                        ),
                    ]),
              ),
            ),
            actions: [
              FilledButton(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size(44, 44)),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close')),
            ],
          ));
}

/// How the check window says a value: a date in words, a count with what
/// it counts ("4 passengers"), and nothing for a count left blank.
String checkWords(PostingField f, Map<String, dynamic> fields) {
  final v = '${fields[f.key] ?? ''}'.trim();
  if (f.type == 'date') {
    final day = ymdDate(v);
    return day == null ? v : dayOf(day);
  }
  if (f.type == 'int') {
    final n = int.tryParse(v) ?? 0;
    if (n == 0) return '';
    final what = f.label.toLowerCase();
    return '$n ${n == 1 && what.endsWith('s') ? what.substring(0, what.length - 1) : what}';
  }
  return v;
}

/// The two dates of a hotel stay: "10 Jan 2027 › 14 Jan 2027", or the one
/// that is there, with its name; '' for a row that is no stay.
String stayWords(Map<String, dynamic> fields) {
  String of(String key) {
    final v = '${fields[key] ?? ''}'.trim(), day = ymdDate(v);
    return day == null ? v : dayOf(day);
  }

  final from = of('checkIn'), to = of('checkOut');
  return from.isEmpty && to.isEmpty
      ? ''
      : to.isEmpty
          ? 'check-in $from, no check-out'
          : from.isEmpty
              ? 'no check-in, check-out $to'
              : '$from › $to';
}

class PostingCheckWindow extends StatefulWidget {
  const PostingCheckWindow(
      {super.key,
      required this.file,
      required this.result,
      required this.board,
      required this.columns,
      required this.send});
  final String file;

  /// The first check: what the server found by itself.
  final ImportResult result;

  /// The accounts to choose from.
  final PostingBoard board;

  /// What each row shows, when the check does not say.
  final List<PostingField> columns;
  final SheetSender send;

  @override
  State<PostingCheckWindow> createState() => _PostingCheckWindowState();
}

class _PostingCheckWindowState extends State<PostingCheckWindow> {
  late ImportResult _result = widget.result;

  /// The account chosen here for an agent name of the sheet, '' for none.
  /// What the server found by itself is no choice: sent back, it would be
  /// remembered as somebody's.
  final _chosen = <String, String>{};

  /// The name the server is asked about again, '' for none.
  String _asking = '';
  bool _saving = false;
  String _error = '';

  /// What was said here of the lines that may be a booking which is there.
  final _answers = <int, String>{};

  /// The sheet is being checked with those answers; [_more]: one was given
  /// meanwhile and goes with the next check.
  bool _checking = false, _more = false;

  /// The list, and its rows by their line, to know where one stands.
  final _scroll = ScrollController();
  final _rowKeys = <int, GlobalKey>{};
  bool _held = false;

  /// A sheet can name more agents than fit; these are open to see.
  bool _allNames = false;
  static const _fewNames = 8;

  bool get _busy => _saving || _asking.isNotEmpty || _checking;

  late final _known = {
    for (final a in [...widget.board.agents, ...widget.board.customers])
      a.id: a,
  };
  late final _options = [
    for (final a in widget.board.agents)
      PickOption(a.id, a.name, subtitle: a.code, tag: 'Travel agent'),
    for (final a in widget.board.customers)
      PickOption(a.id, a.name, subtitle: a.code, tag: 'Customer'),
  ];

  /// What the server found for each name before anybody chose.
  late final _found = {for (final a in widget.result.accounts) a.key: a};

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  double? _topOf(int? line) {
    final box = _rowKeys[line]?.currentContext?.findRenderObject();
    return box is RenderBox ? box.localToGlobal(Offset.zero).dy : null;
  }

  /// Does [change] and leaves row [line] where it stood. The last answers
  /// take away what is said above the list, and the next press would go to
  /// another row than the one that was looked at.
  void _keeping(int? line, VoidCallback change) {
    final before = _topOf(line);
    setState(change);
    // Two changes before the next picture are put right once.
    if (before == null || _held) return;
    _held = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _held = false;
      final now = _topOf(line);
      if (now == null || !_scroll.hasClients) return;
      final at = _scroll.position;
      final to = (at.pixels + now - before)
          .clamp(at.minScrollExtent, at.maxScrollExtent);
      if (to != at.pixels) _scroll.jumpTo(to);
    });
  }

  /// [a] with what was chosen for it here. A choice that was taken back
  /// leaves what the server found, also when it was asked again meanwhile.
  SheetAccount _now(SheetAccount a) {
    final id = _chosen[a.key];
    if (id == null) return _found[a.key] ?? a;
    final to = _known[id];
    return SheetAccount(
        sheet: a.sheet,
        key: a.key,
        rows: a.rows,
        agentId: id,
        agentName: to?.name ?? '',
        code: to?.code ?? '',
        how: id.isEmpty ? 'none' : 'chosen');
  }

  /// What the check says about the sheet, without the question which of
  /// two accounts a name means where it was answered here.
  Iterable<String> get _notes => _result.notes.where((n) => !_result.accounts
      .any((a) =>
          _chosen.containsKey(a.key) &&
          n.contains('accounts are called "${a.sheet}"')));

  Iterable<PreviewRow> _rowsOf(String key) => _result.rows.where((r) =>
      SheetAccount.keyOf('${r.fields['agent'] ?? ''}') == key);

  /// Chooses account [id] for the name [key], '' for none.
  Future<void> _choose(String key, String id) async {
    setState(() {
      _error = '';
      if (id.isNotEmpty && id == _found[key]?.agentId) {
        _chosen.remove(key);
      } else {
        _chosen[key] = id;
      }
    });
    // An account changes nothing in the check but the name behind its
    // rows, and those are here. Only when they cannot be told by the
    // name does the server have to say which they are.
    if (_rowsOf(key).isNotEmpty) return;
    setState(() => _asking = key);
    try {
      final again = await widget.send(Map.of(_chosen),
          dryRun: true, answers: Map.of(_answers));
      if (mounted) setState(() => _result = again);
    } on PostingFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _asking = '');
    }
  }

  /// What row [r] is: the id of a booking that is there, or a new one
  /// ([SheetTwin.isNew]); what was said here, else what the server has. ''
  /// while nobody said anything.
  String _saidOf(PreviewRow r) {
    final said = _answers[r.line] ?? r.like?.answer ?? '';
    return r.like?.of(said)?.id ?? said;
  }
  bool _asks(PreviewRow r) => r.like != null && _saidOf(r).isEmpty;

  /// Takes the [given] answers by the line of the sheet, '' takes one back,
  /// and has the sheet checked with them: only the server knows whether the
  /// row is a good one then.
  Future<void> _answer(Map<int, String> given) async {
    final row = given.length == 1 ? given.keys.first : null;
    _keeping(row, () {
      _error = '';
      _answers.addAll(given);
    });
    if (_checking) {
      _more = true;
      return;
    }
    _checking = true;
    try {
      do {
        _more = false;
        final sent = {
          for (final e in _answers.entries)
            if (e.value.isNotEmpty) e.key: e.value,
        };
        final again =
            await widget.send(Map.of(_chosen), dryRun: true, answers: sent);
        if (!mounted) return;
        _keeping(row, () => _took(sent, again));
      } while (_more);
    } on PostingFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  /// The check as it is with the answers [sent]. One that was not taken is
  /// a question again; its words say why.
  void _took(Map<int, String> sent, ImportResult again) {
    final silent = <int>[];
    for (final r in again.rows) {
      final said = sent[r.line];
      if (said == null || r.like?.answer != '' || _answers[r.line] != said) {
        continue;
      }
      _answers.remove(r.line);
      final was = _result.rows.where((x) => x.line == r.line).firstOrNull;
      if (was?.like?.words == r.like?.words) silent.add(r.line);
    }
    _result = again;
    if (silent.isNotEmpty) {
      _error = 'The answer for row ${silent.join(', ')} was not taken: '
          '${silent.length == 1 ? 'it is' : 'they are'} not imported.';
    }
  }

  static String _titleOf(SheetAccount a) => 'Account for "${a.sheet}"';

  Future<void> _change(SheetAccount a) async {
    final id = await showSearchPicker(context,
        options: _options,
        selected: a.agentId,
        title: _titleOf(a),
        noneLabel: kAllocateLater,
        icon: Icons.business_outlined);
    if (id != null && mounted) await _choose(a.key, id);
  }

  Future<void> _import() async {
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final done = await widget.send(Map.of(_chosen), dryRun: false, answers: {
        for (final e in _answers.entries)
          if (e.value.isNotEmpty) e.key: e.value,
      });
      if (mounted) Navigator.pop(context, done);
      return;
    } on PostingFailure catch (e) {
      _error = e.unanswered
          ? '${e.message} The rows may be stored all the same: press Import '
              'again, and what is stored already is skipped.'
          : e.message;
    } catch (e, trace) {
      // Nothing the server said. The window must not stay locked.
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: trace));
      _error = 'That did not work. Try again.';
    }
    if (mounted) setState(() => _saving = false);
  }

  static String _day(String at) {
    final d = DateTime.tryParse(at);
    if (d == null) return at;
    final words = dayOf(d);
    final year = ' ${DateTime.now().year}';
    return words.endsWith(year)
        ? words.substring(0, words.length - year.length)
        : words;
  }

  /// How the account was found, for the line under it. Only a name that
  /// was not known is sure to be remembered: a code or an account's own
  /// name is found first the next time too, and what the CEO chose is
  /// changed by the CEO alone.
  String _howWords(SheetAccount a) {
    final who = [
      if (a.by.isNotEmpty) 'chosen by ${a.by}',
      if (a.at.isNotEmpty) _day(a.at),
    ].join(', ');
    return switch (a.how) {
      'code' => '(found by its code)',
      'name' => '(the account has this name)',
      'chosen' => switch (_found[a.key]?.how) {
          'code' || 'name' => '(chosen now, for this sheet only)',
          'remembered' => '(chosen now, in place of the remembered one)',
          _ => '(chosen now; it will be remembered)',
        },
      _ when who.isNotEmpty => '(remembered: $who)',
      'remembered' => '(remembered from an earlier import)',
      'none' => 'Its rows wait under Not allocated.',
      _ => '',
    };
  }

  static String _rowsWord(num n) => '$n row${n == 1 ? '' : 's'}';

  Widget _name(SheetAccount a) {
    final rows = a.rows == 0 ? '' : ' · ${_rowsWord(a.rows)}';
    return Text.rich(
        TextSpan(children: [
          const TextSpan(text: 'Sheet says: '),
          TextSpan(
              text: a.sheet,
              style: TextStyle(
                  fontWeight: FontWeight.w700, color: cc.textPrimary)),
          TextSpan(text: rows),
        ]),
        style: AppType.bodySmall(color: cc.textSecondary));
  }

  /// The account a name means, or the box to choose it in.
  Widget _account(SheetAccount a) {
    if (a.unknown) {
      final theme = Theme.of(context);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 6),
        Theme(
          data: theme.copyWith(
              inputDecorationTheme: theme.inputDecorationTheme.copyWith(
                  errorMaxLines: 3,
                  errorStyle: AppType.bodySmall(color: cc.error)
                      .copyWith(fontWeight: FontWeight.w600))),
          child: SearchPickerField(
              key: ValueKey('posting-account-${a.key}'),
              label: 'Account',
              title: _titleOf(a),
              hint: 'Choose an account',
              icon: Icons.business_outlined,
              // Nothing is chosen yet, "No account" neither.
              value: '?',
              noneLabel: kAllocateLater,
              errorText: 'No account matches this name. Choose one; it will '
                  'be remembered.',
              options: _options,
              onChanged: _busy ? null : (id) => _choose(a.key, id)),
        ),
        TextButton(
            key: ValueKey('posting-account-later-${a.key}'),
            onPressed: _busy ? null : () => _choose(a.key, ''),
            style: TextButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                foregroundColor: cc.accentStrong),
            child: Text(kAllocateLater,
                style: TextStyle(
                    decoration: TextDecoration.underline,
                    decorationColor: cc.accentStrong))),
      ]);
    }
    final none = a.agentId.isEmpty;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Icon(none ? Icons.schedule : Icons.check_circle,
            size: 18, color: none ? cc.textSecondary : cc.success),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              none
                  ? kAllocateLater
                  : [a.agentName, a.code].where((s) => s.isNotEmpty).join(' · '),
              key: ValueKey('posting-account-is-${a.key}'),
              style: AppType.bodySmall(
                      color: none ? cc.textPrimary : cc.success)
                  .copyWith(fontWeight: FontWeight.w700)),
          Text(_howWords(a),
              key: ValueKey('posting-account-how-${a.key}'),
              style: AppType.bodySmall(color: cc.textSecondary)
                  .copyWith(fontSize: 13)),
        ]),
      ),
      if (_asking == a.key)
        const Padding(
          padding: EdgeInsets.all(12),
          child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2)),
        )
      else
        TextButton(
            key: ValueKey('posting-account-change-${a.key}'),
            onPressed: _busy ? null : () => _change(a),
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
            child: const Text('Change')),
    ]);
  }

  Widget _accountsCard(bool phone) {
    final all = _result.accounts;
    // Folded, the names without an account come first: they wait for
    // somebody.
    final folded = !_allNames && all.length > _fewNames;
    final waiting = widget.result.accounts
        .where((a) => a.unknown)
        .map((a) => a.key)
        .toSet();
    final shown = !folded
        ? all
        : [
            for (final a in all) if (waiting.contains(a.key)) a,
            for (final a in all) if (!waiting.contains(a.key)) a,
          ].take(math.max(_fewNames, waiting.length)).toList();
    return Container(
      key: const ValueKey('posting-check-accounts'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.lineStrong),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('ACCOUNTS ON THIS SHEET',
            style: AppType.eyebrow(color: cc.textTertiary)),
        for (final (i, a) in shown.indexed) ...[
          if (i > 0)
            Divider(height: 17, color: cc.line)
          else
            const SizedBox(height: 8),
          if (phone) ...[
            _name(a),
            const SizedBox(height: 2),
            _account(_now(a)),
          ] else
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  flex: 4,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 1, right: 12),
                    child: _name(a),
                  )),
              Icon(Icons.chevron_right, size: 20, color: cc.textTertiary),
              const SizedBox(width: 8),
              Expanded(flex: 6, child: _account(_now(a))),
            ]),
        ],
        if (folded)
          TextButton(
              key: const ValueKey('posting-check-all-names'),
              onPressed: () => setState(() => _allNames = true),
              style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
              child: Text('Show all ${all.length} names')),
      ]),
    );
  }

  Widget _amber(String words, {Key? key}) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.warning_amber_rounded, size: 18, color: cc.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(words,
                key: key,
                style: AppType.bodySmall(color: cc.warning)
                    .copyWith(fontWeight: FontWeight.w600)),
          ),
        ]),
      );

  /// "Row 4", with its sheet when the rows in question come from more
  /// than one.
  static String _rowName(SheetTwin t, SheetTwin all) {
    final files = {all.source, for (final o in all.others) o.source};
    return 'Row ${t.line}${files.length > 1 ? ' of ${t.source}' : ''}';
  }

  /// The question about a row that may be there already, and its buttons;
  /// once it is answered, what was said and a way back.
  List<Widget> _like(PreviewRow r, SheetTwin like, bool phone) {
    final said = _saidOf(r), all = [like, ...like.others];
    final one = all.length == 1;
    final locked = _saving || _asking.isNotEmpty;
    final style = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(0, phone ? 44 : 34)),
      padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 14)),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
    );
    Widget button(String answer, String label) => OutlinedButton(
        key: ValueKey('posting-like-$answer-${r.line}'),
        style: style,
        onPressed: locked ? null : () => _answer({r.line: answer}),
        child: Text(label));
    Text words(String text, Color color, {bool bold = true}) => Text(text,
        style: AppType.bodySmall(color: color)
            .copyWith(fontWeight: bold ? FontWeight.w600 : null));
    if (said.isNotEmpty) {
      final same = like.of(said);
      // What the server says of it, once it was checked with the answer.
      final heard = r.fills != null && r.fills?.id == same?.id;
      return [
        Row(children: [
          Flexible(
            child: words(
                same == null
                    ? 'A new one.'
                    : heard && r.already.isNotEmpty
                        ? r.already
                        : 'The same as row ${same.line} of ${same.source}.',
                same == null ? cc.textSecondary : cc.success),
          ),
          TextButton(
              key: ValueKey('posting-like-change-${r.line}'),
              style: style,
              onPressed: locked ? null : () => _answer({r.line: ''}),
              child: const Text('Change')),
        ]),
      ];
    }
    return [
      words(like.words, cc.warning),
      for (final t in all)
        if (t.adds.isNotEmpty)
          words(
              '${one ? 'It' : _rowName(t, like)} would get: ${[
                for (final a in t.adds) '${a.label} ${a.value}',
              ].join(', ')}.',
              cc.textSecondary,
              bold: false),
      const SizedBox(height: 4),
      Wrap(spacing: AppSpace.sm, runSpacing: 6, children: [
        for (final t in all)
          button(
              t.id,
              !one
                  ? _rowName(t, like)
                  : t.adds.isEmpty
                      ? 'The same one'
                      : 'Fill it in'),
        button(SheetTwin.isNew, 'A new one'),
      ]),
      const SizedBox(height: 4),
    ];
  }

  /// The account behind a row, with its colour; '' when its sheet names
  /// none, and for a row that is stored already and stays as it is. A row
  /// with a problem is stored on nobody's account, so it says it in grey.
  (String, Color) _accountOf(PreviewRow r) {
    if (r.already.isNotEmpty) return ('', cc.textSecondary);
    final key = SheetAccount.keyOf('${r.fields['agent'] ?? ''}');
    final found = _result.accounts.where((a) => a.key == key).firstOrNull;
    final a = found == null ? null : _now(found);
    Color ink(Color c) => r.errors.isEmpty ? c : cc.textSecondary;
    if (a == null || a.agentId.isNotEmpty) {
      return (a?.agentName ?? r.agentName, ink(cc.success));
    }
    return a.unknown
        ? ('${a.sheet}: no account yet', ink(cc.warning))
        : ('${a.sheet}: allocate later', cc.textSecondary);
  }

  Widget _row(PreviewRow r, bool phone) {
    final columns = _result.columns.isEmpty ? widget.columns : _result.columns;
    final stay = stayWords(r.fields), nights = stayNights(r.fields);
    final name = '${r.fields['name'] ?? ''}'.trim();
    // The dates of a stay stand together, with what they come to.
    final facts = [
      for (final f in columns)
        if (!const ['name', 'agent', 'salePkr', 'checkIn', 'checkOut']
                .contains(f.key) &&
            !(f.key == 'nights' && r.fields.containsKey('checkIn')))
          checkWords(f, r.fields),
    ].where((s) => s.isNotEmpty).toList();
    final (account, accountColor) = _accountOf(r);
    final like = r.like, asks = _asks(r);
    final bad = r.errors.isNotEmpty,
        old = r.already.isNotEmpty &&
            !asks &&
            _saidOf(r) != SheetTwin.isNew;
    final ink = bad && !old ? cc.error : old ? cc.textSecondary : cc.textPrimary;
    const bold = TextStyle(fontWeight: FontWeight.w700);
    final text = AppType.bodySmall(color: ink);
    final accountSpan = TextSpan(
        text: '› $account',
        style: TextStyle(color: accountColor, fontWeight: FontWeight.w600));
    final stayed = [
      TextSpan(text: stay),
      if (nights != null) ...[
        const TextSpan(text: ' · '),
        TextSpan(text: nightsWords(nights), style: bold),
      ],
    ];
    Widget says(String words, Color color) => Text(words,
        style: AppType.bodySmall(color: color)
            .copyWith(fontWeight: FontWeight.w600));
    return Container(
      key: ValueKey('posting-check-row-${r.line}'),
      padding: EdgeInsets.symmetric(vertical: phone ? 10 : 7),
      decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: cc.line, width: 0.8))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
              asks
                  ? Icons.help_outline
                  : old
                      ? Icons.remove_circle_outline
                      : bad
                          ? Icons.error_outline
                          : Icons.check_circle_outline,
              size: 17,
              color: asks
                  ? cc.warning
                  : old
                      ? cc.textTertiary
                      : bad
                          ? cc.error
                          : cc.success),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (phone) ...[
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                        child: Text(name.isEmpty ? 'No name' : name,
                            style: text.merge(bold))),
                    const SizedBox(width: 8),
                    Text('Row ${r.line}',
                        style: AppType.bodySmall(color: cc.textTertiary)
                            .copyWith(fontSize: 12.5)),
                  ]),
                  if (facts.isNotEmpty) Text(facts.join(' · '), style: text),
                  if (stay.isNotEmpty)
                    Text.rich(TextSpan(children: stayed), style: text),
                  if (account.isNotEmpty) Text.rich(accountSpan, style: text),
                ] else
                  Text.rich(
                      TextSpan(children: [
                        TextSpan(
                            text: 'Row ${r.line}: ',
                            style: TextStyle(color: cc.textSecondary)),
                        TextSpan(text: name.isEmpty ? 'No name' : name,
                            style: const TextStyle(
                                fontWeight: FontWeight.w600)),
                        for (final f in facts) TextSpan(text: ' · $f'),
                        if (stay.isNotEmpty) ...[
                          const TextSpan(text: ' · '),
                          ...stayed,
                        ],
                        if (account.isNotEmpty) ...[
                          const TextSpan(text: ' '),
                          accountSpan,
                        ],
                      ]),
                      style: text),
                if (like != null)
                  ..._like(r, like, phone)
                else if (old)
                  says(r.already, cc.textSecondary),
                if (bad && !old) says(r.errors.join(' '), cc.error),
                for (final n in r.notes) says(n, cc.warning),
              ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // As the other windows of this screen: the whole of a phone.
    final phone = size.width < 700;
    final r = _result, going = r.valid + r.invalid;
    // Rows that may be a booking which is there: what is still open, and
    // those of which one press can say that they are.
    final open = r.rows.where(_asks).toList();
    final fills = {
      for (final x in open)
        if (x.like!.others.isEmpty && x.like!.adds.isNotEmpty)
          x.line: x.like!.id,
    };
    final side = phone ? 16.0 : 24.0;
    final title = Text('Check ${widget.file}',
        key: const ValueKey('posting-check-title'),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: AppType.h3(color: cc.textPrimary));
    final top = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: AppSpace.smd),
      if (r.accounts.isNotEmpty) ...[
        _accountsCard(phone),
        const SizedBox(height: AppSpace.md),
      ],
      Text(
          '${_rowsWord(r.total)}: ${r.valid} valid, ${r.invalid} with '
          'problems, ${r.duplicates - r.asked - r.filled} already '
          'imported${r.filled == 0 ? '' : ', ${r.filled} to fill in'}'
          '${r.asked == 0 ? '' : ', ${r.asked} to be answered'}.',
          key: const ValueKey('posting-preview-count'),
          style: AppType.body(color: cc.textPrimary)
              .copyWith(fontWeight: FontWeight.w600)),
      const SizedBox(height: 2),
      Text(
          'Rows with problems are imported as Failed so they can be '
          'corrected; rows already imported are skipped.',
          style: AppType.bodySmall(color: cc.textSecondary)),
      if (open.isNotEmpty) ...[
        _amber(
            '${_rowsWord(open.length)} may be '
            '${open.length == 1 ? 'a booking that is' : 'bookings that are'} '
            'there already. Say below what '
            '${open.length == 1 ? 'it is' : 'each of them is'}; without an '
            'answer ${open.length == 1 ? 'it is' : 'they are'} not imported.',
            key: const ValueKey('posting-check-asked')),
        if (fills.length > 1)
          TextButton(
              key: const ValueKey('posting-like-fill-all'),
              onPressed: _busy ? null : () => _answer(fills),
              style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
              child: Text('Fill in all ${fills.length}')),
      ],
      if (r.unread.isNotEmpty)
        _amber('Columns not read: ${r.unread.join(', ')}',
            key: const ValueKey('posting-check-unread')),
      for (final (i, n) in _notes.indexed)
        _amber(n, key: ValueKey('posting-check-note-$i')),
      const SizedBox(height: AppSpace.smd),
      Divider(height: 1, color: cc.line),
    ]);
    final import = FilledButton(
        key: const ValueKey('posting-preview-import'),
        autofocus: true,
        style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
        onPressed: going + r.filled + r.same == 0 || _busy ? null : _import,
        child: Text(_saving
            ? 'Importing…'
            : going > 0 || r.filled + r.same == 0
                ? 'Import ${_rowsWord(going)}'
                    '${r.filled == 0 ? '' : ', fill in ${r.filled}'}'
                : r.filled > 0
                    ? 'Fill in ${_rowsWord(r.filled)}'
                    // Nothing to store but what was said, or the next
                    // sheet asks the same again.
                    : 'Keep the answer${r.same == 1 ? '' : 's'}'));
    // A short sheet is as high as it is; a long one scrolls in the window
    // and is drawn as it is scrolled to.
    final short = r.rows.length <= 40;
    return PopScope(
      canPop: !_saving,
      child: Dialog(
        key: const ValueKey('posting-check-window'),
        insetPadding: phone ? EdgeInsets.zero : const EdgeInsets.all(24),
        shape: phone ? const RoundedRectangleBorder() : null,
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: phone
              ? BoxConstraints.tight(size)
              : BoxConstraints(
                  maxWidth: math.min(size.width, 920),
                  maxHeight: math.min(size.height, 780)),
          child: SafeArea(
            child: Column(
                mainAxisSize: phone ? MainAxisSize.max : MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: phone
                        ? const EdgeInsets.fromLTRB(4, 4, 16, 4)
                        : const EdgeInsets.fromLTRB(24, 16, 12, 12),
                    child: Row(children: [
                      if (phone)
                        IconButton(
                            tooltip: 'Back',
                            onPressed:
                                _saving ? null : () => Navigator.pop(context),
                            icon: const Icon(Icons.arrow_back)),
                      if (phone) const SizedBox(width: 4),
                      Expanded(child: title),
                      if (!phone)
                        IconButton(
                            tooltip: 'Close',
                            onPressed:
                                _saving ? null : () => Navigator.pop(context),
                            icon: const Icon(Icons.close)),
                    ]),
                  ),
                  Divider(height: 1, color: cc.line),
                  Flexible(
                    fit: phone || !short ? FlexFit.tight : FlexFit.loose,
                    child: CustomScrollView(
                        key: const ValueKey('posting-check-list'),
                        controller: _scroll,
                        shrinkWrap: short && !phone,
                        slivers: [
                          SliverPadding(
                            padding: EdgeInsets.symmetric(horizontal: side),
                            sliver: SliverToBoxAdapter(child: top),
                          ),
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(side, 0, side, 12),
                            sliver: SliverList.builder(
                                itemCount: r.rows.length,
                                itemBuilder: (context, i) => KeyedSubtree(
                                    key: _rowKeys.putIfAbsent(
                                        r.rows[i].line, GlobalKey.new),
                                    child: _row(r.rows[i], phone))),
                          ),
                        ]),
                  ),
                  Divider(height: 1, color: cc.lineStrong),
                  if (_error.isNotEmpty)
                    Padding(
                      padding: EdgeInsets.fromLTRB(side, 10, side, 0),
                      child: Text(_error,
                          key: const ValueKey('posting-check-error'),
                          style: AppType.bodySmall(color: cc.error)
                              .copyWith(fontWeight: FontWeight.w600)),
                    ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: side, vertical: 12),
                    child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                              style: TextButton.styleFrom(
                                  minimumSize: const Size(88, 44)),
                              onPressed: _saving
                                  ? null
                                  : () => Navigator.pop(context),
                              child: const Text('Cancel')),
                          const SizedBox(width: 12),
                          phone ? Expanded(child: import) : import,
                        ]),
                  ),
                ]),
          ),
        ),
      ),
    );
  }
}
