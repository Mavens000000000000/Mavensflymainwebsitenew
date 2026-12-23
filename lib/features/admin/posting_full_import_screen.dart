/// The CEO's Full detail import (owner, 22 Dec): one Excel file with a tab
/// for every service and every working in it. The file is checked first,
/// which writes nothing; the agent and the vendor accounts are the only
/// thing chosen by hand; one press stores the rows, raises the invoices
/// and enters the vendor bills.
///
/// With a clean file whose names are known that is two presses after the
/// file is chosen: "Import and post", then "Yes". No profit is printed on
/// any of it, not on the page and not in the download: pictures of this
/// page may travel.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/app_messenger.dart';
import '../../core/utils/export/file_ready_sheet.dart' show savesThroughSheet;
import '../../core/utils/export/xlsx.dart';
import '../../core/utils/format.dart';
import '../../data/fx_api.dart'
    show FxCurrency, fxCurrenciesProvider, fxRateText;
import '../../data/posting_full_import.dart';
import '../../data/service_posting.dart';
import 'traveller_lists.dart' show travellerFilePickerProvider;
import 'widgets/admin_ui.dart' show dayOf;
import 'widgets/console_components.dart';
import 'widgets/search_picker.dart';

/// The list to open once the page is closed.
typedef FullImportOpen = ({String service, String view});

/// Opens the import over the Posting Center. [onStored] is told when rows
/// were stored or posted, also when that is answered after the page was
/// left. Gives back the list the CEO asked to see, or null.
Future<FullImportOpen?> showPostingFullImport(BuildContext context,
        {required PostingBoard board, required VoidCallback onStored}) =>
    showDialog<FullImportOpen>(
      context: context,
      // Nothing beside a whole page to tap on, and Escape must not throw
      // away the accounts just chosen.
      barrierDismissible: false,
      builder: (_) => Dialog.fullscreen(
          child: PostingFullImportScreen(board: board, onStored: onStored)),
    );

class PostingFullImportScreen extends ConsumerStatefulWidget {
  const PostingFullImportScreen(
      {super.key, required this.board, required this.onStored});

  /// The Posting Center's own answer: the accounts to choose from.
  final PostingBoard board;
  final VoidCallback onStored;

  @override
  ConsumerState<PostingFullImportScreen> createState() => _State();
}

/// What the page is busy with.
enum _Busy { no, reading, checking, storing, posting }

class _State extends ConsumerState<PostingFullImportScreen> {
  FullImportFile? _file;
  FullImportChoices _choices = const FullImportChoices();
  FullImportCheck? _check;
  FullImportDone? _done;
  _Busy _busy = _Busy.no;

  /// What went wrong last, '' for nothing, and what to do about it.
  String _problem = '';

  /// The page shows an older state than what was chosen since: nothing
  /// can be posted from it until it is checked again.
  bool _stale = false;

  /// The check the CEO had in front of him when the server said that
  /// something changed since.
  FullImportCheck? _before;

  /// A press that writes was not answered: it may have been done.
  bool _unanswered = false;

  // How often a check was asked for: only the last answer counts.
  int _asked = 0;
  Timer? _typing;

  /// What was said, since the last check, of a row that may be a booking
  /// which is there already: it shows at once, by its tab and its line.
  final _said = <(String, int), String>{};

  /// Every row that was asked about. They stand first and stay there once
  /// they are answered.
  final _questions = <(String, int)>{};

  /// What was asked about each row last. The server does not repeat it when
  /// the answer makes the row one that is in the file twice.
  final _twins = <(String, int), SheetTwin>{};

  /// Of which bookings a row was said to be none, and the rows for which one
  /// more came in after that: nobody has said it of that one.
  final _noneOf = <(String, int), Set<String>>{};
  final _oneMore = <(String, int)>{};

  /// The tab of the last answer, until something else is chosen, and what
  /// stands above the rows of each tab ('' is the top of the page).
  String? _kept;
  final _above = <String, GlobalKey>{};
  bool _held = false;

  /// Every reason box shown so far, and what is typed in it: it stays
  /// while the server's list changes under it.
  final _reasons = <String, FullImportReason>{};
  final _reasonText = <String, TextEditingController>{};

  /// Tabs opened or folded by hand, and those that show every row.
  final _open = <String, bool>{};
  final _whole = <String>{};
  final _tuning = <String>{};
  bool _leftWhole = false, _allNames = false, _allTotals = false;

  final _scroll = ScrollController();
  final _currencyAsk = <String, GlobalKey>{};

  late final List<PostingAgent> _agents = [
    ...widget.board.agents, ...widget.board.customers, //
  ];
  late final List<PostingAgent> _vendors = [...widget.board.vendors];
  late final Set<String> _customerIds = {
    for (final c in widget.board.customers) c.id,
  };

  // The pickers' lists, made once: there are thousands of accounts.
  List<PickOption>? _agentOptions, _vendorOptions;

  FullImportApi get _api => ref.read(fullImportApiProvider);

  @override
  void dispose() {
    _typing?.cancel();
    _scroll.dispose();
    for (final c in _reasonText.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ── What the CEO does ──────────────────────────────────────────────

  Future<void> _pick() async {
    final picked = await ref.read(travellerFilePickerProvider)();
    if (picked == null || !mounted) return;
    setState(() {
      _busy = _Busy.reading;
      _problem = '';
    });
    // Paint "Reading" before the file is unpacked on the same thread.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final FullImportFile file;
    try {
      file = FullImportFile.read(picked.name, picked.bytes);
    } on PostingFailure catch (e) {
      return setState(() {
        _busy = _Busy.no;
        _problem = e.message;
      });
    }
    setState(() {
      _file = file;
      // A name means the same account in the next file. How a tab is
      // read does not carry over: its currency must be asked again.
      _choices = FullImportChoices(
          agents: _choices.agents, vendors: _choices.vendors);
      _check = _done = _before = null;
      _unanswered = _stale = false;
      _leftWhole = _allNames = _allTotals = false;
      _reasons.clear();
      for (final c in _reasonText.values) {
        c.clear();
      }
      _open.clear();
      _whole.clear();
      _tuning.clear();
      _said.clear();
      _questions.clear();
      _twins.clear();
      _noneOf.clear();
      _oneMore.clear();
      _kept = null;
    });
    await _recheck();
  }

  /// Asks the server how the file stands with what is chosen now; true
  /// when this answer is the one on the page. [problem] stays there with it.
  Future<bool> _recheck({String problem = ''}) async {
    final file = _file;
    if (file == null) return false;
    _typing?.cancel();
    final ask = ++_asked;
    bool late() => !mounted || ask != _asked;
    setState(() {
      _busy = _Busy.checking;
      _stale = true;
      _problem = problem;
      _unanswered = false;
    });
    try {
      final c = await _api.check(file, _choices);
      if (late()) return false;
      if (_takeBack(c)) return await _recheck(problem: problem);
      _keeping(_kept, () {
        _busy = _Busy.no;
        _show(c);
      });
      return true;
    } on PostingFailure catch (e) {
      if (late()) return false;
      _keeping(_kept, () {
        _busy = _Busy.no;
        _problem = e.message;
      });
      return false;
    }
  }

  void _show(FullImportCheck c) {
    _check = c;
    _stale = false;
    for (final r in c.reasons) {
      _reasons[r.key] = r;
      final box =
          _reasonText.putIfAbsent(r.key, () => TextEditingController());
      if (box.text.isEmpty && r.reason.isNotEmpty) box.text = r.reason;
    }
    _said.clear();
    for (final s in c.sheets) {
      for (final r in s.rows) {
        final at = (s.tab, r.line);
        if (r.like case final like?) _twins[at] = like;
        if (r.asks) _questions.add(at);
      }
    }
  }

  /// Takes back every "It is a new one" that was said before one more booking
  /// came in which the row may be, for the row to be asked about again. True
  /// when there was one: [c] still has the answer in it.
  bool _takeBack(FullImportCheck c) {
    var next = _choices;
    for (final s in c.sheets) {
      for (final r in s.rows) {
        final at = (s.tab, r.line), named = _noneOf[at];
        if (named == null || r.like == null) continue;
        if (r.like!.all.every((t) => named.contains(t.id))) continue;
        next = next.answered(s.tab, r.line, '');
        _noneOf.remove(at);
        _oneMore.add(at);
      }
    }
    if (identical(next, _choices)) return false;
    _choices = next;
    return true;
  }

  void _choose(FullImportChoices next, {String? keep}) {
    _choices = next;
    _before = null;
    _kept = keep;
    _recheck();
  }

  /// What row [line] of [tab] is ([SheetTwin.answer]); '' takes back what was
  /// said. [hidden]: how much of the row is above what is seen of the page.
  void _answer(String tab, int line, String answer, double hidden) {
    final at = (tab, line);
    _oneMore.remove(at);
    if (_twins[at] case final like? when answer == SheetTwin.isNew) {
      _noneOf[at] = {for (final t in like.all) t.id};
    } else {
      _noneOf.remove(at);
    }
    _keeping(tab, () => _said[at] = answer, up: hidden);
    _choose(_choices.answered(tab, line, answer), keep: tab);
  }

  /// Does [change] and leaves the rows of [tab] where they are. What stands
  /// above them comes and goes with an answer, and the next press would hit
  /// another row than the one that was looked at. The page goes [up] that
  /// much all the same: a row that was answered is short, and with its head
  /// out of sight it would be gone altogether.
  void _keeping(String? tab, VoidCallback change, {double up = 0}) {
    double height() {
      var sum = 0.0;
      for (final at in ['', ...?_check?.sheets.map((s) => s.tab)]) {
        final box = _above[at]?.currentContext?.findRenderObject();
        if (box is RenderBox && box.hasSize) sum += box.size.height;
        if (at == tab) break;
      }
      return sum;
    }

    if (tab == null) return setState(change);
    final before = height();
    setState(change);
    // Two changes before the next picture are put right once.
    if (_held) return;
    _held = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _held = false;
      if (!mounted || !_scroll.hasClients) return;
      final at = _scroll.position;
      final to = (at.pixels + height() - before - up)
          .clamp(at.minScrollExtent, at.maxScrollExtent);
      if (to != at.pixels) _scroll.jumpTo(to);
    });
  }

  /// A reason is typed: checked again once the typing rests.
  void _typeReason(String key, String text) {
    final said = text.trim();
    _choices = _choices.copyWith(roeReasons: {
      for (final e in _choices.roeReasons.entries)
        if (e.key != key) e.key: e.value,
      if (said.length >= 3) key: said,
    });
    _before = null;
    _kept = null;
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 900), _recheck);
    if (!_stale) setState(() => _stale = true);
  }

  /// The first tab whose rates may be riyals read as rupees. Nothing is
  /// stored or posted before that is said.
  FullImportSheet? get _askingCurrency =>
      _check?.sheets.where((s) => s.currencyAsk).firstOrNull;

  bool get _idle => _busy == _Busy.no && !_stale && _check != null;

  Future<void> _press({required bool post}) async {
    final check = _check, file = _file;
    if (!_idle || _askingCurrency != null || check == null || file == null) {
      return;
    }
    if (post) {
      final yes = await showDialog<bool>(
          context: context, builder: (_) => _PostQuestion(check: check));
      if (yes != true || !mounted) return;
    }
    setState(() {
      _busy = post ? _Busy.posting : _Busy.storing;
      _problem = '';
      _before = null;
      _kept = null;
    });
    try {
      final done =
          await _api.run(file, _choices, post: post, digest: check.digest);
      widget.onStored();
      if (!mounted) {
        // He left while it ran: the console still says how it ended.
        showRootSnack('Full detail import: ${_doneWords(done)}.',
            duration: const Duration(seconds: 8));
        return;
      }
      setState(() {
        _busy = _Busy.no;
        _done = done;
      });
      _toTop();
    } on FullImportChanged catch (e) {
      if (!mounted) {
        return showRootSnack('Full detail import: ${e.message} Nothing was '
            'posted.', error: true);
      }
      setState(() {
        _busy = _Busy.no;
        _before = check;
        _problem = e.message;
        _show(e.check);
      });
      _toTop();
      if (_takeBack(e.check)) await _recheck(problem: e.message);
    } on PostingFailure catch (e) {
      // What is on the page may be stored or posted by now.
      final later = e.unanswered || e is FullImportStopped;
      if (later) widget.onStored();
      if (!mounted) {
        return showRootSnack('Full detail import: ${e.message}', error: true);
      }
      setState(() {
        _busy = _Busy.no;
        _unanswered = e.unanswered;
        _stale = later;
        _problem = e.message;
      });
      _toTop();
    }
  }

  void _toTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _toQuestion(FullImportSheet s) {
    final at = _currencyAsk[s.tab]?.currentContext;
    if (at == null) return;
    Scrollable.ensureVisible(at, alignment: 0.2, duration: AppMotion.uiBase);
  }

  /// Something would be lost, or is still running.
  bool get _mustAsk =>
      _busy == _Busy.posting ||
      _busy == _Busy.storing ||
      (_done == null && _file != null && !_choices.isEmpty);

  Future<void> _leave() async {
    if (_mustAsk) {
      final running = _busy == _Busy.posting || _busy == _Busy.storing;
      final yes = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                key: const ValueKey('full-import-leave'),
                title: Text(running
                    ? 'It is still running'
                    : 'Leave without importing?'),
                content: Text(running
                    ? 'The server goes on when you leave. Its result shows at '
                        'the bottom of the console, and the invoices stand '
                        'under Posted.'
                    : 'Nothing was saved. The accounts chosen here are only '
                        'remembered once the file is imported.'),
                actions: [
                  TextButton(
                      key: const ValueKey('full-import-leave-yes'),
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Leave')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Stay')),
                ],
              ));
      if (yes != true || !mounted) return;
    }
    Navigator.pop(context);
  }

  // ── Accounts ───────────────────────────────────────────────────────

  List<PickOption> _options({required bool vendor}) => vendor
      ? _vendorOptions ??= [
          for (final v in _vendors)
            PickOption(v.id, v.name, subtitle: v.code, tag: 'Vendor'),
        ]
      : _agentOptions ??= [
          for (final a in _agents)
            PickOption(a.id, a.name,
                subtitle: a.code,
                tag: _customerIds.contains(a.id) ? 'Customer' : 'Travel agent'),
        ];

  /// The options with the account the server matched, which may be newer
  /// than this page's list.
  List<PickOption> _optionsWith(String id, String name, String code,
      {required bool vendor}) {
    final all = _options(vendor: vendor);
    return id.isEmpty || all.any((o) => o.id == id)
        ? all
        : [
            ...all,
            PickOption(id, name,
                subtitle: code, tag: vendor ? 'Vendor' : 'Travel agent'),
          ];
  }

  Future<void> _add(
      {required bool vendor,
      required String name,
      required ValueChanged<String> chosen}) async {
    final made = await showDialog<({PostingAgent party, bool customer})>(
        context: context,
        // A tap beside the window must not lose the account being made.
        barrierDismissible: false,
        builder: (_) => _AddAccount(
            vendor: vendor,
            name: name,
            save: ref.read(fullImportAddPartyProvider)));
    if (made == null || !mounted) return;
    final list = vendor ? _vendors : _agents;
    if (!list.any((x) => x.id == made.party.id)) {
      list.add(made.party);
      if (made.customer) _customerIds.add(made.party.id);
      vendor ? _vendorOptions = null : _agentOptions = null;
    }
    chosen(made.party.id);
  }

  void _setName(FullImportName n, String id, {required bool vendor}) =>
      _choose(vendor
          ? _choices.copyWith(vendors: {..._choices.vendors, n.key: id})
          : _choices.copyWith(agents: {..._choices.agents, n.key: id}));

  void _setTab(String tab, String id, {required bool vendor}) => _choose(vendor
      ? _choices.copyWith(tabVendor: {..._choices.tabVendor, tab: id})
      : _choices.copyWith(tabAgent: {..._choices.tabAgent, tab: id}));

  void _setHow(String tab, FullImportSettings how) =>
      _choose(_choices.copyWith(settings: {..._choices.settings, tab: how}));

  /// The names of the sheet with their pickers, then the tabs whose rows
  /// name nobody: those take one account for the whole tab.
  List<_NameRow> _names(FullImportCheck check, {required bool vendor}) {
    bool counts(FullImportRow r) => !const {
          FullImportStatus.posted, FullImportStatus.setAside,
          FullImportStatus.twice, //
        }.contains(r.status);
    int unnamed(FullImportSheet s) => s.rows
        .where((r) =>
            counts(r) &&
            (vendor
                ? r.vendorSheet.isEmpty && r.cost != null
                : r.agentSheet.isEmpty))
        .length;
    final chosen = vendor ? _choices.tabVendor : _choices.tabAgent;
    return [
      for (final n in vendor ? check.vendors : check.agents)
        _NameRow(
          key: ValueKey('full-import-${vendor ? 'vendor' : 'agent'}-${n.key}'),
          vendor: vendor,
          lead: 'Sheet says',
          rows: n.rows,
          name: n.sheet,
          value: n.id,
          how: n,
          options: _optionsWith(n.id, n.name, n.code, vendor: vendor),
          onChanged: (id) => _setName(n, id, vendor: vendor),
          onAdd: () => _add(
              vendor: vendor,
              name: n.sheet,
              chosen: (id) => _setName(n, id, vendor: vendor)),
        ),
      for (final s in check.sheets)
        if (unnamed(s) case final rows
            when rows > 0 || (chosen[s.tab] ?? '').isNotEmpty)
          _NameRow(
            key: ValueKey(
                'full-import-tab-${vendor ? 'vendor' : 'agent'}-${s.tab}'),
            vendor: vendor,
            lead: 'Without a name',
            rows: rows,
            name: '${s.tab} tab',
            value: chosen[s.tab] ?? '',
            how: null,
            options: _options(vendor: vendor),
            onChanged: (id) => _setTab(s.tab, id, vendor: vendor),
            onAdd: () => _add(
                vendor: vendor,
                name: '',
                chosen: (id) => _setTab(s.tab, id, vendor: vendor)),
          ),
    ];
  }

  // ── Files to keep ──────────────────────────────────────────────────

  Future<void> _save(String name, List<XlsxSheet> Function() sheets) async {
    try {
      await exportXlsxBook(name, sheets());
      if (!savesThroughSheet) {
        showRootSnack("Download started: $name. Your browser's downloads "
            'list shows when it is complete.');
      }
    } catch (_) {
      showRootSnack('Could not start the download of $name. Try again.',
          error: true);
    }
  }

  bool _fetching = false;

  Future<void> _template() async {
    setState(() {
      _fetching = true;
      _problem = '';
    });
    try {
      final tabs = await _api.template();
      if (!mounted) return;
      await _save('Full detail template.xlsx', () => templateSheets(tabs));
    } on PostingFailure catch (e) {
      if (mounted) setState(() => _problem = e.message);
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  // ── The page ───────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final phone = width < 700;
    final side = phone ? AppSpace.md : math.max(28.0, (width - 1440) / 2);
    final check = _check, done = _done, file = _file;
    final writing = _busy == _Busy.posting || _busy == _Busy.storing;
    final part = done != null
        ? (done.posted ? 'posted' : 'imported')
        : check != null
            ? 'check before posting'
            : '';
    return PopScope(
      canPop: !_mustAsk,
      onPopInvokedWithResult: (gone, _) {
        if (!gone) _leave();
      },
      child: Scaffold(
        key: const ValueKey('full-import-page-body'),
        backgroundColor: cc.paper,
        appBar: AppBar(
          key: const ValueKey('full-import-page'),
          titleSpacing: 0,
          leading: IconButton(
            key: const ValueKey('full-import-back'),
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back),
            onPressed: _leave,
          ),
          title: phone
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Full detail import',
                        style: _t(17, w: FontWeight.w600, h: 1.25)),
                    Text('All services${part.isEmpty ? '' : ' · $part'}',
                        style: _t(12.5, c: cc.textSecondary, h: 1.25)),
                  ],
                )
              : Text(
                  'Full detail import — all services'
                  '${part.isEmpty ? '' : ' · $part'}',
                  overflow: TextOverflow.ellipsis,
                  style: AppType.h3()),
          actions: [
            Icon(Icons.lock_outline, size: 17, color: cc.textSecondary),
            const SizedBox(width: 6),
            Text('CEO only', style: _t(13.5, c: cc.textSecondary)),
            SizedBox(width: phone ? AppSpace.md : 28),
          ],
        ),
        // Below the page, so that a message ("Download started") shows
        // above the two buttons and never on them.
        bottomNavigationBar: done == null && check != null
            ? _buttons(check, phone, side)
            : null,
        body: SafeArea(
          child: Stack(children: [
            Column(children: [
              SizedBox(
                height: 2,
                child: _busy == _Busy.checking && check != null
                    ? LinearProgressIndicator(
                        minHeight: 2, color: cc.accent, backgroundColor: cc.mist)
                    : null,
              ),
              Expanded(
                child: done != null
                    ? _resultPage(done, phone, side)
                    : check != null && file != null
                        ? _checkPage(check, file, phone, side)
                        : _startPage(phone, side),
              ),
            ]),
            if (writing) _running(check!),
          ]),
        ),
      ),
    );
  }

  /// The line that says what went wrong, with the way on.
  Widget _notice() {
    final before = _before, now = _check;
    final red = !(before != null);
    return _Box(
      key: const ValueKey('full-import-problem'),
      tone: red ? cc.error : cc.warning,
      icon: red ? Icons.error_outline : Icons.sync_problem_outlined,
      title: _unanswered
          ? 'No answer came. Some rows may have been posted.'
          : _problem,
      lines: [
        if (_unanswered)
          'Press Check again: a row that was posted is named with its '
              'invoice, and nothing is posted twice.',
        if (before != null && now != null) ...[
          'Nothing was posted.',
          'You saw ${_sumWords(before)}.',
          'Now it is ${_sumWords(now)}.',
        ],
      ],
      actions: [
        if (_file != null &&
            _busy == _Busy.no &&
            (_stale || _check == null))
          FilledButton.icon(
              key: const ValueKey('full-import-again'),
              onPressed: _recheck,
              style: _main,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Check again')),
      ],
    );
  }

  Widget _startPage(bool phone, double side) {
    if (_busy == _Busy.reading || _busy == _Busy.checking) {
      return Center(
        key: const ValueKey('full-import-checking'),
        child: Padding(
          padding: EdgeInsets.all(side),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(
                width: 30,
                height: 30,
                child: CircularProgressIndicator(strokeWidth: 3)),
            const SizedBox(height: AppSpace.md),
            Text(
                _busy == _Busy.reading
                    ? 'Reading the file…'
                    : 'Checking ${_file?.name ?? 'the file'}…',
                textAlign: TextAlign.center,
                style: _t(16, w: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('Nothing is saved. A big file takes up to a minute.',
                textAlign: TextAlign.center,
                style: _t(13.5, c: cc.textSecondary)),
          ]),
        ),
      );
    }
    Widget step(int n, IconData icon, String title, String text) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: cc.gold100,
                  borderRadius: BorderRadius.circular(AppRadius.xs)),
              child: Icon(icon, size: 20, color: cc.accentStrong),
            ),
            const SizedBox(width: AppSpace.smd),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$n. $title', style: _t(14.5, w: FontWeight.w600)),
                    Text(text, style: _t(13, c: cc.textSecondary)),
                  ]),
            ),
          ],
        );
    final steps = [
      step(1, Icons.table_view_outlined, 'Fill the sheet',
          'Booking, selling and cost working, a tab for each service'),
      step(2, Icons.manage_accounts_outlined, 'Choose the accounts',
          'The agent account and the vendor account'),
      step(3, Icons.point_of_sale_outlined, 'Import and post',
          'One press, after you have seen every total'),
    ];
    final choose = FilledButton.icon(
        key: const ValueKey('full-import-choose'),
        onPressed: _pick,
        style: _main,
        icon: const Icon(Icons.upload_file_outlined, size: 18),
        label: const Text('Choose the Excel file'));
    final template = OutlinedButton.icon(
        key: const ValueKey('full-import-template'),
        onPressed: _fetching ? null : _template,
        style: _lined,
        icon: const Icon(Icons.download_outlined, size: 18),
        label: Text(_fetching ? 'Preparing…' : 'Download the template'));
    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
          horizontal: side, vertical: phone ? AppSpace.md : AppSpace.xl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_problem.isNotEmpty) ...[
                  _notice(),
                  const SizedBox(height: AppSpace.md),
                ],
                _Card(
                  padding: EdgeInsets.all(phone ? AppSpace.md : 28),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('One Excel file, every service',
                            style: _t(phone ? 19 : 22,
                                w: FontWeight.w700, h: 1.3)),
                        const SizedBox(height: 6),
                        Text(
                            'Visa, Ticket, Hotel, Transport, Umrah & Hajj and '
                            'Tour stand on their own tabs of one file. The '
                            'console works out every sum and shows it to you '
                            'before anything is saved.',
                            style: _t(14.5, c: cc.textSecondary, h: 1.5)),
                        const SizedBox(height: 22),
                        if (phone)
                          for (final s in steps)
                            Padding(
                                padding:
                                    const EdgeInsets.only(bottom: AppSpace.md),
                                child: s)
                        else
                          Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final (i, s) in steps.indexed) ...[
                                  if (i > 0) const SizedBox(width: 20),
                                  Expanded(child: s),
                                ],
                              ]),
                        SizedBox(height: phone ? AppSpace.sm : 26),
                        if (phone) ...[
                          SizedBox(width: double.infinity, child: choose),
                          const SizedBox(height: AppSpace.sm),
                          SizedBox(width: double.infinity, child: template),
                        ] else
                          Wrap(
                              spacing: AppSpace.smd,
                              runSpacing: AppSpace.sm,
                              children: [choose, template]),
                        const SizedBox(height: AppSpace.smd),
                        Text(
                            'Excel Workbook (.xlsx). A CSV has no tabs, so it '
                            'cannot be used here.',
                            style: _t(13, c: cc.textTertiary)),
                      ]),
                ),
              ]),
        ),
      ),
    );
  }

  // ── The check ──────────────────────────────────────────────────────

  Widget _checkPage(
      FullImportCheck check, FullImportFile file, bool phone, double side) {
    final gap = SizedBox(height: phone ? AppSpace.smd : 14);
    final agents = _names(check, vendor: false);
    final vendors = _names(check, vendor: true);
    final accounts = _AccountsCard(
        phone: phone,
        agents: agents,
        vendors: vendors,
        whole: _allNames,
        onWhole: () => setState(() => _allNames = true));
    final totals = _TotalsCard(
        phone: phone,
        check: check,
        whole: _allTotals,
        onWhole: () => setState(() => _allTotals = true));
    final wide = MediaQuery.sizeOf(context).width >= 1080;
    final hasNames = agents.isNotEmpty || vendors.isNotEmpty;
    // A reason that belongs to no row on the page is still asked.
    final placed = {
      for (final s in check.sheets) ..._reasonsOf(s).map((r) => r.key),
    };
    final loose = [
      for (final r in _reasons.values)
        if (!placed.contains(r.key) &&
            check.reasons.any((x) => x.key == r.key))
          r,
    ];
    return CustomScrollView(
      key: const ValueKey('full-import-check'),
      controller: _scroll,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, phone ? 12 : 16, side, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
                key: _above.putIfAbsent('', GlobalKey.new),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_problem.isNotEmpty) ...[_notice(), gap],
                  _FileCard(
                      phone: phone,
                      file: file,
                      check: check,
                      onOther: _busy == _Busy.no ? _pick : null),
                  gap,
                  if (wide && hasNames)
                    // Two cards of one height, until one is unfolded.
                    if (_allNames || _allTotals)
                      Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: accounts),
                            const SizedBox(width: AppSpace.md),
                            Expanded(child: totals),
                          ])
                    else
                      IntrinsicHeight(
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: accounts),
                              const SizedBox(width: AppSpace.md),
                              Expanded(child: totals),
                            ]),
                      )
                  else ...[
                    if (hasNames) ...[accounts, gap],
                    totals,
                  ],
                  if (loose.isNotEmpty) ...[
                    gap,
                    for (final r in loose) _why(r),
                  ],
                ]),
          ),
        ),
        for (final s in check.sheets) ..._tabSlivers(check, file, s, phone, side),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpace.lg)),
      ],
    );
  }

  /// The changed exchange rates the rows of this tab use.
  Iterable<FullImportReason> _reasonsOf(FullImportSheet s) {
    final keys = {
      for (final r in s.rows)
        if (r.status != FullImportStatus.posted) ...[
          ?r.selling?.roeKey, ?r.cost?.roeKey, //
        ],
    };
    return _reasons.values.where((r) => keys.contains(r.key));
  }

  Widget _why(FullImportReason r) {
    final box = _reasonText[r.key]!;
    final given = box.text.trim().length >= 3;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm),
      child: _Box(
        key: ValueKey('full-import-why-${r.key}'),
        tone: given ? cc.success : cc.error,
        icon: given ? Icons.check_circle_outline : Icons.help_outline,
        title: 'Why this rate?',
        lines: [
          '${r.currency} ${r.roe} on ${_many(r.rows, 'row')}; today\'s Daily '
              'ROE is ${r.daily}.${given ? '' : ' These rows wait for the reason.'}',
        ],
        below: TextField(
          key: ValueKey('full-import-reason-${r.key}'),
          controller: box,
          maxLength: 200,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(
              counterText: '', hintText: 'For example: agreed with the agent'),
          onChanged: (t) => _typeReason(r.key, t),
          onSubmitted: (_) {
            if (_typing?.isActive ?? false) _recheck();
          },
        ),
      ),
    );
  }

  /// Which currencies can be said for a tab.
  List<String> _currencies() => {
        'SAR', 'USD', 'PKR',
        for (final c
            in ref.watch(fxCurrenciesProvider).value ?? const <FxCurrency>[])
          if (c.active) c.code,
      }.toList();

  List<Widget> _tabSlivers(FullImportCheck check, FullImportFile file,
      FullImportSheet s, bool phone, double side) {
    final how = _choices.of(s.tab);
    bool asked(FullImportRow r) => _questions.contains((s.tab, r.line));
    // What only he can say stands first, and is never folded away.
    int place(FullImportRow r) => asked(r) ? -1 : r.status.index;
    final rows = [...s.rows]..sort((a, b) {
        final by = place(a).compareTo(place(b));
        return by != 0 ? by : a.line.compareTo(b.line);
      });
    final questions = rows.where(asked).length;
    String mine(FullImportRow r) => _choices.answers[s.tab]?[r.line] ?? '';
    String said(FullImportRow r) =>
        _said[(s.tab, r.line)] ?? r.like?.answer ?? mine(r);
    final waiting =
        rows.where((r) => r.like != null && said(r).isEmpty).length;
    final reasons = _reasonsOf(s).toList();
    final counts = {
      for (final st in FullImportStatus.values)
        if (s.count(st) > 0) st: s.count(st),
    };
    // The first tab and every tab with something to look at stand open.
    final open = _open[s.tab] ??
        (s == check.sheets.first ||
            s.currencyAsk ||
            questions > 0 ||
            reasons.isNotEmpty ||
            counts.containsKey(FullImportStatus.error) ||
            counts.containsKey(FullImportStatus.held));
    const few = 8;
    final whole = _whole.contains(s.tab) || rows.length <= few + 2;
    final shown =
        !open ? 0 : (whole ? rows.length : math.max(few, questions));
    final tab = file.tab(s.tab);
    int number(FullImportRow r) => tab?.rowOf(r.line) ?? r.line;
    bool unseen(FullImportRow r) =>
        tab != null && tab.hiddenRows.contains(number(r));
    final rest = <FullImportStatus, int>{};
    var restNoted = 0;
    for (final r in rows.skip(shown)) {
      rest[r.status] = (rest[r.status] ?? 0) + 1;
      if (r.status == FullImportStatus.ready && (_noted(r) || unseen(r))) {
        restNoted++;
      }
    }
    final atTotal = rows
        .where((r) => r.notes.any((n) => n.startsWith(_atTotal)))
        .length;
    final filtered = rows.where(unseen).length;
    final amber = [
      if (atTotal > 0)
        '${_many(atTotal, 'row')} ${atTotal == 1 ? 'is' : 'are'} priced at '
            'the total on the sheet, not at the working.',
      if (filtered > 0)
        '${_many(filtered, 'row')} ${filtered == 1 ? 'is' : 'are'} hidden in '
            'the file, by a filter for example, and read all the same.',
    ];
    final notes = [
      for (final n in check.notes)
        if (n.tab == s.tab) n.text,
    ];
    Widget row(BuildContext context, int i) {
      final r = rows[i], at = (s.tab, r.line), id = '${s.tab}-${r.line}';
      final given = mine(r).isNotEmpty;
      final like = r.like ?? (given ? _twins[at] : null);
      return _RowView(
          key: ValueKey('full-import-row-$id'),
          phone: phone,
          row: r,
          number: number(r),
          unseen: unseen(r),
          about: fullImportAbout(s, r),
          twin: like == null
              ? null
              : _Twin(
                  id: id,
                  phone: phone,
                  like: like,
                  completes: r.completes,
                  said: said(r),
                  mine: given,
                  again: _oneMore.contains(at)
                      ? 'You said it is a new one. Another booking came in '
                          'since. Look again.'
                      : given && !_stale && r.asks
                          ? 'Your answer was not taken.'
                          : '',
                  onSay: (answer, hidden) =>
                      _answer(s.tab, r.line, answer, hidden)));
    }

    final head = _TabHead(
      sheet: s,
      phone: phone,
      open: open,
      counts: counts,
      how: how,
      tuning: _tuning.contains(s.tab),
      currency: _currencyWords(s, how),
      currencies: _currencies(),
      onOpen: () => setState(() => _open[s.tab] = !open),
      onTune: () => setState(() => _tuning.contains(s.tab)
          ? _tuning.remove(s.tab)
          : _tuning.add(s.tab)),
      onHow: (h) => _setHow(s.tab, h),
    );
    final asks = <Widget>[
      if (s.currencyAsk)
        _Box(
          key: _currencyAsk.putIfAbsent(s.tab, GlobalKey.new),
          tone: cc.error,
          icon: Icons.help_outline,
          title: 'Which currency are the ${s.tab} rates in?',
          lines: const [
            'These rates look like SAR or USD figures. Currency is blank, so '
                'they would post as rupees.',
          ],
          actions: [
            for (final c in _currencies())
              OutlinedButton(
                  key: ValueKey('full-import-currency-${s.tab}-$c'),
                  style: _lined,
                  onPressed: () => _setHow(s.tab, how.copyWith(currency: c)),
                  child: Text(c == 'PKR' ? 'PKR, they are rupees' : c)),
          ],
        ),
      for (final r in reasons) _why(r),
      if (waiting > 0)
        _Box(
          key: ValueKey('full-import-asked-${s.tab}'),
          tone: cc.warning,
          icon: Icons.help_outline,
          title: '${_many(waiting, 'row')} may be '
              '${waiting == 1 ? 'a booking that is' : 'bookings that are'} '
              'there already',
          lines: [
            waiting == 1
                ? 'Say below what it is. Without an answer it stays out, and '
                    'nothing else waits for it.'
                : 'Say below what each of them is. Without an answer they stay '
                    'out, and nothing else waits for them.',
          ],
        ),
      if (amber.isNotEmpty)
        _Notes(amber, loud: true, key: ValueKey('full-import-amber-${s.tab}')),
    ];
    final more = rest.isEmpty || !open
        ? null
        : _More(
            key: ValueKey('full-import-more-${s.tab}'),
            text: 'Show ${_many(rows.length - shown, 'more row')}: '
                '${[
              for (final st in FullImportStatus.values)
                if (rest[st] case final n?)
                  '$n ${st.counted}'
                      '${st == FullImportStatus.ready && restNoted > 0 ? ' ($restNoted with a note)' : ''}',
            ].join(', ')}',
            onTap: () => setState(() => _whole.add(s.tab)));
    final list = SliverList.builder(itemCount: shown, itemBuilder: row);
    if (phone) {
      return [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 22, side, 0),
          sliver: SliverMainAxisGroup(slivers: [
            SliverToBoxAdapter(
              child: Column(
                  key: _above.putIfAbsent(s.tab, GlobalKey.new),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    head,
                    for (final a in asks)
                      Padding(padding: const EdgeInsets.only(top: 8), child: a),
                    if (open) _Notes(notes),
                  ]),
            ),
            list,
            if (more != null) SliverToBoxAdapter(child: more),
          ]),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: EdgeInsets.fromLTRB(side, 14, side, 0),
        sliver: DecoratedSliver(
          decoration: _cardLook(),
          sliver: SliverPadding(
            // The card's own line stays in sight beside a coloured row.
            padding: const EdgeInsets.all(1),
            sliver: SliverMainAxisGroup(slivers: [
              SliverToBoxAdapter(
                child: Column(
                    key: _above.putIfAbsent(s.tab, GlobalKey.new),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      head,
                      for (final a in asks)
                        Padding(
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                            child: a),
                      if (open && notes.isNotEmpty)
                        Padding(
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                            child: _Notes(notes)),
                    ]),
              ),
              list,
              SliverToBoxAdapter(
                child: more == null
                    ? SizedBox(height: open ? AppSpace.sm : 0)
                    : DecoratedBox(
                        decoration: BoxDecoration(
                            border: Border(top: BorderSide(color: cc.line))),
                        child: more),
              ),
            ]),
          ),
        ),
      ),
    ];
  }

  /// "SAR (from the sheet)": what the rates of a tab are read in.
  (String, String) _currencyWords(FullImportSheet s, FullImportSettings how) {
    final used = {
      for (final r in s.rows)
        if (r.selling case final p? when p.currency.isNotEmpty) p.currency,
    };
    if (how.currency.isNotEmpty) return (how.currency, 'chosen here');
    if (s.currencyAsk) return ('not said', '');
    if (s.currency.isNotEmpty) return (s.currency, 'from the sheet');
    return used.isEmpty || (used.length == 1 && used.first == 'PKR')
        ? ('PKR', 'rupees')
        : (used.join(', '), 'from the sheet');
  }

  Widget _buttons(FullImportCheck check, bool phone, double side) {
    final asking = _askingCurrency;
    final waiting = _busy == _Busy.checking || (_stale && _problem.isEmpty);
    // The check was refused, or a press was not answered.
    final again = _stale && _busy == _Busy.no && _problem.isNotEmpty;
    // One that waits for an answer is not stored either.
    final storable = check.sheets.any((s) => s.rows.any((r) =>
        !r.asks &&
        (r.status == FullImportStatus.ready ||
            r.status == FullImportStatus.held ||
            r.status == FullImportStatus.noAccount)));
    final only = OutlinedButton.icon(
        key: const ValueKey('full-import-only'),
        onPressed: _idle && asking == null && storable
            ? () => _press(post: false)
            : null,
        style: _lined,
        icon: const Icon(Icons.download_outlined, size: 18),
        label: const Text('Import only'));
    final post = asking != null && !waiting
        ? FilledButton.icon(
            key: const ValueKey('full-import-to-question'),
            onPressed: () => _toQuestion(asking),
            style: _main,
            icon: const Icon(Icons.help_outline, size: 18),
            label: const Text('Choose the currency'))
        : FilledButton.icon(
            key: const ValueKey('full-import-post'),
            onPressed:
                _idle && check.rows > 0 ? () => _press(post: true) : null,
            style: _main,
            icon: waiting
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: cc.textSecondary))
                : const Icon(Icons.point_of_sale_outlined, size: 18),
            label: Text(waiting
                ? 'Checking…'
                : check.rows == 0
                    ? 'Nothing is ready to post'
                    : 'Import and post ${check.rows} ready'));
    final loud = asking != null || again;
    final say = Text(
        asking != null
            ? 'Say first which currency the ${asking.tab} rates are in.'
            : again
                ? 'Press Check again before you go on.'
                : 'Nothing is saved until you press. The press asks once more, '
                    'with the totals.',
        key: const ValueKey('full-import-say'),
        style: _t(13.5,
            c: loud ? cc.error : cc.textSecondary,
            w: loud ? FontWeight.w600 : FontWeight.w400));
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
          color: cc.surface,
          border: Border(top: BorderSide(color: cc.lineStrong))),
      child: SafeArea(
        top: false,
        minimum: EdgeInsets.symmetric(
            horizontal: side, vertical: phone ? 10 : AppSpace.smd),
        child: phone
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (loud) ...[say, const SizedBox(height: 8)],
                  only,
                  const SizedBox(height: 8),
                  post,
                ],
              )
            : Row(children: [
                Expanded(child: say),
                const SizedBox(width: AppSpace.smd),
                only,
                const SizedBox(width: AppSpace.smd),
                post,
              ]),
      ),
    );
  }

  /// While the server writes: nothing else can be pressed.
  Widget _running(FullImportCheck check) {
    final posting = _busy == _Busy.posting;
    return Positioned.fill(
      child: ColoredBox(
        color: cc.paper.withValues(alpha: .86),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.md),
            child: _Card(
              key: const ValueKey('full-import-running'),
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const SizedBox(
                    width: 32,
                    height: 32,
                    child: CircularProgressIndicator(strokeWidth: 3)),
                const SizedBox(height: AppSpace.md),
                Text(
                    posting
                        ? 'Posting ${_many(check.rows, 'row')}…'
                        : 'Storing the rows…',
                    style: _t(17, w: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                    posting
                        ? '${_many(check.invoices, 'invoice')}'
                            '${check.bills > 0 ? ' and ${_many(check.bills, 'vendor bill')}' : ''}. '
                            'Keep this page open; it can take a minute.'
                        : 'Nothing is posted. Keep this page open.',
                    textAlign: TextAlign.center,
                    style: _t(14, c: cc.textSecondary)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  // ── The result ─────────────────────────────────────────────────────

  Widget _resultPage(FullImportDone done, bool phone, double side) {
    final gap = SizedBox(height: phone ? AppSpace.smd : 14);
    final file = _file, check = _check;
    // Each service once, in the order it was posted, or stored.
    final services = <String, String>{
      for (final p in done.postings) p.service: p.label,
      if (!done.posted)
        for (final r in check?.read ??
            const <({String tab, String service, int rows})>[])
          r.service: kPostingServices[r.service] ?? r.tab,
    };
    final view = done.posted ? 'posted' : 'unposted';
    final again = [
      FilledButton.icon(
          key: const ValueKey('full-import-download'),
          onPressed: file == null || check == null
              ? null
              : () => _save(
                  'full-detail-import-${done.batch.isEmpty ? 'result' : done.batch}.xlsx',
                  () => resultSheets(file, check, done)),
          style: _main,
          icon: const Icon(Icons.download_outlined, size: 18),
          label: const Text('Download result (Excel)')),
      for (final s in services.entries)
        OutlinedButton.icon(
            key: ValueKey('full-import-open-${s.key}'),
            onPressed: () => Navigator.pop<FullImportOpen>(
                context, (service: s.key, view: view)),
            style: _lined,
            icon: const Icon(Icons.open_in_new, size: 17),
            label: Text(
                'Open ${kPostingServices[s.key] ?? (s.value.isEmpty ? s.key : s.value)}')),
      TextButton(
          key: const ValueKey('full-import-other'),
          onPressed: _pick,
          style: _tall,
          child: const Text('Import another file')),
    ];
    final good = done.failed.isEmpty;
    const few = 10;
    final left = _leftWhole || done.left.length <= few + 2
        ? done.left
        : done.left.take(few).toList();
    final asked = {
      for (final s in check?.sheets ?? const <FullImportSheet>[])
        for (final r in s.rows)
          if (r.asks) (s.tab, r.line),
    };
    final waiting =
        done.left.where((l) => asked.contains((l.tab, l.line))).length;
    return ListView(
      key: const ValueKey('full-import-result'),
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(side, phone ? 12 : 16, side, AppSpace.lg),
      children: [
        if (_problem.isNotEmpty) ...[_notice(), gap],
        _Card(
          padding: EdgeInsets.all(phone ? 14 : 20),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(good ? Icons.check_circle : Icons.error_outline,
                      size: 28, color: good ? cc.success : cc.warning),
                  const SizedBox(width: AppSpace.smd),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_doneWords(done),
                              key: const ValueKey('full-import-done'),
                              style: _t(phone ? 17 : 20,
                                  w: FontWeight.w700, h: 1.3)),
                          const SizedBox(height: 2),
                          Text(
                              [
                                ?file?.name,
                                if (done.batch.isNotEmpty)
                                  'Import ${done.batch}',
                                if (done.completed > 0)
                                  '${_many(done.completed, 'waiting row')} '
                                      'completed',
                              ].join(phone ? '\n' : ' · '),
                              style: _t(13.5, c: cc.textSecondary)),
                          if (!done.posted) ...[
                            const SizedBox(height: 6),
                            Text(
                                'Nothing was posted. The rows wait with their '
                                'prices in the Unposted entries of each '
                                'service.',
                                style: _t(14)),
                          ],
                        ]),
                  ),
                ]),
                const SizedBox(height: AppSpace.md),
                if (phone)
                  for (final (i, b) in again.indexed)
                    Padding(
                        padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                        child: SizedBox(width: double.infinity, child: b))
                else
                  Wrap(spacing: 10, runSpacing: 8, children: again),
              ]),
        ),
        for (final f in done.failed) ...[
          gap,
          _Box(
            key: ValueKey('full-import-failed-${f.service}-${f.agent}'),
            tone: cc.error,
            icon: Icons.error_outline,
            title: 'Not posted: ${kPostingServices[f.service] ?? f.service} for '
                '${f.agent}, ${_oneLine(_many(f.rows, 'row'))}',
            lines: [
              if (f.reason.isNotEmpty) f.reason,
              'These rows are still unposted. Import the same file again to '
                  'finish: nothing that is posted is posted twice.',
            ],
          ),
        ],
        if (done.postings.isNotEmpty) ...[
          gap,
          _PostingsCard(phone: phone, postings: done.postings),
        ],
        if (done.left.isNotEmpty) ...[
          gap,
          _Card(
            key: const ValueKey('full-import-left'),
            padding: EdgeInsets.zero,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 13, 16, 11),
                    child: Text.rich(TextSpan(
                        text: 'Left out: ${_many(done.left.length, 'row')}',
                        style: _t(17, w: FontWeight.w600),
                        children: [
                          TextSpan(
                              text: '   each with its reason',
                              style: _t(14, c: cc.textSecondary)),
                        ])),
                  ),
                  if (waiting > 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 11),
                      child: _Notes([
                        '${done.left.length == 1 ? 'It' : '$waiting of them'} '
                            '${waiting == 1 ? 'waits' : 'wait'} for your '
                            'answer. Choose the same file again and say what '
                            '${waiting == 1 ? 'it is' : 'they are'}; nothing '
                            'is posted twice.',
                      ], loud: true),
                    ),
                  for (final l in left)
                    _LeftRow(
                        phone: phone,
                        tab: l.tab,
                        number: file?.tab(l.tab)?.rowOf(l.line) ?? l.line,
                        name: l.name,
                        status: l.status,
                        why: l.why),
                  if (left.length < done.left.length)
                    DecoratedBox(
                      decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: cc.line))),
                      child: _More(
                          key: const ValueKey('full-import-left-more'),
                          text: 'Show ${_many(done.left.length - left.length, 'more row')}',
                          onTap: () => setState(() => _leftWhole = true)),
                    ),
                ]),
          ),
        ],
      ],
    );
  }
}

// ── Words ──────────────────────────────────────────────────────────────

String _many(num n, String what) => '${count(n)} $what${n == 1 ? '' : 's'}';

/// An amount in one piece, and a working that breaks before a sign and
/// nowhere else: no line ends with "PKR", "2" or "at".
String _whole(String s) => s
    .replaceAllMapped(RegExp(r'\b([A-Z]{3}) (?=\d)'), (m) => '${m[1]}\u00A0')
    .replaceAllMapped(RegExp(r'(\d) (?=(?:room|night|person)s?\b)'),
        (m) => '${m[1]}\u00A0')
    .replaceAllMapped(RegExp(r'([×=]) '), (m) => '${m[1]}\u00A0')
    .replaceAll(' at ', '\u00A0at\u00A0');

String _oneLine(String s) => s.replaceAll(' ', '\u00A0');

/// An invoice number is not torn at its dashes: it starts a line.
String _ownLine(String s) => s.replaceFirst(RegExp(r' \((?=MF-)'), '\n(');

/// The dot that parts two things stays with the first of them.
const _dot = '\u00A0· ';

String _pkr(num v) => _whole(moneyPkr(v));

String _fx(List<FullImportFx> list, [String between = _dot]) => [
      for (final x in list)
        _whole('${x.currency} ${money(x.amount)} at ${fxRateText(x.roe)}'),
    ].join(between);

/// "28 rows, selling PKR 3,219,240, cost PKR 2,671,200"
String _sumWords(FullImportCheck c) =>
    '${_many(c.rows, 'row')}, selling ${_pkr(c.sellingPkr)}, cost '
    '${_pkr(c.costPkr)}';

/// "2 invoices · 28 bills · 28 rows posted"
String _doneWords(FullImportDone d) {
  if (!d.posted) {
    return '${_many(d.imported + d.completed, 'row')} imported, nothing posted';
  }
  final rows = d.postings.fold<int>(0, (a, p) => a + p.rows);
  final bills = d.postings.fold<int>(0, (a, p) => a + p.bills);
  return [
    _many(d.postings.length, 'invoice'),
    if (bills > 0) _many(bills, 'bill'),
    _oneLine('${_many(rows, 'row')} posted'),
  ].join(_dot);
}

/// "SAR at Daily ROE 77", for every currency the rows that will post were
/// turned from; '' when all of it is in rupees.
String fullImportRates(FullImportCheck check) {
  final rates = <String, Map<String, bool>>{};
  for (final r in check.ready) {
    for (final p in [r.selling, r.cost]) {
      if (p == null || p.currency.isEmpty || p.currency == 'PKR') continue;
      (rates[p.currency] ??= {})[fxRateText(p.roe)] = p.roeSource == 'daily';
    }
  }
  return [
    for (final e in rates.entries)
      '${e.key} at ${[
        for (final r in e.value.entries) '${r.value ? 'Daily ROE ' : ''}${r.key}',
      ].join(' and ')}',
  ].join(', ');
}

/// The accounts whose rows are too many for one invoice, so that the
/// server splits them: "Hotel for Test Tours One, 260 rows".
List<String> fullImportSplit(FullImportCheck check) {
  final groups = <(String, String), int>{};
  final names = <(String, String), String>{};
  for (final s in check.sheets) {
    for (final r in s.rows) {
      if (r.status != FullImportStatus.ready) continue;
      final group = (s.service, r.agentId);
      groups[group] = (groups[group] ?? 0) + 1;
      names[group] = '${kPostingServices[s.service] ?? s.tab} for '
          '${r.agentName}';
    }
  }
  if (check.invoices <= groups.length) return const [];
  final most = groups.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return [
    for (final (i, g) in most.indexed)
      // An invoice takes 200 rows today; the biggest is named in any case.
      if (i == 0 || g.value > 200)
        '${names[g.key]}, ${_many(g.value, 'row')}',
  ];
}

final _month = DateFormat('d MMM');

/// "10 › 14 Jan 2027", "28 Dec 2026 › 2 Jan 2027", or the one day there is.
String fullImportDays(String from, String to) {
  final a = DateTime.tryParse(from), b = DateTime.tryParse(to);
  if (a == null || b == null || a == b) {
    return [
      if (from.isNotEmpty) a == null ? from : dayOf(a),
      if (to.isNotEmpty && to != from) b == null ? to : dayOf(b),
    ].join(' › ');
  }
  return a.year != b.year
      ? '${dayOf(a)} › ${dayOf(b)}'
      : a.month != b.month
          ? '${_month.format(a)} › ${dayOf(b)}'
          : '${a.day} › ${dayOf(b)}';
}

/// What tells this row from the next, from the columns the server names:
/// what it is and, on a line of its own, when and how much.
/// ["Sample Tower Makkah", "10 › 14 Jan 2027 · 4 nights"]
List<String> fullImportAbout(FullImportSheet s, FullImportRow r) {
  final what = <String>[], when = <String>[];
  for (final c in s.columns) {
    final v = r.text(c.key);
    if (c.key == 'name' || v.isEmpty) continue;
    switch (c.key) {
      case 'checkIn' || 'travelDate':
        final to = c.key == 'checkIn' ? 'checkOut' : 'returnDate';
        final said = s.columns.any((x) => x.key == to);
        when.add(fullImportDays(v, said ? r.text(to) : ''));
      case 'checkOut' when r.text('checkIn').isNotEmpty:
      case 'returnDate' when r.text('travelDate').isNotEmpty:
      case 'dropoff' when r.text('pickup').isNotEmpty:
        // Said with the one before it.
        break;
      case 'pickup':
        what.add([
          v,
          if (r.text('dropoff').isNotEmpty) r.text('dropoff'),
        ].join(' › '));
      case 'nights' || 'rooms' || 'guests' || 'passengers':
        final n = num.tryParse(v);
        when.add(n == null
            ? v
            : _many(n, c.key.substring(0, c.key.length - 1)));
      default:
        c.type == 'date'
            ? when.add(fullImportDays(v, ''))
            : (c.key == 'time' ? when : what).add(v);
    }
  }
  return [
    if (what.isNotEmpty) what.join(_dot),
    // The days and the nights stay on one line; the rest may follow.
    if (when.isNotEmpty)
      [
        _oneLine(when.take(2).join(' · ')),
        ...when.skip(2).map(_oneLine), //
      ].join(_dot),
  ];
}

// ── The Excel files ────────────────────────────────────────────────────

/// The template as the server words it, a tab for each service.
List<XlsxSheet> templateSheets(List<FullImportTemplateTab> tabs) => [
      for (final t in tabs)
        if (t.table.isNotEmpty)
          XlsxSheet(
              name: t.name,
              headers: t.table.first,
              rows: t.table.skip(1).toList(),
              // A figure in a cell without a format: whoever types 470.5
              // over the example sees 470.5.
              types: [
                for (final x in inferTypes(t.table.first, t.table.skip(1).toList()))
                  x == XlsxType.number ? XlsxType.plain : x,
              ]),
    ];

/// For a cell of a sheet: the spaces a typist would use.
String _plain(String s) => s.replaceAll('\u00A0', ' ');

/// The result to keep: the invoices, every row with its sums, and what
/// was left out with its reason. It names what it does not know: an
/// invoice stands beside a row only when one invoice was raised for that
/// service and account.
List<XlsxSheet> resultSheets(
    FullImportFile file, FullImportCheck check, FullImportDone done) {
  String amount(num v) => v == 0 ? '' : '${money2(v)}';
  final left = {for (final l in done.left) (l.tab, l.line)};
  String standing(FullImportSheet s, FullImportRow r) {
    if (!done.posted) return 'Imported, not posted';
    final raised = [
      for (final p in done.postings)
        if (p.service == s.service && p.agent == r.agentName) p.invoice,
    ];
    final broke = done.failed
        .any((f) => f.service == s.service && f.agent == r.agentName);
    return broke
        ? (raised.isEmpty ? 'Not posted' : 'See Invoices')
        : raised.length == 1
            ? raised.single
            : raised.isEmpty
                ? 'Not posted'
                : 'One of ${raised.join(', ')}';
  }

  return [
    XlsxSheet(
      name: 'Invoices',
      title: 'Full detail import ${done.batch} · ${file.name}',
      headers: const [
        'Invoice', 'Posting reference', 'Service', 'Agent account', 'Rows',
        'Total (PKR)', 'Vendor bills', 'Cost (PKR)', //
      ],
      types: const [
        XlsxType.text, XlsxType.text, XlsxType.text, XlsxType.text,
        XlsxType.number, XlsxType.money, XlsxType.number, XlsxType.money, //
      ],
      rows: [
        for (final p in done.postings)
          [
            p.invoice, p.ref, p.label, p.agent, '${p.rows}',
            amount(p.totalPkr), '${p.bills}', amount(p.costPkr), //
          ],
        for (final f in done.failed)
          [
            'Not posted', '', kPostingServices[f.service] ?? f.service, f.agent,
            '${f.rows}', '', '', f.reason, //
          ],
        if (done.postings.length > 1)
          [
            'Total', '', '', '',
            '${done.postings.fold<num>(0, (a, p) => a + p.rows)}',
            amount(done.postings.fold<num>(0, (a, p) => a + p.totalPkr)),
            '${done.postings.fold<num>(0, (a, p) => a + p.bills)}',
            amount(done.postings.fold<num>(0, (a, p) => a + p.costPkr)), //
          ],
      ],
    ),
    XlsxSheet(
      name: done.posted ? 'Rows posted' : 'Rows imported',
      headers: const [
        'Tab', 'Row', 'Name', 'Booking', 'Agent account', 'Selling working',
        'Selling (PKR)', 'Vendor account', 'Cost working', 'Cost (PKR)',
        'Invoice', //
      ],
      types: const [
        XlsxType.text, XlsxType.number, XlsxType.text, XlsxType.notes,
        XlsxType.text, XlsxType.notes, XlsxType.money, XlsxType.text,
        XlsxType.notes, XlsxType.money, XlsxType.text, //
      ],
      rows: [
        for (final s in check.sheets)
          for (final r in s.rows)
            if (!left.contains((s.tab, r.line)))
              [
                s.tab, '${file.tab(s.tab)?.rowOf(r.line) ?? r.line}', r.name,
                _plain(fullImportAbout(s, r).join(' · ')), r.agentName,
                r.selling?.shown ?? '',
                amount(r.selling?.amountPkr ?? 0), r.vendorName,
                r.cost?.shown ?? '', amount(r.cost?.amountPkr ?? 0),
                standing(s, r), //
              ],
      ],
    ),
    XlsxSheet(
      name: 'Left out',
      headers: const ['Tab', 'Row', 'Name', 'Status', 'Reason'],
      types: const [
        XlsxType.text, XlsxType.number, XlsxType.text, XlsxType.text,
        XlsxType.notes, //
      ],
      rows: [
        for (final l in done.left)
          [
            l.tab, '${file.tab(l.tab)?.rowOf(l.line) ?? l.line}', l.name,
            l.status.label, l.why, //
          ],
      ],
    ),
  ];
}

// ── The look ───────────────────────────────────────────────────────────

/// One text style of the page, in the console's type.
TextStyle _t(double size,
        {FontWeight w = FontWeight.w400, Color? c, double h = 1.4}) =>
    AppType.bodySmall(color: c ?? cc.textPrimary).copyWith(
        fontSize: size,
        fontWeight: w,
        height: h,
        fontFeatures: const [FontFeature.tabularFigures()]);

/// Every button of the page can be hit with a finger, and is pale while
/// it cannot be pressed.
ButtonStyle get _tall => ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    foregroundColor: _off(cc.textTertiary),
    iconColor: _off(cc.textTertiary));

/// A button with a line round it.
ButtonStyle get _lined => _tall.copyWith(
    side: WidgetStateProperty.resolveWith((s) =>
        s.contains(WidgetState.disabled) ? BorderSide(color: cc.line) : null));

/// The one button that goes on.
ButtonStyle get _main =>
    _tall.copyWith(backgroundColor: _off(cc.ink100));

/// [c] on a button that cannot be pressed, the theme's own otherwise.
WidgetStateProperty<Color?> _off(Color c) => WidgetStateProperty.resolveWith(
    (s) => s.contains(WidgetState.disabled) ? c : null);

BoxDecoration _cardLook({Color? color, Color? line}) => BoxDecoration(
    color: color ?? cc.surface,
    borderRadius: BorderRadius.circular(AppRadius.sm),
    border: Border.all(color: line ?? cc.line),
    boxShadow: AppShadows.e1);

class _Card extends StatelessWidget {
  const _Card({super.key, required this.child, required this.padding});
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
      clipBehavior: Clip.antiAlias,
      padding: padding,
      decoration: _cardLook(),
      child: child);
}

/// The line under a list that shows the rest of it.
class _More extends StatelessWidget {
  const _More({super.key, required this.text, required this.onTap});
  final String text;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(children: [
            Icon(Icons.expand_more, size: 20, color: cc.textSecondary),
            const SizedBox(width: AppSpace.sm),
            Expanded(
                child: Text(text,
                    style:
                        _t(14, w: FontWeight.w500, c: cc.textSecondary))),
          ]),
        ),
      );
}

/// A coloured box that says or asks something.
class _Box extends StatelessWidget {
  const _Box(
      {super.key,
      required this.tone,
      required this.icon,
      required this.title,
      this.lines = const [],
      this.below,
      this.actions = const []});
  final Color tone;
  final IconData icon;
  final String title;
  final List<String> lines;
  final Widget? below;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
        decoration: BoxDecoration(
            color: Color.alphaBlend(tone.withValues(alpha: .06), cc.surface),
            borderRadius: BorderRadius.circular(AppRadius.xs),
            border: Border.all(color: tone.withValues(alpha: .45))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, size: 19, color: tone)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: _t(14.5, w: FontWeight.w700, c: tone)),
                  for (final l in lines) Text(l, style: _t(13.5)),
                  if (below != null) ...[const SizedBox(height: 8), below!],
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, runSpacing: 8, children: actions),
                  ],
                ]),
          ),
        ]),
      );
}

/// What was read in a way worth knowing, one line each.
class _Notes extends StatelessWidget {
  const _Notes(this.notes, {super.key, this.loud = false});
  final List<String> notes;

  /// Something about the money: in amber.
  final bool loud;
  @override
  Widget build(BuildContext context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final n in notes)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(Icons.info_outline,
                      size: 15, color: loud ? cc.warning : cc.textTertiary)),
              const SizedBox(width: 6),
              Expanded(
                  child: Text(n,
                      style: loud
                          ? _t(13, w: FontWeight.w600, c: cc.warning)
                          : _t(13, c: cc.textSecondary))),
            ]),
          ),
      ]);
}

/// The file: what was read of it, and what was not.
class _FileCard extends StatelessWidget {
  const _FileCard(
      {required this.phone,
      required this.file,
      required this.check,
      required this.onOther});
  final bool phone;
  final FullImportFile file;
  final FullImportCheck check;
  final VoidCallback? onOther;

  @override
  Widget build(BuildContext context) {
    final skipped = <String, List<String>>{};
    for (final s in check.skipped) {
      (skipped[s.why] ??= []).add(s.tab);
    }
    final size = '${math.max(1, (file.size / 1024).round())} KB';
    final read = Text.rich(
        TextSpan(style: _t(14), children: [
          TextSpan(text: check.read.isEmpty ? 'No tab was read' : 'Read: '),
          for (final (i, r) in check.read.indexed) ...[
            if (i > 0) const TextSpan(text: ', '),
            TextSpan(
                text: r.tab, style: const TextStyle(fontWeight: FontWeight.w600)),
            TextSpan(text: ' (${_many(r.rows, 'row')})'),
          ],
        ]),
        key: const ValueKey('full-import-read'));
    final not = [
      for (final e in skipped.entries)
        'Skipped: ${e.value.join(', ')}${e.key.isEmpty ? '' : ' (${e.key})'}',
      if (file.hidden.isNotEmpty)
        'Hidden in the file, not imported: ${file.hidden.join(', ')}',
    ];
    final name = Text.rich(TextSpan(
        text: file.name,
        style: _t(14.5, w: FontWeight.w600),
        children: [
          TextSpan(text: '   $size', style: _t(13.5, c: cc.textTertiary)),
        ]));
    final other = TextButton(
        key: const ValueKey('full-import-other'),
        onPressed: onOther,
        style: _tall,
        child: const Text('Choose another file'));
    final lines = [
      for (final u in check.unread)
        '${u.tab}: column "${u.column}" was not read.'
            '${u.hint.isEmpty ? '' : ' ${u.hint}'}',
    ];
    // A note on a tab of the list below stands at that tab.
    final shown = {for (final s in check.sheets) s.tab};
    final notes = [
      for (final n in check.notes)
        if (!shown.contains(n.tab))
          n.tab.isEmpty ? n.text : '${n.tab}: ${n.text}',
    ];
    return _Card(
      padding: EdgeInsets.fromLTRB(phone ? 14 : 16, phone ? 12 : 8,
          phone ? 14 : 6, phone ? 4 : 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (phone) ...[
          name,
          const SizedBox(height: 2),
          read,
          for (final n in not)
            Text(n,
                style: _t(13, c: cc.textTertiary),
                key: ValueKey('full-import-skipped-$n')),
          Align(
              alignment: Alignment.centerLeft,
              child: Transform.translate(
                  offset: const Offset(-12, 0), child: other)),
        ] else
          Row(children: [
            Icon(Icons.insert_drive_file_outlined,
                size: 20, color: cc.textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Wrap(
                  spacing: 18,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    name,
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(
                          check.read.isEmpty
                              ? Icons.error_outline
                              : Icons.check_circle,
                          size: 17,
                          color:
                              check.read.isEmpty ? cc.error : cc.success),
                      const SizedBox(width: 6),
                      Flexible(child: read),
                    ]),
                    for (final n in not)
                      Text(n, style: _t(13, c: cc.textTertiary)),
                  ]),
            ),
            other,
          ]),
        if (notes.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(bottom: 8), child: _Notes(notes)),
        if (lines.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(
                bottom: 8, right: phone ? 0 : 10, top: phone ? 0 : 2),
            child: _Box(
                key: const ValueKey('full-import-unread'),
                tone: cc.error,
                icon: Icons.error_outline,
                title: lines.length == 1
                    ? 'One column was not read'
                    : '${lines.length} columns were not read',
                lines: lines),
          ),
      ]),
    );
  }
}

/// The account a name stands for. A tap opens the console's account card;
/// a long name takes a second line, it is never cut off.
class _AccountField extends StatelessWidget {
  const _AccountField(
      {required this.label,
      required this.title,
      required this.hint,
      required this.value,
      required this.options,
      required this.noneLabel,
      required this.addLabel,
      required this.icon,
      required this.wrong,
      required this.onChanged});
  final String label, title, hint, value, addLabel;
  final String? noneLabel;
  final List<PickOption> options;
  final IconData icon;
  final bool wrong;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final chosen = value.isEmpty
        ? null
        : options.where((o) => o.id == value).firstOrNull;
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.xs),
      onTap: () async {
        final picked = await showSearchPicker(context,
            options: options,
            // Nobody chose yet: not even "No account" is ticked.
            selected: wrong ? '?' : value,
            title: title,
            noneLabel: noneLabel,
            addLabel: addLabel,
            icon: icon);
        if (picked != null) onChanged(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          suffixIcon: Icon(Icons.search,
              size: 18, color: wrong ? cc.error : cc.textSecondary),
          suffixIconConstraints:
              const BoxConstraints(minWidth: 38, minHeight: 46),
          enabledBorder: wrong
              ? OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.xs),
                  borderSide: BorderSide(color: cc.error))
              : null,
        ),
        child: Text(
            chosen == null
                ? hint
                : [
                    chosen.title,
                    if (chosen.subtitle.isNotEmpty) chosen.subtitle,
                  ].join(_dot),
            style: _t(13.5,
                w: FontWeight.w600,
                c: chosen == null ? cc.textTertiary : null)),
      ),
    );
  }
}

/// One name of the sheet and the account it means.
class _NameRow extends StatelessWidget {
  const _NameRow(
      {super.key,
      required this.vendor,
      required this.lead,
      required this.rows,
      required this.name,
      required this.value,
      required this.how,
      required this.options,
      required this.onChanged,
      required this.onAdd});
  final bool vendor;
  final String lead, name, value;
  final int rows;

  /// The server's match; null for the account of a whole tab.
  final FullImportName? how;
  final List<PickOption> options;
  final ValueChanged<String> onChanged;
  final VoidCallback onAdd;

  bool get open => value.isEmpty && how?.how != 'none';

  /// How it was found and, for a remembered one, who chose it and when.
  (String, String) get _found => switch (how?.how) {
        'code' => ('by its code', ''),
        'name' => ('same name', ''),
        'remembered' => (
            'remembered',
            [
              if (how!.by.isNotEmpty) how!.by,
              if (DateTime.tryParse(how!.at) case final d?)
                _month.format(d.toLocal())
              else if (how!.at.isNotEmpty)
                how!.at,
            ].join(', ')
          ),
        'none' => ('left out', ''),
        _ => ('chosen now', ''),
      };

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 700;
    final what = vendor ? 'vendor' : 'agent';
    final none = how?.how == 'none';
    final field = _AccountField(
      label: vendor ? 'Vendor' : 'Agent',
      title: 'For $name',
      hint: none ? 'No account: these rows stay out' : 'Choose an account',
      icon: vendor ? Icons.storefront_outlined : Icons.business_outlined,
      value: value,
      options: options,
      // Rows without an account are left out, never posted.
      noneLabel:
          vendor || how == null ? null : 'No account: leave these rows out',
      addLabel: 'Add new $what…',
      wrong: open,
      onChanged: (id) => id == kPickerAddNew ? onAdd() : onChanged(id),
    );
    final problem = Text(
        how == null ? 'Choose one for these rows.' : 'No account matches.',
        style: _t(13, w: FontWeight.w500, c: cc.error));
    final add = InkWell(
      key: ValueKey('full-import-add-$what-${how?.key ?? name}'),
      onTap: onAdd,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: Text('Add new $what',
              style: _t(13.5, w: FontWeight.w600, c: cc.accentStrong).copyWith(
                  decoration: TextDecoration.underline,
                  decorationColor: cc.accentStrong)),
        ),
      ),
    );
    final (word, who) = _found;
    final tick = Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(none ? Icons.do_not_disturb_on_outlined : Icons.check_circle,
          size: 16, color: none ? cc.textSecondary : cc.success),
      const SizedBox(width: 4),
      Flexible(
        child: Text(word,
            style: _t(13,
                w: FontWeight.w600,
                c: none ? cc.textSecondary : cc.success)),
      ),
    ]);
    final many = rows > 0 ? _many(rows, 'row') : 'the whole tab';
    if (phone) {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Text.rich(TextSpan(
                  text: '$lead: ',
                  style: _t(13.5, c: cc.textSecondary),
                  children: [
                    TextSpan(text: name, style: _t(14.5, w: FontWeight.w600)),
                  ])),
            ),
            const SizedBox(width: 10),
            open ? Text(many, style: _t(13, c: cc.textTertiary)) : tick,
          ]),
          const SizedBox(height: 10),
          field,
          if (open)
            Row(children: [Expanded(child: problem), add])
          else
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                  [many, if (who.isNotEmpty) 'chosen by $who'].join(_dot),
                  style: _t(12.5, c: cc.textTertiary)),
            ),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 9, bottom: 5),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 158,
          child: Text.rich(TextSpan(
              text: '$lead · $many\n',
              style: _t(12.5, c: cc.textTertiary),
              children: [
                TextSpan(text: name, style: _t(14.5, w: FontWeight.w600)),
              ])),
        ),
        Padding(
            padding: const EdgeInsets.fromLTRB(4, 13, 8, 0),
            child: Icon(Icons.chevron_right, size: 19, color: cc.textTertiary)),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                field,
                if (open)
                  Padding(
                      padding: const EdgeInsets.only(top: 3), child: problem),
              ]),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 120,
          child: open
              ? Align(
                  alignment: Alignment.topLeft, heightFactor: 1, child: add)
              : Padding(
                  padding: EdgeInsets.only(top: who.isEmpty ? 14 : 5),
                  child: Tooltip(
                    message: who.isEmpty ? '' : 'Chosen by $who',
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          tick,
                          if (who.isNotEmpty)
                            Text(who, style: _t(12, c: cc.textTertiary)),
                        ]),
                  ),
                ),
        ),
      ]),
    );
  }
}

/// The two choices made by hand.
class _AccountsCard extends StatelessWidget {
  const _AccountsCard(
      {required this.phone,
      required this.agents,
      required this.vendors,
      required this.whole,
      required this.onWhole});
  final bool phone, whole;
  final List<_NameRow> agents, vendors;
  final VoidCallback onWhole;

  /// A long list shows every name that needs an account, and a few more.
  static const _few = 4;

  List<_NameRow> _shown(List<_NameRow> names) {
    if (whole || agents.length + vendors.length <= _few * 2 + 1) return names;
    final open = names.where((n) => n.open).length;
    var known = math.max(0, _few - open);
    return [
      for (final n in names)
        if (n.open || known-- > 0) n,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final open = [...agents, ...vendors].where((n) => n.open).length;
    final a = _shown(agents), v = _shown(vendors);
    final rest = agents.length + vendors.length - a.length - v.length;
    return _Card(
      key: const ValueKey('full-import-accounts'),
      padding: EdgeInsets.fromLTRB(
          phone ? 14 : 16, 13, phone ? 14 : 16, rest > 0 ? 4 : 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text.rich(TextSpan(
            text: 'Accounts',
            style: _t(17, w: FontWeight.w600),
            children: [
              open == 0
                  ? TextSpan(
                      text: '   the only choice made by hand',
                      style: _t(14, c: cc.textSecondary))
                  : TextSpan(
                      text: '   ${_many(open, 'account')} to choose',
                      style: _t(14, w: FontWeight.w600, c: cc.error)),
            ])),
        const SizedBox(height: 3),
        ...a,
        if (a.isNotEmpty && v.isNotEmpty)
          Padding(
              padding: EdgeInsets.only(top: phone ? 14 : 7, bottom: 2),
              child: Divider(height: 1, color: cc.line)),
        ...v,
        if (rest > 0)
          _More(
              key: const ValueKey('full-import-names-more'),
              text: 'Show ${_many(rest, 'more name')}, each with its account',
              onTap: onWhole),
      ]),
    );
  }
}

/// The money of the rows that will post. Selling and cost only.
class _TotalsCard extends StatelessWidget {
  const _TotalsCard(
      {required this.phone,
      required this.check,
      required this.whole,
      required this.onWhole});
  final bool phone, whole;
  final FullImportCheck check;
  final VoidCallback onWhole;

  /// How many accounts a long list shows before it is unfolded.
  static const _few = 5;

  static String _agentWords(FullImportTotal a) => [
        _many(a.invoices, 'invoice'),
        if (a.bills > 0) _many(a.bills, 'vendor bill'),
      ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final all = FullImportTotal(
        id: '',
        name: 'All of it',
        rows: check.rows,
        invoices: check.invoices,
        bills: check.bills,
        sellingPkr: check.sellingPkr,
        costPkr: check.costPkr);
    List<FullImportTotal> few(List<FullImportTotal> of) =>
        whole || of.length <= _few + 1 ? of : of.take(_few).toList();
    final agents = few(check.byAgent), vendors = few(check.byVendor);
    final rest = check.byAgent.length +
        check.byVendor.length -
        agents.length -
        vendors.length;
    // One agent is the whole of it already.
    final lines = [
      for (final s in check.byService) (s, '', false),
      for (final a in agents)
        (a, _agentWords(a), check.byAgent.length == 1),
      if (check.byAgent.length > 1) (all, _agentWords(all), true),
    ];
    final left = check.left, split = fullImportSplit(check);
    return _Card(
      key: const ValueKey('full-import-totals'),
      padding: const EdgeInsets.fromLTRB(0, 13, 0, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: phone ? 14 : 18),
          child: Text(
              check.rows == 0
                  ? 'Nothing is ready to post yet'
                  : 'The ${_many(check.rows, 'row')} that will post',
              style: _t(17, w: FontWeight.w600)),
        ),
        const SizedBox(height: 8),
        if (!phone && check.rows > 0)
          _line('', 'Rows', 'Selling', 'Cost', head: true),
        if (check.rows > 0)
          for (final (t, words, strong) in lines)
            phone
                ? _block(t, words, strong)
                : _line(t.name, count(t.rows), _pkr(t.sellingPkr),
                    t.costPkr > 0 || t.bills > 0 ? _pkr(t.costPkr) : 'none',
                    under: words,
                    sellingFx: _fx(t.sellingFx, '\n'),
                    costFx: _fx(t.costFx, '\n'),
                    strong: strong),
        if (check.byVendor.isNotEmpty) ...[
          Padding(
            padding: EdgeInsets.fromLTRB(phone ? 14 : 18, 11, 14, 2),
            child: Text('VENDOR BILLS',
                style: AppType.eyebrow(color: cc.textTertiary)),
          ),
          for (final v in vendors)
            Padding(
              padding:
                  EdgeInsets.symmetric(horizontal: phone ? 14 : 18, vertical: 3),
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text.rich(TextSpan(
                          text: v.name,
                          style: _t(14, w: FontWeight.w500),
                          children: [
                            TextSpan(
                                text: '  ${_many(v.bills, 'bill')}',
                                style: _t(13, c: cc.textTertiary)),
                          ])),
                    ),
                    const SizedBox(width: 10),
                    Text.rich(
                        TextSpan(
                            text: _pkr(v.costPkr),
                            style: _t(14, w: FontWeight.w500),
                            children: [
                              if (v.costFx.isNotEmpty)
                                TextSpan(
                                    text: '\n${_fx(v.costFx, '\n')}',
                                    style: _t(12.5, c: cc.textTertiary)),
                            ]),
                        textAlign: TextAlign.right),
                  ]),
            ),
        ],
        if (rest > 0)
          _More(
              key: const ValueKey('full-import-totals-more'),
              text: 'Show ${_many(rest, 'more account')}',
              onTap: onWhole),
        if (split.isNotEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(phone ? 14 : 18, 9, 14, 0),
            child: _Notes([
              'Too many rows for one invoice, so they are split: '
                  '${split.join('; ')}.',
            ], key: const ValueKey('full-import-split')),
          ),
        if (left.rows > 0)
          Padding(
            padding: EdgeInsets.fromLTRB(phone ? 14 : 18, 11, 14, 0),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(Icons.do_not_disturb_on_outlined,
                      size: 18, color: cc.textSecondary)),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                    key: const ValueKey('full-import-left-out'),
                    TextSpan(
                        text: 'Left out: ${_many(left.rows, 'row')}',
                        style: _t(14, w: FontWeight.w600),
                        children: [
                          TextSpan(
                              text: ' (${left.words})',
                              style: _t(14, c: cc.textSecondary)),
                        ])),
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _line(String name, String rows, String selling, String cost,
      {String under = '',
      String sellingFx = '',
      String costFx = '',
      bool head = false,
      bool strong = false}) {
    final style = head
        ? _t(12.5, w: FontWeight.w600, c: cc.textTertiary)
        : _t(strong ? 15.5 : 14.5,
            w: strong ? FontWeight.w700 : FontWeight.w500);
    Widget cell(String text, String fx) => Text.rich(
        TextSpan(text: text, style: style, children: [
          if (fx.isNotEmpty)
            TextSpan(
                text: '\n$fx',
                style: _t(12.5, w: FontWeight.w500, c: cc.textTertiary)),
        ]),
        textAlign: TextAlign.right);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 18, vertical: head ? 5 : 9),
      decoration: BoxDecoration(
          color: strong ? cc.ink50 : null,
          border: Border(bottom: BorderSide(color: cc.line))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          flex: 11,
          child: Text.rich(TextSpan(
              text: name,
              style: _t(14.5, w: FontWeight.w600),
              children: [
                if (under.isNotEmpty)
                  TextSpan(
                      text: '\n$under',
                      style: _t(12.5, w: FontWeight.w500, c: cc.textTertiary)),
              ])),
        ),
        SizedBox(width: 48, child: cell(rows, '')),
        Expanded(flex: 10, child: cell(selling, sellingFx)),
        Expanded(flex: 10, child: cell(cost, costFx)),
      ]),
    );
  }

  Widget _block(FullImportTotal t, String words, bool strong) {
    Widget money(String what, num pkr, List<FullImportFx> fx) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text.rich(TextSpan(
                  text: what,
                  style: _t(14, c: cc.textSecondary),
                  children: [
                    if (fx.isNotEmpty)
                      TextSpan(
                          text: '  ${_fx(fx)}',
                          style: _t(12.5, c: cc.textTertiary)),
                  ])),
            ),
            const SizedBox(width: 8),
            Text(_pkr(pkr), style: _t(14.5, w: FontWeight.w600)),
          ],
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      decoration: BoxDecoration(
          color: strong ? cc.ink50 : null,
          border: Border(top: BorderSide(color: cc.line))),
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(t.name, style: _t(14.5, w: FontWeight.w600))),
          const SizedBox(width: 8),
          Text(words.isEmpty ? _many(t.rows, 'row') : words,
              style: _t(13.5, c: cc.textSecondary)),
        ]),
        const SizedBox(height: 2),
        money('Selling', t.sellingPkr, t.sellingFx),
        if (t.costPkr > 0) money('Cost', t.costPkr, t.costFx),
      ]),
    );
  }
}

/// A small switch with its words beside it: the whole line is the target.
class _Switch extends StatelessWidget {
  const _Switch(
      {super.key,
      required this.label,
      required this.value,
      required this.onChanged});
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: InkWell(
          onTap: () => onChanged(!value),
          borderRadius: BorderRadius.circular(6),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                width: 36,
                height: 22,
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: Switch(
                      value: value,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: onChanged),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(label,
                    style: _t(13.5,
                        c: value ? cc.textPrimary : cc.textSecondary,
                        w: value ? FontWeight.w600 : FontWeight.w400)),
              ),
            ]),
          ),
        ),
      );
}

/// The head of one tab: its name, how its rows stand, its currency and
/// the two switches.
class _TabHead extends StatelessWidget {
  const _TabHead(
      {required this.sheet,
      required this.phone,
      required this.open,
      required this.counts,
      required this.how,
      required this.tuning,
      required this.currency,
      required this.currencies,
      required this.onOpen,
      required this.onTune,
      required this.onHow});
  final FullImportSheet sheet;
  final bool phone, open, tuning;
  final Map<FullImportStatus, int> counts;
  final FullImportSettings how;
  final (String, String) currency;
  final List<String> currencies;
  final VoidCallback onOpen, onTune;
  final ValueChanged<FullImportSettings> onHow;

  @override
  Widget build(BuildContext context) {
    final tab = sheet.tab;
    final title = Text.rich(TextSpan(
        text: 'Rows · $tab',
        style: _t(16.5, w: FontWeight.w600),
        children: [
          TextSpan(
              text: '   ${_many(sheet.rows.length, 'row')}',
              style: _t(14, c: cc.textSecondary)),
        ]));
    final chips = [
      for (final e in counts.entries) _chip(e.key, '${e.value} ${e.key.label}'),
    ];
    final (code, from) = currency;
    final money = PopupMenuButton<String>(
      key: ValueKey('full-import-currency-$tab'),
      tooltip: 'For the rows that name no currency',
      position: PopupMenuPosition.under,
      color: cc.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xs),
          side: BorderSide(color: cc.line)),
      onSelected: (c) => onHow(how.copyWith(currency: c)),
      itemBuilder: (_) => [
        PopupMenuItem(
            enabled: false,
            height: 34,
            child: Text('For the rows that name no currency',
                style: _t(12.5, c: cc.textTertiary))),
        for (final c in currencies) PopupMenuItem(value: c, child: Text(c)),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: Text.rich(TextSpan(
                text: 'Currency for this tab: ',
                style: _t(13.5, c: cc.textSecondary),
                children: [
                  TextSpan(
                      text: code,
                      style: _t(13.5,
                          w: FontWeight.w600,
                          c: sheet.currencyAsk ? cc.error : null)),
                  if (from.isNotEmpty) TextSpan(text: ' ($from)'),
                ])),
          ),
          Icon(Icons.arrow_drop_down, size: 20, color: cc.textTertiary),
        ]),
      ),
    );
    final switches = [
      _Switch(
          key: ValueKey('full-import-strict-$tab'),
          label: 'Fail rows whose total disagrees',
          value: how.strictTotals,
          onChanged: (v) => onHow(how.copyWith(strictTotals: v))),
      _Switch(
          key: ValueKey('full-import-aside-$tab'),
          label: 'Include rows set aside earlier',
          value: how.includeSetAside,
          onChanged: (v) => onHow(how.copyWith(includeSetAside: v))),
    ];
    final fold = IconButton(
        key: ValueKey('full-import-open-$tab'),
        tooltip: open ? 'Fold the rows' : 'Show the rows',
        onPressed: onOpen,
        icon: Icon(open ? Icons.expand_less : Icons.expand_more,
            size: 22, color: cc.textSecondary));
    if (phone) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
              child: InkWell(
                  onTap: onOpen,
                  child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: title))),
          IconButton(
              key: ValueKey('full-import-tune-$tab'),
              tooltip: 'How this tab is read',
              onPressed: onTune,
              icon: Icon(Icons.tune,
                  size: 20,
                  color: tuning ? cc.accentStrong : cc.textSecondary)),
          fold,
        ]),
        Wrap(spacing: 6, runSpacing: 6, children: chips),
        if (tuning) ...[money, ...switches],
      ]);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
      child: Row(children: [
        Expanded(
          child: open
              ? Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 18,
                  children: [
                    Wrap(
                        spacing: 22,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [title, money]),
                    Wrap(spacing: 10, children: switches),
                  ],
                )
              : InkWell(
                  onTap: onOpen,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [title, ...chips]),
                  ),
                ),
        ),
        fold,
      ]),
    );
  }
}

Widget _chip(FullImportStatus s, String text) => switch (s) {
      FullImportStatus.ready => StatusChip.confirmed(text),
      FullImportStatus.error ||
      FullImportStatus.noAccount =>
        StatusChip.cancelled(text),
      FullImportStatus.held => StatusChip.followUp(text),
      _ => StatusChip.draft(text),
    };

/// How the server words a row whose sum and total differ.
const _atTotal = "Priced at the sheet's total";

/// Only how a word was read: nothing to look into.
bool _calm(String note) =>
    RegExp(r'^[A-Za-z ]+ ".*" read as ').hasMatch(note);

/// A row that can post and still says something in amber.
bool _noted(FullImportRow r) =>
    r.completes.isNotEmpty || r.notes.any((n) => !_calm(n));

/// The question whether a row is a booking that is there already, and its
/// buttons; once it is answered, what it is taken for and the way to say
/// otherwise.
class _Twin extends StatelessWidget {
  const _Twin(
      {required this.id,
      required this.phone,
      required this.like,
      required this.completes,
      required this.said,
      required this.mine,
      required this.again,
      required this.onSay});
  final String id;
  final bool phone;
  final SheetTwin like;

  /// The booking the row completes as it is taken now, in the server's words.
  final String completes;

  /// The answer as it stands ([SheetTwin.answer]), '' for none. [mine]: it was
  /// given on this page, and not by the server itself.
  final String said;
  final bool mine;

  /// Why it is asked once more, '' the first time.
  final String again;

  /// Takes the answer, and how much of the row was above what is seen.
  final void Function(String answer, double hidden) onSay;

  static double _hiddenOf(BuildContext context) {
    RenderObject? row;
    context.visitAncestorElements((e) {
      if (e.widget is! _RowView) return true;
      row = e.findRenderObject();
      return false;
    });
    final page = Scrollable.of(context).context.findRenderObject();
    if (row case final RenderBox row when page != null) {
      return math.max(0, -row.localToGlobal(Offset.zero, ancestor: page).dy);
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final it = like.of(said), asks = said.isEmpty;
    // Beside what is said a button is as quiet as it is seldom needed.
    final size = ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(0, phone ? 44 : 34)),
        padding: WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: asks ? 14 : 4)),
        visualDensity: VisualDensity.standard);
    Widget button(String key, String label, String answer) {
      final at = ValueKey('full-import-$key'), text = Text(label);
      void press() => onSay(answer, _hiddenOf(context));
      return asks
          ? OutlinedButton(
              key: at, style: size.merge(_lined), onPressed: press, child: text)
          : TextButton(
              key: at, style: size.merge(_tall), onPressed: press, child: text);
    }

    Widget words(String text, Color color, {bool bold = true}) => Text(text,
        style: _t(13, c: color, w: bold ? FontWeight.w600 : FontWeight.w400));
    final same = [
      for (final t in like.all)
        button('same-$id${t == like ? '' : '-${t.id}'}', like.buttonOf(t),
            t.id.isEmpty ? SheetTwin.fill : t.id),
    ];
    final other = button('new-$id', 'It is a new one', SheetTwin.isNew);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (asks) ...[
        if (again.isNotEmpty) words(again, cc.error),
        words(like.question, cc.warning),
        for (final t in like.all)
          if (like.gainOf(t) case final gain when gain.isNotEmpty)
            words(gain, cc.textSecondary, bold: false),
      ],
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (asks) ...[...same, other] else ...[
                it == null
                    ? words('A new one.', cc.textSecondary)
                    : completes.isNotEmpty && like.others.isEmpty
                        ? words(completes, cc.warning)
                        : words('The same as ${like.placeOf(it)}.',
                            cc.textSecondary),
                if (mine)
                  button('unsay-$id', 'Change', '')
                else
                  ...it == null ? same : [other],
              ],
            ]),
      ),
      // Of several it says which one first.
      if (it != null && completes.isNotEmpty && like.others.isNotEmpty)
        words(completes, cc.warning),
    ]);
  }
}

/// One row of the sheet: who, both sums, and where it stands.
class _RowView extends StatelessWidget {
  const _RowView(
      {super.key,
      required this.phone,
      required this.row,
      required this.number,
      required this.unseen,
      required this.about,
      this.twin});

  /// [unseen]: hidden in the file.
  final bool phone, unseen;
  final FullImportRow row;
  final int number;
  final List<String> about;

  /// What is asked or was said about a booking that it may be.
  final Widget? twin;

  @override
  Widget build(BuildContext context) {
    final r = row, s = r.status;
    final over = s == FullImportStatus.posted ||
        s == FullImportStatus.setAside ||
        s == FullImportStatus.twice;
    final why = [
      for (final w in r.why)
        if (w != r.like?.words) w,
      if (r.why.isEmpty)
        if (s == FullImportStatus.noAccount)
          r.agentId.isEmpty
              ? '${r.agentSheet.isEmpty ? 'No agent' : r.agentSheet}: choose '
                  'its account above.'
              : '${r.vendorSheet.isEmpty ? 'No vendor' : r.vendorSheet}: '
                  'choose its account above.'
        else if (s == FullImportStatus.posted)
          'Already imported and posted'
              '${r.invoice.isEmpty ? '' : ' (${r.invoice})'}.',
    ];
    final says = [
      ?twin,
      for (final w in why)
        Text(_ownLine(w),
            style: _t(13,
                w: s.open ? FontWeight.w600 : FontWeight.w400,
                c: s == FullImportStatus.error || s == FullImportStatus.noAccount
                    ? cc.error
                    : s == FullImportStatus.held
                        ? cc.warning
                        : cc.textSecondary)),
      if (r.completes.isNotEmpty && twin == null)
        Text(r.completes,
            style: _t(13, w: FontWeight.w600, c: cc.warning)),
      if (unseen)
        Text('Hidden in the file',
            style: _t(13, w: FontWeight.w600, c: cc.warning)),
      for (final n in r.notes)
        Text(n,
            style: _calm(n)
                ? _t(13, c: cc.textSecondary)
                : _t(13, w: FontWeight.w600, c: cc.warning)),
    ];
    final sums = [
      if (r.selling case final p?)
        Text(_whole(p.shown),
            style: _t(13.5, w: FontWeight.w600, h: 1.45)),
      if (r.cost case final p?)
        Text(_whole('Cost: ${p.shown}'),
            style: _t(13.5, h: 1.45, c: cc.textSecondary)),
    ];
    final chip = _chip(s, s.label);
    final tint = s == FullImportStatus.error || s == FullImportStatus.noAccount
        ? Color.alphaBlend(cc.error.withValues(alpha: .05), cc.surface)
        : s == FullImportStatus.held
            ? Color.alphaBlend(cc.warning.withValues(alpha: .06), cc.surface)
            : over
                ? cc.paper
                : null;
    final name = r.name.isEmpty ? 'No name' : r.name;
    if (phone) {
      // On the smallest phones the days have a line of their own.
      final lines = MediaQuery.sizeOf(context).width < 380
          ? about
          : [about.join(_dot)];
      return Container(
        margin: const EdgeInsets.only(top: 9),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
        decoration: _cardLook(
            color: tint,
            line: s == FullImportStatus.error || s == FullImportStatus.noAccount
                ? cc.error.withValues(alpha: .4)
                : null),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Text.rich(TextSpan(
                  text: name,
                  style: _t(15, w: FontWeight.w600, h: 1.3),
                  children: [
                    TextSpan(
                        text: '  row\u00A0$number',
                        style: _t(12.5, c: cc.textTertiary)),
                  ])),
            ),
            const SizedBox(width: 8),
            chip,
          ]),
          for (final l in lines)
            if (l.isNotEmpty) Text(l, style: _t(13.5, c: cc.textSecondary)),
          if (sums.isNotEmpty) const SizedBox(height: 3),
          ...sums,
          if (says.isNotEmpty) const SizedBox(height: 3),
          ...says,
        ]),
      );
    }
    return Container(
      decoration: BoxDecoration(
          color: tint, border: Border(top: BorderSide(color: cc.line))),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
            width: 58,
            child: Text('Row $number', style: _t(13, c: cc.textTertiary))),
        Expanded(
          flex: 24,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: _t(14.5, w: FontWeight.w600)),
            for (final a in about)
              Text(a, style: _t(13, c: cc.textSecondary)),
          ]),
        ),
        const SizedBox(width: 16),
        Expanded(
          flex: 46,
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: sums.isEmpty && s == FullImportStatus.posted
                  ? [Text('Not posted again.', style: _t(13.5, c: cc.textSecondary))]
                  : sums),
        ),
        const SizedBox(width: 16),
        Expanded(
          flex: 34,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            chip,
            if (says.isNotEmpty) const SizedBox(height: 4),
            ...says,
          ]),
        ),
      ]),
    );
  }
}

/// The last question, with the money in it.
class _PostQuestion extends StatelessWidget {
  const _PostQuestion({required this.check});
  final FullImportCheck check;

  @override
  Widget build(BuildContext context) {
    final c = check;
    final rates = fullImportRates(c);
    final phone = MediaQuery.sizeOf(context).width < 700;
    final no = TextButton(
        style: _tall,
        onPressed: () => Navigator.pop(context, false),
        child: const Text('No, go back'));
    final yes = FilledButton.icon(
        key: const ValueKey('full-import-yes'),
        style: _main,
        onPressed: () => Navigator.pop(context, true),
        icon: const Icon(Icons.point_of_sale_outlined, size: 18),
        label: const Text('Yes, import and post'));
    return AlertDialog(
      key: const ValueKey('full-import-question'),
      title: Text('Import and post ${_many(c.rows, 'row')}?'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                    'Raise ${_many(c.invoices, 'invoice')} for '
                    '${_pkr(c.sellingPkr)}'
                    '${c.bills > 0 ? ' and ${_many(c.bills, 'vendor bill')} for ${_pkr(c.costPkr)}' : ', and no vendor bill'}, '
                    'dated today${rates.isEmpty ? '' : ', $rates'}?',
                    key: const ValueKey('full-import-question-money'),
                    style: _t(15.5, h: 1.55)),
                if (c.byAgent.length > 1) ...[
                  const SizedBox(height: 12),
                  for (final a in c.byAgent)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                                child: Text(
                                    '${a.name} · ${_many(a.invoices, 'invoice')}',
                                    style: _t(14))),
                            const SizedBox(width: 10),
                            Text(_pkr(a.sellingPkr),
                                style: _t(14, w: FontWeight.w600)),
                          ]),
                    ),
                ],
                if (c.left.rows > 0) ...[
                  const SizedBox(height: 12),
                  Text('Left out: ${c.left.words}.',
                      style: _t(14, c: cc.textSecondary)),
                ],
              ]),
        ),
      ),
      actions: phone
          ? [
              // One above the other and as wide as the window: the thumb
              // finds both.
              SizedBox(
                width: double.maxFinite,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [yes, const SizedBox(height: 6), no]),
              ),
            ]
          : [no, yes],
    );
  }
}

/// Adds the account a sheet names, without leaving the check.
class _AddAccount extends StatefulWidget {
  const _AddAccount(
      {required this.vendor, required this.name, required this.save});
  final bool vendor;
  final String name;
  final PostingPartyCreator save;
  @override
  State<_AddAccount> createState() => _AddAccountState();
}

class _AddAccountState extends State<_AddAccount> {
  late final _name = TextEditingController(text: widget.name);
  final _phone = TextEditingController();
  String _city = '', _error = '';
  bool _customer = false, _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_name.text.trim().length < 2) {
      return setState(() => _error = 'Write the name.');
    }
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final party = await widget.save(
          type: widget.vendor
              ? 'vendor'
              : _customer
                  ? 'customer'
                  : 'agent',
          name: _name.text.trim(),
          phone: _phone.text.trim(),
          city: _city);
      if (mounted) Navigator.pop(context, (party: party, customer: _customer));
    } on PostingFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final what = widget.vendor ? 'vendor' : (_customer ? 'customer' : 'agent');
    return PopScope(canPop: !_saving, child: _window(what));
  }

  Widget _window(String what) {
    return AlertDialog(
      key: const ValueKey('full-import-add'),
      title: Text('Add new $what'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!widget.vendor) ...[
                  SegmentedButton<bool>(
                    key: const ValueKey('add-party-kind'),
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: false, label: Text('Travel agent')),
                      ButtonSegment(value: true, label: Text('Customer')),
                    ],
                    selected: {_customer},
                    onSelectionChanged: (v) =>
                        setState(() => _customer = v.first),
                  ),
                  const SizedBox(height: 14),
                ],
                TextField(
                  key: const ValueKey('add-party-name'),
                  controller: _name,
                  autofocus: true,
                  decoration: InputDecoration(
                      labelText:
                          '${what[0].toUpperCase()}${what.substring(1)} name *'),
                  onSubmitted: (_) => _save(),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('add-party-phone'),
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone'),
                  onSubmitted: (_) => _save(),
                ),
                if (widget.vendor) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('add-party-city'),
                    initialValue: _city,
                    decoration: const InputDecoration(labelText: 'Location'),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('Not said')),
                      for (final c in kVendorLocations)
                        DropdownMenuItem(value: c, child: Text(c)),
                    ],
                    onChanged: (v) => setState(() => _city = v ?? ''),
                  ),
                ],
                if (_error.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(_error, style: _t(13.5, w: FontWeight.w600, c: cc.error)),
                ],
              ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
            key: const ValueKey('add-party-save'),
            style: _main,
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save')),
      ],
    );
  }
}

/// The invoices that were raised.
class _PostingsCard extends StatelessWidget {
  const _PostingsCard({required this.phone, required this.postings});
  final bool phone;
  final List<FullImportPosting> postings;

  @override
  Widget build(BuildContext context) => _Card(
        key: const ValueKey('full-import-invoices'),
        padding: EdgeInsets.zero,
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 13, 16, 11),
                child: Text('Invoices', style: _t(17, w: FontWeight.w600)),
              ),
              for (final p in postings) _one(p),
            ]),
      );

  Widget _one(FullImportPosting p) {
    final who = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(p.invoice, style: _t(15, w: FontWeight.w700)),
      Text('${p.label} · ${p.agent} · ${_many(p.rows, 'row')}',
          style: _t(13.5, c: cc.textSecondary)),
    ]);
    final bills = p.bills > 0
        ? '${_many(p.bills, 'vendor bill')} ${_pkr(p.costPkr)}'
        : 'No vendor bill';
    return Container(
      key: ValueKey('full-import-invoice-${p.invoice}'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      decoration:
          BoxDecoration(border: Border(top: BorderSide(color: cc.line))),
      child: phone
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              who,
              const SizedBox(height: 4),
              Text(_pkr(p.totalPkr), style: _t(15, w: FontWeight.w700)),
              Text(bills, style: _t(13.5, c: cc.textSecondary)),
            ])
          : Row(children: [
              Expanded(flex: 5, child: who),
              Expanded(
                flex: 3,
                child: Text(_pkr(p.totalPkr),
                    textAlign: TextAlign.right,
                    style: _t(15.5, w: FontWeight.w700)),
              ),
              Expanded(
                flex: 4,
                child: Text(bills,
                    textAlign: TextAlign.right,
                    style: _t(14, c: cc.textSecondary)),
              ),
            ]),
    );
  }
}

/// A row that was not posted, and why.
class _LeftRow extends StatelessWidget {
  const _LeftRow(
      {required this.phone,
      required this.tab,
      required this.number,
      required this.name,
      required this.status,
      required this.why});
  final bool phone;
  final String tab, name, why;
  final int number;
  final FullImportStatus status;

  @override
  Widget build(BuildContext context) {
    final who = Text.rich(TextSpan(
        text: name.isEmpty ? 'No name' : name,
        style: _t(14.5, w: FontWeight.w600),
        children: [
          TextSpan(
              text: '  ${_oneLine('$tab, row $number')}',
              style: _t(13, c: cc.textTertiary)),
        ]));
    final reason = Text(phone ? _ownLine(why) : why,
        style: _t(13.5, c: cc.textSecondary));
    final chip = _chip(status, status.label);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration:
          BoxDecoration(border: Border(top: BorderSide(color: cc.line))),
      child: phone
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: who),
                const SizedBox(width: 8),
                chip,
              ]),
              if (why.isNotEmpty) reason,
            ])
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 4, child: who),
              SizedBox(
                  width: 160,
                  child: Align(alignment: Alignment.centerLeft, child: chip)),
              Expanded(flex: 6, child: reason),
            ]),
    );
  }
}
