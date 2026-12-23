/// Import & Posting: per service (visa, ticket, hotel, transport) a
/// sheet is imported, rows are allocated to a travel agent in bulk and
/// Accounts posts them to the agent's account. Built for the keyboard:
/// `/` search, Ctrl+A tick all shown, Ctrl+Enter post, Esc clear.
library;

import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart' show finTxnsProvider;
import '../../data/fx_api.dart' show fxApiProvider, fxRateText;
import '../../data/models/cms_models.dart';
import '../../data/service_posting.dart';
import '../../data/visa_travel.dart';
import '../../data/traveller_lists.dart'
    show travellerFileTable, TravellerListFailure;
import 'admin_invoices.dart' show showInvoiceEditor;
import 'admin_providers.dart' show invoicesProvider;
import 'invoice_costs_dialog.dart' show showInvoiceCosts;
import 'transaction_panel.dart' show TransactionDialog;
import 'traveller_lists.dart' show travellerFilePickerProvider;
import 'posting_check_window.dart';
import 'posting_dialog.dart';
import 'posting_download.dart';
import 'posting_import_history.dart';
import 'travel_dates_editor.dart';
import 'widgets/profit_gate.dart';
import 'widgets/admin_ui.dart';
import 'posting_full_import_screen.dart' show showPostingFullImport;
import 'widgets/console_components.dart';
import 'widgets/fx_convert.dart';
import 'widgets/missing_travel_dates_alert.dart';
import 'widgets/posting_page_parts.dart';
import 'widgets/posting_price_block.dart';
import 'widgets/search_picker.dart';
import 'widgets/service_vendors.dart';

const _views = <String, String>{
  'unposted': 'Unposted entries',
  'all': 'All imported',
  'ready': 'Ready for posting',
  'unallocated': 'Not allocated',
  'allocated': 'Allocated',
  'posted': 'Posted to account',
  'pending': 'Payment pending',
  'paid': 'Fully paid',
  'failed': 'Failed or rejected',
  'aside': 'Set aside',
};

class _Step {
  const _Step(this.view, this.name, this.title, this.help);
  final String view, name, title, help;
}

const _steps = [
  _Step('all', 'IMPORT', 'Step 1 · Import the sheet',
      'Download the template, fill it in, then import it. Rows already '
          'imported are skipped.'),
  _Step('failed', 'FIX', 'Step 2 · Fix what failed',
      'These rows have a problem. Use the pencil to correct a row, or tick '
          'it and set it aside.'),
  _Step('unallocated', 'ALLOCATE', 'Step 3 · Choose the agent or customer',
      'Tick the rows of one agent or customer, pick the account, then press '
          'Allocate.'),
  _Step('ready', 'POST', 'Step 4 · Post to the account',
      'These rows have an account and a rate. Tick them and post; each '
          'becomes an invoice on that agent or customer account.'),
  _Step('posted', 'DONE', 'Step 5 · Posted',
      'Posted rows with their invoice and payment status. Click a row '
          'to view it whole and edit it — account, rate and details; '
          'the invoice and ledger move with it. A posting can also be '
          'reversed with a reason.'),
];

/// A step of the work, with how many rows it has. With a [height] it is
/// one small line, for a window that needs its room for the list; there
/// it can also be the button of a [menu], which has no number.
class _StepCard extends StatelessWidget {
  const _StepCard(
      {super.key,
      this.number = 0,
      required this.name,
      required this.label,
      required this.selected,
      required this.attention,
      this.height,
      this.menu = false,
      this.onTap});
  final int number;
  final String name, label;
  final bool selected, attention, menu;
  final double? height;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // The dark ground of the chosen one is a light one at night.
    final fg = selected ? cc.onAccent : cc.textPrimary;
    final small = height != null;
    final words = small
        ? stepWords(fg)
        : AppType.bodySmall(color: fg).copyWith(fontWeight: FontWeight.w600);
    final circle = Container(
      width: small ? 20 : 26,
      height: small ? 20 : 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
          shape: BoxShape.circle, color: selected ? cc.onAccent : cc.mist),
      child: Text('$number',
          style: AppType.bodySmall(color: cc.ink800).copyWith(
              fontSize: small ? 12 : null, fontWeight: FontWeight.w700)),
    );
    return Material(
      color: selected ? cc.ink800 : cc.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: Container(
          height: height,
          padding: small
              ? const EdgeInsets.symmetric(horizontal: 9)
              : const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                  color: selected
                      ? cc.ink800
                      : (attention ? cc.error : cc.line))),
          child: small
              ? Tooltip(
                  message: menu ? '' : name,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (!menu) ...[circle, const SizedBox(width: 6)],
                    Text(label, maxLines: 1, style: words),
                    if (menu) ...[
                      const SizedBox(width: 6),
                      Icon(Icons.expand_more, size: 18, color: fg),
                    ],
                  ]),
                )
              : Row(children: [
                  circle,
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name,
                              style: AppType.eyebrow(
                                  color: selected
                                      ? cc.onAccent.withValues(alpha: 0.7)
                                      : cc.textTertiary)),
                          Text(label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: words),
                        ]),
                  ),
                ]),
        ),
      ),
    );
  }
}

bool _inView(String view, PostingRow r) => switch (view) {
      'unposted' => !r.posted && r.state != 'rejected',
      'ready' => r.ready,
      'unallocated' => !r.failed && !r.posted && r.agentId.isEmpty,
      'allocated' => !r.failed && !r.posted && r.agentId.isNotEmpty,
      'posted' => r.posted,
      'pending' => r.posted && r.payment != 'Fully Paid',
      'paid' => r.payment == 'Fully Paid',
      'failed' => r.failed,
      'aside' => r.setAside,
      _ => true,
    };

/// A status badge in the owner's four colours.
Widget postingBadge(String text) {
  if (text.isEmpty) return const SizedBox.shrink();
  return switch (text) {
    'Posted to Agent Account' ||
    'Posted to Customer Account' ||
    'Fully Paid' => StatusChip.confirmed(text),
    'Ready for posting' => StatusChip.sent(text),
    'Check manually' ||
    'Rate required' ||
    'Agent not selected' ||
    'Vendor missing' ||
    'Cost missing' =>
      StatusChip.followUp(text),
    'Validation required' ||
    'Posting failed' ||
    'Not Posted to Agent Account' ||
    'Not Allocated' ||
    'Failed' ||
    'Rejected' ||
    'Invoice cancelled' =>
      StatusChip.cancelled(text),
    'Payment Pending' ||
    'Payment Submitted' ||
    'Partially Paid' =>
      StatusChip.followUp(text),
    // Rooms "2 rooms" is not a whole number: as the other counts that were
    // not read. What the sheet says stands in the tip and in the window.
    _ when text.endsWith('" is not a whole number') =>
      StatusChip.followUp('Not read: ${text.split(' "').first.toLowerCase()}'),
    // A hotel stay that cannot be priced yet: what is missing ("Rooms not
    // stated"), without what it is needed for.
    _ when text.contains(' — ') =>
      StatusChip.followUp(text.split(RegExp(' — |: ')).first),
    _ => StatusChip.sent(text),
  };
}

class ServicePostingScreen extends ConsumerStatefulWidget {
  const ServicePostingScreen(
      {super.key, this.embedded = false, this.mayPost = true});

  /// True inside the Posting Center, which already shows a title.
  final bool embedded;

  /// False for a login that imports and allocates only: Accounts posts
  /// (showsFinance). The server's answer alone would let a Manager post.
  final bool mayPost;

  @override
  ConsumerState<ServicePostingScreen> createState() => _State();
}

class _State extends ConsumerState<ServicePostingScreen>
    with AutomaticKeepAliveClientMixin {
  /// A look at the other tab of the Posting Center loses nothing here:
  /// the service, the view, the search and the ticks stay.
  @override
  bool get wantKeepAlive => true;

  /// The tabs this page stands behind, its own place among them, and
  /// whether another one is looked at now.
  TabController? _tabs;
  int _tab = 0;
  bool _aside = false;
  String _service = 'visa';
  String _view = 'unposted';
  PostingSummary? _summary;
  String _agentFilter = '';
  PostingBoard? _board;
  String? _error;
  bool _loading = true;
  bool _busy = false;
  // The services this login may open, kept while a list is read.
  List<String>? _services;
  // How often the list was asked for: only the last answer counts.
  int _asked = 0;
  // Alert counts, fetched by themselves on load (owner, 21 Dec):
  // rows still Posted although taken off their invoice, rows that
  // need a manual check, and rows whose vendor bill is Accounts' to
  // decide about. Nobody has to go looking or click.
  int _stuckCount = 0;
  int _manualCount = 0;
  int _accountsCount = 0;
  final _picked = <String>{};
  final _search = FocusNode(), _fullSearch = FocusNode();
  // One text for the search box here and in the full-screen list, so
  // what filters the rows always stands in the box.
  final _searchText = TextEditingController();
  String get _query => _searchText.text;
  final _agent = TextEditingController();
  String _agentId = '';

  /// Counts how often this page was drawn: the full-screen list is a page
  /// of its own over it and follows, so its buttons wait when these do.
  final _drawn = ValueNotifier(0);

  /// On a low window and on a phone: what "More" shows, and the buttons
  /// over the bar of a phone.
  bool _more = false, _barOpen = false;

  /// The red and the amber notice as somebody opened or folded them; null
  /// until then.
  bool? _datesOpen, _syncOpen;

  /// The bar at the foot of the page.
  final _foot = GlobalKey();

  ServicePostingApi get _api => ref.read(servicePostingApiProvider);

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _drawn.value++;
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tabs = DefaultTabController.maybeOf(context);
    if (tabs == _tabs) return;
    _tabs?.removeListener(_onTab);
    _tabs = tabs?..addListener(_onTab);
    _tab = tabs?.index ?? 0;
  }

  void _onTab() {
    final aside = _tabs?.index != _tab;
    if (aside == _aside) return;
    _aside = aside;
    // Back on this page: the list is read again without a word.
    if (!aside) _load(quiet: _board != null);
  }

  /// The screen's keys, wherever the focus is, while it is the page on
  /// top. Typing in a field keeps its own Ctrl+A and `/`.
  bool _onKey(KeyEvent e) {
    if (!mounted ||
        _aside ||
        ModalRoute.of(context)?.isCurrent == false) {
      return false;
    }
    return _keys(e, _search, () {
      if (mounted) setState(() {});
    });
  }

  /// The same keys here and on the full-screen list: [search] is the box
  /// of the one on top, [redraw] draws it again.
  bool _keys(KeyEvent e, FocusNode search, VoidCallback redraw) {
    if (e is! KeyDownEvent) return false;
    final typing = FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<EditableText>() !=
        null;
    final ctrl = HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final k = e.logicalKey;
    if (ctrl && k == LogicalKeyboardKey.enter) {
      _post().then((_) => redraw());
    } else if (ctrl && k == LogicalKeyboardKey.keyA && !typing) {
      _tickAllShown();
      redraw();
    } else if (k == LogicalKeyboardKey.slash && !typing && !ctrl) {
      search.requestFocus();
    } else if (k == LogicalKeyboardKey.escape && _picked.isNotEmpty) {
      _picked.clear();
      redraw();
    } else {
      return false;
    }
    return true;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _tabs?.removeListener(_onTab);
    _search.dispose();
    _fullSearch.dispose();
    _searchText.dispose();
    _agent.dispose();
    _drawn.dispose();
    super.dispose();
  }

  /// Another service: nothing of the one just left stays on screen,
  /// not its rows and not its counts.
  Future<bool> _openService(String service, String view) {
    setState(() {
      _service = service;
      _view = view;
      _picked.clear();
      _board = null;
      _stuckCount = _manualCount = _accountsCount = 0;
    });
    return _load();
  }

  /// Reads the list again; false when it could not be read. An answer
  /// that comes after a later question (another service, a newer save)
  /// is dropped.
  Future<bool> _load({bool quiet = false}) async {
    final ask = ++_asked;
    bool late() => !mounted || ask != _asked;
    if (!quiet) setState(() => _loading = true);
    try {
      final sheet = await _api.board(_service);
      final b = widget.mayPost ? sheet : sheet.withoutPosting;
      // The counters across services; the list still shows without them.
      PostingSummary? sum;
      try {
        sum = await _api.summary();
      } on PostingFailure {
        sum = _summary;
      }
      if (late()) return false;
      ref.invalidate(postingSummaryProvider);
      _summary = sum;
      setState(() {
        _board = b;
        _services = b.services;
        _error = null;
        _loading = false;
        // A row that is gone, or posted by somebody else, has no tick.
        _picked.retainAll([
          for (final r in b.rows)
            if (!r.posted) r.id,
        ]);
      });
      if (b.canPost) {
        try {
          final found = await _api.stuckRows(b.service);
          if (!late()) {
            final held = found.manual.where((r) => r.needsAccounts).length;
            setState(() {
              _stuckCount = found.stuck.length;
              _manualCount = found.manual.length - held;
              _accountsCount = held;
            });
          }
        } on PostingFailure {
          // The banner simply stays away; the rows still show.
        }
      }
      return true;
    } on PostingFailure catch (e) {
      if (late()) return false;
      // A desk opened on a service that is not its own: its own opens, and
      // only its own have a button.
      if (e.services case [final own, ...] when !e.services.contains(_service)) {
        _services = e.services;
        return _openService(own, _view);
      }
      setState(() {
        _error = e.message;
        _loading = false;
      });
      return false;
    }
  }

  /// Says [text] over the bar at the foot of the page: what was done just
  /// now never covers the button that comes next.
  void _say(String text, {bool good = false}) {
    final foot = _foot.currentContext?.findRenderObject();
    final bar = foot is RenderBox && foot.hasSize ? foot.size.height : 0.0;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      margin: EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, bar + 8),
      content: Text(text,
          // On the green: the bar's own light text is lost there at
          // night.
          style: good ? AppType.bodySmall(color: cc.onAccent) : null),
      backgroundColor: good ? cc.success : null,
    ));
  }

  /// True, and said, while another answer is awaited: what is pressed
  /// now is not done, and is never dropped in silence.
  bool _waits() {
    if (_busy) {
      _say('Not done: another answer is still on its way. Press it again '
          'in a moment.');
    }
    return _busy;
  }

  /// Runs [work] with the service buttons, the row buttons and the other
  /// buttons locked: what was asked belongs to the service it was asked
  /// for. A failure is said in the bar below, or by [failed].
  Future<T?> _run<T>(Future<T> Function() work,
      {void Function(PostingFailure e)? failed}) async {
    if (_waits()) return null;
    setState(() => _busy = true);
    try {
      return await work();
    } on PostingFailure catch (e) {
      if (mounted) failed == null ? _say(e.message) : failed(e);
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<PostingRow> get _shown {
    final q = _query.trim().toLowerCase();
    return [
      for (final r in _board?.rows ?? const <PostingRow>[])
        if (_inView(_view, r) &&
            // What is ticked stays in sight: Allocate and Post act on it.
            (_agentFilter.isEmpty ||
                r.agentId == _agentFilter ||
                _picked.contains(r.id)) &&
            (q.isEmpty ||
                r.fields.values.any((v) => '$v'.toLowerCase().contains(q)) ||
                r.travelDeparture.contains(q) ||
                r.travelReturn.contains(q) ||
                r.agentName.toLowerCase().contains(q) ||
                r.invoice.toLowerCase().contains(q) ||
                r.postingRef.toLowerCase().contains(q) ||
                r.importedAt.startsWith(q)))
          r,
    ];
  }

  List<PostingRow> get _pickedRows => [
        for (final r in _board?.rows ?? const <PostingRow>[])
          if (_picked.contains(r.id) && !r.posted) r,
      ];

  /// How many of the [picked] rows are not among those on show: the
  /// buttons act on them all the same, so it is said beside the ticks. ''
  /// when there are none.
  static String _away(List<PostingRow> picked, List<PostingRow> shown) {
    final on = {for (final r in shown) r.id};
    final n = picked.where((r) => !on.contains(r.id)).length;
    return n == 0 ? '' : '$n not in this view';
  }

  static TextStyle get _awayStyle => AppType.bodySmall(color: cc.warning)
      .copyWith(fontWeight: FontWeight.w700);

  /// The top tick marks every row on show that is not posted, failed
  /// and rejected rows included (owner, 22 Dec: "when I click at the
  /// top they do not all get marked"). Allocate and Post skip the
  /// failed ones with their reason; Set aside and Delete take them.
  void _tickAllShown() => setState(() {
        final open = [
          for (final r in _shown)
            if (!r.posted) r.id,
        ];
        if (open.every(_picked.contains)) {
          _picked.removeAll(open);
        } else {
          _picked.addAll(open);
        }
      });

  Future<void> _template(PostingBoard b) async {
    final t = b.template;
    if (t.length < 2) return;
    await exportSheet('${b.service}-import-template.xlsx', t[0], [t[1]]);
  }

  /// The sheet goes where Import was pressed, also when another service
  /// was opened while the file was chosen.
  Future<void> _import() async {
    if (_waits()) return;
    final service = _service, board = _board!;
    final file = await ref.read(travellerFilePickerProvider)();
    if (file == null || !mounted) return;
    List<List<String>> table;
    try {
      table = travellerFileTable(file.name, file.bytes);
    } on TravellerListFailure catch (e) {
      _say(e.message);
      return;
    }
    final preview = await _run(
        () => _api.import(service, file.name, table, dryRun: true),
        // Refused as it stands (a column is missing, it is the CEO's
        // sheet): why is a sentence to read, not one that is gone in
        // four seconds. No answer says nothing about the file.
        failed: (e) => e.unanswered
            ? _say(e.message)
            : showSheetRefused(context,
                file: file.name,
                why: e.message,
                template: () => _template(board)));
    if (preview == null || !mounted) return;
    final (:done, :tried) = await showPostingCheck(context,
        file: file.name,
        result: preview,
        board: board,
        columns: checkColumns(board),
        send: (accounts, {required dryRun, answers = const {}}) => _api
            .withAnswers(rows: answers)
            .import(service, file.name, table,
                dryRun: dryRun, accounts: accounts));
    if (!mounted) return;
    if (done != null) {
      // Stored, but on nobody's account: the sheet names an agent no
      // account matches.
      final waiting = done.rows
          .where((r) =>
              r.errors.isEmpty &&
              r.already.isEmpty &&
              r.agentName.isEmpty &&
              '${r.fields['agent'] ?? ''}'.trim().isNotEmpty)
          .length;
      final here = _service == service;
      _say('${here ? '' : '${kPostingServices[service] ?? service}: '}'
          '${done.valid} imported, ${done.invalid} failed, '
          '${done.duplicates - done.asked - done.filled - done.left.length} '
          'already imported.'
          '${done.filled == 0 ? '' : ' ${done.filled} filled in.'}'
          '${done.asked == 0 ? '' : ' ${done.asked} not imported: nobody said '
              'whether ${done.asked == 1 ? 'it is a new one' : 'they are new '
                  'ones'}.'}'
          '${waiting == 0 ? '' : ' $waiting without an account yet: '
              'allocate ${waiting == 1 ? 'it' : 'them'} in Step 3.'}');
      if (here) setState(() => _view = done.valid > 0 ? 'all' : 'failed');
    }
    if (tried) await _load(quiet: true);
    if (mounted && done != null && done.left.isNotEmpty) {
      await showNotFilled(context, done);
    }
  }

  /// The entries on show, as they are filtered, as an Excel file.
  Future<void> _download() async {
    final b = _board;
    if (b == null) return;
    final rows = _shown;
    if (rows.isEmpty) return _say('There is no entry in this view.');
    final account = [
      for (final a in [...b.agents, ...b.customers])
        if (a.id == _agentFilter) a.name,
    ].firstOrNull;
    await downloadPostingView(b, rows,
        view: _views[_view] ?? _view,
        filters: [
          if (account != null) 'account $account',
          if (_query.trim().isNotEmpty) 'search "${_query.trim()}"',
        ],
        // Cost beside the sale is profit, and is sent only to a login
        // that may post.
        showCost: b.canPost && ref.read(profitVisibleProvider));
  }

  Future<void> _allocate() async {
    final ids = [
      for (final r in _pickedRows)
        if (!r.posted && !r.failed) r.id,
    ];
    // The top tick marks failed rows too (owner, 22 Dec); they cannot
    // be allocated, so say how many stayed behind instead of dropping
    // them in silence.
    final failed = [
      for (final r in _pickedRows)
        if (!r.posted && r.failed) r,
    ].length;
    if (ids.isEmpty) {
      return _say(failed > 0
          ? 'Only failed or rejected rows are ticked: they cannot be '
              'allocated. Fix the failed ones first.'
          : 'Tick the rows to allocate first.');
    }
    if (_agentId.isEmpty) return _say('Choose the agent or customer first.');
    // Rows that already stand with another account move only on a yes.
    final others = [
      for (final r in _pickedRows)
        if (ids.contains(r.id) &&
            r.agentId.isNotEmpty &&
            r.agentId != _agentId)
          r,
    ];
    if (others.isNotEmpty) {
      final one = others.length == 1;
      final go = await confirmDialog(context,
          title: 'Move ${one ? 'it' : 'them'} to another account?',
          message: '${others.length} of the ${ids.length} ticked '
              'row${ids.length == 1 ? '' : 's'} already '
              '${one ? 'stands' : 'stand'} with '
              '${{for (final r in others) r.agentName}.join(', ')}. '
              'Move ${one ? 'it' : 'them'} to ${_agent.text} too?',
          confirmLabel: 'Move',
          destructive: false);
      if (!go || !mounted) return;
    }
    final r = await _run(() => _api.allocate(ids, _agentId));
    if (r == null || !mounted) return;
    // A row that leaves the view with this keeps no tick: out of sight
    // it went to the next agent as well.
    setState(() => _picked.removeAll(ids));
    _say('${r.done} allocated to ${_agent.text}.'
        '${failed > 0 ? ' $failed failed or rejected ${failed == 1 ? 'row' : 'rows'} skipped: they cannot be allocated.' : ''}');
    await _load(quiet: true);
    if (!mounted || _error != null) return;
    // One that is still on show stays ticked for Post and Add costing.
    setState(() => _picked.addAll([
          for (final r in _shown)
            if (ids.contains(r.id)) r.id,
        ]));
  }

  static const _asideMeans = 'Nothing is deleted. The row stays in the '
      'view Set aside. It is not posted while it is set aside. Saving it '
      'brings it back.';

  Future<void> _reject() async {
    final ids = [
      for (final r in _pickedRows)
        if (!r.posted) r.id,
    ];
    if (ids.isEmpty) return _say('Tick the rows to set aside first.');
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: Text('Set ${ids.length} row${ids.length == 1 ? '' : 's'} '
                  'aside as Rejected?'),
              content: Text(ids.length == 1
                  ? _asideMeans
                  : 'Nothing is deleted. The rows stay in the view Set '
                      'aside. They are not posted while they are set aside. '
                      'Saving a row brings it back.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Set aside')),
              ],
            ));
    if (ok != true) return;
    final r = await _run(() => _api.allocate(ids, '', reject: true));
    if (r == null || !mounted) return;
    setState(() => _picked.clear());
    _say('${r.done} set aside as Rejected: kept in the view Set aside, '
        'nothing deleted.');
    await _load(quiet: true);
  }

  /// Delete (owner, 22 Dec): the CEO removes traveller rows for good
  /// from the Posting Center, ticked rows or one row. A posted row never
  /// goes: its invoice line points at it (reverse the posting first).
  /// The server keeps a copy of every removed row in its bin.
  Future<void> _deleteRows() async {
    final rows = _pickedRows;
    if (rows.isEmpty) return _say('Tick the rows to delete first.');
    await _deleteThese(rows);
  }

  Future<void> _deleteRow(PostingRow row) => _deleteThese([row]);

  Future<void> _deleteThese(List<PostingRow> rows) async {
    final posted = rows.where((r) => r.posted).length;
    final going = rows.length - posted;
    if (going == 0) {
      return _say(posted == 1
          ? 'This row is posted to an account, so it cannot be deleted. '
              'Reverse the posting first.'
          : 'All $posted ticked rows are posted to accounts, so none can '
              'be deleted. Reverse the postings first.');
    }
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              key: const ValueKey('posting-delete-confirm'),
              title: Text(
                  'Delete $going traveller row${going == 1 ? '' : 's'}?'),
              content: Text([
                'The ${going == 1 ? 'row leaves' : 'rows leave'} the '
                    'Posting Center for good, and the Traveller Register '
                    'unless the traveller is also on a saved list. '
                    'A copy stays in the server\'s bin.',
                if (posted > 0)
                  '$posted posted row${posted == 1 ? ' is' : 's are'} '
                      'skipped: a posted row is never deleted.',
              ].join('\n\n')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel')),
                FilledButton(
                    key: const ValueKey('posting-delete-go'),
                    style: FilledButton.styleFrom(
                        backgroundColor:
                            Theme.of(context).colorScheme.error),
                    onPressed: () => Navigator.pop(context, true),
                    child: Text('Delete $going')),
              ],
            ));
    if (ok != true) return;
    final ids = [
      for (final r in rows)
        if (!r.posted) r.id,
    ];
    // The server takes at most 2,000 ids a call (its MAX_ROWS): send a
    // long tick in parts and add the counts up. The counts live outside
    // the call, so an error in a later part still reports and reloads
    // what the earlier parts removed.
    const part = 2000;
    var done = 0, skipped = 0, postedKept = 0;
    final r = await _run(() async {
      for (var i = 0; i < ids.length; i += part) {
        final x = await _api.delete(ids.sublist(
            i, i + part > ids.length ? ids.length : i + part));
        done += x.done;
        skipped += x.skipped;
        postedKept += x.posted;
      }
      return (done: done, skipped: skipped, posted: postedKept);
    });
    if (!mounted) return;
    if (r == null) {
      // _run has shown the error; the rows already removed leave the
      // list on reload, and _load drops their ticks.
      if (done > 0) {
        _say('$done deleted before the error; the rest are still here.');
        await _load(quiet: true);
      }
      return;
    }
    setState(() => _picked.removeAll(ids));
    final other = r.skipped - r.posted;
    _say('${r.done} deleted.'
        '${r.posted > 0 ? ' ${r.posted} posted ${r.posted == 1 ? 'row' : 'rows'} kept.' : ''}'
        '${other > 0 ? ' $other not found or not open to your login.' : ''}');
    await _load(quiet: true);
  }

  /// One row's Set aside (every login that may import): the row is
  /// marked Rejected, same as ticking it and pressing Set aside.
  /// Nothing is deleted from the books; the CEO's Delete does that.
  Future<void> _rejectRow(PostingRow row) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Set this row aside as Rejected?'),
              content: const Text(_asideMeans),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Set aside')),
              ],
            ));
    if (ok != true) return;
    final r = await _run(() => _api.allocate([row.id], '', reject: true));
    if (r == null || !mounted) return;
    setState(() => _picked.remove(row.id));
    _say(r.done > 0
        ? 'Set aside as Rejected: kept in the view Set aside, nothing '
            'deleted.'
        : 'Not set aside: the row is posted or already gone.');
    await _load(quiet: true);
  }

  Future<void> _post() async {
    final board = _board;
    if (board?.canPost != true || _waits()) return;
    final rows = _pickedRows;
    if (rows.isEmpty) return _say('Tick the rows to post first.');
    // Agent, rates and vendor costs are entered and checked in the window.
    // It sends them itself and stays open until they are answered, so a
    // refusal loses nothing that was typed.
    final r = await showPostWindow(context,
        board: board!,
        rows: rows,
        send: (ask) => ask.postTo(_api),
        refresh: _refresh,
        line: board.columns.line,
        correct: board.canImport ? _corrected : null,
        showProfit: ref.read(profitVisibleProvider));
    if (!mounted) return;
    if (r.done case final done?) {
      final posted = done.postings.fold<int>(0, (n, p) => n + p.rows);
      _say(_postedWords(done, posted: posted, held: r.held, gone: r.gone));
      setState(() {
        _picked.clear();
        // Stay on what is still unposted; show the posted when none is.
        if (r.held == 0 && posted + done.already > 0) _view = 'posted';
      });
    }
    if (r.tried) await _load(quiet: true);
  }

  /// What a posting did: [posted] rows are on an account now, [held] are
  /// still unposted, those that failed among them, and [gone] are not in
  /// the Posting Center any more: somebody deleted them meanwhile.
  static String _postedWords(PostingOutcome done,
      {required int posted, required int held, required int gone}) {
    String rows(int n) => '$n row${n == 1 ? '' : 's'}';
    final back = held - done.failed.length;
    final nothing = done.postings.isEmpty && held == 0;
    return [
      if (done.postings.isNotEmpty)
        'Posted: ${[
          for (final p in done.postings)
            '${p.rows} to ${p.agent} on ${p.invoice}',
        ].join('; ')}.',
      for (final p in done.postings)
        for (final x in p.datesRefused)
          'Travel dates not saved for ${x.name}: ${x.reason}',
      if (nothing && done.already == 0)
        'Nothing was posted: these rows are no longer in the Posting Center.'
      else ...[
        if (nothing && gone > 0)
          'Nothing new was posted: ${done.already} of these rows '
              '${done.already == 1 ? 'was' : 'were'} already posted.'
        else if (nothing)
          'Nothing new was posted: these rows were already posted.',
        if (gone > 0)
          '${rows(gone)} ${gone == 1 ? 'is' : 'are'} no longer in the Posting '
              'Center: nothing was posted for ${gone == 1 ? 'it' : 'them'}.',
      ],
      if (back > 0)
        '$back held back and still unposted${done.blocked.isEmpty ? '' : ' ('
            '${done.blocked.first.name}: ${done.blocked.first.reason})'}.',
      if (done.failed.isNotEmpty)
        '${done.failed.length} failed and stay unposted: ${done.failed.first}',
    ].join(' ');
  }

  Future<void> _reverse(PostingRow row) async {
    final why = await showDialog<String>(
        context: context,
        builder: (_) => _ReverseDialog(
            rows: [
              for (final r in _board!.rows)
                if (r.invoice == row.invoice) r,
            ],
            costs: (context) => _withInvoice(ref, row.invoice, (doc) async {
                  if (context.mounted) await showInvoiceCosts(context, doc);
                  return true;
                })));
    if (why == null || !mounted) return;
    final n = await _run(() => _api.reverse(row.invoice, why));
    if (n == null || !mounted) return;
    _say('Reversed ${row.invoice}: $n row${n == 1 ? '' : 's'} back to '
        'Allocated.');
    setState(() => _view = 'allocated');
    await _load(quiet: true);
  }

  /// The invoice of a row that was added on it: corrected there, and taken
  /// off there.
  Future<void> _toInvoice(PostingRow row) async {
    final bool? saved;
    try {
      saved = await _invoiceEditor(context, ref, row.invoice);
    } catch (e) {
      if (mounted) _say(_invoiceNotRead(e, row.invoice));
      return;
    }
    if (!mounted) return;
    if (saved == null) return _say('Invoice ${row.invoice} was not found.');
    if (saved) await _load(quiet: true);
  }

  void _reversalHistory() => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
            title: const Text('Reversed postings'),
            content: SizedBox(
              width: 520,
              height: 360,
              child: ListView(children: [
                for (final r in _board!.reversals)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('${r.invoice} · ${r.agent} · ${r.rows} row'
                        '${r.rows == 1 ? '' : 's'} · ${moneyPkr(r.totalPkr)}'),
                    subtitle: Text('${momentOfRaw(r.at)} '
                        'by ${r.by}. Reason: ${r.reason}'),
                  ),
              ]),
            ),
            actions: [
              FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close')),
            ],
          ));

  /// The CEO's import of every service from one file (owner, 22 Dec), on
  /// a page of its own. Afterwards the list shows what it stored.
  Future<void> _fullImport() async {
    final open = await showPostingFullImport(context, board: _board!,
        onStored: () {
      if (mounted) _load(quiet: true);
    });
    if (open != null && mounted) _openService(open.service, open.view);
  }

  /// Review (owner, 21 and 22 Dec): posted rows whose line was taken
  /// off their invoice before invoice sync existed, rows nobody can
  /// match to a line for certain, and rows whose vendor bill is
  /// Accounts' to decide about, in one card.
  Future<void> _stuckRows() async {
    final service = _service;
    final found = await _run(() => _api.stuckRows(service));
    if (found == null || !mounted) return;
    if (found.stuck.isEmpty && found.manual.isEmpty) {
      _say('No stuck rows: every posted row is still on its invoice.');
      return;
    }
    await _popup((changed) => _ManualCheckDialog(
          serviceLabel: kPostingServices[service] ?? service,
          stuck: found.stuck,
          manual: found.manual,
          openInvoice: (context, number) =>
              _invoiceEditor(context, ref, number),
          board: _board!,
          api: _api,
          travelApi: ref.read(visaTravelApiProvider),
          changed: changed,
          refresh: _refresh,
        ));
  }

  /// Opens a popup of entries; the list behind is read again only when
  /// something was changed in it.
  Future<void> _popup(
      Widget Function(void Function(List<PostingRow>) changed) popup) async {
    var changed = false;
    await showDialog<void>(
        context: context,
        builder: (_) => popup((rows) {
              changed = true;
              _keep(rows);
            }));
    if (changed && mounted) await _load(quiet: true);
  }

  Future<void> _edit(PostingRow row) async {
    final saved = await showDialog<bool>(
        context: context,
        builder: (_) => _EditDialog(
            row: row, board: _board!, api: _api));
    if (saved == true) await _load(quiet: true);
  }

  /// The pencil out of the posting window: the row as it is afterwards.
  Future<PostingRow?> _corrected(PostingRow row) async {
    await _edit(row);
    return _board?.rows.where((r) => r.id == row.id).firstOrNull;
  }

  /// [rows] as a save left them, shown until the list is read again.
  void _keep(List<PostingRow> rows) {
    if (mounted) setState(() => _board = _board?.withRows(rows));
  }

  /// The list again, for a popup that is open over it; null when it
  /// could not be read.
  Future<PostingBoard?> _refresh() async =>
      await _load(quiet: true) ? _board : null;

  /// See Unposted (owner, 22 Dec): the returned rows themselves in
  /// one popup, not a squeezed list far below the banner where
  /// nothing seemed to come up. A row click opens its card.
  Future<void> _returnedRows() => _popup((changed) => _ReturnedDialog(
        serviceLabel: kPostingServices[_service] ?? _service,
        board: _board!,
        api: _api,
        travelApi: ref.read(visaTravelApiProvider),
        changed: changed,
        refresh: _refresh,
      ));

  /// The red banner's list (owner, 22 Dec): one big popup screen with
  /// every posted visa that has no travelling dates, roomy and
  /// searchable — not squeezed under the banner. A row click opens
  /// that traveller's card, where Edit adds the dates.
  Future<void> _missingDates() => _popup((changed) => _MissingDatesDialog(
        board: _board!,
        api: _api,
        travelApi: ref.read(visaTravelApiProvider),
        changed: changed,
        refresh: _refresh,
      ));

  /// View: the whole entry in one popup, with Edit inside it. A posted
  /// entry is edited there too — account, rate, details, vendor cost —
  /// and the invoice and ledger move with it (owner, 21 Dec).
  Future<void> _viewRow(PostingRow row) async {
    final done = await showDialog<_Saved>(
        context: context,
        builder: (_) => _EntryDialog(
            row: row,
            board: _board!,
            api: _api,
            travelApi: ref.read(visaTravelApiProvider)));
    if (done == null || !mounted) return;
    _keep([done.row]);
    if (done.message.isNotEmpty) _say(done.message, good: true);
    await _load(quiet: true);
  }

  /// View More (owner, 22 Dec): a whole new page, travellers full
  /// screen and clear, scroll as well. Select travellers there and
  /// the adjust buttons stand on top — choose the agent/customer
  /// account, Allocate, Post to account, the same with costing (the
  /// posting dialog's vendor + cost) — the same structure as below.
  Future<void> _viewMore(PostingBoard board) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog.fullscreen(
        // Drawn again with the page under it, and by itself at every
        // letter of the search.
        child: ListenableBuilder(listenable: _drawn, builder: (_, _) =>
            StatefulBuilder(builder: (context, setLocal) {
          final b = _board ?? board;
          final shown = _shown;
          final picked = _pickedRows;
          final pickedTotal = picked.fold<num>(0, (a, r) => a + r.salePkr);
          void refresh() {
            if (mounted) setState(() {});
          }

          final page = Scaffold(
            appBar: AppBar(
              key: const ValueKey('posting-full-page'),
              title: Text(
                  'Travellers — ${kPostingServices[_service] ?? _service} '
                  '(${shown.length})'),
              leading: IconButton(
                key: const ValueKey('posting-full-close'),
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.of(dialogContext).pop(),
              ),
              actions: [
                if (MediaQuery.sizeOf(context).width < 700)
                  IconButton(
                    key: const ValueKey('posting-full-download'),
                    tooltip: 'Download this view (Excel)',
                    icon: const Icon(Icons.download_outlined),
                    onPressed: shown.isEmpty ? null : _download,
                  )
                else
                  TextButton.icon(
                    key: const ValueKey('posting-full-download'),
                    onPressed: shown.isEmpty ? null : _download,
                    style:
                        TextButton.styleFrom(minimumSize: const Size(0, 44)),
                    icon: const Icon(Icons.download_outlined, size: 18),
                    label: const Text('Download this view'),
                  ),
                const SizedBox(width: 12),
              ],
            ),
            body: Padding(
              padding: EdgeInsets.all(
                  MediaQuery.sizeOf(context).width < 600 ? 10 : AppSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: MediaQuery.sizeOf(context).width < 520
                            ? MediaQuery.sizeOf(context).width - 20
                            : 420,
                        child: TextFormField(
                          key: const ValueKey('posting-full-search'),
                          controller: _searchText,
                          focusNode: _fullSearch,
                          decoration: InputDecoration(
                              filled: true,
                              prefixIcon:
                                  const Icon(Icons.search, size: 24),
                              hintText:
                                  'Search traveller name, passport, type, date',
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14)),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 16)),
                          // The list under this page follows when it
                          // is closed, not at every letter.
                          onChanged: (_) => setLocal(() {}),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                            color: cc.mist,
                            borderRadius:
                                BorderRadius.circular(AppRadius.sm)),
                        child: Wrap(
                            spacing: 10,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                  '${picked.length} selected · '
                                  '${moneyPkr(pickedTotal)}',
                                  key: const ValueKey('posting-full-picked'),
                                  style: AppType.body()
                                      .copyWith(fontWeight: FontWeight.w600)),
                              if (_away(picked, shown) case final n
                                  when n.isNotEmpty)
                                Text(n,
                                    key: const ValueKey(
                                        'posting-full-picked-away'),
                                    style: _awayStyle),
                            ]),
                      ),
                      if (b.canImport) ...[
                        SizedBox(
                          width: MediaQuery.sizeOf(context).width < 380
                              ? MediaQuery.sizeOf(context).width - 20
                              : 280,
                          child: SearchPickerField(
                            key: const ValueKey('posting-full-agent'),
                            label: 'Travel agent — show only theirs',
                            hint: 'All accounts',
                            noneLabel: 'All accounts — show everyone',
                            icon: Icons.business_outlined,
                            value: _agentId,
                            options: [
                              for (final a in b.agents)
                                PickOption(a.id, a.name,
                                    subtitle: a.code, tag: 'Travel agent'),
                              for (final a in b.customers)
                                PickOption(a.id, a.name,
                                    subtitle: a.code, tag: 'Customer'),
                            ],
                            onChanged: (v) {
                              // Choosing the agent filters the page
                              // to that agent's travellers only
                              // (owner, 22 Dec) and is also the
                              // account Allocate/Post act on.
                              _agentId = v;
                              _agentFilter = v;
                              _agent.text = [
                                for (final a in [...b.agents, ...b.customers])
                                  if (a.id == v) a.name,
                              ].firstOrNull ?? '';
                              refresh();
                            },
                          ),
                        ),
                        FilledButton.icon(
                          key: const ValueKey('posting-full-allocate'),
                          onPressed: _busy
                              ? null
                              : () async {
                                  await _allocate();
                                  refresh();
                                },
                          icon: const Icon(Icons.person_add_alt_outlined,
                              size: 18),
                          label: const Text('Allocate'),
                        ),
                      ],
                      if (b.canPost) ...[
                        FilledButton.icon(
                          key: const ValueKey('posting-full-post'),
                          onPressed: _busy
                              ? null
                              : () async {
                                  await _post();
                                  refresh();
                                },
                          icon: const Icon(Icons.point_of_sale_outlined,
                              size: 18),
                          label: const Text('Post to account'),
                        ),
                        OutlinedButton.icon(
                          key: const ValueKey('posting-full-costing'),
                          onPressed: _busy
                              ? null
                              : () async {
                                  // The posting dialog carries vendor
                                  // + cost per row: it posts.
                                  await _post();
                                  refresh();
                                },
                          icon: const Icon(Icons.payments_outlined, size: 18),
                          label: const Text('Post to account with costing'),
                        ),
                      ],
                      if (b.canDelete)
                        OutlinedButton.icon(
                          key: const ValueKey('posting-full-delete'),
                          onPressed: _busy
                              ? null
                              : () async {
                                  await _deleteRows();
                                  refresh();
                                },
                          style: OutlinedButton.styleFrom(
                              foregroundColor:
                                  Theme.of(context).colorScheme.error),
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('Delete'),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Expanded(
                    child: shown.isEmpty
                        ? const Center(child: Text('No rows in this view.'))
                        : _Table(
                            board: b,
                            columns: wideColumns(b),
                            fullPage: true,
                            rows: shown,
                            picked: _picked,
                            onTick: (r) {
                              _picked.contains(r.id)
                                  ? _picked.remove(r.id)
                                  : _picked.add(r.id);
                              refresh();
                            },
                            onTickAll: () {
                              _tickAllShown();
                              refresh();
                            },
                            onEdit: b.canImport
                                ? (r) async {
                                    await _edit(r);
                                    refresh();
                                  }
                                : null,
                            onView: (r) async {
                              await _viewRow(r);
                              refresh();
                            },
                            onPayments: _payments,
                            onInvoice: b.canPost ? _toInvoice : null,
                            onReverse: b.canPost
                                ? (r) async {
                                    await _reverse(r);
                                    refresh();
                                  }
                                : null,
                            locked: _busy,
                            deleteIsReal: b.canDelete,
                            onDelete: b.canDelete
                                ? (r) async {
                                    await _deleteRow(r);
                                    refresh();
                                  }
                                : b.canImport
                                    ? (r) async {
                                        await _rejectRow(r);
                                        refresh();
                                      }
                                    : null,
                          ),
                  ),
                ],
              ),
            ),
          );
          return FocusScope(
            autofocus: true,
            onKeyEvent: (_, e) => _keys(e, _fullSearch, refresh)
                ? KeyEventResult.handled
                : KeyEventResult.ignored,
            child: page,
          );
        })),
      ),
    );
    if (mounted) setState(() {});
  }

  /// By its number first: an invoice made in Invoices & Receipts has a
  /// document name of its own.
  Future<void> _payments(PostingRow row) async {
    final DocumentSnapshot<Map<String, dynamic>> snap;
    try {
      final all = FirebaseFirestore.instance.collection('invoices');
      final byNumber =
          await all.where('number', isEqualTo: row.invoice).limit(1).get();
      snap = byNumber.docs.firstOrNull ?? await all.doc(row.invoice).get();
    } catch (e) {
      if (mounted) _say(_invoiceNotRead(e, row.invoice));
      return;
    }
    if (!mounted) return;
    if (!snap.exists) return _say('Invoice ${row.invoice} was not found.');
    await showDialog<void>(
        context: context,
        builder: (_) => TransactionDialog(
            invoice: InvoiceDoc.fromMap(snap.id, snap.data()!)));
    await _load(quiet: true);
  }

  /// The height from which the page shows everything at once. On a lower
  /// window, and on a phone, what is not the list folds: the list is what
  /// the page is for.
  static const _roomy = 780.0;

  /// Five rows under their heading.
  static const _listRoom = 270.0;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final b = _board;
    return LayoutBuilder(builder: (context, box) {
      final phone = MediaQuery.sizeOf(context).width < 700;
      final roomy = !phone && box.maxHeight >= _roomy;
      const side = EdgeInsets.symmetric(horizontal: AppSpace.md);
      Widget column(List<Widget> all) => Padding(
            padding: side,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: roomy ? AppSpace.sm : 6),
                  for (final w in all) ...[
                    w,
                    SizedBox(height: roomy || phone ? 6 : 4),
                  ],
                ]),
          );
      final top = [
        if (!widget.embedded) _title(roomy: roomy),
        _serviceLine(b, phone: phone, roomy: roomy),
      ];
      if (_loading || b == null) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          column(top),
          Expanded(
            child: Center(
              child: _loading
                  ? const CircularProgressIndicator()
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_error ?? 'Could not load.',
                          key: const ValueKey('posting-error')),
                      const SizedBox(height: 8),
                      OutlinedButton(
                          onPressed: _load, child: const Text('Try again')),
                    ]),
            ),
          ),
        ]);
      }
      final shown = _shown;
      final head = HeadOverList(
        room: _listRoom,
        child: column([
          ...top,
          ..._head(b, shown,
              phone: phone,
              roomy: roomy,
              width: box.maxWidth - side.horizontal),
        ]),
      );
      final list = Padding(
        padding: side,
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                  child: NeverLower(height: 90, child: _list(b, shown))),
              if (roomy) _tools(b),
            ]),
      );
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          // Inside a page that scrolls the same way already, a second one
          // of its kind hangs the console (see TablePageColumn).
          child: context.findAncestorWidgetOfExactType<NestedScrollView>() !=
                  null
              ? CustomScrollView(slivers: [
                  head,
                  SliverFillRemaining(hasScrollBody: true, child: list),
                ])
              : NestedScrollView(
                  headerSliverBuilder: (_, _) => [head], body: list),
        ),
        KeyedSubtree(key: _foot, child: _bar(b, shown, phone: phone)),
      ]);
    });
  }

  Widget _title({required bool roomy}) {
    const title = 'Unposted Entries Center';
    final says = widget.mayPost
        ? 'Import the basic sheet, complete each entry here, then post '
            'it to the agent\'s account with its rate. An entry stays here '
            'until its posting succeeds.'
        : 'Import the basic sheet and complete each entry here. Accounts '
            'posts it to the agent\'s account with its rate; an entry stays '
            'here until then.';
    final close = [
      // Is there a page below this one? A window over it does not count.
      if (ModalRoute.of(context)?.canPop ?? false)
        IconButton(
            tooltip: 'Close',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close)),
    ];
    return roomy
        ? SectionToolbar(title: title, subtitle: says, actions: close)
        : Row(children: [
            Expanded(
              child: Tooltip(
                message: says,
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.h3(color: cc.textPrimary)),
              ),
            ),
            ...close,
          ]);
  }

  /// The services, on a phone in one line that is swiped.
  Widget _serviceLine(PostingBoard? b,
      {required bool phone, required bool roomy}) {
    final services = _services ?? kPostingServices.keys.toList();
    final chips = <Widget>[
      Text('SERVICE', style: AppType.eyebrow(color: cc.textTertiary)),
      for (final s in services)
        ChoiceChip(
          key: ValueKey('posting-service-$s'),
          label: Text('${kPostingServices[s]}'),
          padding: phone
              ? const EdgeInsets.symmetric(horizontal: 12, vertical: 13.5)
              : null,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          selected: _service == s,
          onSelected: _busy ? null : (_) => _openService(s, 'all'),
        ),
    ];
    if (phone) {
      return SwipedLine(
          selected: 1 + services.indexOf(_service), children: chips);
    }
    return Row(children: [
      Expanded(
        child: Wrap(
            spacing: AppSpace.sm,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: chips),
      ),
      if (b != null && b.canFullImport)
        _fullImportButton(size: _size(phone: false, roomy: roomy)),
    ]);
  }

  /// The step's own action is the filled one; the rest stay to hand.
  Widget _stepButton(
      {required Key key,
      required bool primary,
      required VoidCallback? onPressed,
      required IconData icon,
      required String label,
      ButtonStyle? size}) {
    final style = size ??
        const ButtonStyle(
            minimumSize: WidgetStatePropertyAll(Size(0, 44)),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap);
    return primary
        ? FilledButton.icon(
            key: key,
            onPressed: onPressed,
            style: style,
            icon: Icon(icon, size: 18),
            label: Text(label))
        : OutlinedButton.icon(
            key: key,
            onPressed: onPressed,
            style: style,
            icon: Icon(icon, size: 18),
            label: Text(label));
  }

  Widget _fullImportButton({ButtonStyle? size}) => _stepButton(
        key: const ValueKey('posting-full-import'),
        primary: false,
        size: size,
        onPressed: _busy ? null : _fullImport,
        icon: Icons.table_view_outlined,
        label: 'Full detail import — all services (CEO)',
      );

  List<PickOption> _accounts(PostingBoard b) => [
        for (final a in b.agents)
          PickOption(a.id, a.name, subtitle: a.code, tag: 'Travel agent'),
        for (final a in b.customers)
          PickOption(a.id, a.name, subtitle: a.code, tag: 'Customer'),
      ];

  /// How high the buttons over the list are: a finger's width on a phone,
  /// lower where the list needs the room.
  ButtonStyle? _size({required bool phone, required bool roomy}) => roomy
      ? null
      : ButtonStyle(
          minimumSize: WidgetStatePropertyAll(Size(0, phone ? 44 : 34)),
          padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 14)),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard);

  /// Everything between the services and the list. On a low window and on
  /// a phone each notice is one line, the steps are small, and what is
  /// looked at now and then stands behind "More".
  List<Widget> _head(PostingBoard b, List<PostingRow> shown,
      {required bool phone, required bool roomy, required double width}) {
    // One pass over the rows for every view's count: a sheet can hold
    // thousands of travellers and this runs on every rebuild.
    final counts = <String, int>{for (final v in _views.keys) v: 0};
    for (final r in b.rows) {
      for (final v in _views.keys) {
        if (_inView(v, r)) counts[v] = counts[v]! + 1;
      }
    }
    int count(String v) => counts[v] ?? 0;
    _Step? step;
    for (final st in _steps) {
      if (st.view == _view) step = st;
    }
    // Where the work is waiting: the first step with rows in it. A row
    // set aside is finished work, not a fault to fix.
    final toFix = b.rows.where((r) => r.state == 'failed').length;
    final (String nextView, String nextLabel) = b.rows.isEmpty
        ? ('all', 'Start: import a sheet')
        : toFix > 0
            ? ('failed', 'Next: fix $toFix failed')
            : count('unallocated') > 0
                ? ('unallocated',
                    'Next: allocate ${count('unallocated')} '
                        'row${count('unallocated') == 1 ? '' : 's'}')
                : count('ready') > 0
                    ? (
                        'ready',
                        b.canPost
                            ? 'Next: post ${count('ready')} ready'
                            : '${count('ready')} ready for Accounts'
                      )
                    : ('posted', 'All done: see posted');
    // The buttons somebody works with are as wide as a phone.
    Widget wide(Widget button) =>
        phone ? SizedBox(width: double.infinity, child: button) : button;
    final size = _size(phone: phone, roomy: roomy);
    final next = nextView == _view
        ? null
        : FilledButton.tonalIcon(
            key: const ValueKey('posting-next-step'),
            onPressed: () => setState(() => _view = nextView),
            style: size,
            icon: const Icon(Icons.arrow_forward, size: 16),
            label:
                Text(nextLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
          );
    final title = Text(step?.title ?? _views[_view] ?? '',
        key: const ValueKey('posting-step-title'),
        maxLines: roomy ? null : 1,
        overflow: roomy ? null : TextOverflow.ellipsis,
        style: roomy
            ? AppType.h3(color: cc.textPrimary)
            : AppType.body(color: cc.textPrimary)
                .copyWith(fontWeight: FontWeight.w700));
    // What to do in it, for a login that may do it.
    final says = switch (step?.view) {
      null => b.canPost
          ? 'Tick rows, then allocate or post them.'
          : b.canImport
              ? 'Tick rows, then allocate them.'
              : '',
      'posted' when !b.canPost =>
        'Posted rows with their invoice and payment status. Click a row to '
            'view it whole.',
      'ready' when !b.canPost =>
        'These rows have an account and a rate. Accounts posts them.',
      'all' || 'failed' || 'unallocated' when !b.canImport => '',
      _ => step!.help,
    };
    final help = says.isEmpty
        ? null
        : Text(says,
            key: const ValueKey('posting-step-help'),
            style: AppType.bodySmall(color: cc.textSecondary));
    final counters = _summary == null
        ? null
        : UnpostedCounters(
            compact: true,
            summary: _summary!,
            selected: _service,
            onOpen: _busy ? null : (s) => _openService(s, 'unposted'));
    final more = roomy
        ? null
        : TextButton.icon(
            key: const ValueKey('posting-more'),
            onPressed: () => setState(() => _more = !_more),
            style: size,
            icon: Icon(_more ? Icons.expand_less : Icons.expand_more,
                size: 18),
            label: Text(_more ? 'Less' : 'More'));

    return [
      ..._notices(b, phone: phone, roomy: roomy, width: width),
      if (roomy) ?counters,
      _searchLine(b, phone: phone, roomy: roomy, width: width),
      _stepLine(count,
          toFix: toFix, phone: phone, roomy: roomy, width: width),
      if (roomy) _otherViews(count),
      // On a phone the chosen view says what is on show; its title and
      // what to do there stand behind "More".
      if (phone) ...[
        Row(children: [
          Expanded(child: next ?? title),
          const SizedBox(width: AppSpace.sm),
          more!,
        ]),
        ?_importLine(b, phone: true),
        if (b.canFullImport) wide(_fullImportButton()),
      ] else
        Row(children: [
          Expanded(
            child: roomy
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [title, const SizedBox(height: 2), ?help])
                : title,
          ),
          const SizedBox(width: AppSpace.sm),
          if (next != null) ...[next, const SizedBox(width: AppSpace.sm)],
          _viewMoreButton(b, shown.length, style: size),
          if (roomy) ...[
            const SizedBox(width: AppSpace.sm),
            _downloadButton(shown.isEmpty),
          ],
          ?more,
        ]),
      // Folded away: opened with "More".
      if (!roomy && _more) ...[
        if (phone && next != null) title,
        ?help,
        ?counters,
        if (phone) ...[
          wide(_viewMoreButton(b, shown.length, style: size)),
          wide(_downloadButton(shown.isEmpty, style: size)),
          _tools(b),
        ] else
          _tools(b, download: _downloadButton(shown.isEmpty, style: size)),
      ],
    ];
  }

  /// The two notices of the day, a line each; side by side where there is
  /// room. Somebody opens and closes them; until then a window with room
  /// shows them whole.
  List<Widget> _notices(PostingBoard b,
      {required bool phone, required bool roomy, required double width}) {
    final serviceLabel = kPostingServices[_service] ?? _service;
    // Rows an invoice/agent removal already brought back Unposted
    // by itself — shown at once, so nobody has to go looking.
    final putBack = b.rows.where((r) => r.putBack).length;
    final returned = b.rows.where((r) => r.cameBack).length - putBack;
    // Posted visas with no travelling dates: tracking cannot count
    // them, so they are named here at once, not left to be found.
    final missingDates = _service == 'visa'
        ? b.rows.where((r) => r.posted && r.missingTravelDates).length
        : 0;
    final checks = _stuckCount + _manualCount + _accountsCount;
    final datesOpen = _datesOpen ?? roomy, syncOpen = _syncOpen ?? roomy;
    final all = [
      // Big red alert with the count (owner, 21 Dec): a posted visa
      // without travelling dates cannot be tracked, so it shouts.
      if (missingDates > 0)
        PostingNotice(
          key: const ValueKey('posting-missing-dates-alert'),
          loud: true,
          number: '$missingDates',
          short: 'posted visa${missingDates == 1 ? '' : 's'} '
              '${missingDates == 1 ? 'has' : 'have'} NO TRAVEL DATES',
          says: 'posted visa${missingDates == 1 ? '' : 's'} '
              '${missingDates == 1 ? 'has' : 'have'} NO TRAVEL DATES'
              // Only to a login that may set them.
              '${b.canPost || b.canSetDates ? ' — click a traveller and add '
                  'the dates in Edit' : ''}.',
          buttons: [
            (
              key: 'posting-missing-dates-open',
              label: 'See Posted',
              onPressed: _missingDates
            ),
          ],
          open: datesOpen,
          onFold: () => setState(() => _datesOpen = !datesOpen),
        ),
      if (returned + putBack + checks > 0)
        PostingNotice(
          key: const ValueKey('posting-sync-alert'),
          short: [
            if (returned > 0) '$returned came back',
            if (putBack > 0) '$putBack put back',
            if (_stuckCount > 0)
              '$_stuckCount still show${_stuckCount == 1 ? 's' : ''} Posted',
            if (_manualCount > 0) '$_manualCount to check',
            if (_accountsCount > 0) '$_accountsCount for Accounts',
          ].join(' · '),
          says: [
            if (returned > 0)
              '$returned $serviceLabel '
                  'row${returned == 1 ? '' : 's'} taken off '
                  'an invoice or agent account came back Unposted '
                  'by ${returned == 1 ? 'itself' : 'themselves'}'
                  '${putBack == 0 ? '' : ', and $putBack '
                      '${putBack == 1 ? 'was' : 'were'} put back by a '
                      'person'} — ready to post to the right account.'
            else if (putBack > 0)
              '$putBack $serviceLabel '
                  'row${putBack == 1 ? ' was' : 's were'} put back '
                  'to Unposted by a person — ready to post to the '
                  'right account.',
            if (_stuckCount > 0)
              '$_stuckCount old $serviceLabel '
                  'row${_stuckCount == 1 ? ' still shows' : 's still '
                      'show'} Posted although taken off the '
                  'invoice (from before automatic sync).',
            if (_manualCount > 0)
              '$_manualCount $serviceLabel '
                  'row${_manualCount == 1 ? ' needs' : 's need'} '
                  'a manual check — nothing is changed '
                  'for ${_manualCount == 1 ? 'it' : 'them'} until a '
                  'person checks.',
            if (_accountsCount > 0)
              '$_accountsCount $serviceLabel '
                  'row${_accountsCount == 1 ? ' needs' : 's need'} '
                  'Accounts: the vendor bill is paid or in a '
                  'closed month.',
          ].join(' '),
          buttons: [
            if (returned + putBack > 0)
              (
                key: 'posting-sync-alert-view',
                label: 'See Unposted',
                onPressed: _returnedRows
              ),
            if (checks > 0)
              (
                key: 'posting-sync-alert-check',
                label: 'Review',
                onPressed: _busy ? null : _stuckRows
              ),
          ],
          open: syncOpen,
          onFold: () => setState(() => _syncOpen = !syncOpen),
        ),
    ];
    if (phone || all.length < 2 || datesOpen || syncOpen) return all;
    final need = [for (final n in all) n.lineWidth];
    return need[0] + AppSpace.sm + need[1] > width
        ? all
        : [
            Row(children: [
              Expanded(flex: need[0].round(), child: all[0]),
              const SizedBox(width: AppSpace.sm),
              Expanded(flex: need[1].round(), child: all[1]),
            ]),
          ];
  }

  /// Search first and big (owner, 22 Dec): find a traveller by name at
  /// once. Beside it whose rows are shown, and the sheet that comes in.
  Widget _searchLine(PostingBoard b,
      {required bool phone, required bool roomy, required double width}) {
    final search = TextField(
      key: const ValueKey('posting-search'),
      controller: _searchText,
      focusNode: _search,
      decoration: InputDecoration(
          filled: true,
          isDense: !roomy,
          prefixIcon: const Icon(Icons.search, size: 24),
          prefixIconConstraints:
              const BoxConstraints(minWidth: 48, minHeight: 44),
          hintText: 'Search traveller name, passport, type, date  ( / )',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          contentPadding: EdgeInsets.symmetric(
              horizontal: 16, vertical: roomy ? 13 : 11)),
      onChanged: (_) => setState(() {}),
    );
    const label = 'Show account', all = 'All accounts';
    const icon = Icons.business_outlined;
    void only(String v) => setState(() => _agentFilter = v);
    final account = SearchPickerField(
      key: const ValueKey('posting-agent-filter'),
      label: label,
      hint: all,
      icon: icon,
      value: _agentFilter,
      noneLabel: all,
      options: _accounts(b),
      onChanged: only,
    );
    if (phone) {
      // One button beside the search until an account is chosen: from then
      // on its name stands under it, as what filters the rows is always
      // seen.
      return _agentFilter.isNotEmpty
          ? Column(
              children: [search, const SizedBox(height: 12), account])
          : Row(children: [
              Expanded(child: search),
              const SizedBox(width: AppSpace.sm),
              IconButton.outlined(
                key: const ValueKey('posting-agent-filter'),
                tooltip: label,
                style: IconButton.styleFrom(
                    fixedSize: const Size(44, 44),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    side: BorderSide(color: cc.lineStrong),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14))),
                onPressed: () async {
                  final v = await showSearchPicker(context,
                      options: _accounts(b),
                      title: label,
                      noneLabel: all,
                      icon: icon);
                  if (v != null && mounted) only(v);
                },
                icon: const Icon(icon, size: 20),
              ),
            ]);
    }
    final import = _importLine(b, phone: false);
    final find = Row(children: [
      Expanded(
        child: Row(children: [
          Flexible(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: search),
          ),
          const SizedBox(width: AppSpace.sm),
          SizedBox(width: width < 1300 ? 240 : 320, child: account),
        ]),
      ),
      if (width >= 1300) ...[
        const SizedBox(width: AppSpace.sm),
        _shortcuts(posts: b.canPost),
      ],
      if (width >= 900 && import != null) ...[
        const SizedBox(width: AppSpace.sm),
        import,
      ],
    ]);
    return width >= 900 || import == null
        ? find
        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            find,
            const SizedBox(height: 6),
            import,
          ]);
  }

  /// The template and the import; null for a login that brings no sheet.
  Widget? _importLine(PostingBoard b, {required bool phone}) {
    if (!b.canImport) return null;
    final template = OutlinedButton.icon(
      key: const ValueKey('posting-template'),
      onPressed: () => _template(b),
      style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 44),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: phone ? const EdgeInsets.symmetric(horizontal: 12) : null),
      icon: const Icon(Icons.download_outlined, size: 18),
      label: const Text('Template'),
    );
    final import = _stepButton(
      key: const ValueKey('posting-import'),
      primary: _view == 'all' || b.rows.isEmpty,
      onPressed: _busy ? null : _import,
      icon: Icons.upload_file_outlined,
      label: 'Import Excel or CSV',
    );
    return Row(mainAxisSize: MainAxisSize.min, children: [
      template,
      const SizedBox(width: AppSpace.sm),
      phone ? Expanded(child: import) : import,
    ]);
  }

  Widget _shortcuts({required bool posts}) => Tooltip(
        message: '/ search · Ctrl+A tick all shown · '
            '${posts ? 'Ctrl+Enter post · ' : ''}'
            'Esc clear ticks. Click a row to tick it; the pencil '
            'corrects it.',
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.keyboard_outlined, size: 16, color: cc.textTertiary),
          const SizedBox(width: 4),
          Text('Shortcuts', style: AppType.bodySmall(color: cc.textTertiary)),
        ]),
      );

  /// The work, in the order it is done. A step is a view of the rows plus
  /// the one thing to do with them. On a low window the steps are small
  /// and the other views stand behind them in a menu; on a phone all of
  /// them are in one line that is swiped.
  Widget _stepLine(int Function(String) count,
      {required int toFix,
      required bool phone,
      required bool roomy,
      required double width}) {
    void show(String view) => setState(() => _view = view);
    String label(String view) => '${_views[view]} ${count(view)}';
    final others = [
      for (final v in _views.keys)
        if (!_steps.any((st) => st.view == v)) v,
    ];
    final cards = [
      for (var n = 0; n < _steps.length; n++)
        _StepCard(
          key: ValueKey('posting-view-${_steps[n].view}'),
          number: n + 1,
          name: _steps[n].name,
          label: label(_steps[n].view),
          height: roomy ? null : phone ? 44 : 34,
          selected: _view == _steps[n].view,
          attention: _steps[n].view == 'failed' && toFix > 0,
          onTap: () => show(_steps[n].view),
        ),
    ];
    if (phone) {
      final all = [
        for (final st in _steps) st.view,
        ...others,
      ];
      return SwipedLine(selected: all.indexOf(_view), children: [
        ...cards,
        for (final v in others)
          FilterChip(
            key: ValueKey('posting-view-$v'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13.5),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            label: Text(label(v)),
            selected: _view == v,
            onSelected: (_) => show(v),
          ),
      ]);
    }
    if (roomy) {
      return width >= 900
          ? Row(children: [
              for (var n = 0; n < cards.length; n++) ...[
                if (n > 0)
                  Icon(Icons.chevron_right, size: 18, color: cc.textTertiary),
                Expanded(child: cards[n]),
              ],
            ])
          : Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in cards) SizedBox(width: 200, child: c),
            ]);
    }
    final other = others.contains(_view) ? _view : '';
    final menu = PopupMenuButton<String>(
      key: const ValueKey('posting-more-views'),
      tooltip: 'More views',
      position: PopupMenuPosition.under,
      onSelected: show,
      itemBuilder: (_) => [
        for (final v in others)
          CheckedPopupMenuItem(
              key: ValueKey('posting-view-$v'),
              value: v,
              checked: _view == v,
              child: Text(label(v))),
      ],
      child: _StepCard(
          name: 'MORE VIEWS',
          label: other.isEmpty ? 'More views' : label(other),
          height: 34,
          selected: other.isNotEmpty,
          attention: false,
          menu: true),
    );
    // As wide as their words; each arrow is worth less than a word.
    final need = [
      for (final c in cards) stepWidth(c.label),
      stepWidth(other.isEmpty ? 'More views' : label(other)),
    ];
    final free = width - need.fold(0.0, (a, w) => a + w);
    if (free < 5 * 4) {
      return Wrap(spacing: 6, runSpacing: 6, children: [...cards, menu]);
    }
    return Row(children: [
      for (final (i, c) in [...cards, menu].indexed) ...[
        if (i > 0)
          free >= 5 * 18 && i < cards.length
              ? Icon(Icons.chevron_right, size: 18, color: cc.textTertiary)
              : SizedBox(width: math.min(12, free / 5)),
        c,
      ],
    ]);
  }

  Widget _otherViews(int Function(String) count) => Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('MORE VIEWS', style: AppType.eyebrow(color: cc.textTertiary)),
          for (final v in _views.entries)
            if (!_steps.any((st) => st.view == v.key))
              FilterChip(
                key: ValueKey('posting-view-${v.key}'),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text('${v.value} ${count(v.key)}'),
                selected: _view == v.key,
                onSelected: (_) => setState(() => _view = v.key),
              ),
        ],
      );

  /// View More (owner, 22 Dec): the travellers also open on a whole new
  /// full-screen page where they stand clear, with the adjust buttons on
  /// top. Scrolling here stays as it is.
  Widget _viewMoreButton(PostingBoard b, int shown, {ButtonStyle? style}) =>
      FilledButton.tonalIcon(
        key: const ValueKey('posting-view-more'),
        onPressed: () => _viewMore(b),
        style: style,
        icon: const Icon(Icons.open_in_full, size: 18),
        label: Text('View More — all $shown '
            'traveller${shown == 1 ? '' : 's'} full screen'),
      );

  Widget _downloadButton(bool nothing, {ButtonStyle? style}) =>
      OutlinedButton.icon(
        key: const ValueKey('posting-download'),
        onPressed: nothing ? null : _download,
        style: style,
        icon: const Icon(Icons.download_outlined, size: 18),
        label: const Text('Download this view'),
      );

  /// What is looked at now and then: the check for stuck rows, what was
  /// reversed, what was imported.
  Widget _tools(PostingBoard b, {Widget? download}) => Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (download != null) ...[
            download,
            const SizedBox(width: AppSpace.sm),
          ],
          if (b.canPost)
            TextButton.icon(
              key: const ValueKey('posting-stuck-rows'),
              onPressed: _busy ? null : _stuckRows,
              icon: const Icon(Icons.fact_check_outlined, size: 16),
              label: const Text('Check stuck rows'),
            ),
          if (b.reversals.isNotEmpty)
            TextButton(
              key: const ValueKey('posting-reversals'),
              onPressed: _reversalHistory,
              child: Text('${b.reversals.length} reversed posting'
                  '${b.reversals.length == 1 ? '' : 's'}: who, when and why'),
            ),
          if (b.batches.firstOrNull case final last?)
            TextButton.icon(
              key: const ValueKey('posting-history-open'),
              onPressed: () => showImportHistory(context,
                  serviceLabel: kPostingServices[b.service] ?? b.service,
                  batches: b.batches),
              icon: const Icon(Icons.history, size: 16),
              label: Text(
                  'Last import: ${last.source.isEmpty ? 'file' : last.source}, '
                  '${dayOf(DateTime.tryParse(last.at))} by ${last.by}: '
                  '${last.valid} valid, ${last.invalid} failed, '
                  '${last.duplicates} already imported. '
                  '${b.batches.length} import'
                  '${b.batches.length == 1 ? '' : 's'} in the history.',
                  key: const ValueKey('posting-history')),
            ),
        ],
      );

  Widget _list(PostingBoard b, List<PostingRow> shown) => shown.isEmpty
      ? Align(
          alignment: const Alignment(0, -0.6),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.md),
            child: Text(
                b.rows.isEmpty
                    ? 'Nothing imported yet. Download the template, '
                        'fill it, then press Import Excel or CSV.'
                    : 'No rows in this view.',
                key: const ValueKey('posting-empty')),
          ))
      : _Table(
          board: b,
          columns: tableColumns(b),
          rows: shown,
          picked: _picked,
          onTick: (r) => setState(() => _picked.contains(r.id)
              ? _picked.remove(r.id)
              : _picked.add(r.id)),
          onTickAll: _tickAllShown,
          onEdit: b.canImport ? _edit : null,
          onView: _viewRow,
          onPayments: _payments,
          onReverse: b.canPost ? _reverse : null,
          onInvoice: b.canPost ? _toInvoice : null,
          locked: _busy,
          deleteIsReal: b.canDelete,
          onDelete:
              b.canDelete ? _deleteRow : (b.canImport ? _rejectRow : null),
        );

  /// The bar under the list: what is ticked and what to do with it. It
  /// never scrolls away. On a phone it keeps the ticks and the button that
  /// posts; the rest opens over them with a press on the ticks.
  Widget _bar(PostingBoard b, List<PostingRow> shown, {required bool phone}) {
    final picked = _pickedRows;
    final total = picked.fold<num>(0, (a, r) => a + r.salePkr);
    final away = _away(picked, shown);
    // One above the other: the buttons keep their places beside them.
    final ticks = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${picked.length} ticked · ${moneyPkr(total)}',
              key: const ValueKey('posting-picked'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.body(color: cc.textPrimary)
                  .copyWith(height: 1.2, fontWeight: FontWeight.w600)),
          if (away.isNotEmpty)
            Text(away,
                key: const ValueKey('posting-picked-away'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _awayStyle.copyWith(height: 1.2)),
        ]);
    final waiting = _busy
        ? const Padding(
            padding: EdgeInsets.symmetric(horizontal: AppSpace.smd),
            child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2)),
          )
        : null;
    final post = b.canPost
        ? _stepButton(
            key: const ValueKey('posting-post'),
            primary: _view != 'all' && _view != 'unallocated',
            onPressed: _busy ? null : _post,
            icon: Icons.point_of_sale_outlined,
            label: 'Post to account',
          )
        : Text('Accounts posts allocated rows.',
            style: AppType.bodySmall(color: cc.textSecondary));
    final account = SearchPickerField(
      key: const ValueKey('posting-agent'),
      label: 'Agent or customer',
      hint: 'Choose an account',
      icon: Icons.business_outlined,
      value: _agentId,
      options: _accounts(b),
      onChanged: (v) => setState(() {
        _agentId = v;
        _agent.text = [
          for (final a in [...b.agents, ...b.customers])
            if (a.id == v) a.name,
        ].firstOrNull ?? '';
      }),
    );
    final others = [
      if (b.canImport) ...[
        _stepButton(
          key: const ValueKey('posting-allocate'),
          primary: _view == 'unallocated',
          onPressed: _busy ? null : _allocate,
          icon: Icons.person_add_alt_outlined,
          label: 'Allocate',
        ),
        TextButton(
          key: const ValueKey('posting-reject'),
          onPressed: _busy ? null : _reject,
          style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
          child: const Text('Set aside'),
        ),
      ],
      if (b.canDelete)
        TextButton.icon(
          key: const ValueKey('posting-delete-picked'),
          onPressed: _busy ? null : _deleteRows,
          style: TextButton.styleFrom(
              minimumSize: const Size(0, 44),
              foregroundColor: Theme.of(context).colorScheme.error),
          icon: const Icon(Icons.delete_outline, size: 18),
          label: const Text('Delete'),
        ),
    ];
    final more = b.canImport || b.canDelete;
    return Container(
      key: const ValueKey('posting-bar'),
      decoration: BoxDecoration(
          color: cc.surface,
          border: Border(top: BorderSide(color: cc.lineStrong))),
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: 4),
      child: phone
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                  if (more && _barOpen) ...[
                    if (b.canImport) ...[
                      const SizedBox(height: 6),
                      account,
                      const SizedBox(height: 6),
                    ],
                    Wrap(spacing: AppSpace.sm, children: others),
                  ],
                  Row(children: [
                    Expanded(
                      child: InkWell(
                        key: const ValueKey('posting-bar-more'),
                        onTap: !more
                            ? null
                            : () => setState(() => _barOpen = !_barOpen),
                        child: SizedBox(
                          height: 44,
                          child: Row(children: [
                            Flexible(child: ticks),
                            if (more)
                              Icon(
                                  _barOpen
                                      ? Icons.expand_more
                                      : Icons.expand_less,
                                  size: 20,
                                  color: cc.textSecondary),
                            ?waiting,
                          ]),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    b.canPost ? post : Flexible(child: post),
                  ]),
                ])
          : Row(children: [
              Expanded(
                child: Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                            color: cc.mist,
                            borderRadius:
                                BorderRadius.circular(AppRadius.sm)),
                        child: ticks,
                      ),
                      if (b.canImport) SizedBox(width: 260, child: account),
                      ...others,
                    ]),
              ),
              ?waiting,
              const SizedBox(width: AppSpace.sm),
              post,
            ]),
    );
  }
}

/// The columns that identify a row: the import template's columns in
/// the template's order (for a visa: name, passport, visa type,
/// gender), then any other required field. The table and the import
/// check show these, so they match the sheet staff fill in.
@visibleForTesting
List<PostingField> keyFields(PostingBoard board) {
  final byLabel = {for (final f in board.fields) f.label: f};
  final out = <PostingField>[];
  for (final h in board.template.isEmpty ? const <String>[] : board.template.first) {
    final f = byLabel[h];
    if (f != null && !out.contains(f)) out.add(f);
  }
  for (final f in board.fields) {
    if (f.required && !out.contains(f)) out.add(f);
  }
  return out;
}

/// The columns of the main list: the server's, else the template's first
/// five. The nights of a hotel stand under its check-out.
@visibleForTesting
List<PostingField> tableColumns(PostingBoard board) {
  final sent = board.columns.table;
  if (sent.isEmpty) return keyFields(board).take(5).toList();
  return sent.any((f) => f.key == 'checkOut')
      ? [for (final f in sent) if (f.key != 'nights') f]
      : sent;
}

/// The columns of View More, which has the whole screen: the server's
/// longer list, else those of the main list.
@visibleForTesting
List<PostingField> wideColumns(PostingBoard board) =>
    board.columns.wide.isEmpty ? tableColumns(board) : board.columns.wide;

/// What the check of a sheet shows of each row, unless it says so itself:
/// the main list's columns; from a server without lists the template's,
/// then what the check always showed (empty values are left out of each
/// line anyway).
List<PostingField> checkColumns(PostingBoard board) =>
    board.columns.table.isNotEmpty
        ? board.columns.table
        : {...keyFields(board), ...board.fields.take(4)}.take(6).toList();

/// The amber badges of what a sheet said and the import could not take:
/// `Guests "2 adults" not read; fill in later.` is "Not read: Guests", a
/// second trip on a passport that is there is "Same passport", another
/// guest under one confirmation number "Same confirmation". The whole
/// sentence stands in the tooltip and in the entry's window.
@visibleForTesting
List<String> noteBadges(List<String> notes) {
  final unread = <String>[], other = <String>[];
  for (final n in notes) {
    final what = RegExp(r'^(.+?) ".*" not read').firstMatch(n)?.group(1);
    what != null
        ? unread.add(what)
        : other.add(switch (n) {
            _ when n.startsWith('Same passport as ') ||
                n.startsWith('This passport is on another row ') =>
              'Same passport',
            _ when n.startsWith('Confirmation number ') &&
                n.contains(' is on another row ') =>
              'Same confirmation',
            _ => n.split(RegExp(r'[.,;:](\s|$)| \(')).first,
          });
  }
  return [
    if (unread.isNotEmpty) 'Not read: ${unread.join(', ')}',
    ...other,
  ];
}

typedef _Width = ({double room, double whole});

class _Table extends StatefulWidget {
  const _Table({
    required this.board,
    required this.columns,
    this.fullPage = false,
    required this.rows,
    required this.picked,
    required this.onTick,
    required this.onTickAll,
    required this.onEdit,
    required this.onView,
    required this.onPayments,
    required this.onReverse,
    this.onInvoice,
    required this.onDelete,
    this.deleteIsReal = false,
    this.locked = false,
  });

  /// An answer is awaited: the buttons of the rows wait for it too. A row
  /// can be ticked meanwhile.
  final bool locked;

  /// True when [onDelete] removes the row for good (the CEO); false
  /// when it only sets the row aside as Rejected, so the icon and its
  /// words say which (owner, 22 Dec: delete looked like delete but
  /// only set aside).
  final bool deleteIsReal;

  final PostingBoard board;

  /// The facts of a row, before its agent, sale and status.
  final List<PostingField> columns;

  /// View More: the list has the screen to itself.
  final bool fullPage;
  final List<PostingRow> rows;
  final Set<String> picked;
  final void Function(PostingRow) onTick;
  final VoidCallback onTickAll;
  final void Function(PostingRow)? onEdit;
  final void Function(PostingRow) onView;
  final void Function(PostingRow) onPayments;
  final void Function(PostingRow)? onReverse;

  /// Opens the invoice of a row that was added on it, in place of
  /// [onReverse].
  final void Function(PostingRow)? onInvoice;
  final void Function(PostingRow)? onDelete;

  @override
  State<_Table> createState() => _TableState();
}

class _TableState extends State<_Table> {
  /// How far the table is swiped to the side.
  final _across = ScrollController();

  @override
  void dispose() {
    _across.dispose();
    super.dispose();
  }

  /// What stays free on each side of a cell.
  static const _side = 6.0;

  static TextStyle _cellStyle({bool head = false}) =>
      AppType.bodySmall(color: head ? cc.textSecondary : cc.textPrimary)
          .copyWith(height: 1.25, fontWeight: head ? FontWeight.w700 : null);

  /// How wide a cell has to be for [text] on one line, or on [lines] with
  /// no word of it broken.
  static double _fits(String text, {bool head = false, int lines = 1}) {
    final p = TextPainter(
        text: TextSpan(text: text, style: _cellStyle(head: head)),
        textDirection: TextDirection.ltr,
        maxLines: lines)
      ..layout();
    var w = p.width.ceilToDouble();
    if (lines > 1) {
      w = p.minIntrinsicWidth.ceilToDouble();
      for (p.layout(maxWidth: w); p.didExceedMaxLines && w < 200;) {
        p.layout(maxWidth: w += 6);
      }
    }
    p.dispose();
    return w + 2 * _side;
  }

  /// How many letters wide [v] is on two lines: broken at the space
  /// nearest to its middle.
  static int _halves(String v) {
    final mid = v.length ~/ 2;
    var best = v.length;
    for (final at in [v.lastIndexOf(' ', mid), v.indexOf(' ', mid)]) {
      if (at > 0) best = math.min(best, math.max(at, v.length - at - 1));
    }
    return best;
  }

  /// How a column of names is drawn: its width when there is room, and the
  /// width every name is read whole at on two lines. [of] says the name of
  /// a row.
  _Width _names(String label, bool phone, String Function(PostingRow) of) {
    // The few that need the most room by their letters, then measured. Of
    // every row, shown or not: the columns stand still while somebody
    // searches.
    final longest = <(int, String)>[];
    for (final r in widget.board.rows) {
      final v = of(r), n = _halves(v);
      if (longest.length == 6 && n <= longest.last.$1 ||
          longest.contains((n, v))) {
        continue;
      }
      if (longest.length == 6) longest.removeLast();
      longest
        ..add((n, v))
        ..sort((a, b) => b.$1.compareTo(a.$1));
    }
    var whole =
        math.max(phone ? 132.0 : 60.0, _fits(label, head: true, lines: 2));
    for (final (_, v) in longest) {
      // A little over: another name of as many letters can be wider.
      whole = math.max(whole, math.min(220, _fits(v, lines: 2) + 4));
    }
    return (room: math.max(150, whole), whole: whole);
  }

  /// The same for a fact: a date and a count stand on one line.
  _Width _widthOf(PostingField f, bool phone) {
    if (f.type == 'date') return (room: 120, whole: 95);
    if (f.type != 'int') return _names(f.label, phone, (r) => r.shown(f.key));
    final w = math.max(
        phone ? 92.0 : 60.0, _fits(f.label, head: true, lines: 2));
    return (room: math.max(92, w), whole: w);
  }

  @override
  Widget build(BuildContext context) {
    final _Table(
      :board, :fullPage, :rows, :picked, :locked, :deleteIsReal, //
      :onTick, :onTickAll, :onEdit, :onView, :onPayments, :onReverse, //
      :onInvoice, :onDelete,
    ) = widget;
    final cols = widget.columns;
    final ownNights = cols.any((f) => f.key == 'nights');
    // The table fits the screen it is on (owner, 22 Dec: View More
    // was stuck, spaces everywhere, not the whole screen). Columns
    // keep their full widths on a wide screen and share out extra room
    // to Status/Reason. On a narrow one they are as wide as it takes to
    // read a name and a passport number whole; what has no room then is
    // swiped, with the mouse too, under the buttons of the rows, which
    // stay at the right edge.
    return LayoutBuilder(builder: (context, box) {
      final avail = box.maxWidth.isFinite ? box.maxWidth : 1600.0;
      // A phone shows a few columns at a time, whatever their widths: a
      // name, a passport number and a badge are read there in one piece.
      final phone = MediaQuery.sizeOf(context).width < 700;
      final names = [
        for (final f in cols) _widthOf(f, phone),
        _names('Agent', phone, (r) => r.agentName),
      ];
      // A row's number in its sheet and an amount are never cut: one
      // digit less is another number. No digit is wider than a 4.
      final line = math.max(
          41.0, board.rows.any((r) => r.line > 999) ? _fits('4444') : 0.0);
      final most = board.rows
          .fold<num>(0, (most, r) => math.max(most, r.salePkr));
      final sale = math.max(_fits('Sale (PKR)', head: true, lines: 2),
          _fits(money(most).replaceAll(RegExp(r'\d'), '4')));
      // What is posted has no reason why not, and more to its status.
      final done = rows.isNotEmpty && rows.every((r) => r.posted);
      // Where nothing on show is posted there is no number of an invoice.
      final ref = rows.any((r) => r.posted)
          ? 100.0
          : _fits('Posting reference', head: true, lines: 2);
      // Three buttons, and the line that sets them off. On a phone each is
      // a finger wide, as the tick is: the eye and the bin are neighbours.
      final edge = phone ? 44.0 : 32.0, buttons = 3 * edge + 1;
      final tick = phone ? 44.0 : 40.0;
      double sum(Iterable<double> all) => all.fold(0.0, (a, b) => a + b);
      // The least of the columns after the names: a reason is read whole
      // there, and of the status "Not allocated".
      List<double> least({required double status}) => [
            sale, done ? 86 : 168, status, ref, buttons,
          ];
      final off = tick + line + sum([for (final n in names) n.whole]) +
          sum(least(status: done ? 203 : 133)) + 5 - avail;
      // A page of its own that has to be swiped all the same shows every
      // status whole. Beside the menu each step counts.
      const everyStatus = 229.0;
      final swiped = fullPage && off > 0;
      // tick, row, fields…, agent, sale, reason, status, ref, actions
      final w = <double>[
        tick, line,
        for (final n in names) n.whole,
        ...least(
            status: phone
                ? 170
                : swiped
                    ? everyStatus
                    : done ? 203 : 133),
      ];
      final reason = w.length - 4, status = w.length - 3;
      var free = avail - sum(w) - 5;
      if (free > 0) {
        final more = math.min(free, math.max(0.0, everyStatus - w[status]));
        w[status] += more;
        free -= more;
        // Then what each column likes to have, and the rest to the badges.
        final likes = <double>[
          44, 48, for (final n in names) n.room, 100, done ? 120 : 260,
          done ? 360 : 240, 180, buttons,
        ];
        final wish = [
          for (final (i, l) in likes.indexed) math.max(0.0, l - w[i]),
        ];
        final share = math.min(1.0, free / math.max(1, sum(wish)));
        for (final (i, x) in wish.indexed) {
          w[i] += x * share;
        }
        free -= sum(wish) * share;
        w[status] += free * 0.6;
        w[reason] += free * 0.4;
      }
      final wTick = w[0], wRow = w[1];
      final wAgent = w[2 + cols.length];
      final wSale = w[3 + cols.length];
      final wReason = w[reason];
      final wStatus = w[status];
      final wRef = w[6 + cols.length];
      final wActions = w[7 + cols.length];
      final width = sum(w) + 5;
    // The buttons of a row, at the right edge of a laptop's list wherever
    // it is swiped to. A phone has no room for them beside a name.
    Widget fixed(Color ground, [Widget? child]) => phone
        ? SizedBox(width: wActions, child: child)
        : ListenableBuilder(
            listenable: _across,
            builder: (_, child) => Transform.translate(
                offset: Offset(
                    math.min(
                        0,
                        avail - width +
                            (_across.hasClients ? _across.offset : 0)),
                    0),
                child: child),
            child: Material(
              color: width > avail ? ground : Colors.transparent,
              child: Container(
                  width: wActions,
                  height: double.infinity,
                  decoration: width > avail
                      ? BoxDecoration(
                          border: Border(left: BorderSide(color: cc.line)))
                      : null,
                  child: child),
            ),
          );
    final paper = Theme.of(context).scaffoldBackgroundColor;
    Widget button(String key, String tip, IconData icon,
            VoidCallback? onPressed, {Color? color}) =>
        IconButton(
            key: ValueKey(key),
            style: IconButton.styleFrom(
                minimumSize: Size(edge, phone ? edge : 36),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap),
            padding: EdgeInsets.zero,
            constraints: BoxConstraints.tightFor(
                width: edge, height: phone ? edge : 36),
            tooltip: tip,
            icon: Icon(icon, size: 18, color: color),
            onPressed: onPressed);
    Widget cell(double w, Widget child, {bool right = false}) => SizedBox(
        width: w,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: _side),
          child: Align(
              alignment:
                  right ? Alignment.centerRight : Alignment.centerLeft,
              child: !right
                  ? child
                  : DefaultTextStyle.merge(
                      textAlign: TextAlign.right, child: child)),
        ));
    Widget txt(String s, {bool head = false, int lines = 1}) => Text(s,
        maxLines: head ? 2 : lines,
        overflow: TextOverflow.ellipsis,
        style: _cellStyle(head: head));
    // What a row says for [f]. The nights of a hotel stand under its
    // check-out where they have no column.
    Widget fact(PostingRow r, PostingField f) {
      final v = r.shown(f.key);
      final nights = f.key == 'checkOut' && !ownNights ? r.nights : null;
      if (nights == null) {
        return f.type == 'int'
            ? txt(v.isEmpty ? '—' : v)
            : txt(v, lines: f.type == 'date' ? 1 : 2);
      }
      return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            txt(v),
            Text(nightsWords(nights),
                key: ValueKey('posting-nights-${r.id}'),
                maxLines: 1,
                style: AppType.bodyDense(color: cc.textTertiary)),
          ]);
    }

    // Every unposted row on show can be ticked, failed and rejected
    // ones too, so the top tick is never dead in the Failed view and
    // marks all (owner, 22 Dec); same rule as _tickAllShown.
    final open = rows.where((r) => !r.posted).toList();
    VoidCallback? press(void Function(PostingRow) what, PostingRow r) =>
        locked ? null : () => what(r);
    return ScrollConfiguration(
      // A mouse drag swipes the table too (owner, 22 Dec: swipe
      // did not work); the wheel and touch already did.
      behavior: ScrollConfiguration.of(context).copyWith(dragDevices: {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      }),
      child: Scrollbar(
      controller: _across,
      child: SingleChildScrollView(
        controller: _across,
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: width,
          child: Column(children: [
            Container(
              // The top tick is as high as a finger, and its line under it.
              height: phone ? 45 : 40,
              decoration: BoxDecoration(
                  color: cc.mist,
                  border: Border(bottom: BorderSide(color: cc.lineStrong))),
              child: Row(children: [
                // As wide as the red mark at the start of a row, so that a
                // heading stands over its column.
                const SizedBox(width: 5),
                SizedBox(
                  width: wTick,
                  child: Checkbox(
                    key: const ValueKey('posting-tick-all'),
                    value: open.isNotEmpty &&
                        open.every((r) => picked.contains(r.id)),
                    onChanged: open.isEmpty ? null : (_) => onTickAll(),
                  ),
                ),
                cell(wRow, txt('Row', head: true)),
                for (final (i, f) in cols.indexed)
                  cell(w[2 + i], txt(f.label, head: true)),
                cell(wAgent, txt('Agent', head: true)),
                cell(wSale, txt('Sale (PKR)', head: true), right: true),
                cell(wReason, txt('Reason for not posting', head: true)),
                cell(wStatus, txt('Status', head: true)),
                cell(wRef, txt('Posting reference', head: true)),
                fixed(cc.mist),
              ]),
            ),
            Expanded(
              child: ListView.builder(
                itemExtent: 46,
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  final r = rows[i];
                  final on = picked.contains(r.id);
                  final noDates =
                      board.service == 'visa' && r.missingTravelDates;
                  final notes = r.openNotes(board.fields);
                  return InkWell(
                    key: ValueKey('posting-row-${r.id}'),
                    onTap: r.posted ? press(onView, r) : () => onTick(r),
                    child: Container(
                      decoration: BoxDecoration(
                          color: on ? cc.ink50 : null,
                          border: Border(
                              left: BorderSide(
                                  color: noDates ? cc.error : Colors.transparent,
                                  width: 5),
                              bottom: BorderSide(color: cc.line))),
                      child: Row(children: [
                        SizedBox(
                          width: wTick,
                          child: r.posted
                              ? Icon(Icons.check_circle,
                                  size: 18, color: cc.success)
                              : Checkbox(
                                  value: on, onChanged: (_) => onTick(r)),
                        ),
                        cell(wRow, txt('${r.line}')),
                        for (final (i, f) in cols.indexed)
                          cell(w[2 + i], fact(r, f)),
                        cell(
                            wAgent,
                            txt(r.agentName.isEmpty ? '—' : r.agentName,
                                lines: 2)),
                        cell(wSale,
                            txt(r.salePkr > 0 ? money(r.salePkr) : '—'),
                            right: true),
                        cell(
                            wReason,
                            r.posted
                                ? const SizedBox.shrink()
                                : _BadgeLines([
                                    if (r.linkCheck.isNotEmpty)
                                      postingBadge('Check manually'),
                                    if (r.postError.isNotEmpty)
                                      postingBadge('Posting failed'),
                                    if (r.reasons.isEmpty)
                                      postingBadge('Ready for posting'),
                                    for (final x in r.reasons) postingBadge(x),
                                    if (r.errors.isNotEmpty)
                                      Text(r.errors.join(' '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppType.bodyDense(
                                                  color: cc.error)
                                              .copyWith(
                                                  fontWeight: FontWeight.w600)),
                                    if (r.missing.isNotEmpty)
                                      StatusChip.followUp('To fill in later: '
                                          '${r.missing.join(', ')}'),
                                    for (final x in noteBadges(notes))
                                      StatusChip.followUp(x),
                                  ],
                                    tip: [
                                      if (r.linkCheck.isNotEmpty) r.linkCheck,
                                      ...r.reasons,
                                      if (r.missing.isNotEmpty)
                                        'To fill in later: '
                                            '${r.missing.join(', ')}',
                                      ...notes,
                                      if (r.postError.isNotEmpty) r.postError,
                                      ...r.errors,
                                    ])),
                        cell(
                            wStatus,
                            _BadgeLines([
                              if (r.failed)
                                postingBadge(r.importStatus)
                              else ...[
                                // What waits for its travel dates says so
                                // first, in the red it has everywhere.
                                if (noDates) ...[
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: MissingTravelDatesBadge(
                                        key: ValueKey(
                                            'posting-no-dates-${r.id}'),
                                        incomplete: r.travelDatesIncomplete),
                                  ),
                                  // Before the badge the green tick says too.
                                  if (r.payment.isNotEmpty)
                                    postingBadge(r.payment),
                                ],
                                // Posted says allocated already; the agent
                                // is in its own column.
                                if (!r.posted) postingBadge(r.allocation),
                                postingBadge(r.posting),
                                if (!r.posted && r.reversals.isNotEmpty)
                                  Tooltip(
                                    message: [
                                      for (final x in r.reversals)
                                        '${x.invoice} reversed by ${x.by}: ${x.reason}',
                                    ].join('\n'),
                                    child: StatusChip.sent('Reversed'),
                                  ),
                                if (!noDates && r.payment.isNotEmpty)
                                  postingBadge(r.payment),
                              ],
                            ],
                                tip: r.failed
                                    ? r.errors
                                    : [
                                        if (!r.posted) r.allocation,
                                        r.posting,
                                        for (final x in r.reversals)
                                          '${x.invoice} reversed by ${x.by}: ${x.reason}',
                                        r.payment,
                                      ])),
                        cell(
                            wRef,
                            r.posted
                                ? Tooltip(
                                    message: 'Posted ${dayOf(DateTime.tryParse(r.postedAt))} '
                                        'by ${r.postedBy} (${r.postingRef}). '
                                        'Paid ${moneyPkr(r.paidPkr)}.',
                                    child: txt(r.invoice, lines: 2))
                                : txt('—')),
                        fixed(
                            on ? cc.ink50 : paper,
                            Row(children: [
                              button('posting-view-${r.id}', 'View entry',
                                  Icons.visibility_outlined, press(onView, r)),
                              if (r.posted) ...[
                                button(
                                    'posting-pay-${r.id}',
                                    'Payments on ${r.invoice}',
                                    Icons.payments_outlined,
                                    press(onPayments, r)),
                                if (r.viaInvoice) ...[
                                  if (onInvoice != null)
                                    button(
                                        'posting-invoice-${r.id}',
                                        'Open invoice ${r.invoice}',
                                        Icons.receipt_long_outlined,
                                        press(onInvoice, r)),
                                ] else if (onReverse != null)
                                  r.paidPkr == 0
                                      ? button(
                                          'posting-reverse-${r.id}',
                                          'Reverse posting ${r.invoice}',
                                          Icons.undo,
                                          press(onReverse, r))
                                      : button(
                                          'posting-reverse-${r.id}',
                                          'Money was received on this '
                                              'invoice: reverse the receipt '
                                              'first',
                                          Icons.undo,
                                          null),
                              ] else ...[
                                if (onEdit != null)
                                  button('posting-edit-${r.id}', 'Edit this row',
                                      Icons.edit_outlined, press(onEdit, r)),
                                if (onDelete != null)
                                  button(
                                      'posting-delete-${r.id}',
                                      deleteIsReal
                                          ? 'Delete this row'
                                          : 'Set aside as Rejected '
                                              '(nothing is deleted)',
                                      deleteIsReal
                                          ? Icons.delete_outline
                                          : Icons.block,
                                      press(onDelete, r),
                                      color: deleteIsReal
                                          ? Theme.of(context).colorScheme.error
                                          : null),
                              ],
                            ])),
                      ]),
                    ),
                  );
                },
              ),
            ),
          ]),
        ),
      ),
      ),
    );
    });
  }
}

/// The badges of a row in its cell, on two lines, so that they are read
/// without swiping the cell. What finds no room there is counted ("+1");
/// [tip] says all of it, a line each.
class _BadgeLines extends StatelessWidget {
  const _BadgeLines(this.badges, {required this.tip});
  final List<Widget> badges;
  final List<String> tip;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tip.where((s) => s.isNotEmpty).join('\n'),
        child: ClipRect(
          child: DefaultTextStyle.merge(
            // Low enough for two of them in a row of the list.
            style: const TextStyle(height: 1.2),
            child: CustomMultiChildLayout(
              delegate: _TwoLines(badges.length),
              children: [
                for (final (i, b) in badges.indexed)
                  LayoutId(id: i, child: b),
                for (var n = 1; n < badges.length; n++)
                  LayoutId(
                      id: -n,
                      child: Text('+$n',
                          style: AppType.bodyDense(color: cc.textSecondary)
                              .copyWith(fontWeight: FontWeight.w700))),
              ],
            ),
          ),
        ),
      );
}

/// Sets [count] badges, numbered from 0, on two lines, and behind the
/// last one that fits how many are left out: -1 is "+1".
class _TwoLines extends MultiChildLayoutDelegate {
  _TwoLines(this.count);
  final int count;

  static const _gap = 4.0, _between = 2.0, _more = 22.0;

  @override
  void performLayout(Size size) {
    final badges = [
      for (var i = 0; i < count; i++)
        // Behind a badge that fills its line there is still room for the
        // number of those left out.
        layoutChild(
            i,
            BoxConstraints(
                maxWidth: size.width - (i > 0 && count > 2 ? _more : 0),
                maxHeight: i == 0 && count == 1 ? size.height : size.height / 2)),
    ];
    final more = [
      for (var n = 1; n < count; n++)
        layoutChild(-n, BoxConstraints.loose(size)),
    ];

    final at = <(double, int)>[];
    var x = 0.0, line = 0;
    for (final b in badges) {
      if (x > 0 && x + b.width > size.width) {
        if (line == 1) break;
        line = 1;
        x = 0;
      }
      at.add((x, line));
      x += b.width + _gap;
    }
    while (at.length < count &&
        at.last.$1 > 0 &&
        x + more[count - at.length - 1].width > size.width) {
      x = at.removeLast().$1;
    }

    final high = [
      for (final l in [0, 1])
        [
          for (final (i, p) in at.indexed)
            if (p.$2 == l) badges[i].height,
        ].fold(0.0, math.max),
    ];
    final all = high[0] + (high[1] == 0 ? 0 : _between + high[1]);
    final top = (size.height - all) / 2;
    double y(int l, double height) =>
        top + (l == 0 ? 0 : high[0] + _between) + (high[l] - height) / 2;
    final out = Offset(size.width, size.height);
    for (final (i, b) in badges.indexed) {
      positionChild(
          i,
          i < at.length
              ? Offset(at[i].$1, y(at[i].$2, b.height))
              : out);
    }
    for (final (i, m) in more.indexed) {
      positionChild(-i - 1,
          i + 1 == count - at.length ? Offset(x, y(at.last.$2, m.height)) : out);
    }
  }

  @override
  bool shouldRelayout(_TwoLines old) => old.count != count;
}

/// Shows the invoice [number] as Invoices & Receipts has it, and hands
/// back what [show] does; null when it is not to be found there.
Future<T?> _withInvoice<T>(WidgetRef ref, String number,
    Future<T> Function(InvoiceDoc doc) show) async {
  // Nothing on this screen shows the invoices or the ledger, and a
  // list nobody listens to does not load: its reader waits for ever.
  // Invoices & Receipts has both open under its editor.
  final lists = [
    ref.listenManual(invoicesProvider, (_, _) {}),
    ref.listenManual(finTxnsProvider, (_, _) {}),
  ];
  try {
    final doc = (await ref.read(invoicesProvider.future))
        .where((d) => d.number == number)
        .firstOrNull;
    return doc == null ? null : await show(doc);
  } finally {
    for (final l in lists) {
      l.close();
    }
  }
}

/// Why the invoice [number] is not on show, in words.
String _invoiceNotRead(Object e, String number) =>
    '$e'.contains('permission-denied')
        ? 'Your login may not open invoice $number. Ask Accounts.'
        : 'Invoice $number could not be read. Check your connection and try '
            'again.';

/// Opens invoice [number] in its editor the way Invoices & Receipts does:
/// true when it was saved there, null when it is not to be found.
Future<bool?> _invoiceEditor(
        BuildContext context, WidgetRef ref, String number) =>
    _withInvoice(ref, number, (doc) async {
      var saved = false;
      if (!context.mounted) return saved;
      await showInvoiceEditor(context, ProviderScope.containerOf(context),
          existing: doc,
          partyType: doc.partyType,
          onSaved: (_) async => saved = true);
      return saved;
    });

/// "Reverse posting?": what goes out with it and what stays, with the
/// sums the list knows, and the reason. Gives the reason back.
class _ReverseDialog extends StatefulWidget {
  const _ReverseDialog({required this.rows, required this.costs});

  /// Every row of the invoice.
  final List<PostingRow> rows;

  /// Opens the invoice's Costs and vendors; null when it has no such
  /// invoice.
  final Future<bool?> Function(BuildContext context) costs;

  @override
  State<_ReverseDialog> createState() => _ReverseDialogState();
}

class _ReverseDialogState extends State<_ReverseDialog> {
  final _reason = TextEditingController();
  bool _notFound = false;
  String get _why => _reason.text.trim();
  bool get _ready => _why.length >= 4;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  /// "Taken out with it: 2 vendor bills, PKR 240,000 (…)."; '' when the
  /// posting raised none.
  String get _bills {
    final bills = <String>{}, owed = <String, num>{};
    for (final r in widget.rows) {
      if (r.costBill.isEmpty) continue;
      bills.add(r.costBill);
      owed.update(r.costVendor, (a) => a + r.costPkr,
          ifAbsent: () => r.costPkr);
    }
    if (bills.isEmpty) return '';
    final one = owed.length == 1;
    return 'Taken out with it: ${bills.length} vendor '
        'bill${bills.length == 1 ? '' : 's'}, '
        '${moneyPkr(owed.values.fold<num>(0, (a, v) => a + v))} (${[
      for (final e in owed.entries)
        one ? e.key : '${e.key} ${moneyPkr(e.value)}',
    ].join(', ')}).';
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows, first = rows.first;
    final total = rows.fold<num>(0, (a, r) => a + r.salePkr);
    final small = AppType.bodySmall(color: cc.textPrimary);
    Widget says(String key, String words, [TextStyle? style]) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(words, key: ValueKey(key), style: style ?? small));
    return AlertDialog(
      title: Text('Reverse posting ${first.invoice}?'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  '${rows.length} row${rows.length == 1 ? '' : 's'}, '
                  '${moneyPkr(total)}, ${first.agentName}. The invoice '
                  'is cancelled, its sale leaves the agent\'s '
                  'account, and the rows go back to Allocated so '
                  'they can be corrected and posted again. Nothing '
                  'is deleted.',
                  key: const ValueKey('posting-reverse-summary')),
              if (_bills.isNotEmpty)
                says('posting-reverse-bills', _bills,
                    small.copyWith(fontWeight: FontWeight.w700)),
              says(
                  'posting-reverse-stays',
                  'Not taken out: a cost entered on this invoice in Costs '
                      'and vendors. It stays on the vendor\'s account. If '
                      'it is not owed any more, take it out there first.'),
              TextButton.icon(
                key: const ValueKey('posting-reverse-costs'),
                onPressed: () async {
                  final found = await widget.costs(context);
                  if (mounted) setState(() => _notFound = found == null);
                },
                icon: const Icon(Icons.price_change_outlined, size: 16),
                label: const Text('Costs and vendors'),
              ),
              if (_notFound)
                Text('Invoice ${first.invoice} was not found.',
                    style: AppType.bodySmall(color: cc.error)),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('posting-reverse-reason'),
                controller: _reason,
                autofocus: true,
                decoration: InputDecoration(
                    isDense: true,
                    labelText: 'Reason *',
                    helperText:
                        _ready ? null : 'Write the reason (4 letters or more)'),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) =>
                    _ready ? Navigator.pop(context, _why) : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
            key: const ValueKey('posting-reverse-confirm'),
            onPressed: _ready ? () => Navigator.pop(context, _why) : null,
            child: const Text('Reverse posting')),
      ],
    );
  }
}

/// What a save in an entry's window did: the words for it ('' when the
/// window showed them itself), and the entry as it is now, to show
/// until the list is read again.
class _Saved {
  const _Saved(this.message, this.row, {this.datesOnly = false});
  final String message;
  final PostingRow row;

  /// Only its travelling dates changed, so nothing else in the list is
  /// out of date.
  final bool datesOnly;
}

/// View one entry whole, and edit it in the same popup. Posted entries
/// are editable by Accounts staff, the Accounts Manager and the CEO
/// (board.canPost): account, selling rate, every detail and the vendor
/// cost; the server moves the invoice, sale voucher and vendor bill
/// with the entry, and keeps the correction in its history. A desk that
/// may set travelling dates (board.canSetDates) edits those of a posted
/// visa, and nothing else on it. Everyone else sees the detail only.
///
/// Only what was changed here is sent. The rate or the dates may have
/// been corrected elsewhere while this window was open; what it only
/// showed must not put the old ones back.
class _EntryDialog extends ConsumerStatefulWidget {
  const _EntryDialog(
      {required this.row,
      required this.board,
      required this.api,
      required this.travelApi});
  final PostingRow row;
  final PostingBoard board;
  final ServicePostingApi api;
  final VisaTravelApi travelApi;

  @override
  ConsumerState<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends ConsumerState<_EntryDialog> {
  /// The entry as it is saved: as the list had it, then as each save in
  /// this window left it.
  late PostingRow r = widget.row;

  /// Something was saved and the window stayed open (an entry that
  /// could not be posted).
  bool _kept = false;

  /// The list behind may be out of date: something was saved here, or a
  /// save was refused or got no answer. However the window is closed,
  /// the list must hear.
  bool _behind = false;

  /// Opened on an entry that was set aside: a save takes it back in,
  /// and nothing in this window posts it.
  late final bool _aside = widget.row.setAside;
  bool _editing = false;
  bool _saving = false;
  String _error = '';
  late String _agentId = r.agentId;
  late String _vendorId = r.costVendorId;
  late final _c = {
    for (final f in _boxes) f.key: TextEditingController(text: _textOf(f)),
  };
  late final _cost =
      TextEditingController(text: r.costPkr > 0 ? '${r.costPkr}' : '');
  final _reason = TextEditingController();

  /// For the invoice an entry that is not posted yet goes on: the price
  /// in another currency its rate comes from, why that price cannot be
  /// saved as it is typed, and the Description.
  late PostingFx? _fx = r.pricedAt;
  String _fxProblem = '';
  late final _description = TextEditingController(text: r.description);

  /// The same for the vendor cost of a posted entry. It starts as it is
  /// saved: the currency box speaks up only when it is changed.
  late PostingFx? _costFx = r.costFx;
  String _costFxProblem = '';

  /// The vendors of this service, and the others behind "Show every vendor",
  /// as in the posting window. Whoever has the bill now is always offered.
  late final _supply = ServiceVendors(widget.board.service)
    ..add(r.costVendorId);
  bool _suppliesAsked = false;

  /// The price of a hotel stay and, once it is posted, what its vendor is
  /// owed: worked out as in the posting window, from the first Edit on.
  /// Null for the other services, whose rupees and currency have boxes of
  /// their own.
  late final bool _stays = isStayBoard(widget.board);
  late final DailyRoe _daily;
  StayPrice? _sale, _paid;

  /// Why a rate of exchange typed for another service is not the day's;
  /// [_askWhy] once the server said that it has to be said.
  final _why = TextEditingController();
  bool _askWhy = false;
  // Travelling dates as tracking reads them, picked in Edit (owner,
  // 22 Dec: the Edit had no way to add them).
  late String _departure = r.shown('travelDate');
  late String _return = r.shown('returnDate');

  bool get _visa => widget.board.service == 'visa';
  bool get _canEdit => r.posted
      ? widget.board.canPost && !r.viaInvoice || _datesOnly
      : widget.board.canImport;

  /// A posted visa of which only the dates are changed here: on a desk
  /// that may set them and no more, and for everybody when it was added on
  /// its invoice.
  bool get _datesOnly =>
      r.posted &&
      _visa &&
      (r.viaInvoice || !widget.board.canPost) &&
      (widget.board.canPost || widget.board.canSetDates);

  /// Why its invoice did not open; '' when it did.
  String _noInvoice = '';

  /// All that a save of a posted entry does is open to read.
  bool _moreSaid = false;

  /// The invoice this entry was added on. Saved there, the list behind is
  /// read again.
  Future<void> _toInvoice() async {
    var said = '';
    try {
      final saved = await _invoiceEditor(context, ref, r.invoice);
      if (saved == true && mounted) Navigator.pop(context, _Saved('', r));
      if (saved == null) said = 'Invoice ${r.invoice} was not found.';
    } catch (e) {
      said = _invoiceNotRead(e, r.invoice);
    }
    if (mounted) setState(() => _noInvoice = said);
  }

  /// Saving posts the entry too: it has an account, it was not set
  /// aside, and this login may post.
  bool get _posts =>
      !r.posted && !_aside && _agentId.isNotEmpty && widget.board.canPost;

  /// The details with a box of their own; a visa's two dates are picked
  /// in the travelling dates instead.
  List<PostingField> get _boxes => [
        for (final f in widget.board.fields)
          if (f.key != 'agent' && !(_visa && _isTravelDate(f))) f,
      ];
  static bool _isTravelDate(PostingField f) =>
      f.key == 'travelDate' || f.key == 'returnDate';

  /// What the box of [f] shows for the entry as it is saved.
  String _textOf(PostingField f) =>
      f.key == 'salePkr' && r.salePkr == 0 || _stays && _noCount(r, f.key)
          ? ''
          : r.shown(f.key);

  /// The rupees typed, as the server reads them; 0 for an empty box,
  /// null for what is no amount.
  static num? _rupees(String typed) {
    final n = typed.replaceAll(
        RegExp(r'(rs\.?|pkr|,|\s)', caseSensitive: false), '');
    return n.isEmpty ? 0 : num.tryParse(n);
  }

  /// The boxes that say something else than the saved entry.
  Map<String, String> get _typed => {
        for (final f in _boxes)
          if (_sale case final sale? when f.key == 'salePkr') ...{
            if (sale.changed) f.key: sale.pkr > 0 ? '${sale.pkr}' : '',
          } else if (f.type == 'money'
              ? _rupees(_c[f.key]!.text) != _rupees(_textOf(f))
              : _c[f.key]!.text.trim() != _textOf(f).trim())
            f.key: _c[f.key]!.text,
      };

  static num _n(String v) => num.tryParse(v.replaceAll(',', '').trim()) ?? 0;

  @override
  void initState() {
    super.initState();
    _daily = DailyRoe(ref.read(fxApiProvider))
      ..addListener(() {
        if (mounted) setState(() {});
      });
  }

  /// Edit has a box for the vendor: a posted entry's bill can be another
  /// vendor's.
  bool get _hasVendorBox =>
      r.posted && !_datesOnly && widget.board.vendors.isNotEmpty;

  /// Into Edit. What was typed there before is still in its boxes.
  void _toEdit() {
    if (_hasVendorBox && !_suppliesAsked) {
      _suppliesAsked = true;
      unawaited(_supply.read().then((_) {
        if (mounted) setState(() {});
      }));
    }
    setState(() {
      _editing = true;
      if (!_stays || _datesOnly || _sale != null) return;
      final stay = HotelStay.of(r.fields);
      _sale = StayPrice(_daily,
          what: 'Rate', saved: SavedPrice.rateOf(r), stay: stay);
      if (r.posted) {
        _paid = StayPrice(_daily,
            what: 'Cost', saved: SavedPrice.costOf(r), stay: stay);
      }
    });
  }

  /// A price typed in another currency, while [rupees] are what it comes
  /// to; null once other rupees were typed over it.
  static PostingFx? _comesTo(PostingFx? fx, num rupees) =>
      fx != null && (_n(fx.amount) * _n(fx.rate) - rupees).abs() < 1
          ? fx
          : null;
  PostingFx? get _pricedAt => switch (_sale) {
        final sale? => sale.fx,
        _ => _comesTo(_fx, _rupees(_c['salePkr']?.text ?? '') ?? 0),
      };

  /// The vendor cost typed, and the price it comes from.
  num get _costPkr => _paid?.pkr ?? _rupees(_cost.text) ?? 0;
  PostingFx? get _costPricedAt => switch (_paid) {
        final paid? => paid.fx,
        _ => _comesTo(_costFx, _costPkr),
      };

  /// A rate of exchange typed here, for another service than a stay, that
  /// is not the one it was saved with: whether it has to say why.
  ({String currency, num roe, RoeToday today, ReasonNeed need})?
      get _changedRoe {
    if (_stays) return null;
    final (fx, was) =
        r.posted ? (_costPricedAt, r.costFx) : (_pricedAt, r.pricedAt);
    if (fx == null) return null;
    final roe = _n(fx.rate);
    if (was?.currency == fx.currency && _n(was!.rate) == roe) return null;
    final today = _daily.of(fx.currency);
    final need = _askWhy ? ReasonNeed.yes : reasonNeed(roe, today);
    return need == ReasonNeed.no
        ? null
        : (currency: fx.currency, roe: roe, today: today, need: need);
  }

  String get _roeReason => _changedRoe == null ? '' : _why.text.trim();

  /// Another vendor, other rupees, or the same rupees from another price:
  /// what the vendor is owed is not what is saved. 400.00 is 400.
  bool get _newCost {
    if (_paid case final paid?) {
      return paid.changed || _vendorId != r.costVendorId;
    }
    final now = _costPricedAt, was = _comesTo(r.costFx, r.costPkr);
    return _vendorId != r.costVendorId ||
        _costPkr != r.costPkr ||
        now?.currency != was?.currency ||
        _n(now?.amount ?? '') != _n(was?.amount ?? '') ||
        _n(now?.rate ?? '') != _n(was?.rate ?? '');
  }

  TravelSeen get _seen =>
      (departure: r.shown('travelDate'), returnDate: r.shown('returnDate'));
  TravelSeen get _dates => (departure: _departure, returnDate: _return);
  bool get _datesChanged => _visa && _dates != _seen;
  Map<String, String> get _dateFields =>
      {'travelDate': _departure, 'returnDate': _return};

  /// [typed] as the list holds it.
  Map<String, dynamic> _asListed(Map<String, String> typed) => {
        ...typed,
        if (typed['salePkr'] case final sale?)
          'salePkr': _rupees(sale) ?? r.salePkr,
      };

  String get _who =>
      r.text('name').isEmpty ? 'this entry' : r.text('name');

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _cost.dispose();
    _reason.dispose();
    _description.dispose();
    _why.dispose();
    _sale?.dispose();
    _paid?.dispose();
    _daily.dispose();
    super.dispose();
  }

  /// Why the prices cannot be saved as they stand; '' when they can.
  String get _priceProblem {
    final why = _changedRoe;
    return [
      _fxProblem,
      _costFxProblem,
      for (final p in [?_sale, ?_paid])
        if (p.problem.isNotEmpty) '${p.problem} Nothing was saved.',
      if (why != null && why.need == ReasonNeed.yes && !isReason(_why.text))
        '${sayWhy(why.currency, why.roe, why.today)} Nothing was saved.',
    ].where((x) => x.isNotEmpty).firstOrNull ??
        '';
  }

  /// [post] false is Save only: nothing is posted.
  /// [different]: the same once more, and it is a booking of its own.
  Future<void> _save({bool post = true, bool different = false}) async {
    _others = different ? {..._others, ..._twins} : const {};
    _posting = post;
    final wrong = _priceProblem.isNotEmpty
        ? _priceProblem
        : _datesChanged
            ? TravelDatesEditor.problem(_departure, _return)
            : null;
    setState(() {
      _error = wrong ?? '';
      _twins = const [];
      _saving = wrong == null;
    });
    if (wrong != null) return;
    _Saved? done;
    try {
      done = r.posted ? await _savePosted() : await _saveUnposted(post);
    } on PostingFailure catch (e) {
      if (e.message.startsWith(kSayWhy)) {
        _askWhy = true;
        _sale?.askWhy();
        _paid?.askWhy();
      }
      _error = _refusal(e);
      _twins = e.twins;
      _behind = true;
    } on VisaTravelFailure catch (e) {
      _error = e.message;
      _behind = true;
    } catch (e, trace) {
      // Nothing the server said. The window must not stay locked.
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: trace));
      _error = 'That did not work. Try again.';
      _behind = true;
    }
    if (!mounted) return;
    if (done != null) return Navigator.pop(context, done);
    setState(() => _saving = false);
  }

  /// Saves a posted entry; null, with the reason in [_error], when the
  /// window has to stay open.
  Future<_Saved?> _savePosted() async {
    final typed = _typed;
    final cost = _costPkr, costFx = _costPricedAt, newCost = _newCost;
    final moved = _agentId != r.agentId;
    final reason = _reason.text.trim();
    if (typed.isEmpty && !newCost && !moved) {
      if (!_datesChanged) {
        _error = 'Nothing was changed, so nothing was saved.';
        return null;
      }
      // Only the travelling dates changed: save them through travel
      // tracking itself, so every posted visa can take dates here,
      // including one added on its invoice (owner, 22 Dec), and from a
      // desk that has no say in the account or the money.
      final now = await widget.travelApi.setDates(r.id,
          departure: _departure,
          returnDate: _return,
          seen: _seen,
          reason: reason);
      final dates = (departure: now.departure, returnDate: now.returnDate);
      return _Saved(_datesSaved(dates), r.saved(dates: dates),
          datesOnly: true);
    }
    if (moved && _agentId.isEmpty) {
      _error = 'Choose the agent or customer account from the list.';
      return null;
    }
    if (newCost && _vendorId.isEmpty && r.costVendorId.isEmpty) {
      _error = 'Choose the vendor for this cost, or clear the cost.';
      return null;
    }
    final paid = newCost && _vendorId.isNotEmpty ? _paid : null;
    final done = await _api.editPostedPriced(r.id,
        agentId: moved ? _agentId : '',
        // Both dates always, with what was shown: the server then knows
        // which one, if any, was changed here.
        fields: {...typed, if (_visa) ..._dateFields},
        travelSeen: _visa ? _seen : null,
        cost: newCost && _vendorId.isNotEmpty
            ? (vendorId: _vendorId, costPkr: cost)
            : null,
        costFx: newCost && _vendorId.isNotEmpty ? costFx : null,
        clearCost: newCost && _vendorId.isEmpty,
        price: _sale?.changed == true ? _sale!.toSave : null,
        costPrice: paid?.sent == null ? null : paid!.toSave,
        roeReason: [
          _roeReason,
          for (final p in [?_sale, ?paid])
            if (p.changed) p.reasonText,
        ].where((x) => x.isNotEmpty).firstOrNull ?? '',
        reason: reason);
    return _Saved(
        [
          done.moved
              ? 'Moved to ${done.agentName}: invoice ${done.invoice}, '
                  '${moneyPkr(done.amountPkr)}. The old account no '
                  'longer carries this entry.'
              : 'Saved: ${done.agentName}, invoice ${done.invoice}, '
                  '${moneyPkr(done.amountPkr)}.',
          if (done.bill.isNotEmpty)
            'Vendor bill ${done.bill} of ${moneyPkr(done.billPkr)} raised '
                'for ${done.vendorName}${done.voidedBill.isEmpty ? '.' : '; '
                    '${done.voidedBill} is voided.'}'
          else if (done.voidedBill.isNotEmpty)
            'Vendor bill ${done.voidedBill} is voided.',
          if (_datesChanged) _datesSaved(_dates),
        ].join(' '),
        r.saved(
            fields: {..._asListed(typed), 'salePkr': done.amountPkr},
            agentId: moved ? _agentId : null,
            agentName: done.agentName,
            invoice: done.invoice,
            dates: _datesChanged ? _dates : null,
            cost: !newCost
                ? null
                : _vendorId.isEmpty
                    ? (vendorId: '', vendor: '', pkr: 0, fx: null)
                    : (
                        vendorId: _vendorId,
                        vendor: [
                          for (final v in widget.board.vendors)
                            if (v.id == _vendorId) v.name,
                        ].firstOrNull ?? r.costVendor,
                        pkr: cost,
                        fx: costFx,
                      ),
            pricedAt: _sale?.changed == true ? (fx: _sale!.fx) : null,
            pricing: (sum: _sale?.after(r.pricing)),
            costPricing: (
              sum: _vendorId.isEmpty ? null : _paid?.after(r.costPricing)
            )));
  }

  /// The bookings this one looks the same as, after a save was refused
  /// for it; and those of which a person said here that they are others.
  List<String> _twins = const [];
  Set<String> _others = const {};
  bool _posting = true;

  /// The server, with what was said about the twins.
  ServicePostingApi get _api => widget.api.withAnswers(different: _others);

  /// Out of Edit. What was typed stays in its box, except an amount that
  /// could not be worked out: it is as it was saved again.
  void _backToView() => setState(() {
        _editing = false;
        if (_fxProblem.isNotEmpty) {
          _fx = r.pricedAt;
          _c['salePkr']?.text = r.salePkr > 0 ? '${r.salePkr}' : '';
        }
        if (_costFxProblem.isNotEmpty) {
          _costFx = r.costFx;
          _cost.text = r.costPkr > 0 ? '${r.costPkr}' : '';
        }
        for (final p in [?_sale, ?_paid]) {
          if (p.problem.isNotEmpty) p.reset();
        }
        _error = _fxProblem = _costFxProblem = '';
      });

  /// Saves an entry that is not posted yet and, with an account chosen,
  /// posts it into that account at once (owner, 22 Dec), unless [post]
  /// is false. Each step is kept as it is done: when the posting does
  /// not go through, the details and the account are saved all the same.
  Future<_Saved?> _saveUnposted(bool post) async {
    void keep(PostingRow now) {
      r = now;
      _kept = _behind = true;
    }

    final typed = _typed;
    final price = _pricedAt, words = _description.text.trim();
    final newPrice = _sale?.changed ?? (price != r.pricedAt);
    final newWords = words != r.description;
    // A row that failed its checks is checked again as it stands.
    if (typed.isNotEmpty ||
        _datesChanged ||
        newPrice ||
        newWords ||
        r.failed) {
      final errors = await _api.updatePriced(
          r.id, {...typed, if (_datesChanged) ..._dateFields},
          travelSeen: _datesChanged ? _seen : null,
          pricedAt: newPrice ? (fx: price) : null,
          description: newWords ? words : null,
          pricing:
              _sale?.changed == true ? (price: _sale!.toSave) : null,
          roeReason: !newPrice ? '' : _sale?.reasonText ?? _roeReason);
      // The server takes the account off a row that fails its checks.
      final failed = errors.isNotEmpty;
      keep(r.saved(
          fields: _asListed(typed),
          dates: _datesChanged ? _dates : null,
          pricedAt: (fx: price),
          description: words,
          pricing: (sum: _sale?.after(r.pricing)),
          state: failed ? 'failed' : 'imported',
          errors: errors,
          agentId: failed ? '' : null,
          agentName: failed ? '' : null));
      _sale?.nowSaved(SavedPrice.rateOf(r), HotelStay.of(r.fields));
      if (failed) {
        _error = errors.join(' ');
        return null;
      }
    } else if (!post && _agentId == r.agentId) {
      _error = 'Nothing was changed, so nothing was saved.';
      return null;
    }
    final accounts = [...widget.board.agents, ...widget.board.customers];
    final account = [
      for (final a in accounts) if (a.id == _agentId) a.name,
    ].firstOrNull ?? r.agentName;
    if (_agentId != r.agentId) {
      final chosen = await widget.api.allocate([r.id], _agentId);
      if (chosen.done == 0) {
        _behind = true;
        _error = 'The account was not saved: somebody changed this entry '
            'meanwhile. Close it and open it again.';
        return null;
      }
      keep(r.saved(agentId: _agentId, agentName: account));
    }
    if (_aside) {
      return _Saved(
          'Saved. $_who is back in the Unposted list; it was not posted.', r);
    }
    if (_agentId.isEmpty) {
      return _Saved(
          widget.board.canPost
              ? 'Entry saved. Choose an agent account and save again '
                  'to post it into that account.'
              : 'Entry saved. No account is chosen yet.',
          r);
    }
    if (!widget.board.canPost) {
      return _Saved('Saved. $account is chosen; Accounts posts it.', r);
    }
    if (!post) {
      return _Saved('Saved, not posted. The account chosen is $account.', r);
    }
    final notPosted = _kept ? 'Saved, but not posted' : 'Not posted';
    if (r.salePkr <= 0) {
      _error = '$notPosted: add the selling rate first, then save again to '
          'post it into the account.';
      return null;
    }
    final PostingOutcome outcome;
    try {
      // At the rate and with the dates saved on the entry just now.
      outcome = await widget.api
          .post([r.id], agentId: _agentId, description: words);
    } on PostingFailure catch (e) {
      _behind = true;
      _error = e.unanswered
          ? '${_kept ? 'Saved. ' : ''}No answer came for the posting. Close '
              'this window: the list shows whether it went through.'
          : '$notPosted: ${e.message}';
      return null;
    }
    if (outcome.postings.isEmpty) {
      _behind = true;
      final why = outcome.blocked.isNotEmpty
          ? outcome.blocked.first.reason
          : outcome.failed.firstOrNull ??
              // An entry the CEO deleted while this window was open is in
              // none of the lists the server answers with.
              (outcome.already == 0
                  ? 'it is no longer in the Posting Center'
                  : null);
      _error = why == null
          ? 'This entry is posted already. Close this window: the list '
              'shows its invoice.'
          : '$notPosted: $why${why.endsWith('.') ? '' : '.'}';
      return null;
    }
    final done = outcome.postings.first;
    final name = r.text('name');
    return _Saved(
        'Saved — ${name.isEmpty ? '' : '$name '}posted into ${done.agent} '
        'account (invoice ${done.invoice}, ${moneyPkr(done.totalPkr)}).'
        // The cost kept on the entry is a bill again from now on.
        '${done.costPkr > 0 ? ' Vendor bill of ${moneyPkr(done.costPkr)} '
            'raised${r.costVendor.isEmpty ? '' : ' for ${r.costVendor}'}.' : ''}',
        r.saved(invoice: done.invoice, agentName: done.agent));
  }

  /// What a save of the travelling dates says it saved.
  String _datesSaved(TravelSeen d) {
    final going = travelDate(d.departure), back = travelDate(d.returnDate);
    if (going.isEmpty && back.isEmpty) return 'Travel dates taken off $_who.';
    return 'Travel dates saved for $_who: ${going.isEmpty
        ? 'return $back, the departure date is still missing'
        : back.isEmpty
            ? 'departure $going, the return date is still missing'
            : '$going to $back'}.';
  }

  Widget _detail(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              // On a phone the value needs the room: a passport number
              // or a date is read in one piece.
              width: MediaQuery.sizeOf(context).width < 480 ? 120 : 170,
              child: Text(label,
                  style: AppType.bodySmall(color: cc.textSecondary))),
          Expanded(
              child: Text(value.isEmpty ? '—' : value,
                  style: AppType.bodySmall(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w600))),
        ]),
      );

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 4),
        child: Text(title,
            style: AppType.eyebrow(color: cc.textTertiary)),
      );

  /// One side of a correction: the account with its amount and invoice, or
  /// that it was Unposted.
  static String _stood(String agent, num pkr, String invoice) =>
      invoice.isEmpty
          ? 'Unposted, ${agent.isEmpty ? 'no account' : agent}'
          : '$agent ${moneyPkr(pkr)} ($invoice)';

  /// Why the entry failed its checks, or why its last posting did. The
  /// first thing to read, in the view and in Edit.
  List<Widget> _whyFailed() {
    final why = [
      ...r.errors,
      if (r.postError.isNotEmpty) 'Not posted: ${r.postError}',
    ];
    return [
      if (why.isNotEmpty && !r.posted)
        Container(
          key: const ValueKey('posting-entry-failed'),
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
              color: cc.error.withValues(alpha: cc.dark ? 0.16 : 0.08),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: cc.error)),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final w in why)
                  Text(w,
                      style: AppType.bodySmall(color: cc.error)
                          .copyWith(fontWeight: FontWeight.w700)),
              ]),
        ),
    ];
  }

  /// Why nothing here posts an entry that was set aside.
  Widget _asideNote([String more = '']) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text('Set aside: it is not posted.$more',
            key: const ValueKey('posting-entry-set-aside'),
            style: AppType.bodySmall(color: cc.textSecondary)),
      );

  /// Why the last save did not go through. Above the buttons and never
  /// scrolled away: the box it speaks of may be far down the form.
  Widget _errorLine(String said) => ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: (MediaQuery.sizeOf(context).height -
                    MediaQuery.viewInsetsOf(context).bottom) /
                4),
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 10),
          child: Text(said,
              key: const ValueKey('posting-entry-error'),
              style: AppType.bodySmall(color: cc.error)),
        ),
      );

  /// A traveller of the same name is invoiced already. A person says
  /// whether this is somebody else, before he is billed here.
  Widget _sameNameNote() => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(r.linkCheck,
            key: const ValueKey('posting-entry-link-check'),
            style: AppType.bodySmall(color: cc.warning)
                .copyWith(fontWeight: FontWeight.w600)),
      );

  /// What the sheet said and the import could not take.
  Widget _amberNote(String words) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(words,
            style: AppType.bodySmall(color: cc.warning)
                .copyWith(fontWeight: FontWeight.w600)),
      );

  String _fxWords(PostingFx fx) =>
      '${fx.currency} ${fx.amount} at ROE ${fx.rate}';

  /// "PKR 289,520 · SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77". A
  /// price that waits for its rooms or guests comes to nothing yet, and is
  /// its rate.
  String _priced(num pkr, HotelPricing? pricing) {
    if (pkr <= 0 && pricing != null) return pricing.wordsOf(pkr);
    final sum = savedSumWords(r, pricing, pkr);
    return sum.isEmpty ? moneyPkr(pkr) : '${moneyPkr(pkr)} · $sum';
  }

  /// Counted from the two dates; '' while one of them is missing.
  String get _nights {
    final stay = HotelStay.of(r.fields);
    return stay.dated && !stay.backwards ? '${stay.nights}' : '';
  }

  /// "Why this rate?" beside the currency of the other services.
  Widget _whyBox() => switch (_changedRoe) {
        final x? => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: WhyThisRateBox(
                key: const ValueKey('posting-entry-why'),
                controller: _why,
                currency: x.currency,
                roe: x.roe,
                today: x.today,
                need: x.need,
                onChanged: () => setState(() {})),
          ),
        _ => const SizedBox.shrink(),
      };

  /// A price in another currency was typed, or taken away.
  void _priceIn(PostingFx? fx, void Function() keep) {
    if (fx != null) _daily.ask(fx.currency);
    setState(keep);
  }

  List<Widget> _viewBody() {
    final b = widget.board;
    return [
      ..._whyFailed(),
      if (_aside) _asideNote(),
      if (r.linkCheck.isNotEmpty) _sameNameNote(),
      Wrap(spacing: 6, runSpacing: 6, children: [
        postingBadge(r.posting),
        if (b.service == 'visa' && r.missingTravelDates)
          MissingTravelDatesBadge(incomplete: r.travelDatesIncomplete),
        if (r.payment.isNotEmpty) postingBadge(r.payment),
        if (!r.posted && r.allocation.isNotEmpty)
          postingBadge(r.allocation),
      ]),
      for (final n in r.openNotes(widget.board.fields)) _amberNote(n),
      _section('TRAVELLER'),
      for (final f in _boxes)
        if (f.key != 'salePkr') ...[
          _detail(
              f.label,
              switch (r.unread[f.key]) {
                final said? => 'Not read: the sheet says "$said"',
                _ => _textOf(f),
              }),
          if (_stays && f.key == 'checkOut') _detail('Nights', _nights),
        ],
      if (_visa) ...[
        // As they are saved, not as they were just picked in Edit.
        _section('TRAVELLING DATES'),
        _detail('Departure', r.shown('travelDate')),
        _detail('Return', r.shown('returnDate')),
      ],
      _section('ACCOUNT & AMOUNT'),
      _detail('Account', r.agentName),
      _detail(
          'Selling rate',
          r.salePkr > 0 || r.pricing != null
              ? _priced(r.salePkr, r.pricing)
              : ''),
      // The sum of a stay says both already.
      if (r.pricedAt case final fx? when r.pricing == null)
        _detail('Priced at', _fxWords(fx)),
      if (r.pricing case final p? when p.roeReason.isNotEmpty)
        _detail('Why ROE ${fxRateText(p.roe)}', p.roeReason),
      // Vendor and cost are Accounts' to see and enter.
      if (b.canPost && (r.costVendor.isNotEmpty || r.costPkr > 0)) ...[
        _detail(
            'Vendor cost',
            '${r.costVendor.isEmpty ? 'Vendor missing' : r.costVendor} · '
                '${_priced(r.costPkr, r.costPricing)}'),
        if (r.costFx case final fx? when r.costPricing == null)
          _detail('Cost priced at', _fxWords(fx)),
      ],
      if (!r.posted && r.description.isNotEmpty)
        _detail('Description', r.description),
      if (r.posted) ...[
        _section('POSTING'),
        if (r.viaInvoice)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
                'Added on the invoice itself. Its account, rate and details '
                'are changed there.',
                key: const ValueKey('posting-entry-via-invoice'),
                style: AppType.bodySmall(color: cc.textSecondary)),
          ),
        _detail('Invoice', r.invoice),
        if (r.description.isNotEmpty)
          _detail('Description', r.description),
        _detail('Posting reference', r.postingRef),
        _detail('Posted by', '${r.postedBy} · ${momentOfRaw(r.postedAt)}'),
        _detail('Invoice total', moneyPkr(r.invoiceTotalPkr)),
        _detail('Paid on invoice', moneyPkr(r.paidPkr)),
        _detail('Balance on invoice',
            moneyPkr(r.invoiceTotalPkr - r.paidPkr)),
      ],
      _section('IMPORT'),
      _detail('Imported by', '${r.importedBy} · ${momentOfRaw(r.importedAt)}'),
      if (r.allocatedBy.isNotEmpty)
        _detail(
            'Allocated by', '${r.allocatedBy} · ${momentOfRaw(r.allocatedAt)}'),
      if (r.edits.isNotEmpty) ...[
        _section('CORRECTIONS'),
        for (final e in r.edits)
          _detail(
              '${e.by} · ${momentOfRaw(e.at)}',
              '${_stood(e.fromAgent, e.fromAmountPkr, e.fromInvoice)} to '
                  '${_stood(e.toAgent, e.toAmountPkr, e.toInvoice)}'
                  '${e.changed.isEmpty ? '' : ' · changed ${e.changed.join(', ')}'}'
                  '${e.reason.isEmpty ? '' : ' · ${e.reason}'}'),
      ],
      if (r.reversals.isNotEmpty) ...[
        _section('REVERSED BEFORE'),
        for (final x in r.reversals)
          _detail('${x.by} · ${momentOfRaw(x.at)}',
              '${x.invoice} reversed: ${x.reason}'),
      ],
      if (r.history.isNotEmpty) ...[
        _section('HISTORY'),
        for (final h in r.history)
          _detail('${h.by} · ${momentOfRaw(h.at)}', h.words),
      ],
      if (r.posted && !_canEdit && !(r.viaInvoice && b.canPost))
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Text(
              'View only. Accounts staff, the Accounts Manager or the '
              'CEO can edit a posted entry.',
              key: const ValueKey('posting-entry-view-only'),
              style: AppType.bodySmall(color: cc.textSecondary)),
        ),
    ];
  }

  List<Widget> _datesBody() => [
        SizedBox(
          width: double.infinity,
          child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text('TRAVELLING DATES',
                    style: AppType.eyebrow(color: cc.textTertiary)),
                if (r.travelReturned.isEmpty &&
                    (_departure.isEmpty || _return.isEmpty))
                  MissingTravelDatesBadge(
                      incomplete: _departure.isEmpty != _return.isEmpty),
              ]),
        ),
        const SizedBox(height: 6),
        TravelDatesEditor(
          key: const ValueKey('posting-entry-travel-dates'),
          departure: _departure,
          returnDate: _return,
          onChanged: (d, x) => setState(() {
            _departure = d;
            _return = x;
          }),
        ),
        const SizedBox(height: 10),
      ];

  /// What a save of a posted entry does. The rest of it is for whoever
  /// wants to know: Edit is opened many times a day.
  List<Widget> _savingMeans() {
    final style = AppType.bodySmall(color: cc.textSecondary);
    return [
      Text(
          'This entry is posted. What you save here also changes its invoice '
          'and the ledger.',
          key: const ValueKey('posting-entry-posted-note'),
          style: style),
      if (_moreSaid)
        for (final s in [
          'Another account: the entry leaves ${r.agentName} at once.',
          'Another rate: the invoice, the statement and the balance take the '
              'new amount.',
          'Another vendor cost: the old vendor bill is cancelled and a new '
              'one is raised under the invoice\'s next cost number, in the '
              'currency you enter. A vendor bill that is paid, or dated in a '
              'closed month, is never changed here.',
          'Nothing is entered twice, and every correction is kept in the '
              'history of the entry.',
        ])
          Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(s, style: style)),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
            key: const ValueKey('posting-entry-posted-more'),
            onPressed: () => setState(() => _moreSaid = !_moreSaid),
            style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: const Size(44, 44)),
            child: Text(_moreSaid ? 'Less' : 'More')),
      ),
    ];
  }

  List<Widget> _editBody() {
    final b = widget.board;
    final accounts = [...b.agents, ...b.customers];
    final suppliers = _supply.offer(b.vendors, _vendorId);
    if (_datesOnly) {
      return [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
              'The travelling dates can be changed here. The account, the '
              'rate and the other details '
              '${r.viaInvoice ? 'are changed on invoice ${r.invoice}.' : 'of a '
                  'posted entry are changed by Accounts.'}',
              key: const ValueKey('posting-entry-dates-only'),
              style: AppType.bodySmall(color: cc.textSecondary)),
        ),
        ..._datesBody(),
      ];
    }
    return [
      ..._whyFailed(),
      if (_aside)
        _asideNote(' Saving takes it back into the Unposted list and does '
            'not post it.'),
      if (r.linkCheck.isNotEmpty) _sameNameNote(),
      if (r.posted) ..._savingMeans(),
      SearchPickerField(
        key: const ValueKey('posting-entry-agent'),
        label: 'Agent / customer account',
        hint: 'Choose account',
        icon: Icons.business_outlined,
        value: accounts.any((a) => a.id == _agentId) ? _agentId : '',
        noneLabel: 'Choose account',
        options: [
          for (final a in b.agents)
            PickOption(a.id, a.name, subtitle: a.code, tag: 'Travel agent'),
          for (final a in b.customers)
            PickOption(a.id, a.name, subtitle: a.code, tag: 'Customer'),
        ],
        onChanged: (v) => setState(() => _agentId = v),
      ),
      const SizedBox(height: 8),
      if (_visa) ..._datesBody(),
      for (final f in _boxes) ...[
        // Sold in riyals or dollars: the amount and the ROE fill the
        // rupee box below, and the invoice says both.
        if (f.key == 'salePkr' && !r.posted && _sale == null) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: FxConvert(
                key: const ValueKey('posting-entry-fx'),
                what: 'Rate',
                pkr: _c[f.key]!,
                initial: _fx,
                onProblem: (p) => _fxProblem = p,
                onChanged: (fx) => _priceIn(fx, () => _fx = fx)),
          ),
          _whyBox(),
        ],
        if (_sale case final sale? when f.key == 'checkIn')
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  StayFactsBoxes(
                      id: 'posting-entry',
                      fields: b.fields,
                      boxes: _c,
                      unread: r.unread,
                      onChanged: (stay) => setState(() {
                            sale.stay = stay;
                            _paid?.stay = stay;
                          })),
                  const SizedBox(height: 12),
                  HotelPriceBlock(
                      id: 'posting-entry-price',
                      amountKey: 'posting-entry-salePkr',
                      price: sale,
                      wholeLabel: 'Sale amount for the whole stay'),
                ]),
          )
        else if (_sale != null &&
            (f.key == 'salePkr' || StayFactsBoxes.keys.contains(f.key)))
          const SizedBox.shrink()
        else if (f.type == 'gender')
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _GenderPick(
                key: ValueKey('posting-entry-${f.key}'),
                label: f.label,
                controller: _c[f.key]!),
          )
        else
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              key: ValueKey('posting-entry-${f.key}'),
              controller: _c[f.key],
              keyboardType: f.type == 'money'
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : TextInputType.text,
              decoration: InputDecoration(
                  isDense: true,
                  errorText: StayFactsBoxes.unreadWords(
                      r.unread[f.key], _c[f.key]!.text),
                  errorMaxLines: 4,
                  labelText:
                      '${f.label}${f.required ? ' *' : ''}${f.type == 'date' ? ' (year-month-day)' : ''}'),
              onChanged: r.unread.containsKey(f.key)
                  ? (_) => setState(() {})
                  : null,
            ),
          ),
      ],
      if (!r.posted)
        TextField(
          key: const ValueKey('posting-entry-description'),
          controller: _description,
          maxLength: 500,
          decoration: const InputDecoration(
              isDense: true,
              labelText: 'Description (optional)',
              hintText: 'Shown on the invoice and statement',
              counterText: ''),
        ),
      if (_hasVendorBox) ...[
        SearchPickerField(
          key: const ValueKey('posting-entry-vendor'),
          label: 'Vendor (cost)',
          hint: 'No vendor cost',
          icon: Icons.storefront_outlined,
          value: b.vendors.any((v) => v.id == _vendorId) ? _vendorId : '',
          noneLabel: 'No vendor cost',
          options: suppliers.own,
          more: suppliers.others,
          moreLabel: kEveryVendor,
          onChanged: (v) => setState(() => _vendorId = v),
        ),
        const SizedBox(height: 8),
        // Bought in riyals: the bill is raised in riyals, as at posting.
        if (_paid case final paid?)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: HotelPriceBlock(
                id: 'posting-entry-paid',
                amountKey: 'posting-entry-cost',
                price: paid,
                wholeLabel: 'Vendor cost for the whole stay'),
          )
        else ...[
          FxConvert(
              key: const ValueKey('posting-entry-cost-fx'),
              what: 'Cost',
              pkr: _cost,
              initial: _costFx,
              onProblem: (p) => _costFxProblem = p,
              onChanged: (fx) => _priceIn(fx, () => _costFx = fx)),
          const SizedBox(height: 8),
          _whyBox(),
          TextField(
            key: const ValueKey('posting-entry-cost'),
            controller: _cost,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
                isDense: true, labelText: 'Vendor cost (PKR)'),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('posting-entry-reason'),
          controller: _reason,
          decoration: const InputDecoration(
              isDense: true,
              labelText: 'Reason for this correction',
              helperText: 'Kept in history'),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final name = r.text('name');
    final phone = MediaQuery.sizeOf(context).width < 700;
    final aside = [
      if (_editing)
        TextButton(
            key: const ValueKey('posting-entry-back'),
            onPressed: _saving ? null : _backToView,
            child: const Text('Back to view')),
      TextButton(
          onPressed: _saving ? null : () => Navigator.maybePop(context),
          child: const Text('Close')),
      if (_editing && _twins.isNotEmpty)
        TextButton(
            key: const ValueKey('posting-entry-different'),
            onPressed: _saving
                ? null
                : () => _save(post: _posting, different: true),
            child: const Text(_anotherBooking)),
      if (_editing && _posts)
        TextButton(
            key: const ValueKey('posting-entry-save-only'),
            onPressed: _saving ? null : () => _save(post: false),
            child: const Text('Save only')),
    ];
    final save = !_editing
        ? null
        : FilledButton(
            key: const ValueKey('posting-entry-save'),
            onPressed: _saving ? null : _save,
            child: Text(_saving
                ? 'Saving…'
                : _posts
                    ? 'Save & post to account'
                    : 'Save changes'));
    return PopScope<_Saved>(
      // Closed with Close, with Escape or by a tap beside the window
      // after a save that left it open: the list hears of it. While a
      // save is under way the window stays.
      canPop: !_behind && !_saving,
      onPopInvokedWithResult: (closed, _) {
        if (!closed && !_saving) Navigator.pop(context, _Saved('', r));
      },
      child: AlertDialog(
        title: Text(
            '${name.isEmpty ? 'Entry' : name} · '
            '${kPostingServices[widget.board.service] ?? widget.board.service}'
            '${r.posted ? ' · ${r.invoice}' : ''}',
            key: const ValueKey('posting-entry-title')),
        // On a phone the boxes need the width.
        insetPadding: phone
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 16)
            : null,
        content: SizedBox(
          width: 560,
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    // Room for the label on the first box's edge.
                    padding: EdgeInsets.only(top: _editing ? 8 : 0),
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: _editing ? _editBody() : _viewBody()),
                  ),
                ),
                if ((_editing ? _error : _noInvoice) case final said
                    when said.isNotEmpty)
                  _errorLine(said),
              ]),
        ),
        actions: [
          // Under each other on a phone they would take the room of the
          // boxes: two lines, and the one that saves has its own.
          if (phone && save != null)
            Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      children: aside),
                  const SizedBox(height: 4),
                  save,
                ])
          else ...[
            ...aside,
            if (!_editing && r.viaInvoice && widget.board.canPost)
              FilledButton.icon(
                  key: const ValueKey('posting-entry-invoice'),
                  onPressed: _toInvoice,
                  icon: const Icon(Icons.receipt_long_outlined, size: 16),
                  label: const Text('Open invoice')),
            if (!_editing && _canEdit)
              FilledButton.icon(
                  key: const ValueKey('posting-entry-edit'),
                  onPressed: _toEdit,
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: Text(r.viaInvoice ? 'Edit travel dates' : 'Edit')),
            ?save,
          ],
        ],
      ),
    );
  }
}


/// A popup that lists entries and opens their windows. What a save did
/// shows here as soon as it is answered: the entry as it is now, and a
/// green line that says so.
abstract class _EntriesPopup extends StatefulWidget {
  const _EntriesPopup(
      {required this.board,
      required this.api,
      required this.travelApi,
      required this.changed,
      required this.refresh});
  final PostingBoard board;
  final ServicePostingApi api;
  final VisaTravelApi travelApi;

  /// Hands the screen behind the entries as a save left them, so its
  /// alerts drop with this list.
  final void Function(List<PostingRow> rows) changed;

  /// Reads the list again and hands it back; null when it could not be.
  final Future<PostingBoard?> Function() refresh;
}

abstract class _EntriesPopupState<T extends _EntriesPopup>
    extends State<T> {
  late PostingBoard _board = widget.board;

  /// What the last save said, '' before the first.
  String _saved = '';
  int _saves = 0;

  /// Opens the window of [row]; true when something was saved that may
  /// change more than its travelling dates.
  Future<bool> _open(PostingRow row) async {
    final done = await showDialog<_Saved>(
        context: context,
        builder: (_) => _EntryDialog(
            row: row,
            board: _board,
            api: widget.api,
            travelApi: widget.travelApi));
    if (done == null || !mounted) return false;
    _saved = done.message;
    _keep([done.row]);
    // A list read before this save knows nothing of it, and one that
    // cannot be read changes nothing here. Dates alone need no reading:
    // the screen behind reads the list when this popup is closed.
    final save = ++_saves;
    if (done.datesOnly) return false;
    final fresh = await widget.refresh();
    if (fresh != null && mounted && save == _saves) {
      setState(() => _show(fresh));
    }
    return true;
  }

  /// [rows] as a save left them, in this list and on the screen behind.
  void _keep(List<PostingRow> rows) {
    widget.changed(rows);
    if (mounted) setState(() => _show(_board.withRows(rows)));
  }

  void _show(PostingBoard board) => _board = board;

  /// On a phone these windows take the whole screen.
  bool get _phone => MediaQuery.sizeOf(context).width < 700;

  /// The window itself, at most [width] wide and [height] of the screen
  /// high. It cannot be closed while [busy]: an answer is on its way.
  Widget _window(String key,
      {required double width,
      required double height,
      required bool busy,
      required List<Widget> children}) {
    final size = MediaQuery.sizeOf(context);
    return PopScope(
      canPop: !busy,
      child: Dialog(
        key: ValueKey(key),
        insetPadding: _phone ? EdgeInsets.zero : const EdgeInsets.all(24),
        shape: _phone ? const RoundedRectangleBorder() : null,
        child: SizedBox(
          width: _phone ? size.width : math.min(size.width * 0.94, width),
          height: _phone ? size.height : size.height * height,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: children),
            ),
          ),
        ),
      ),
    );
  }

  /// The green line, with [left]: how many are still in this list.
  Widget _savedLine(String key, String left) => Container(
        key: ValueKey(key),
        margin: const EdgeInsets.only(top: AppSpace.md),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: cc.success.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: cc.success),
        ),
        child: Row(children: [
          Icon(Icons.check_circle, size: 20, color: cc.success),
          const SizedBox(width: 10),
          Expanded(
            child: Text('$_saved $left'.trim(),
                style: AppType.bodySmall(color: cc.textPrimary)
                    .copyWith(fontWeight: FontWeight.w700)),
          ),
        ]),
      );
}

/// One big popup screen: every posted visa with no travelling dates
/// (owner, 22 Dec). Roomy rows, search on top, the whole list scrolls
/// inside the popup; a row click opens that traveller's card, and
/// Edit there adds the dates. The traveller leaves this list, and the
/// count drops, as soon as the save is answered.
class _MissingDatesDialog extends _EntriesPopup {
  const _MissingDatesDialog(
      {required super.board,
      required super.api,
      required super.travelApi,
      required super.changed,
      required super.refresh});

  @override
  State<_MissingDatesDialog> createState() => _MissingDatesDialogState();
}

class _MissingDatesDialogState
    extends _EntriesPopupState<_MissingDatesDialog> {
  final _search = TextEditingController();
  String _query = '';

  /// The account and the invoice that are open, '' for none.
  String _account = '';
  String _invoice = '';
  String _dep = '';
  String _ret = '';

  /// The dates of a whole invoice are being saved: nothing here moves
  /// until the answer is in.
  bool _applying = false;
  String _error = '';

  List<PostingRow> get _missing => [
        for (final r in _board.rows)
          if (r.posted && r.missingTravelDates) r,
      ];

  /// What a visa is listed under: its account, not the account's name.
  /// Two agents may have one name, and a renamed one has two.
  String _accountOf(PostingRow r) =>
      r.agentId.isNotEmpty ? r.agentId : r.agentName.trim();

  /// How an account is called now; the code too where two have one name.
  String _nameOf(String account, [Iterable<PostingRow> rows = const []]) {
    final all = [..._board.agents, ..._board.customers];
    final known = [for (final a in all) if (a.id == account) a].firstOrNull;
    if (known == null) {
      final said = rows.isEmpty ? account : rows.first.agentName.trim();
      return said.isEmpty ? 'No agent name' : said;
    }
    return all.where((a) => a.name == known.name).length > 1
        ? known.label
        : known.name;
  }

  bool get _maySetDates => _board.canPost || _board.canSetDates;

  bool _has(String q, Iterable<String> words) =>
      words.join(' ').toLowerCase().contains(q);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// An invoice or an agent with nobody left steps back out by itself.
  @override
  void _show(PostingBoard board) {
    super._show(board);
    final mine = [
      for (final r in _missing) if (_accountOf(r) == _account) r,
    ];
    if (!mine.any((r) => r.invoice == _invoice)) _invoice = '';
    if (mine.isEmpty) _account = '';
  }

  /// Opens an account or an invoice, or goes back out of it: what was
  /// searched, picked or said before belongs to the page that is left.
  void _go({required String account, String invoice = ''}) => setState(() {
        _account = account;
        _invoice = invoice;
        _dep = _ret = _error = _saved = _query = '';
        _search.clear();
      });

  /// One pair of dates for the travellers [rows] of the open invoice, in
  /// one go. The server fills only what is empty at that moment.
  Future<void> _applyToAll(List<PostingRow> rows) async {
    final wrong = _dep.isEmpty || _ret.isEmpty
        ? 'Select both the departure and return dates, then Apply to all.'
        : TravelDatesEditor.problem(_dep, _ret);
    setState(() {
      _error = wrong ?? '';
      _applying = wrong == null;
      if (wrong == null) _saved = '';
    });
    if (wrong != null) return;
    final dep = _dep, ret = _ret, invoice = _invoice;
    var saved = 0, kept = 0;
    final refused = <String, List<String>>{};
    var stopped = '';
    try {
      for (var i = 0; i < rows.length; i += kFillDatesMax) {
        final some = rows.skip(i).take(kFillDatesMax);
        final out = await widget.travelApi.fillDates(
            [for (final r in some) r.id],
            departure: dep, returnDate: ret);
        saved += out.saved.length;
        kept += out.kept.length;
        for (final f in out.failed) {
          (refused[f.reason] ??= []).add(f.name);
        }
        final now = {for (final v in [...out.saved, ...out.kept]) v.id: v};
        _keep([
          for (final r in some)
            if (now[r.id] case final v?)
              r.saved(dates: (departure: v.departure, returnDate: v.returnDate)),
        ]);
      }
    } on VisaTravelFailure catch (e) {
      stopped = '${e.message}${saved == 0 ? '' : ' $saved of ${rows.length} '
          'are saved; press again for the rest.'}';
    } catch (e, trace) {
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: trace));
      stopped = 'That did not work. Try again.';
    }
    if (!mounted) return;
    String who(List<String> names) =>
        names.length > 3 ? '${names.length} travellers' : names.join(', ');
    setState(() {
      _applying = false;
      _saved = [
        if (saved > 0)
          'Saved — travel dates applied to $saved traveller'
              '${saved == 1 ? '' : 's'} on invoice $invoice: '
              '${travelDate(dep)} to ${travelDate(ret)}.',
        if (kept > 0)
          '$kept had both dates already; ${kept == 1 ? 'it stays' : 'they stay'}.',
      ].join(' ');
      _error = [
        for (final MapEntry(key: why, value: names) in refused.entries)
          'Not saved for ${who(names)}: $why',
        if (stopped.isNotEmpty) stopped,
      ].join(' ');
    });
  }

  /// The two dates for the whole invoice, and the button that puts them
  /// on its travellers; under the dates where there is no room beside.
  Widget _applyPanel(List<PostingRow> rows, int onInvoice, bool phone) {
    final half = rows.where((r) => r.travelDatesIncomplete).length;
    final dates = TravelDatesEditor(
      departure: _dep,
      returnDate: _ret,
      halves: phone,
      enabled: !_applying,
      onChanged: (d, x) => setState(() {
        _dep = d;
        _ret = x;
        _error = '';
      }),
    );
    final apply = FilledButton.icon(
      key: const ValueKey('missing-dates-apply-all'),
      onPressed: _applying || rows.isEmpty ? null : () => _applyToAll(rows),
      icon: const Icon(Icons.done_all, size: 17),
      label: Text(_applying
          ? 'Applying…'
          : rows.length < onInvoice
              ? 'Apply to these ${rows.length} of $onInvoice'
              : 'Apply to all ${rows.length}'),
    );
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(phone ? AppSpace.sm : AppSpace.md),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (phone) ...[
          dates,
          const SizedBox(height: 10),
          SizedBox(width: double.infinity, child: apply),
        ] else
          Row(children: [
            Expanded(child: dates),
            const SizedBox(width: AppSpace.md),
            apply,
          ]),
        if (half > 0)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xs),
            child: Text(
                '$half of ${rows.length} already '
                '${half == 1 ? 'has' : 'have'} one date. It stays; only the '
                'missing one is filled.',
                key: const ValueKey('missing-dates-half'),
                style: AppType.bodySmall(color: cc.textSecondary)),
          ),
      ]),
    );
  }

  /// One line of the list: [title], under it [subs] and [foot], and
  /// [trailing] beside them.
  Widget _groupRow({
    required Key key,
    required String title,
    required List<String> subs,
    Widget? foot,
    String trailing = '',
    required VoidCallback onTap,
  }) {
    return Material(
      color: cc.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: _applying ? null : onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: cc.error, width: 1.4),
          ),
          child: Row(children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: AppType.body(color: cc.textPrimary)
                            .copyWith(fontWeight: FontWeight.w700)),
                    for (final sub in subs) ...[
                      const SizedBox(height: 3),
                      Text(sub,
                          style: AppType.bodySmall(color: cc.textSecondary)),
                    ],
                    if (foot != null) ...[const SizedBox(height: 8), foot],
                  ]),
            ),
            if (trailing.isNotEmpty) ...[
              const SizedBox(width: 10),
              Text(trailing,
                  style: AppType.bodySmall(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w700)),
            ],
            const SizedBox(width: 6),
            Icon(Icons.chevron_right, color: cc.textTertiary),
          ]),
        ),
      ),
    );
  }

  /// One traveller; [where] adds the account and the invoice when they
  /// are not in the heading. On a phone each thing has a line of its own.
  Widget _travellerRow(PostingRow r, {bool where = false}) {
    String line(List<String> words) =>
        words.where((v) => v.isNotEmpty).join(' · ');
    final who = [r.text('passportNumber'), r.text('visaType')];
    final amount = r.salePkr > 0 ? moneyPkr(r.salePkr) : '';
    final at = [if (where) ...[_nameOf(_accountOf(r), [r]), r.invoice]];
    return _groupRow(
      key: ValueKey('missing-dates-row-${r.id}'),
      title: r.text('name'),
      subs: _phone
          ? [line(who), if (where) line(at)]
          : [line([...who, amount, ...at])],
      foot: !_phone
          ? null
          : Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              MissingTravelDatesBadge(incomplete: r.travelDatesIncomplete),
              const SizedBox(width: 8),
              Flexible(
                child: Text(amount,
                    style: AppType.bodySmall(color: cc.textPrimary)
                        .copyWith(fontWeight: FontWeight.w700)),
              ),
            ]),
      trailing: _phone
          ? ''
          : r.travelDatesIncomplete ? 'DATES INCOMPLETE' : 'NO TRAVEL DATES',
      onTap: () => _open(r),
    );
  }

  /// [rows] in groups by [key], the largest first, then by [name].
  List<(String, List<PostingRow>)> _groups(Iterable<PostingRow> rows,
      String Function(PostingRow) key, String Function(String) name) {
    final by = <String, List<PostingRow>>{};
    for (final r in rows) {
      (by[key(r)] ??= []).add(r);
    }
    return [for (final e in by.entries) (e.key, e.value)]
      ..sort((a, b) => a.$2.length != b.$2.length
          ? b.$2.length.compareTo(a.$2.length)
          : name(a.$1).compareTo(name(b.$1)));
  }

  /// What the page lists: the travellers a search names, else those of
  /// the open invoice, the invoices of the open account, or the accounts
  /// (owner, 22 Dec: the flat list was messy, the same agent and invoice
  /// again and again). With the number of travellers in it.
  (String, int, List<Widget Function()>) _listed(
      List<PostingRow> shown, List<PostingRow> onInvoice, String q) {
    String travellers(int n) => '$n traveller${n == 1 ? '' : 's'}';
    if (_invoice.isNotEmpty) {
      return ('list', onInvoice.length,
          [for (final r in onInvoice) () => _travellerRow(r)]);
    }
    final named = q.isEmpty
        ? const <PostingRow>[]
        : [
            for (final r in shown)
              if (_has(q, [r.text('name'), r.text('passportNumber')])) r,
          ];
    if (named.isNotEmpty) {
      return ('list', named.length, [
        for (final r in named) () => _travellerRow(r, where: true),
      ]);
    }
    if (_account.isNotEmpty) {
      final mine = shown.where((r) => _accountOf(r) == _account);
      return ('invoices', mine.length, [
        for (final (invoice, rows)
            in _groups(mine, (r) => r.invoice, (i) => i))
          () => _groupRow(
                key: ValueKey('missing-dates-invoice-$invoice'),
                title: 'Invoice $invoice',
                subs: ['${travellers(rows.length)} with no travel dates'],
                trailing: '${rows.length}',
                onTap: () => _go(account: _account, invoice: invoice),
              ),
      ]);
    }
    return ('agents', shown.length, [
      for (final (account, rows) in _groups(shown, _accountOf, _nameOf))
        () {
          final invoices = {for (final r in rows) r.invoice}.length;
          return _groupRow(
            key: ValueKey('missing-dates-agent-$account'),
            title: _nameOf(account, rows),
            subs: ['$invoices invoice${invoices == 1 ? '' : 's'} · '
                '${rows.length} visa${rows.length == 1 ? '' : 's'} '
                'with no travel dates'],
            trailing: '${rows.length}',
            onTap: () => _go(account: account),
          );
        },
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final phone = _phone;
    final missing = _missing;
    final q = _query.trim().toLowerCase();
    final shown = [
      for (final r in missing)
        if (q.isEmpty ||
            _has(q, [
              r.text('name'),
              r.text('passportNumber'),
              _nameOf(_accountOf(r), [r]),
              r.agentName,
              r.invoice,
            ]))
          r,
    ];
    bool onOpen(PostingRow r) =>
        _accountOf(r) == _account && r.invoice == _invoice;
    final onInvoice = shown.where(onOpen).toList();
    final (what, inList, list) = _listed(shown, onInvoice, q);
    final account = _nameOf(
        _account, missing.where((r) => _accountOf(r) == _account));

    final heading = Row(children: [
      Container(
        width: phone ? 32 : 46,
        height: phone ? 32 : 46,
        decoration: BoxDecoration(color: cc.error, shape: BoxShape.circle),
        child: Icon(Icons.warning_amber_rounded,
            size: phone ? 20 : 29, color: Colors.white),
      ),
      SizedBox(width: phone ? 10 : 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              '${missing.length} posted visa'
              '${missing.length == 1 ? '' : 's'} '
              'with no travel dates',
              key: const ValueKey('missing-dates-count'),
              style: phone
                  ? AppType.h3(color: cc.textPrimary)
                  : AppType.h2(color: cc.textPrimary)),
          if (!phone || _invoice.isEmpty)
            Text(
                _invoice.isNotEmpty
                    ? '$account · Invoice $_invoice'
                        '${_maySetDates ? ' — choose the dates once and Apply '
                            'to all, or click one traveller to set only '
                            'theirs.' : ''}'
                    : !_maySetDates
                        ? _account.isNotEmpty
                            ? '$account — open an invoice to see its '
                                'travellers.'
                            : 'Open a travel agent, then an invoice, to see '
                                'its travellers.'
                    : _account.isNotEmpty
                        ? '$account — open an invoice to add dates for all '
                            'its travellers at once.'
                        : 'Open a travel agent, then an invoice, and add the '
                            'travelling dates once for every traveller on it.',
                style: AppType.bodySmall(color: cc.textSecondary))
          else
            Text('$account · Invoice $_invoice',
                style: AppType.bodySmall(color: cc.textSecondary)),
        ]),
      ),
      IconButton(
          tooltip: 'Close',
          onPressed: _applying ? null : () => Navigator.pop(context),
          icon: const Icon(Icons.close)),
    ]);
    final said = [
      if (_saved.isNotEmpty)
        _savedLine(
            'missing-dates-saved',
            missing.isEmpty
                ? 'Every posted visa has its travel dates now.'
                : '${missing.length} posted visa'
                    '${missing.length == 1 ? ' is' : 's are'} '
                    'still without travel dates.'),
      if (_error.isNotEmpty) ...[
        const SizedBox(height: AppSpace.sm),
        Text(_error,
            key: const ValueKey('missing-dates-error'),
            style: AppType.bodySmall(color: cc.error)
                .copyWith(fontWeight: FontWeight.w700)),
      ],
    ];
    final top = [
      heading,
      if (!phone) ...said,
      SizedBox(height: phone ? AppSpace.sm : AppSpace.md),
      if (_account.isNotEmpty)
        Padding(
          padding: EdgeInsets.only(bottom: phone ? 0 : AppSpace.sm),
          child: TextButton.icon(
            key: const ValueKey('missing-dates-back'),
            onPressed: _applying
                ? null
                : () => _go(account: _invoice.isEmpty ? '' : _account),
            icon: const Icon(Icons.arrow_back, size: 17),
            label: Text(_invoice.isNotEmpty
                ? 'Back to $account invoices'
                : 'Back to all travel agents'),
          ),
        ),
      TextField(
        key: const ValueKey('missing-dates-search'),
        controller: _search,
        enabled: !_applying,
        onChanged: (v) => setState(() => _query = v),
        decoration: const InputDecoration(
          isDense: true,
          prefixIcon: Icon(Icons.search, size: 19),
          hintText: 'Search name, passport, agent or invoice',
        ),
      ),
      SizedBox(height: phone ? AppSpace.sm : AppSpace.md),
      if (_invoice.isNotEmpty && _maySetDates) ...[
        _applyPanel(onInvoice, missing.where(onOpen).length, phone),
        SizedBox(height: phone ? AppSpace.sm : AppSpace.md),
      ],
    ];
    final Widget? instead = missing.isEmpty
        ? Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.check_circle_outline, size: 44, color: cc.success),
            const SizedBox(height: 10),
            Text('All posted visas have travel dates.',
                key: const ValueKey('missing-dates-done'),
                style: AppType.body(color: cc.textPrimary)
                    .copyWith(fontWeight: FontWeight.w700)),
          ])
        : list.isEmpty
            ? Text('No traveller matches "$_query".',
                style: AppType.body(color: cc.textSecondary))
            : null;
    Widget item(BuildContext context, int i) => list[i]();
    Widget gap(BuildContext context, int i) => const SizedBox(height: 10);
    return _window('missing-dates-dialog',
        width: 1100,
        height: 0.88,
        busy: _applying,
        children: [
          // On a phone the heading, the dates and the travellers
          // scroll as one: a list under them would have no room. What
          // was said stays, above the button.
          if (phone)
            Expanded(
              child: CustomScrollView(
                key: const ValueKey('missing-dates-page'),
                slivers: [
                  SliverToBoxAdapter(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: top),
                  ),
                  if (instead != null)
                    SliverToBoxAdapter(
                        child: Padding(
                            padding: const EdgeInsets.all(AppSpace.md),
                            child: Center(child: instead)))
                  else
                    SliverList.separated(
                        key: ValueKey('missing-dates-$what'),
                        itemCount: list.length,
                        separatorBuilder: gap,
                        itemBuilder: item),
                ],
              ),
            )
          else ...[
            ...top,
            Expanded(
              child: instead != null
                  ? Center(child: instead)
                  : ListView.separated(
                      key: ValueKey('missing-dates-$what'),
                      itemCount: list.length,
                      separatorBuilder: gap,
                      itemBuilder: item),
            ),
          ],
          if (phone) ...said,
          const SizedBox(height: AppSpace.sm),
          Row(children: [
            Text('Showing $inList of ${missing.length}',
                style: AppType.bodySmall(color: cc.textSecondary)),
            const Spacer(),
            FilledButton(
                onPressed:
                    _applying ? null : () => Navigator.pop(context),
                child: const Text('Done')),
          ]),
        ]);
  }
}


/// The manual-check card (owner, 22 Dec): every row says WHY it is
/// here and what its real state is — which account and invoice it is
/// posted on, and which vendor bill goes with it — and is sorted out
/// inside this card: open the entry or the invoice, say which line of the
/// invoice is its own, confirm it is posted correctly (it leaves the card
/// and stays out until the invoice changes), or put it back to Unposted.
/// Green confirmation, counts update at once. A row whose vendor bill is
/// paid or in a closed month is Accounts' to decide about: nothing here
/// moves it.
class _ManualCheckDialog extends _EntriesPopup {
  const _ManualCheckDialog(
      {required this.serviceLabel,
      required this.stuck,
      required this.manual,
      required this.openInvoice,
      required super.board,
      required super.api,
      required super.travelApi,
      required super.changed,
      required super.refresh});
  final String serviceLabel;
  final List<StuckRow> stuck;
  final List<StuckRow> manual;

  /// Opens an invoice by its number: true when it was saved there, null
  /// when it was not found.
  final Future<bool?> Function(BuildContext context, String number)
      openInvoice;

  @override
  State<_ManualCheckDialog> createState() => _ManualCheckDialogState();
}

/// What a person answers when asked for a traveller's line, unless it is
/// the line itself.
enum _NoLine { notOnInvoice, openEntry }

class _ManualCheckDialogState
    extends _EntriesPopupState<_ManualCheckDialog> {
  late List<StuckRow> _stuck = widget.stuck;
  late List<StuckRow> _manual = widget.manual;
  String _error = '';

  /// An answer is on its way: nothing here moves until it is in.
  bool _busy = false;

  /// Asks again what is left to check. When there is no answer the card
  /// stays as it is.
  Future<void> _again() async {
    try {
      final found = await widget.api.stuckRows(widget.board.service);
      if (!mounted) return;
      setState(() {
        _stuck = found.stuck;
        _manual = found.manual;
      });
    } on PostingFailure {
      return;
    }
  }

  /// Sends one answer and says what became of it, '' when nothing was
  /// done. After a refusal the invoice or the bill is not what this card
  /// shows: it asks again.
  Future<void> _send(Future<String> Function() work) async {
    setState(() {
      _busy = true;
      _error = _saved = '';
    });
    try {
      final said = await work();
      if (said.isEmpty) return;
      widget.changed(const []);
      if (mounted) setState(() => _saved = said);
    } on PostingFailure catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      await _again();
    } catch (e, trace) {
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: trace));
      if (mounted) setState(() => _error = 'That did not work. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resolve(StuckRow r, String action,
          {bool notOnInvoice = false, StuckLine? line}) =>
      _send(() async {
        final out = await widget.api.manualResolve(r.id, action,
            invoice: r.invoice, notOnInvoice: notOnInvoice, line: line);
        _stuck = [for (final x in _stuck) if (x.id != r.id) x];
        _manual = [for (final x in _manual) if (x.id != r.id) x];
        // What was said about one may settle the others on that invoice.
        if ([..._stuck, ..._manual].any((x) => x.invoice == r.invoice)) {
          await _again();
        }
        return switch (action) {
          'confirm' => 'Saved — ${out.name} confirmed posted correctly to '
              '${out.agentName} on invoice ${out.invoice}. Removed from '
              'manual check.',
          'line' => 'Saved — "${line!.title}" on ${out.invoice} is '
              '${out.name}\'s line.${out.amountPkr == out.wasPkr ? '' : ' The '
                  'entry takes its amount: ${moneyPkr(out.amountPkr)} instead '
                  'of ${moneyPkr(out.wasPkr)}.'}',
          _ => 'Saved — ${out.name} is back to Unposted, account cleared, '
              'amount kept. Post it to the right account.',
        };
      });

  /// Sent back while the traveller is still on the invoice, he is charged
  /// there and again where he is posted next: the lines he may be on are
  /// named first.
  Future<void> _wrong(StuckRow r) async {
    if (r.openLines.isEmpty) return _resolve(r, 'unpost');
    switch (await _askLine(r, back: true)) {
      case final StuckLine his:
        await _resolve(r, 'line', line: his);
      case _NoLine.notOnInvoice:
        await _resolve(r, 'unpost', notOnInvoice: true);
      case _NoLine.openEntry:
        await _openEntry(r);
    }
  }

  Future<void> _hisLine(StuckRow r) async {
    if (await _askLine(r) case final StuckLine his) {
      await _resolve(r, 'line', line: his);
    }
  }

  static String _titleOf(StuckLine l) =>
      l.title.isEmpty ? 'A line without a title' : l.title;

  static String _billOf(StuckRow r) => 'vendor bill ${r.bill} of '
      '${moneyPkr(r.billPkr)}'
      '${r.vendorName.isEmpty ? '' : ' for ${r.vendorName}'}';

  /// Which line of the invoice is this traveller's: a [StuckLine], a
  /// [_NoLine], or null when it was not answered. [back]: asked before he
  /// goes back to Unposted.
  Future<Object?> _askLine(StuckRow r, {bool back = false}) {
    final one = r.openLines.length == 1;
    final account = r.agentName.isEmpty ? 'the account' : r.agentName;
    Widget line(BuildContext context, StuckLine l) => Container(
          key: ValueKey('manual-line-${l.line}'),
          width: double.infinity,
          margin: const EdgeInsets.only(top: AppSpace.sm),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.md, vertical: AppSpace.sm),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: cc.line),
          ),
          child: Wrap(
              spacing: AppSpace.md,
              runSpacing: AppSpace.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_titleOf(l),
                          style: AppType.body(color: cc.textPrimary)
                              .copyWith(fontWeight: FontWeight.w700)),
                      Text(
                          [
                            moneyPkr(l.amountPkr),
                            if (l.named) 'carries his name',
                            if (!l.single) 'not a line for one entry',
                          ].join(' · '),
                          style: AppType.bodySmall(color: cc.textSecondary)),
                    ]),
                if (l.single)
                  OutlinedButton(
                      key: ValueKey('manual-line-his-${l.line}'),
                      onPressed: () => Navigator.pop(context, l),
                      child: const Text('This line is his')),
              ]),
        );
    return showDialog<Object>(
        context: context,
        builder: (context) => AlertDialog(
              // On a phone there is a lot to read in it.
              insetPadding: _phone
                  ? const EdgeInsets.all(AppSpace.md)
                  : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
              title: Text(back
                  ? 'Is ${r.name} still on ${r.invoice}?'
                  : 'Which line of ${r.invoice} is ${r.name}\'s?'),
              content: SizedBox(
                width: 560,
                child: SingleChildScrollView(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                            back
                                ? '${one ? 'This line is' : 'These lines are'} '
                                    'still on the invoice, charged to '
                                    '$account, and no entry is matched to '
                                    '${one ? 'it' : 'them'}:'
                                : 'No entry is matched to '
                                    '${one ? 'this line' : 'these lines'}. '
                                    'The entry will get the amount of '
                                    '${one ? 'this line' : 'the line you choose'}. '
                                    'You can correct it afterwards.',
                            key: const ValueKey('manual-line-text'),
                            style: AppType.body(color: cc.textPrimary)),
                        for (final l in r.openLines) line(context, l),
                        if (back) ...[
                          const SizedBox(height: AppSpace.md),
                          Text(
                              'If ${one ? 'it' : 'one of them'} is ${r.name}, '
                              'do not put the entry back, or the traveller is '
                              'charged twice: say which line is his and change '
                              'the account in the entry, or take the line off '
                              'the invoice.'
                              '${r.bill.isEmpty ? '' : ' If you put it '
                                  'back, ${_billOf(r)} is cancelled.'}',
                              key: const ValueKey('manual-back-text'),
                              style: AppType.body(color: cc.textPrimary)),
                        ],
                      ]),
                ),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel')),
                if (back) ...[
                  OutlinedButton(
                      key: const ValueKey('manual-not-on-open'),
                      onPressed: () =>
                          Navigator.pop(context, _NoLine.openEntry),
                      child: const Text('Open entry')),
                  FilledButton(
                      key: const ValueKey('manual-not-on-yes'),
                      onPressed: () =>
                          Navigator.pop(context, _NoLine.notOnInvoice),
                      child: const Text(
                          'Not on this invoice: back to Unposted')),
                ],
              ],
            ));
  }

  Future<void> _approveAllStuck() => _send(() async {
        final asked = _stuck.length;
        final n = await widget.api
            .reconcileStuck([for (final r in _stuck) r.id]);
        _stuck = const [];
        if (n < asked) await _again();
        return 'Saved — $n row${n == 1 ? '' : 's'} back to Unposted, '
            'amounts kept.';
      });

  Future<void> _openEntry(StuckRow r) async {
    final row = [for (final x in _board.rows) if (x.id == r.id) x].firstOrNull;
    if (row == null) {
      setState(() => _error =
          'This entry is not on the board just now — close this card '
          'and refresh, then open it from Posted.');
      return;
    }
    // Its account or its line may be another one now.
    if (!await _open(row) || !mounted) return;
    setState(() => _error = '');
    await _again();
  }

  /// The invoice itself, where a line is given back its name or taken
  /// off. Once it is saved its entries have followed it.
  Future<void> _openInvoice(StuckRow r) => _send(() async {
        final saved = await widget.openInvoice(context, r.invoice);
        if (saved == null) {
          throw PostingFailure('Invoice ${r.invoice} was not found.');
        }
        if (!saved) return '';
        await _again();
        final fresh = await widget.refresh();
        if (fresh != null && mounted) setState(() => _show(fresh));
        return 'Invoice ${r.invoice} is saved.';
      });

  Widget _rowCard(StuckRow r, {required bool manual}) {
    void Function()? unlessBusy(Future<void> Function(StuckRow) press) =>
        _busy ? null : () => press(r);
    return Container(
      key: ValueKey('manual-row-${r.id}'),
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(
                '${r.name}'
                '${r.passport.isEmpty ? '' : ' · ${r.passport}'}',
                style: AppType.body(color: cc.textPrimary)
                    .copyWith(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 10),
          Text(moneyPkr(r.amountPkr),
              style: AppType.body(color: cc.textPrimary)
                  .copyWith(fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 4),
        Text(
            r.notPosted
                ? 'Not posted · ${r.agentName.isEmpty ? 'No account chosen'
                    : 'Account chosen: ${r.agentName}'}'
                : 'Posted to ${r.agentName.isEmpty ? 'no account' : r.agentName}'
                    ' · Invoice ${r.invoice}'
                    '${r.invoiceStatus.isEmpty ? '' : ' (${r.invoiceStatus})'}',
            style: AppType.bodySmall(color: cc.textSecondary)),
        const SizedBox(height: 4),
        Text('Why here: ${r.reason}',
            style: AppType.bodySmall(color: cc.textPrimary)),
        // Which vendor bill goes when the row goes back, before anybody
        // presses. Under Needs Accounts the reason names it already.
        if (r.bill.isNotEmpty && !r.needsAccounts) ...[
          const SizedBox(height: 4),
          Text(
              r.billHold.isEmpty
                  ? 'Has ${_billOf(r)}.'
                  : '${r.billHold}: the row cannot go back to Unposted '
                      'before Accounts has decided about that bill.',
              key: ValueKey('manual-bill-${r.id}'),
              style: AppType.bodySmall(
                  color: r.billHold.isEmpty ? cc.textSecondary : cc.warning)),
        ],
        if (r.paidPkr > 0) ...[
          const SizedBox(height: 4),
          Text(
              'Money was received on this invoice '
              '(${moneyPkr(r.paidPkr)}) — sorting this out does '
              'not move that receipt.',
              style: AppType.bodySmall(color: cc.warning)),
        ],
        const SizedBox(height: AppSpace.sm),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
            key: ValueKey('manual-open-${r.id}'),
            onPressed: unlessBusy(_openEntry),
            icon: const Icon(Icons.open_in_new, size: 16),
            label: const Text('Open entry'),
          ),
          if (r.reasonCode != 'invoice-missing' && r.reasonCode != 'deleted')
            OutlinedButton.icon(
              key: ValueKey('manual-invoice-${r.id}'),
              onPressed: unlessBusy(_openInvoice),
              icon: const Icon(Icons.receipt_long_outlined, size: 16),
              label: const Text('Open invoice'),
            ),
          if (manual && r.openLines.any((l) => l.single))
            OutlinedButton.icon(
              key: ValueKey('manual-line-of-${r.id}'),
              onPressed: unlessBusy(_hisLine),
              icon: const Icon(Icons.playlist_add_check, size: 16),
              label: const Text('Which line is his?'),
            ),
          if (manual)
            FilledButton.icon(
              key: ValueKey('manual-confirm-${r.id}'),
              onPressed: unlessBusy((r) => _resolve(r, 'confirm')),
              icon: const Icon(Icons.check, size: 16),
              label: const Text('Posted correctly — confirm'),
            ),
          if (!r.needsAccounts && !r.notPosted)
            OutlinedButton.icon(
              key: ValueKey('manual-unpost-${r.id}'),
              onPressed: unlessBusy(_wrong),
              icon: const Icon(Icons.undo, size: 16),
              label: const Text('Wrong — back to Unposted'),
            ),
        ]),
      ]),
    );
  }

  List<Widget> _part(String title, List<StuckRow> rows,
          {Key? key, required String about, bool manual = false}) =>
      [
        if (rows.isNotEmpty) ...[
          Text('$title (${rows.length})',
              key: key,
              style: AppType.body(color: cc.textPrimary)
                  .copyWith(fontWeight: FontWeight.w700)),
          Text(about, style: AppType.bodySmall(color: cc.textSecondary)),
          const SizedBox(height: AppSpace.sm),
          for (final r in rows) _rowCard(r, manual: manual),
          const SizedBox(height: AppSpace.sm),
        ],
      ];

  @override
  Widget build(BuildContext context) {
    final total = _stuck.length + _manual.length;
    final top = [
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                total == 0
                    ? 'All sorted out'
                    : '$total ${widget.serviceLabel} '
                        'row${total == 1 ? '' : 's'} to check',
                key: const ValueKey('manual-check-count'),
                style: _phone
                    ? AppType.h3(color: cc.textPrimary)
                    : AppType.h2(color: cc.textPrimary)),
            Text(
                'Each row says why it is here and where it is posted. Sort '
                'it out here: confirm it is posted correctly, open the entry '
                'or the invoice, or put it back to Unposted. Nothing moves '
                'until you choose.',
                style: AppType.bodySmall(color: cc.textSecondary)),
          ]),
        ),
        IconButton(
            tooltip: 'Close',
            onPressed: _busy ? null : () => Navigator.pop(context),
            icon: const Icon(Icons.close)),
      ]),
    ];
    final said = [
      if (_saved.isNotEmpty)
        _savedLine('manual-check-done',
            total == 0 ? '' : '$total left to check.'),
      if (_error.isNotEmpty)
        Container(
          key: const ValueKey('manual-check-error'),
          width: double.infinity,
          margin: const EdgeInsets.only(top: AppSpace.md),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: cc.error.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: cc.error),
          ),
          child: Text(_error),
        ),
    ];
    final rows = total == 0
        ? [
            Center(
              child: Text(
                  'Nothing left to check. Every posted row is on its invoice.',
                  style: AppType.body(color: cc.textSecondary)),
            ),
          ]
        : [
            ..._part('Need a manual check',
                [
                  for (final r in _manual)
                    if (!r.needsAccounts && !r.notPosted) r,
                ],
                manual: true,
                about: 'Put back to Unposted, the account is cleared and the '
                    'selling amount kept. The vendor bill named on the row is '
                    'cancelled; it is raised again when the row is posted '
                    'again.'),
            ..._part('Check manually — not changed by this',
                [for (final r in _manual) if (r.notPosted) r],
                key: const ValueKey('posting-same-name'),
                about: 'Nothing is unposted or moved for these '
                    '${widget.serviceLabel} rows here. Somebody else: open '
                    'the entry and post it. The same person: tick the row in '
                    'the Unposted list and press Set aside.'),
            ..._part('Needs Accounts — not changed by this',
                [for (final r in _manual) if (r.needsAccounts) r],
                key: const ValueKey('posting-stuck-accounts'),
                about: 'The vendor bill of each row below is paid, or dated '
                    'in a closed month, so it was not cancelled and the row '
                    'stays Posted. Accounts decides what happens to that '
                    'bill and its payment. Once the bill is free, the row '
                    'can be put back to Unposted here.'),
            ..._part(
                'Taken off their invoice, still showing the old account',
                _stuck,
                key: const ValueKey('posting-stuck-summary'),
                about: 'Put back to Unposted, the account is cleared and the '
                    "selling amount kept. A row's vendor bill, if it has "
                    'one, is cancelled; it is raised again when the row is '
                    'posted again. Nothing is deleted.'),
          ];
    return _window('manual-check-dialog',
        width: 920,
        height: 0.84,
        busy: _busy,
        children: [
          // On a phone the heading scrolls away with the rows. What was
          // said stays, above the buttons.
          if (!_phone) ...[...top, ...said],
          if (!_phone) const SizedBox(height: AppSpace.md),
          Expanded(
            child: ListView(
                key: const ValueKey('manual-check-list'),
                children: [
                  if (_phone) ...[...top, const SizedBox(height: AppSpace.md)],
                  ...rows,
                ]),
          ),
          if (_phone) ...said,
          const SizedBox(height: AppSpace.md),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: const Text('Close')),
            if (_stuck.isNotEmpty) ...[
              const SizedBox(width: 8),
              FilledButton(
                  key: const ValueKey('posting-stuck-approve'),
                  onPressed: _busy ? null : _approveAllStuck,
                  child: Text('Put ${_stuck.length} back to Unposted')),
            ],
          ]),
        ]);
  }
}


/// The rows automatic sync already brought back Unposted, in one
/// popup (owner, 22 Dec: See Unposted showed nothing up front).
/// Each row says which invoice it came off and why; a click opens
/// its card, ready to post to the right account. Saving there
/// posts the row, shows the green confirmation here, and the row
/// leaves this list with the count dropping at once (owner,
/// 22 Dec: it stayed stuck with no sign anything had moved).
class _ReturnedDialog extends _EntriesPopup {
  const _ReturnedDialog(
      {required this.serviceLabel,
      required super.board,
      required super.api,
      required super.travelApi,
      required super.changed,
      required super.refresh});
  final String serviceLabel;

  @override
  State<_ReturnedDialog> createState() => _ReturnedDialogState();
}

class _ReturnedDialogState extends _EntriesPopupState<_ReturnedDialog> {
  List<PostingRow> get _rows => [
        for (final r in _board.rows)
          if (r.cameBack) r,
      ];

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return _window('returned-dialog',
        width: 920,
        height: 0.82,
        busy: false,
        children: [
          Row(children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        '${rows.length} ${widget.serviceLabel} '
                        'row${rows.length == 1 ? '' : 's'} back '
                        'to Unposted',
                        key: const ValueKey('returned-count'),
                        style: _phone
                            ? AppType.h3(color: cc.textPrimary)
                            : AppType.h2(color: cc.textPrimary)),
                    Text(
                        'Taken off an invoice or agent account, '
                        'so they came back by themselves'
                        '${rows.any((r) => r.putBack) ? ', or put back '
                            'by a person' : ''}. The '
                        'selling amount is kept'
                        '${!_board.canImport ? '.' : '; click a row, '
                            'choose the right account and save'
                            '${_board.canPost ? ' — it posts into that '
                                'account at once. Several for one '
                                'agent? Tick them in the list and press '
                                'Post to account.' : '. Accounts posts '
                                'it.'}'}',
                        style: AppType.bodySmall(color: cc.textSecondary)),
                  ]),
            ),
            IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close)),
          ]),
          if (_saved.isNotEmpty)
            _savedLine(
                'returned-saved',
                rows.isEmpty
                    ? 'Nothing is left in this list.'
                    : '${rows.length} left in this list.'),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: rows.isEmpty
                ? Center(
                    child: Text('All posted. Nothing is waiting here.',
                        style: AppType.body(color: cc.textSecondary)))
                : ListView.separated(
                    key: const ValueKey('returned-list'),
                    itemCount: rows.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) => _row(rows[i]),
                  ),
          ),
          const SizedBox(height: AppSpace.sm),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Done')),
          ),
        ]);
  }

  /// One row: who it is, why it came back and its amount, which stands
  /// beside the name on a phone.
  Widget _row(PostingRow r) {
    final name = Text(
        r.text('name').isEmpty ? 'Entry ${r.line}' : r.text('name'),
        style: AppType.body(color: cc.textPrimary)
            .copyWith(fontWeight: FontWeight.w700));
    final amount = [
      const SizedBox(width: 14),
      Text(r.salePkr > 0 ? moneyPkr(r.salePkr) : '',
          style: AppType.bodySmall(color: cc.textPrimary)
              .copyWith(fontWeight: FontWeight.w700)),
    ];
    return Material(
      color: cc.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        key: ValueKey('returned-row-${r.id}'),
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: () => _open(r),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: cc.line),
          ),
          child: Row(children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _phone
                        ? Row(children: [Expanded(child: name), ...amount])
                        : name,
                    const SizedBox(height: 3),
                    Text(r.wentBack!.reason,
                        style: AppType.bodySmall(color: cc.textSecondary)),
                  ]),
            ),
            if (!_phone) ...amount,
            const SizedBox(width: 6),
            Icon(Icons.chevron_right, color: cc.textTertiary),
          ]),
        ),
      ),
    );
  }
}

/// The pencil: one row that is not posted yet, box by box. Only the
/// boxes that were changed are sent, like in the entry's window. A hotel
/// stay has its dates picked, its nights counted and its price worked out,
/// with the boxes of the posting window.
class _EditDialog extends ConsumerStatefulWidget {
  const _EditDialog(
      {required this.row, required this.board, required this.api});
  final PostingRow row;
  final PostingBoard board;
  final ServicePostingApi api;

  @override
  ConsumerState<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends ConsumerState<_EditDialog> {
  late final _fields = widget.board.fields;
  late final bool _stays = isStayBoard(widget.board);
  late final _shown = {
    for (final f in _fields)
      if (f.key != 'agent')
        f.key: f.key == 'salePkr' && widget.row.salePkr == 0 ||
                _stays && _noCount(widget.row, f.key)
            ? ''
            : widget.row.shown(f.key),
  };
  late final _c = {
    for (final e in _shown.entries)
      e.key: TextEditingController(text: e.value),
  };

  /// The price of a hotel stay; null for the other services, which have
  /// their rupees in a box.
  late final DailyRoe _daily;
  late final StayPrice? _price;

  /// Why the row failed its checks, and why the last save did not go
  /// through.
  late final List<String> _errors = widget.row.errors;
  String _error = '';
  bool _saving = false;

  /// A save was sent and did not go through as it was: the list behind may
  /// show what was before, and is read again when this window closes.
  bool _behind = false;

  /// As in the entry's window: the bookings this one looks the same as,
  /// and those a person said here are others.
  List<String> _twins = const [];
  Set<String> _others = const {};

  @override
  void initState() {
    super.initState();
    _daily = DailyRoe(ref.read(fxApiProvider));
    _price = !_stays
        ? null
        : StayPrice(_daily,
            what: 'Rate',
            saved: SavedPrice.rateOf(widget.row),
            stay: HotelStay.of(widget.row.fields));
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _price?.dispose();
    _daily.dispose();
    super.dispose();
  }

  /// [different]: the same once more, and it is a booking of its own.
  Future<void> _save({bool different = false}) async {
    _others = different ? {..._others, ..._twins} : const {};
    final price = _price;
    if (price != null && price.problem.isNotEmpty) {
      return setState(() => _error = '${price.problem} Nothing was saved.');
    }
    setState(() {
      _saving = true;
      _error = '';
      _twins = const [];
    });
    const dates = ['travelDate', 'returnDate'];
    final typed = {
      for (final e in _c.entries)
        if (e.key == 'salePkr' && price != null) ...{
          if (price.changed) e.key: price.pkr > 0 ? '${price.pkr}' : '',
        } else if (e.value.text.trim() != _shown[e.key]!.trim())
          e.key: e.value.text,
    };
    // A visa's two dates belong together, and go with what was shown.
    final dated = widget.board.service == 'visa' &&
        dates.any(typed.containsKey);
    final priced = price != null && price.changed;
    final api = widget.api.withAnswers(different: _others);
    try {
      final errors = await api.updatePriced(
          widget.row.id,
          {
            ...typed,
            if (dated)
              for (final k in dates) k: _c[k]?.text ?? '',
          },
          travelSeen: dated
              ? (
                  departure: _shown['travelDate'] ?? '',
                  returnDate: _shown['returnDate'] ?? '',
                )
              : null,
          pricedAt: priced ? (fx: price.fx) : null,
          pricing: priced ? (price: price.toSave) : null,
          roeReason: priced ? price.reasonText : '');
      if (!mounted) return;
      if (errors.isEmpty) return Navigator.pop(context, true);
      setState(() {
        _error = errors.join(' ');
        _saving = false;
        _behind = true;
      });
    } on PostingFailure catch (e) {
      if (!mounted) return;
      if (e.message.startsWith(kSayWhy)) price?.askWhy();
      setState(() {
        _error = _refusal(e);
        _twins = e.twins;
        _saving = false;
        _behind = true;
      });
    } catch (e, trace) {
      // Nothing the server said. The window must not stay locked.
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: trace));
      if (!mounted) return;
      setState(() {
        _error = 'That did not work. Try again.';
        _saving = false;
        _behind = true;
      });
    }
  }

  Widget _box(PostingField f) => f.type == 'gender'
      ? _GenderPick(
          key: ValueKey('posting-edit-${f.key}'),
          label: '${f.label}${f.need ? ' (fill in later)' : ''}',
          controller: _c[f.key]!)
      : TextField(
          key: ValueKey('posting-edit-${f.key}'),
          controller: _c[f.key],
          autofocus: f.key == _fields.first.key,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
              isDense: true,
              errorText: StayFactsBoxes.unreadWords(
                  widget.row.unread[f.key], _c[f.key]!.text),
              errorMaxLines: 4,
              labelText: '${StayFactsBoxes.labelOf(f)}'
                  '${f.type == 'date' ? ' (year-month-day)' : ''}'),
          onChanged: widget.row.unread.containsKey(f.key)
              ? (_) => setState(() {})
              : null,
          onSubmitted: f.key == _fields.last.key ? (_) => _save() : null,
        );

  @override
  Widget build(BuildContext context) {
    final price = _price;
    Widget message(String text, {Key? key}) => Text(text,
        key: key, style: AppType.bodySmall(color: cc.error));
    // However it is closed. While a save is under way it stays.
    return PopScope<bool>(
      canPop: !_behind && !_saving,
      onPopInvokedWithResult: (closed, _) {
        if (!closed && !_saving) Navigator.pop(context, true);
      },
      child: AlertDialog(
      title: Text('Correct row ${widget.row.line}'),
      // On a phone the boxes need the width.
      insetPadding: MediaQuery.sizeOf(context).width < 700
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 16)
          : null,
      content: SizedBox(
        width: 460,
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  // Room for the label on the first box's edge.
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_errors.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: message(_errors.join(' '),
                                key: _error.isEmpty
                                    ? const ValueKey('posting-edit-errors')
                                    : null),
                          ),
                        for (final f in _fields)
                          if (price != null && f.key == 'checkIn') ...[
                            StayFactsBoxes(
                                id: 'posting-edit',
                                fields: _fields,
                                boxes: _c,
                                unread: widget.row.unread,
                                onChanged: (stay) =>
                                    setState(() => price.stay = stay)),
                            const SizedBox(height: 12),
                            HotelPriceBlock(
                                id: 'posting-edit-price',
                                amountKey: 'posting-edit-salePkr',
                                price: price,
                                wholeLabel: 'Sale amount for the whole stay'),
                            const SizedBox(height: 12),
                          ] else if (f.key != 'agent' &&
                              (price == null ||
                                  f.key != 'salePkr' &&
                                      !StayFactsBoxes.keys.contains(f.key)))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _box(f),
                            ),
                      ]),
                ),
              ),
              // Over the buttons and never scrolled away.
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: message(_error,
                      key: const ValueKey('posting-edit-errors')),
                ),
            ]),
      ),
      actions: [
        TextButton(
            onPressed: _saving
                ? null
                : () => Navigator.maybePop(context, false),
            child: const Text('Cancel')),
        if (_twins.isNotEmpty)
          TextButton(
              key: const ValueKey('posting-edit-different'),
              onPressed: _saving ? null : () => _save(different: true),
              child: const Text(_anotherBooking)),
        FilledButton(
            key: const ValueKey('posting-edit-save'),
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save')),
      ],
      ),
    );
  }
}

/// What a person answers when a row looks the same as one that is there.
const _anotherBooking = 'A different booking';

/// Why a save was refused, for the window it is read in. A row that was
/// posted meanwhile is answered with the way to its Edit, and until the import
/// with "Open View on the row and edit it there": he is in that window, and it
/// shows what was before.
String _refusal(PostingFailure e) =>
    e.message.contains(RegExp('press Edit|Open View on the row'))
        ? 'Somebody posted this entry meanwhile. Close this window and open '
            'it again.'
        : e.message;

/// A count of rooms or guests that nobody wrote: the box is empty, and says
/// no 0.
bool _noCount(PostingRow r, String key) =>
    (key == 'rooms' || key == 'guests') && num.tryParse(r.text(key)) == 0;

/// Male or Female, written into [controller] so the row saves it with
/// the other fields. A value from the sheet that is neither (a failed
/// row) stays listed until it is corrected.
class _GenderPick extends StatefulWidget {
  const _GenderPick(
      {super.key, required this.label, required this.controller});
  final String label;
  final TextEditingController controller;

  @override
  State<_GenderPick> createState() => _GenderPickState();
}

class _GenderPickState extends State<_GenderPick> {
  @override
  Widget build(BuildContext context) {
    final now = widget.controller.text;
    final options = ['', 'Male', 'Female', if (!['', 'Male', 'Female'].contains(now)) now];
    // On a phone it is as wide as its box, whatever the sheet said.
    final phone = MediaQuery.sizeOf(context).width < 700;
    return DropdownButtonFormField<String>(
      initialValue: now,
      isDense: true,
      isExpanded: phone,
      decoration: InputDecoration(isDense: true, labelText: widget.label),
      items: [
        for (final o in options)
          DropdownMenuItem(
              value: o,
              child: Text(o.isEmpty ? 'Not given' : o,
                  overflow: phone ? TextOverflow.ellipsis : null)),
      ],
      onChanged: (v) => setState(() => widget.controller.text = v ?? ''),
    );
  }
}
